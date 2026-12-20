import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../models/media_models.dart';
import '../models/youtube_result.dart';
import '../services/ffmpeg_args.dart';
import '../services/ffmpeg_service.dart';
import '../services/library_service.dart';
import '../services/playback_guard.dart';
import '../services/queue_nav.dart';
import '../services/sync_service.dart';
import '../services/youtube_audio_service.dart';
import '../theme/aura_theme.dart';

/// Cubos de 100 ms: suficiente para el karaoke sin rebuilds por cada tick.
int positionNotifyBucket(Duration position) =>
    position.inMilliseconds ~/ 100;

class AppState extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  AppState(this._lib, {Player? player}) : _player = player;
  final LibraryService _lib;
  Player? _player;
  Player get player => _player ??= Player();
  final Uuid _uuid = const Uuid();
  final YoutubeAudioService _yt = YoutubeAudioService();
  final FfmpegService _ffmpeg = FfmpegService();

  bool ready = false;
  String? busyMessage;

  List<Track> tracks = <Track>[];
  List<MediaJob> jobs = <MediaJob>[];
  List<PlaylistCard> playlists = <PlaylistCard>[];
  String downloadDir = '';
  String defaultConvertFormat = 'mp3';
  bool downloadConsentAccepted = false;

  static const Map<String, int> conversionPresets = <String, int>{
    'mp3_320': 320,
    'mp3_192': 192,
    'mp3_128': 128,
    'm4a_192': 192,
    'flac': 0,
    'wav': 0,
    'ogg_160': 160,
  };

  Track? current;
  List<Track> queue = <Track>[];
  int queueIndex = -1;
  bool playing = false;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double volume = 80;
  bool muted = false;
  double _volumeBeforeMute = 80;
  String? error;

  // Lyrics / queue extras
  double lyricsOffsetSec = 0.0;
  bool showLyrics = true;
  List<RecentEntry> recents = <RecentEntry>[];

  // Playback extras
  double playbackRate = 1.0;
  bool crossfadeEnabled = false;
  int crossfadeSeconds = 3;
  int _fadeToken = 0;
  Timer? _sleepTimer;
  Timer? _watchScanTimer;
  Duration? sleepRemaining;
  bool auroraEnabled = true;
  bool beatBuddyEnabled = false;
  String skin = 'wave';
  bool miniPlayerMode = false;
  String djMode = 'off'; // off,chill,energia,enfoque,noche
  List<String> watchFolders = <String>[];

  // Sincronización Wi-Fi (PC servidor, móvil cliente)
  static const AuraSyncClient syncClient = AuraSyncClient();
  AuraSyncService? _syncService;
  bool syncServerRunning = false;
  int syncPort = 0;
  String syncCode = '';
  String syncHost = '';
  String syncToken = '';
  String syncDeviceId = '';
  String syncDeviceName = '';
  String syncServerName = '';
  SyncScope syncScope = SyncScope.global;
  List<SyncTrustedDevice> syncTrusted = <SyncTrustedDevice>[];
  Map<String, String> syncPending = <String, String>{};
  bool syncBusy = false;
  String syncMessage = '';
  String syncProgress = '';
  SyncPlan? _syncPreparedPlan;

  // YouTube search
  bool ytSearching = false;
  String ytQuery = '';
  List<YoutubeAudioResult> ytResults = <YoutubeAudioResult>[];
  String? ytError;
  Timer? _ytDebounce;
  int _ytSearchToken = 0;

  final Map<String, http.Client> _dlClients = <String, http.Client>{};
  final Map<String, FfmpegTask> _convProcs = <String, FfmpegTask>{};

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _playSub;
  StreamSubscription<bool>? _compSub;
  StreamSubscription<String>? _errorSub;
  int _lastPosNotifyBucket = -1;

  void _resetPositionNotify() => _lastPosNotifyBucket = -1;

  Future<void> init() async {
    busyMessage = 'Cargando tu biblioteca...';
    notifyListeners();
    bool syncIdentityChanged = false;
    bool pathsFixed = false;
    try {
      playlists = await _lib.loadPlaylists();
      tracks = await _lib.loadTracks();
      jobs = await _lib.loadJobs();
      final Map<String, dynamic> s = await _lib.loadSettings();
      final String configuredDir = ((s['downloadDir'] as String?) ?? '').trim();
      // Una cadena vacía no es null: sin esta comprobación las descargas se
      // guardaban con rutas relativas y media_kit no podía abrirlas.
      downloadDir = configuredDir.isEmpty
          ? (await _lib.downloadsDir()).path
          : p.normalize(configuredDir);
      tracks = tracks.map((Track t) {
        final String? raw = t.localPath;
        if (raw == null || raw.trim().isEmpty || p.isAbsolute(raw)) return t;
        final String resolved = resolveExistingMediaPath(raw, downloadDir);
        if (resolved == raw) return t;
        pathsFixed = true;
        return t.copyWith(localPath: resolved);
      }).toList();
      defaultConvertFormat = (s['defaultConvertFormat'] as String?) ?? 'mp3';
      downloadConsentAccepted = (s['downloadConsentAccepted'] ?? false) as bool;
      volume = ((s['volume'] ?? 80) as num).toDouble();
      muted = (s['muted'] ?? false) as bool;
      _volumeBeforeMute = ((s['volumeBeforeMute'] ?? volume) as num).toDouble();
      lyricsOffsetSec = ((s['lyricsOffsetSec'] ?? 0.0) as num).toDouble();
      showLyrics = (s['showLyrics'] ?? true) as bool;
      playbackRate = ((s['playbackRate'] ?? 1.0) as num).toDouble();
      crossfadeEnabled = (s['crossfadeEnabled'] ?? false) as bool;
      crossfadeSeconds = (s['crossfadeSeconds'] ?? 3) as int;
      auroraEnabled = (s['auroraEnabled'] ?? true) as bool;
      beatBuddyEnabled = (s['beatBuddyEnabled'] ?? false) as bool;
      skin = (s['skin'] ?? 'wave') as String;
      AuraColors.applySkin(
        skinPalettes.firstWhere(
          (SkinPalette p) => p.id == skin,
          orElse: () => skinPalettes.first,
        ),
      );
      miniPlayerMode = (s['miniPlayerMode'] ?? false) as bool;
      djMode = (s['djMode'] ?? 'off') as String;
      watchFolders =
          ((s['watchFolders'] as List<dynamic>?) ?? const <dynamic>[])
              .cast<String>();
      final String loadedId = (s['syncDeviceId'] as String?)?.trim() ?? '';
      final String loadedName = (s['syncDeviceName'] as String?)?.trim() ?? '';
      syncDeviceId = loadedId.isEmpty ? _uuid.v4() : loadedId;
      syncDeviceName = loadedName.isEmpty ? _deviceName() : loadedName;
      syncIdentityChanged = loadedId.isEmpty || loadedName.isEmpty;
      syncHost = (s['syncHost'] ?? '') as String;
      syncToken = (s['syncToken'] ?? '') as String;
      syncScope = (s['syncScope'] ?? 'global') == 'device'
          ? SyncScope.device
          : SyncScope.global;
      syncTrusted =
          ((s['syncTrusted'] as List<dynamic>?) ?? const <dynamic>[])
              .whereType<Map>()
              .map(
                (Map e) =>
                    SyncTrustedDevice.fromJson(e.cast<String, dynamic>()),
              )
              .toList();
      final Map<String, dynamic> session = await _lib.loadSession();
      final List<dynamic> rq =
          (session['queue'] as List<dynamic>?) ?? const <dynamic>[];
      final List<String> qids = rq.whereType<String>().toList();
      queue = qids
          .map(
            (id) => tracks
                .where((t) => t.id == id)
                .cast<Track?>()
                .firstWhere((e) => true, orElse: () => null),
          )
          .whereType<Track>()
          .toList();
      queueIndex = (session['queueIndex'] ?? -1) as int;
      if (queueIndex >= queue.length) queueIndex = queue.isEmpty ? -1 : 0;
      final String? curId = session['currentId'] as String?;
      if (curId != null) {
        for (final Track tr in tracks) {
          if (tr.id == curId) {
            current = tr;
            break;
          }
        }
      }
      final List<dynamic> rr =
          (session['recents'] as List<dynamic>?) ?? const <dynamic>[];
      recents = rr
          .whereType<Map>()
          .map((e) => RecentEntry.fromJson(e.cast<String, dynamic>()))
          .toList();
      try {
        await player.setVolume(effectiveVolume(muted: muted, volume: volume));
        _posSub = player.stream.position.listen((Duration d) {
          position = d;
          // Throttle suave: 10 veces/seg evita el karaoke retrasado sin
          // notificar en cada tick del reproductor.
          final int bucket = positionNotifyBucket(d);
          if (bucket == _lastPosNotifyBucket) return;
          _lastPosNotifyBucket = bucket;
          notifyListeners();
        });
        _durSub = player.stream.duration.listen((Duration d) {
          duration = d;
          final Track? cur = current;
          if (cur != null && d > Duration.zero && cur.duration != d) {
            _updateTrack(cur.id, cur.copyWith(duration: d));
          }
          notifyListeners();
        });
        _playSub = player.stream.playing.listen((bool v) {
          playing = v;
          notifyListeners();
        });
        _compSub = player.stream.completed.listen((bool done) {
          if (done) unawaited(_onTrackCompleted());
        });
        _errorSub = player.stream.error.listen((String message) {
          if (message.trim().isEmpty) return;
          error = 'Error de reproducción: $message';
          notifyListeners();
        });
      } catch (_) {
        // sin backend de audio (tests/entorno limitado)
      }
      // La sesión guarda la pista actual, pero el reproductor arranca vacío.
      // Se vuelve a abrir en pausa para que el botón de play tenga media.
      final Track? restored = current;
      final String? restoredPath = restored?.localPath == null
          ? null
          : resolveExistingMediaPath(restored!.localPath!, downloadDir);
      if (restoredPath != null &&
          restoredPath.isNotEmpty &&
          File(restoredPath).existsSync() &&
          !isPathBeingWritten(jobs, restoredPath)) {
        try {
          _resetPositionNotify();
          await player.open(Media(restoredPath), play: false);
          await player.setRate(playbackRate);
        } catch (_) {
          // Archivo no reproducible o sin backend de audio.
        }
      }
    } catch (_) {
      // primer arranque o entorno sin plugins
      try {
        downloadDir = (await _lib.downloadsDir()).path;
      } catch (_) {}
    }

    if (playlists.isEmpty) {
      playlists = _lib.defaultPlaylists();
    }
    // mark stale running jobs as failed (app restarted)
    bool changed = false;
    jobs = jobs.map((MediaJob j) {
      if (j.state == JobState.running || j.state == JobState.queued) {
        changed = true;
        return j.copyWith(
          state: JobState.failed,
          subtitle: 'Interrumpido al cerrar la app',
          error: 'Interrumpido',
        );
      }
      return j;
    }).toList();
    if (changed) {
      try {
        await _lib.saveJobs(jobs);
      } catch (_) {}
    }
    _refreshPlaylistCounts();
    if (syncIdentityChanged || pathsFixed) {
      try {
        await _persist();
      } catch (_) {}
    }
    ready = true;
    busyMessage = null;
    _startWatchScanTimer();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _lib.saveTracks(tracks);
    await _lib.saveJobs(jobs);
    await _lib.savePlaylists(playlists);
    await _lib.saveSettings(<String, dynamic>{
      'downloadDir': downloadDir,
      'defaultConvertFormat': defaultConvertFormat,
      'downloadConsentAccepted': downloadConsentAccepted,
      'volume': volume,
      'muted': muted,
      'volumeBeforeMute': _volumeBeforeMute,
      'lyricsOffsetSec': lyricsOffsetSec,
      'showLyrics': showLyrics,
      'playbackRate': playbackRate,
      'crossfadeEnabled': crossfadeEnabled,
      'crossfadeSeconds': crossfadeSeconds,
      'auroraEnabled': auroraEnabled,
      'beatBuddyEnabled': beatBuddyEnabled,
      'skin': skin,
      'miniPlayerMode': miniPlayerMode,
      'djMode': djMode,
      'watchFolders': watchFolders,
      'syncDeviceId': syncDeviceId,
      'syncDeviceName': syncDeviceName,
      'syncHost': syncHost,
      'syncToken': syncToken,
      'syncScope': syncScope.name,
      'syncTrusted': syncTrusted
          .map((SyncTrustedDevice d) => d.toJson())
          .toList(),
    });
    await _lib.saveSession(<String, dynamic>{
      'queue': queue.map((t) => t.id).toList(),
      'queueIndex': queueIndex,
      'currentId': current?.id,
      'recents': recents.map((r) => r.toJson()).toList(),
    });
  }

  Future<void> importFiles() async {
    error = null;
    busyMessage = 'Importando archivos...';
    notifyListeners();
    try {
      final List<Track> added = await _lib.pickAndImportFiles();
      busyMessage = null;
      await _mergeTracks(added);
    } catch (e) {
      busyMessage = null;
      error = 'No se pudieron importar archivos: $e';
      notifyListeners();
    }
  }

  Future<void> scanFolder() async {
    error = null;
    busyMessage = 'Escaneando carpeta...';
    notifyListeners();
    try {
      final List<Track> added = await _lib.scanFolder();
      busyMessage = null;
      await _mergeTracks(added);
    } catch (e) {
      busyMessage = null;
      error = 'No se pudo escanear la carpeta: $e';
      notifyListeners();
    }
  }

  Future<void> _mergeTracks(List<Track> added) async {
    if (added.isEmpty) {
      notifyListeners();
      return;
    }
    final Set<String> known = tracks.map((t) => t.localPath ?? '').toSet();
    final List<Track> fresh = <Track>[];
    for (final Track t in added) {
      final String? lp = t.localPath;
      if (lp != null && !known.contains(lp)) fresh.add(t);
    }
    if (fresh.isEmpty) {
      error = 'No se encontraron archivos nuevos.';
      notifyListeners();
      return;
    }
    tracks = <Track>[...fresh, ...tracks];
    _refreshPlaylistCounts();
    await _persist();
    notifyListeners();
  }

  void _refreshPlaylistCounts() {
    playlists = playlists.map((PlaylistCard p) {
      if (p.id == 'p_fav') {
        final List<String> favIds = tracks
            .where((Track t) => t.isFavorite)
            .map((Track t) => t.id)
            .toList();
        return p.copyWith(count: favIds.length, trackIds: favIds);
      }
      if (p.id == 'p_rec') {
        final List<String> recIds = tracks
            .where((Track t) => t.kind == MediaKind.recording)
            .map((Track t) => t.id)
            .toList();
        return p.copyWith(count: recIds.length, trackIds: recIds);
      }
      final int c = p.trackIds
          .where((String id) => tracks.any((Track t) => t.id == id))
          .length;
      return p.copyWith(
        count: c,
        trackIds: p.trackIds
            .where((String id) => tracks.any((Track t) => t.id == id))
            .toList(),
      );
    }).toList();
  }

  Future<void> playTrack(Track t, {List<Track>? contextList}) async {
    _fadeToken++;
    error = null;
    final String? raw = t.localPath;
    final String path =
        raw == null ? '' : resolveExistingMediaPath(raw, downloadDir);
    if (path.isEmpty || !File(path).existsSync()) {
      error = 'Archivo no encontrado: $path';
      notifyListeners();
      return;
    }
    if (isPathBeingWritten(jobs, path)) {
      error =
          'Espera a que termine la descarga o conversión antes de reproducir este archivo.';
      notifyListeners();
      return;
    }
    if (path != raw) {
      t = t.copyWith(localPath: path);
      final int i = tracks.indexWhere((Track x) => x.id == t.id);
      if (i >= 0) tracks[i] = t;
    }
    current = t;
    if (contextList != null) {
      queue = List<Track>.from(contextList);
      queueIndex = queue.indexWhere((x) => x.id == t.id);
    } else if (queueIndex < 0 || !queue.any((x) => x.id == t.id)) {
      queue = <Track>[...queue, t];
      queueIndex = queue.indexWhere((x) => x.id == t.id);
    } else {
      queueIndex = queue.indexWhere((x) => x.id == t.id);
    }
    _pushRecent(t);
    await _persist();
    notifyListeners();
    unawaited(_ensureLyricsFor(t));
    try {
      _resetPositionNotify();
      await player.open(Media(path), play: true);
      try {
        await player.setRate(playbackRate);
      } catch (_) {}
    } catch (e) {
      error = 'No se pudo reproducir: $e';
      notifyListeners();
    }
  }

  void _pushRecent(Track t) {
    recents.removeWhere((r) => r.trackId == t.id);
    recents.insert(
      0,
      RecentEntry(
        trackId: t.id,
        playedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (recents.length > 30) recents = recents.take(30).toList();
  }

  List<PlaylistCard> smartPlaylists() {
    final List<Track> recent = recentTracks(limit: 50);
    final List<Track> favs = tracks.where((t) => t.isFavorite).toList();
    final List<Track> unplayed = tracks
        .where((t) => !recents.any((r) => r.trackId == t.id))
        .take(50)
        .toList();
    PlaylistCard mk(
      String id,
      String name,
      String desc,
      List<Track> l,
      int accent,
    ) {
      return PlaylistCard(
        id: id,
        name: name,
        count: l.length,
        accentIndex: accent,
        description: desc,
        trackIds: l.map((t) => t.id).toList(),
      );
    }

    return <PlaylistCard>[
      mk('smart_recent', 'Recientes', 'Últimas reproducidas', recent, 0),
      mk('smart_fav', 'Favoritas', 'Tus pistas favoritas', favs, 4),
      mk('smart_unplayed', 'Sin escuchar', 'Aún no reproducidas', unplayed, 2),
    ];
  }

  Future<String?> exportM3U() async {
    try {
      final File f = File(
        p.join(
          downloadDir.isEmpty ? (await _lib.downloadsDir()).path : downloadDir,
          'auramedia_playlists.m3u',
        ),
      );
      final StringBuffer b = StringBuffer('#EXTM3U\n');
      for (final Track t in tracks) {
        if (t.localPath == null) continue;
        b.writeln('#EXTINF:${t.duration.inSeconds},${t.artist} - ${t.title}');
        b.writeln(t.localPath);
      }
      await f.writeAsString(b.toString());
      return f.path;
    } catch (_) {
      return null;
    }
  }

  Future<int> importM3U() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['m3u', 'm3u8'],
      );
      if (result == null || result.files.single.path == null) return 0;
      final File f = File(result.files.single.path!);
      final List<String> lines = await f.readAsLines();
      final List<String> paths = <String>[];
      for (final String line in lines) {
        final String s = line.trim();
        if (s.isEmpty || s.startsWith('#')) continue;
        if (await File(s).exists()) paths.add(s);
      }
      if (paths.isEmpty) return 0;
      final List<Track> added = await _lib.importPaths(paths);
      await _mergeTracks(added);
      return added.length;
    } catch (_) {
      return 0;
    }
  }

  List<Track> recentTracks({int limit = 12}) {
    final List<Track> out = <Track>[];
    for (final RecentEntry r in recents) {
      for (final Track tr in tracks) {
        if (tr.id == r.trackId) {
          out.add(tr);
          break;
        }
      }
      if (out.length >= limit) break;
    }
    return out;
  }

  Future<void> _ensureLyricsFor(Track t) async {
    if ((t.lyrics ?? '').trim().isNotEmpty) return;
    try {
      final String artist = t.artist.trim();
      final String title = t.title.trim();
      if (title.isEmpty) return;
      final Uri uri = Uri.https('lrclib.net', '/api/get', <String, String>{
        'artist_name': artist == 'Desconocido' ? '' : artist,
        'track_name': title,
      });
      final http.Response r = await http
          .get(uri, headers: <String, String>{'User-Agent': 'AuraMedia/1.0'})
          .timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return;
      final dynamic j = jsonDecode(r.body);
      if (j is! Map) return;
      String? lyrics = (j['syncedLyrics'] as String?)?.trim();
      lyrics ??= (j['plainLyrics'] as String?)?.trim();
      if (lyrics == null || lyrics.isEmpty) return;
      _updateTrack(t.id, t.copyWith(lyrics: lyrics));
      if (current?.id == t.id) {
        current = current!.copyWith(lyrics: lyrics);
        notifyListeners();
      }
      await _persist();
    } catch (_) {}
  }

  Future<void> togglePlay() async {
    if (current == null) {
      if (tracks.isNotEmpty) await playTrack(tracks.first, contextList: tracks);
      return;
    }
    final String? raw = current!.localPath;
    final String path =
        raw == null ? '' : resolveExistingMediaPath(raw, downloadDir);
    if (path.isEmpty || !File(path).existsSync()) {
      error = 'Archivo no encontrado: $path';
      notifyListeners();
      return;
    }
    if (isPathBeingWritten(jobs, path)) {
      error =
          'Espera a que termine la descarga o conversión antes de reproducir este archivo.';
      notifyListeners();
      return;
    }
    error = null;
    try {
      // Tras un reinicio (o un stop) puede haber `current` sin media abierto:
      // en ese caso playOrPause solo cambia el icono, sin avance ni sonido.
      final List<Media> medias = player.state.playlist.medias;
      final bool sameMedia = medias.isNotEmpty &&
          normalizePlaybackPath(medias.first.uri) == normalizePlaybackPath(path);
      if (!sameMedia) {
        _resetPositionNotify();
        await player.open(Media(path), play: false);
        await player.setRate(playbackRate);
      }
      await player.playOrPause();
    } catch (e) {
      error = 'No se pudo reproducir: $e';
      notifyListeners();
    }
  }

  /// Para el sonido por completo (cierre de app, notificación descartada).
  /// Mantiene la pista seleccionada para poder retomarla al dar play.
  Future<void> stopPlayback() async {
    _fadeToken++;
    _resetPositionNotify();
    await player.stop();
    playing = false;
    position = Duration.zero;
    notifyListeners();
  }

  Future<void> seek(Duration d) async {
    _resetPositionNotify();
    position = d;
    notifyListeners();
    await player.seek(d);
  }
  Future<void> seekFraction(double f) async {
    final Duration target = Duration(
      milliseconds: (duration.inMilliseconds * f.clamp(0.0, 1.0)).round(),
    );
    await seek(target);
  }

  Future<void> _setPlayerVolume(double v) async {
    try {
      await player.setVolume(v.clamp(0, 100));
    } catch (_) {}
  }

  /// Cambio automatico al terminar una pista: con fundido activo, baja el
  /// volumen de la actual, abre la siguiente y vuelve a subirlo.
  Future<void> _onTrackCompleted() async {
    if (!crossfadeEnabled || crossfadeSeconds <= 0) {
      await next();
      return;
    }
    final int token = _fadeToken;
    final double target = effectiveVolume(muted: muted, volume: volume);
    const int steps = 8;
    final Duration stepDuration =
        Duration(milliseconds: (crossfadeSeconds * 1000) ~/ steps);
    for (int i = 1; i <= steps; i++) {
      if (token != _fadeToken) return;
      await _setPlayerVolume(fadeVolume(target, i, steps));
      await Future<void>.delayed(stepDuration);
    }
    if (token != _fadeToken) return;
    await next();
    final int afterToken = _fadeToken;
    for (int i = steps - 1; i >= 0; i--) {
      if (afterToken != _fadeToken) return;
      await _setPlayerVolume(fadeVolume(target, i, steps));
      await Future<void>.delayed(stepDuration);
    }
    if (afterToken == _fadeToken) await _applyVolume();
  }

  Future<void> setCrossfadeEnabled(bool enabled) async {
    crossfadeEnabled = enabled;
    if (!enabled) await _applyVolume();
    await _persist();
    notifyListeners();
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    crossfadeSeconds = seconds.clamp(1, 10).toInt();
    await _persist();
    notifyListeners();
  }

  Future<void> next() async {
    _fadeToken++;
    if (queue.isEmpty) return;
    queueIndex = stepQueueIndex(queueIndex, queue.length);
    await playTrack(queue[queueIndex], contextList: queue);
  }

  Future<void> prev() async {
    _fadeToken++;
    if (queue.isEmpty) return;
    if (position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    queueIndex = stepQueueIndex(queueIndex, queue.length, forward: false);
    await playTrack(queue[queueIndex], contextList: queue);
  }

  Future<void> _applyVolume() async {
    try {
      await player.setVolume(effectiveVolume(muted: muted, volume: volume));
    } catch (_) {}
  }

  Future<void> setVolume(double v) async {
    _fadeToken++;
    final double next = v.clamp(0, 100);
    if (next > 0) _volumeBeforeMute = next;
    volume = next;
    muted = next == 0;
    await _applyVolume();
    await _persist();
    notifyListeners();
  }

  /// Silencia o restaura el volumen anterior.
  Future<void> toggleMute() async {
    _fadeToken++;
    if (muted) {
      muted = false;
      volume = _volumeBeforeMute > 0 ? _volumeBeforeMute : 80;
    } else {
      _volumeBeforeMute = volume;
      muted = true;
    }
    await _applyVolume();
    await _persist();
    notifyListeners();
  }

  Future<void> toggleFavorite(String id) async {
    tracks = tracks
        .map(
          (Track t) => t.id == id ? t.copyWith(isFavorite: !t.isFavorite) : t,
        )
        .toList();
    final Track? cur = current;
    if (cur != null && cur.id == id) {
      current = cur.copyWith(isFavorite: !cur.isFavorite);
    }
    _refreshPlaylistCounts();
    await _persist();
    notifyListeners();
  }

  Future<void> deleteTrack(String id) async {
    tracks = tracks.where((Track t) => t.id != id).toList();
    queue = queue.where((Track t) => t.id != id).toList();
    if (current?.id == id) {
      current = null;
      await player.stop();
    }
    _refreshPlaylistCounts();
    await _persist();
    notifyListeners();
  }

  void _updateTrack(String id, Track t) {
    tracks = tracks.map((Track x) => x.id == id ? t : x).toList();
    queue = queue.map((Track x) => x.id == id ? t : x).toList();
    if (current?.id == id) current = t;
  }

  Future<void> renamePlaylist(String id, String name) async {
    playlists = playlists
        .map((p) => p.id == id ? p.copyWith(name: name) : p)
        .toList();
    await _persist();
    notifyListeners();
  }

  Future<void> createPlaylist(String name) async {
    playlists = <PlaylistCard>[
      ...playlists,
      PlaylistCard(
        id: _uuid.v4(),
        name: name,
        count: 0,
        accentIndex: playlists.length % 4,
        description: 'Lista personal',
      ),
    ];
    await _persist();
    notifyListeners();
  }

  Future<void> addToPlaylist(String playlistId, String trackId) async {
    playlists = playlists.map((p) {
      if (p.id != playlistId) return p;
      if (p.trackIds.contains(trackId)) return p;
      final List<String> ids = <String>[...p.trackIds, trackId];
      return p.copyWith(trackIds: ids, count: ids.length);
    }).toList();
    await _persist();
    notifyListeners();
  }

  Future<void> deletePlaylist(String id) async {
    if (id == 'p_fav' || id == 'p_rec') return;
    playlists = playlists.where((PlaylistCard p) => p.id != id).toList();
    await _persist();
    notifyListeners();
  }

  Future<void> acceptDownloadConsent() async {
    if (downloadConsentAccepted) return;
    downloadConsentAccepted = true;
    await _persist();
    notifyListeners();
  }

  // ---- DOWNLOAD ----
  Future<void> startDownload(
    String url, {
    bool confirmedPermission = false,
  }) async {
    error = null;
    final Uri? uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      error = 'Pega un enlace http/https valido.';
      notifyListeners();
      return;
    }
    final bool allowed = confirmedPermission || downloadConsentAccepted;
    if (!allowed) {
      error = 'Confirma que tienes permiso para descargar este contenido.';
      notifyListeners();
      return;
    }
    if (confirmedPermission && !downloadConsentAccepted) {
      downloadConsentAccepted = true;
      await _persist();
    }
    final String name = _nameFromUrl(uri);
    final String ext = p.extension(name).replaceFirst('.', '').toLowerCase();
    final String fmt = ext.isEmpty ? 'mp3' : ext;
    final String out = await _uniquePath(
      downloadDir,
      name.isEmpty ? 'audio.$fmt' : name,
    );
    final MediaJob job = MediaJob(
      id: _uuid.v4(),
      title: p.basenameWithoutExtension(out),
      subtitle: 'Descargando en $downloadDir',
      type: JobType.download,
      state: JobState.running,
      progress: 0.0,
      formatFrom: 'WEB',
      formatTo: fmt.toUpperCase(),
      outputPath: out,
      source: url.trim(),
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    jobs = <MediaJob>[job, ...jobs];
    await _persist();
    notifyListeners();
    unawaited(_runDownload(job));
  }

  // ---- YOUTUBE SEARCH / DOWNLOAD ----
  void setYoutubeQuery(String q) {
    ytQuery = q;
    ytError = null;
    _ytDebounce?.cancel();
    final String trimmed = q.trim();
    if (trimmed.isEmpty) {
      ytResults = <YoutubeAudioResult>[];
      ytSearching = false;
      notifyListeners();
      return;
    }
    ytSearching = true;
    notifyListeners();
    _ytDebounce = Timer(const Duration(milliseconds: 450), () {
      unawaited(_performYoutubeSearch(trimmed));
    });
  }

  Future<void> _performYoutubeSearch(String q) async {
    final int token = ++_ytSearchToken;
    try {
      // Un enlace de playlist puede contener muchos vídeos; las búsquedas
      // normales también muestran más resultados para evitar quedarnos cortos.
      final int limit = YoutubeAudioService.looksLikeYoutubeUrl(q) ? 200 : 50;
      final List<YoutubeAudioResult> res = await _yt.search(q, limit: limit);
      if (token != _ytSearchToken) return;
      ytResults = res;
      ytError = null;
      ytSearching = false;
      notifyListeners();
    } catch (e) {
      if (token != _ytSearchToken) return;
      ytResults = <YoutubeAudioResult>[];
      ytError = 'No se pudo buscar en YouTube: $e';
      ytSearching = false;
      notifyListeners();
    }
  }

  Future<void> downloadYoutubeAudio(
    YoutubeAudioResult item, {
    required bool confirmedPermission,
    required String targetFormat,
  }) async {
    error = null;
    final bool allowed = confirmedPermission || downloadConsentAccepted;
    if (!allowed) {
      error = 'Confirma que tienes permiso para descargar este contenido.';
      notifyListeners();
      return;
    }
    if (confirmedPermission && !downloadConsentAccepted) {
      downloadConsentAccepted = true;
      await _persist();
    }
    final String fmt = targetFormat.toLowerCase().replaceAll('.', '');
    final String safeBase = _safeName('${item.author} - ${item.title}');
    final String out = await _uniquePath(downloadDir, '$safeBase.$fmt');
    final MediaJob job = MediaJob(
      id: _uuid.v4(),
      title: item.title,
      subtitle: 'Descargando audio de YouTube...',
      type: JobType.download,
      state: JobState.running,
      progress: 0.0,
      formatFrom: 'YOUTUBE',
      formatTo: fmt.toUpperCase(),
      outputPath: out,
      source: item.url,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    jobs = <MediaJob>[job, ...jobs];
    await _persist();
    notifyListeners();
    unawaited(_runYoutubeDownload(job, item, fmt));
  }

  Future<void> _runYoutubeDownload(
    MediaJob job,
    YoutubeAudioResult item,
    String targetFormat,
  ) async {
    final Directory temp = await Directory.systemTemp.createTemp('aura_yt_');
    try {
      _updateJob(
        job.id,
        (j) => j.copyWith(subtitle: 'Descargando audio...', progress: 0.02),
      );
      final DownloadedYoutubeAudio dl = await _yt.downloadAudio(
        item: item,
        tempDir: temp,
        onProgress: (double p) {
          _updateJob(
            job.id,
            (j) => j.state == JobState.running
                ? j.copyWith(
                    progress: (p * 0.7).clamp(0.0, 0.7),
                    subtitle: 'Descargando... ${(p * 100).toStringAsFixed(0)}%',
                  )
                : j,
          );
        },
      );

      _updateJob(
        job.id,
        (j) => j.copyWith(
          progress: 0.75,
          subtitle: 'Convirtiendo e incrustando metadatos...',
        ),
      );
        final List<String> args = <String>[
          '-y',
          '-i',
          dl.sourceFile.path,
          if (dl.coverFile != null) ...<String>['-i', dl.coverFile!.path],
          '-map',
          '0:a',
          if (dl.coverFile != null) ...<String>['-map', '1:0'],
          ...audioCodecArgs(targetFormat),
          '-metadata',
          'title=${item.title}',
          '-metadata',
          'artist=${item.author}',
          '-metadata',
          'album=YouTube',
          '-metadata',
          'comment=Descargado desde YouTube con AuraMedia',
          '-metadata',
          'date=${DateTime.now().year}',
          if (dl.coverFile != null) ...coverArgs(targetFormat),
          job.outputPath!,
        ];
        FfmpegResult res = await _execFfmpeg(job.id, args);
        if (!res.ok) {
          // fallback: try without cover mapping
          final List<String> args2 = <String>[
            '-y',
            '-i',
            dl.sourceFile.path,
            '-vn',
            ...audioCodecArgs(targetFormat),
            '-metadata',
            'title=${item.title}',
            '-metadata',
            'artist=${item.author}',
            '-metadata',
            'album=YouTube',
            '-metadata',
            'comment=Descargado desde YouTube con AuraMedia',
            job.outputPath!,
          ];
          res = await _execFfmpeg(job.id, args2);
          if (!res.ok) {
            throw Exception(res.lastLine);
          }
        }

      _updateJob(
        job.id,
        (j) => j.copyWith(
          state: JobState.done,
          progress: 1.0,
          subtitle: 'Guardado con metadatos y portada',
        ),
      );
      final Track imported = await _lib.trackFromPath(job.outputPath!);
      // persist cover next to library so it survives temp cleanup
      String? coverPath = imported.artworkPath ?? dl.coverFile?.path;
      if (coverPath != null) {
        try {
          final File cf = File(coverPath);
          if (await cf.exists()) {
            final Directory dir = await _lib.appDir();
            final Directory artDir = Directory(p.join(dir.path, 'artwork'));
            if (!await artDir.exists()) await artDir.create(recursive: true);
            final File saved = File(p.join(artDir.path, 'yt_${item.id}.jpg'));
            if (p.normalize(cf.path) != p.normalize(saved.path)) {
              await cf.copy(saved.path);
            }
            coverPath = saved.path;
          }
        } catch (_) {}
      }
      final Track enriched = imported.copyWith(
        title: item.title,
        artist: item.author,
        album: 'YouTube',
        duration: imported.duration == Duration.zero
            ? item.duration
            : imported.duration,
        artworkPath: coverPath,
      );
      await _mergeTracks(<Track>[enriched]);
    } catch (e) {
      _updateJob(
        job.id,
        (j) => j.copyWith(
          state: JobState.failed,
          subtitle: 'Error en descarga/conversión',
          error: '$e',
        ),
      );
    } finally {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  String _safeName(String name) {
    final String cleaned = name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return 'audio';
    return cleaned.length > 120 ? cleaned.substring(0, 120).trim() : cleaned;
  }

  Future<void> _runDownload(MediaJob job) async {
    final client = http.Client();
    _dlClients[job.id] = client;
    try {
      final http.Request req = http.Request('GET', Uri.parse(job.source!));
      final http.StreamedResponse res = await client.send(req);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }
      final int total = res.contentLength ?? 0;
      final File file = File(job.outputPath!);
      final IOSink sink = file.openWrite();
      int received = 0;
      await for (final List<int> chunk in res.stream) {
        if (!_dlClients.containsKey(job.id)) {
          // canceled
          await sink.close();
          try {
            await file.delete();
          } catch (_) {}
          return;
        }
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          final double prog = (received / total).clamp(0.0, 1.0);
          _updateJob(
            job.id,
            (j) => j.copyWith(
              progress: prog,
              subtitle: 'Descargando... ${(prog * 100).toStringAsFixed(0)}%',
            ),
          );
        }
      }
      await sink.close();
      _dlClients.remove(job.id);
      _updateJob(
        job.id,
        (j) => j.copyWith(
          state: JobState.done,
          progress: 1.0,
          subtitle: 'Guardado en ${p.dirname(j.outputPath!)}',
        ),
      );
      // import to library
      final Track imported = await _lib.trackFromPath(job.outputPath!);
      await _mergeTracks(<Track>[imported]);
    } catch (e) {
      final bool wasCanceled = !_dlClients.containsKey(job.id);
      _dlClients.remove(job.id);
      if (wasCanceled) return;
      _updateJob(
        job.id,
        (j) => j.copyWith(
          state: JobState.failed,
          subtitle: 'Error al descargar',
          error: '$e',
        ),
      );
    }
  }

  Future<void> cancelJob(String id) async {
    final http.Client? c = _dlClients.remove(id);
    c?.close();
    final FfmpegTask? task = _convProcs.remove(id);
    if (task != null) unawaited(task.cancel());
    _updateJob(
      id,
      (j) => j.copyWith(
        state: JobState.canceled,
        subtitle: 'Cancelado por el usuario',
      ),
    );
  }

  void _updateJob(String id, MediaJob Function(MediaJob) fn) {
    jobs = jobs.map((j) => j.id == id ? fn(j) : j).toList();
    _lib.saveJobs(jobs);
    notifyListeners();
  }

  // ---- CONVERT ----
  Future<void> convertTrack(
    Track t,
    String targetFormat, {
    String? title,
    String? artist,
    String? album,
  }) async {
    error = null;
    if (t.localPath == null || !File(t.localPath!).existsSync()) {
      error = 'El archivo origen no existe.';
      notifyListeners();
      return;
    }
    final String fmt = targetFormat.toLowerCase().replaceAll('.', '');
    final String out = await _uniquePath(
      p.dirname(t.localPath!),
      conversionOutputName(t.localPath!, fmt),
    );
    final MediaJob job = MediaJob(
      id: _uuid.v4(),
      title: (title != null && title.trim().isNotEmpty)
          ? title.trim()
          : t.title,
      subtitle: 'Convirtiendo a ${fmt.toUpperCase()}...',
      type: JobType.convert,
      state: JobState.running,
      progress: 0.0,
      formatFrom: t.format,
      formatTo: fmt.toUpperCase(),
      outputPath: out,
      source: t.localPath,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    jobs = <MediaJob>[job, ...jobs];
    await _persist();
    notifyListeners();
    unawaited(
      _runConvert(
        job,
        metaTitle: (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : t.title,
        metaArtist: (artist != null && artist.trim().isNotEmpty)
            ? artist.trim()
            : t.artist,
        metaAlbum: (album != null && album.trim().isNotEmpty)
            ? album.trim()
            : t.album,
        artworkPath: t.artworkPath,
      ),
    );
  }

  Future<void> _runConvert(
    MediaJob job, {
    String? metaTitle,
    String? metaArtist,
    String? metaAlbum,
    String? artworkPath,
  }) async {
    try {
      final List<String> a = <String>['-y', '-i', job.source!];
      final bool hasArt =
          artworkPath != null &&
          artworkPath.isNotEmpty &&
          File(artworkPath).existsSync() &&
          <String>{
            'mp3',
            'm4a',
            'flac',
          }.contains(job.formatTo.toLowerCase());
      if (hasArt) {
        a.addAll(<String>[
          '-i',
          artworkPath,
          '-map',
          '0:a',
          '-map',
          '1:v',
          '-c:v',
          'copy',
          '-disposition:v',
          'attached_pic',
        ]);
      } else {
        a.add('-vn');
      }
      a.addAll(audioCodecArgs(job.formatTo));
      a.addAll(
        trackMetadataArgs(
          title: metaTitle,
          artist: metaArtist,
          album: metaAlbum,
        ),
      );
      a.add(job.outputPath!);
      int ticks = 0;
      final Timer timer = Timer.periodic(const Duration(milliseconds: 400), (
        _,
      ) {
        ticks++;
        if (_convProcs.containsKey(job.id)) {
          final double prog = (0.1 + ticks * 0.03).clamp(0.0, 0.9);
          _updateJob(
            job.id,
            (j) => j.state == JobState.running
                ? j.copyWith(progress: prog, subtitle: 'Convirtiendo a ${j.formatTo}...')
                : j,
          );
        }
      });
      final FfmpegResult res = await _execFfmpeg(job.id, a);
      timer.cancel();
      if (_jobStateOf(job.id) == JobState.canceled) return;
      if (res.ok) {
        _updateJob(
          job.id,
          (j) => j.copyWith(
            state: JobState.done,
            progress: 1.0,
            subtitle: 'Convertido a ${j.formatTo}',
          ),
        );
        final Track imported = await _lib.trackFromPath(job.outputPath!);
        await _mergeTracks(<Track>[imported]);
      } else {
        _updateJob(
          job.id,
          (j) => j.copyWith(
            state: JobState.failed,
            subtitle: 'Error al convertir',
            error: res.lastLine,
          ),
        );
      }
    } catch (e) {
      _updateJob(
        job.id,
        (j) => j.copyWith(
          state: JobState.failed,
          subtitle: 'FFmpeg no disponible',
          error: '$e',
        ),
      );
    }
  }

  /// Executes FFmpeg keeping the task registered so it can be cancelled.
  Future<FfmpegResult> _execFfmpeg(String jobId, List<String> args) async {
    final FfmpegTask task = await _ffmpeg.start(args);
    _convProcs[jobId] = task;
    try {
      return await task.result;
    } finally {
      _convProcs.remove(jobId);
    }
  }

  JobState? _jobStateOf(String id) {
    for (final MediaJob j in jobs) {
      if (j.id == id) return j.state;
    }
    return null;
  }

  Future<void> pickDownloadDir() async {
    if (Platform.isAndroid || Platform.isIOS) return;
    final String? dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Carpeta para descargas',
    );
    if (dirPath == null) return;
    downloadDir = dirPath;
    await _persist();
    notifyListeners();
  }

  bool get canPickDownloadDir => !Platform.isAndroid && !Platform.isIOS;

  Future<void> setDefaultConvertFormat(String fmt) async {
    defaultConvertFormat = fmt;
    await _persist();
    notifyListeners();
  }

  Future<String> _uniquePath(String dir, String name) async {
    String base = p.basenameWithoutExtension(name);
    String ext = p.extension(name);
    String candidate = p.join(dir, '$base$ext');
    int i = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir, '$base ($i)$ext');
      i++;
    }
    return candidate;
  }

  String _nameFromUrl(Uri uri) {
    if (uri.pathSegments.isNotEmpty) return uri.pathSegments.last;
    return 'descarga';
  }

  Future<void> clearFinishedJobs() async {
    jobs = jobs
        .where((j) => j.state == JobState.running || j.state == JobState.queued)
        .toList();
    await _persist();
    notifyListeners();
  }

  void clearMessages() {
    error = null;
    busyMessage = null;
    notifyListeners();
  }

  List<LyricLine> parseLyrics(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <LyricLine>[];
    final List<LyricLine> out = <LyricLine>[];
    final RegExp tag = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]');
    for (final String line in raw.split(RegExp(r'\r?\n'))) {
      final Iterable<RegExpMatch> matches = tag.allMatches(line);
      final String text = line.replaceAll(tag, '').trim();
      if (text.isEmpty) continue;
      if (matches.isEmpty) {
        out.add(LyricLine(Duration.zero, text));
      } else {
        for (final RegExpMatch m in matches) {
          final int min = int.tryParse(m.group(1) ?? '0') ?? 0;
          final int sec = int.tryParse(m.group(2) ?? '0') ?? 0;
          final String msRaw = (m.group(3) ?? '0').padRight(3, '0');
          final int ms = int.tryParse(msRaw.substring(0, 3)) ?? 0;
          out.add(
            LyricLine(
              Duration(minutes: min, seconds: sec, milliseconds: ms),
              text,
            ),
          );
        }
      }
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  Future<void> playNext(Track t) async {
    if (queue.isEmpty || queueIndex < 0) {
      queue = <Track>[t];
      queueIndex = current?.id == t.id ? 0 : -1;
    } else {
      queue.removeWhere((x) => x.id == t.id);
      final int insert = (queueIndex + 1).clamp(0, queue.length);
      queue.insert(insert, t);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> enqueue(Track t) async {
    if (!queue.any((x) => x.id == t.id)) queue = <Track>[...queue, t];
    if (queueIndex < 0 && current != null) {
      queueIndex = queue.indexWhere((x) => x.id == current!.id);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> removeFromQueue(String id) async {
    final int idx = queue.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    queue.removeAt(idx);
    if (idx < queueIndex) queueIndex--;
    if (idx == queueIndex && queueIndex >= queue.length) {
      queueIndex = queue.length - 1;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    if (newIndex < 0 || newIndex >= queue.length) return;
    final Track item = queue.removeAt(oldIndex);
    queue.insert(newIndex, item);
    final String? curId = current?.id;
    if (curId != null) queueIndex = queue.indexWhere((t) => t.id == curId);
    await _persist();
    notifyListeners();
  }

  Future<void> playFromQueue(int index) async {
    if (index < 0 || index >= queue.length) return;
    queueIndex = index;
    await playTrack(queue[index], contextList: queue);
  }

  Future<void> setLyricsOffset(double sec) async {
    lyricsOffsetSec = sec.clamp(-10.0, 10.0);
    await _persist();
    notifyListeners();
  }

  /// Muestra u oculta el panel de letras en la pantalla «Ahora suena».
  /// Al ocultarlo, portada, título, artista y controles ocupan todo el alto.
  Future<void> setShowLyrics(bool value) async {
    if (showLyrics == value) return;
    showLyrics = value;
    await _persist();
    notifyListeners();
  }

  Future<void> setPlaybackRate(double rate) async {
    playbackRate = rate.clamp(0.5, 2.0);
    try {
      await player.setRate(playbackRate);
    } catch (_) {}
    await _persist();
    notifyListeners();
  }

  void setSleepTimerMinutes(int? minutes) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepRemaining = null;
    if (minutes != null && minutes > 0) {
      sleepRemaining = Duration(minutes: minutes);
      _sleepTimer = Timer.periodic(const Duration(seconds: 1), (Timer tm) {
        if (sleepRemaining == null) {
          tm.cancel();
          return;
        }
        final Duration next = sleepRemaining! - const Duration(seconds: 1);
        if (next <= Duration.zero) {
          sleepRemaining = null;
          tm.cancel();
          player.pause();
          playing = false;
          notifyListeners();
        } else {
          sleepRemaining = next;
          // notify occasionally to avoid heavy rebuilds
          if (next.inSeconds % 5 == 0 || next.inSeconds < 10) notifyListeners();
        }
      });
    }
    notifyListeners();
  }

  Future<void> toggleAurora() async {
    auroraEnabled = !auroraEnabled;
    await _persist();
    notifyListeners();
  }

  /// Cambia la piel (skin) de la app: aplica la paleta, guarda la preferencia
  /// y notifica para reconstruir la interfaz y el tema.
  Future<void> setSkin(String id) async {
    skin = id;
    AuraColors.applySkin(
      skinPalettes.firstWhere(
        (SkinPalette p) => p.id == id,
        orElse: () => skinPalettes.first,
      ),
    );
    await _persist();
    notifyListeners();
  }

  Future<void> toggleBeatBuddy() async {
    beatBuddyEnabled = !beatBuddyEnabled;
    await _persist();
    notifyListeners();
  }

  Future<void> toggleMiniPlayer() async {
    miniPlayerMode = !miniPlayerMode;
    await _persist();
    notifyListeners();
  }

  Future<void> setDjMode(String mode) async {
    djMode = mode;
    await _persist();
    notifyListeners();
  }

  List<Track> djTracks({int limit = 25}) {
    if (tracks.isEmpty) return <Track>[];
    final List<Track> base = List<Track>.from(tracks);
    int score(Track t) {
      final bool played = recents.any((r) => r.trackId == t.id);
      switch (djMode) {
        case 'chill':
          return (t.mood.toLowerCase().contains('calm') ? 3 : 0) +
              (t.kind == MediaKind.podcast ? 1 : 0) -
              (played ? 0 : 1);
        case 'energia':
          return (t.mood.toLowerCase().contains('energy') ||
                      t.mood.toLowerCase().contains('up')
                  ? 3
                  : 0) +
              (t.format == 'mp3' ? 0 : 0) +
              (played ? 1 : 0);
        case 'enfoque':
          return (t.kind == MediaKind.recording ? 2 : 0) + (played ? 0 : 1);
        case 'noche':
          return (t.mood.toLowerCase().contains('night') ? 3 : 0) +
              (t.isFavorite ? 2 : 0);
        default:
          return (t.isFavorite ? 2 : 0) + (played ? 1 : 0);
      }
    }

    base.sort((a, b) => score(b).compareTo(score(a)));
    return base.take(limit).toList();
  }

  Future<void> playDj() async {
    final List<Track> list = djTracks();
    if (list.isEmpty) return;
    await playTrack(list.first, contextList: list);
  }

  Future<void> addWatchFolder() async {
    final String? dir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Carpeta para auto-scan',
    );
    if (dir == null) return;
    if (!watchFolders.contains(dir)) {
      watchFolders = <String>[...watchFolders, dir];
    }
    await _persist();
    _startWatchScanTimer();
    notifyListeners();
    unawaited(scanWatchFolders(silent: true));
  }

  Future<void> removeWatchFolder(String dir) async {
    watchFolders = watchFolders.where((d) => d != dir).toList();
    await _persist();
    _startWatchScanTimer();
    notifyListeners();
  }

  void _startWatchScanTimer() {
    _watchScanTimer?.cancel();
    if (watchFolders.isEmpty) return;
    _watchScanTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(scanWatchFolders(silent: true)),
    );
  }

  Future<void> scanWatchFolders({bool silent = false}) async {
    if (watchFolders.isEmpty) return;
    if (!silent) {
      busyMessage = 'Escaneando carpetas...';
      notifyListeners();
    }
    try {
      final List<Track> all = <Track>[];
      for (final String dir in watchFolders) {
        final d = Directory(dir);
        if (!await d.exists()) continue;
        await for (final FileSystemEntity ent in d.list(
          recursive: true,
          followLinks: false,
        )) {
          if (ent is! File) continue;
          final String ext = p
              .extension(ent.path)
              .toLowerCase()
              .replaceFirst('.', '');
          if (!LibraryService.audioExts.contains(ext)) continue;
          all.add(await _lib.trackFromPath(ent.path));
        }
      }
      if (!silent) busyMessage = null;
      await _mergeTracks(all);
    } catch (e) {
      if (!silent) busyMessage = null;
      if (!silent) {
        error = 'No se pudo escanear carpetas: $e';
        notifyListeners();
      }
    }
  }

  // ---- SINCRONIZACIÓN WI-FI ----
  String _deviceName() {
    if (Platform.isWindows) return 'PC AuraMedia';
    if (Platform.isAndroid) return 'Móvil AuraMedia';
    return 'AuraMedia';
  }

  String get syncLanAddress => _syncService?.lanAddress ?? '127.0.0.1';
  String get syncAddress =>
      _syncService != null ? '$syncLanAddress:$syncPort' : '';
  String get _syncHostUrl => normalizeSyncHost(syncHost);

  Future<String> _syncRootPath() async =>
      downloadDir.isEmpty ? (await _lib.downloadsDir()).path : downloadDir;

  Future<Directory> _syncDeviceDir(String id) async {
    final String safe = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final Directory dir = Directory(
      p.join(await _syncRootPath(), 'Sync', safe.isEmpty ? 'dispositivo' : safe),
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> _syncLocalDir() =>
      syncScope == SyncScope.device
          ? _syncDeviceDir(syncDeviceId)
          : _syncRootPath().then((String path) => Directory(path));

  Future<List<SyncFileItem>> _localSyncManifest() async {
    final Directory dir = await _syncLocalDir();
    if (!await dir.exists()) return <SyncFileItem>[];
    final List<SyncFileItem> out = <SyncFileItem>[];
    await for (final FileSystemEntity ent in dir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (ent is! File) continue;
      if (syncScope == SyncScope.global &&
          p.split(ent.path).contains('Sync')) {
        continue;
      }
      final String name = sanitizeSyncFileName(p.basename(ent.path));
      if (name.isEmpty) continue;
      final FileStat st = await ent.stat();
      out.add(
        SyncFileItem(
          name: name,
          size: st.size,
          modifiedMs: st.modified.millisecondsSinceEpoch,
          path: ent.path,
        ),
      );
    }
    out.sort((SyncFileItem a, SyncFileItem b) => a.name.compareTo(b.name));
    return out;
  }

  Future<void> startSyncServer() async {
    if (_syncService != null) return;
    final AuraSyncService s = AuraSyncService(
      getRootDir: _syncRootPath,
      getDeviceDir: _syncDeviceDir,
      deviceName: syncDeviceName.isEmpty ? _deviceName() : syncDeviceName,
      trusted: syncTrusted,
      onChanged: () {
        syncTrusted = _syncService?.trustedDevices ?? syncTrusted;
        syncPending = _syncService?.pendingDevices ?? <String, String>{};
        unawaited(_persist());
        notifyListeners();
      },
    );
    await s.start();
    _syncService = s;
    syncCode = s.code;
    syncPort = s.port;
    syncServerRunning = true;
    syncPending = s.pendingDevices;
    syncTrusted = s.trustedDevices;
    syncMessage =
        'Servidor activo en $syncAddress. Comparte el código solo con tus dispositivos.';
    await _persist();
    notifyListeners();
  }

  Future<void> stopSyncServer() async {
    final AuraSyncService? s = _syncService;
    _syncService = null;
    syncServerRunning = false;
    syncCode = '';
    syncPort = 0;
    syncPending = <String, String>{};
    syncMessage = 'Servidor detenido.';
    if (s != null) await s.stop();
    notifyListeners();
  }

  Future<void> approveSyncDevice(String id) async {
    _syncService?.approve(id);
    syncPending = _syncService?.pendingDevices ?? <String, String>{};
    syncTrusted = _syncService?.trustedDevices ?? syncTrusted;
    syncMessage = 'Dispositivo autorizado. Ya puede sincronizar.';
    await _persist();
    notifyListeners();
  }

  Future<void> rejectSyncDevice(String id) async {
    _syncService?.reject(id);
    syncPending = _syncService?.pendingDevices ?? <String, String>{};
    syncMessage = 'Solicitud rechazada.';
    await _persist();
    notifyListeners();
  }

  Future<void> revokeSyncDevice(String id) async {
    _syncService?.revoke(id);
    syncTrusted = _syncService?.trustedDevices ?? syncTrusted;
    if (syncDeviceId == id) syncToken = '';
    syncMessage = 'Dispositivo desautorizado.';
    await _persist();
    notifyListeners();
  }

  Future<void> setSyncScope(SyncScope scope) async {
    syncScope = scope;
    _syncPreparedPlan = null;
    await _persist();
    notifyListeners();
  }

  Future<void> setSyncDeviceName(String name) async {
    final String clean = name.trim();
    if (clean.isEmpty) return;
    syncDeviceName = clean;
    await _persist();
    notifyListeners();
  }

  Future<void> pairSyncHost(String host, String code) async {
    final String normalized = normalizeSyncHost(host);
    if (normalized.isEmpty) {
      error = 'Escribe una IP válida (por ejemplo 192.168.1.20:8765).';
      notifyListeners();
      return;
    }
    if (code.trim().length < 6) {
      error = 'Introduce el código de 6 dígitos que muestra el PC.';
      notifyListeners();
      return;
    }
    error = null;
    syncBusy = true;
    syncMessage = 'Buscando servidor...';
    notifyListeners();
    try {
      final SyncProbe probe = await syncClient.probe(normalized);
      final SyncPairResult r = await syncClient.pair(
        normalized,
        code: code.trim(),
        deviceId: syncDeviceId,
        deviceName: syncDeviceName,
      );
      syncHost = normalized;
      syncServerName = probe.name;
      if (r.status == 'approved' && r.token != null) {
        syncToken = r.token!;
        syncMessage =
            'Autorizado en ${probe.name}. Ya puedes sincronizar.';
      } else if (r.status == 'rejected') {
        syncMessage =
            '${probe.name} rechazó este dispositivo. Pide autorización de nuevo.';
      } else {
        syncMessage =
            'Solicitud enviada a ${probe.name}. Autorízala en el PC y pulsa "Comprobar".';
      }
      await _persist();
    } catch (e) {
      error = 'No se pudo conectar: $e';
      syncMessage = 'Conexión fallida.';
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  Future<void> checkSyncPair(String code) async {
    final String host = _syncHostUrl;
    if (host.isEmpty) {
      error = 'Escribe una IP válida (por ejemplo 192.168.1.20:8765).';
      notifyListeners();
      return;
    }
    syncBusy = true;
    syncMessage = 'Comprobando autorización...';
    notifyListeners();
    try {
      final SyncPairResult r = await syncClient.status(
        host,
        code: code.trim(),
        deviceId: syncDeviceId,
      );
      if (r.status == 'approved' && r.token != null) {
        syncToken = r.token!;
        syncMessage = 'Autorización confirmada.';
        await _persist();
      } else if (r.status == 'rejected') {
        syncToken = '';
        syncMessage = 'Autorización rechazada en el PC.';
        await _persist();
      } else {
        syncMessage = 'Aún pendiente de autorización en el PC.';
      }
    } catch (e) {
      error = 'No se pudo comprobar: $e';
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  /// Reconnects using the host and token saved from a previous pairing.
  /// The PC accepts the token even when its one-time code has changed.
  Future<void> reconnectSyncHost() async {
    final String host = _syncHostUrl;
    if (host.isEmpty || syncToken.isEmpty) {
      error = 'Empareja y autoriza el dispositivo antes de sincronizar.';
      notifyListeners();
      return;
    }
    syncBusy = true;
    syncMessage = 'Reconectando con $syncServerName...';
    notifyListeners();
    try {
      final SyncProbe probe = await syncClient.probe(host);
      final SyncPairResult r = await syncClient.status(
        host,
        code: '',
        deviceId: syncDeviceId,
        token: syncToken,
      );
      syncServerName = probe.name;
      if (r.status == 'approved' && r.token != null) {
        syncToken = r.token!;
        error = null;
        syncMessage = 'Autorizado en ${probe.name}. Ya puedes sincronizar.';
      } else if (r.status == 'rejected') {
        syncToken = '';
        syncMessage = 'Autorización rechazada en el PC.';
      } else {
        syncMessage = 'Autorización pendiente en ${probe.name}.';
      }
      await _persist();
    } catch (e) {
      error = 'No se pudo reconectar: $e';
      syncMessage = 'Conexión fallida.';
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  Future<SyncPlan?> prepareSyncPlan() async {
    final String host = _syncHostUrl;
    if (syncToken.isEmpty || host.isEmpty) {
      error = 'Empareja y autoriza el dispositivo antes de sincronizar.';
      notifyListeners();
      return null;
    }
    if (jobs.any((MediaJob j) =>
        j.state == JobState.running || j.state == JobState.queued)) {
      error =
          'Espera a que terminen las descargas y conversiones antes de sincronizar.';
      notifyListeners();
      return null;
    }
    syncBusy = true;
    syncMessage = 'Preparando sincronización...';
    notifyListeners();
    try {
      final List<SyncFileItem> remote = await syncClient.manifest(
        host,
        token: syncToken,
        deviceId: syncDeviceId,
        scope: syncScope,
      );
      final List<SyncFileItem> local = await _localSyncManifest();
      final SyncPlan plan = buildSyncPlan(local, remote);
      _syncPreparedPlan = plan;
      syncMessage = plan.totalFiles == 0
          ? 'Todo ya está sincronizado.'
          : 'Listo para sincronizar ${plan.totalFiles} archivos.';
      return plan;
    } catch (e) {
      error = 'No se pudo preparar la sincronización: $e';
      return null;
    } finally {
      syncBusy = false;
      notifyListeners();
    }
  }

  Future<void> syncNow({SyncPlan? plan}) async {
    final SyncPlan? usePlan = plan ?? _syncPreparedPlan;
    if (usePlan == null) {
      final SyncPlan? prepared = await prepareSyncPlan();
      if (prepared == null) return;
    }
    final SyncPlan active = usePlan ?? _syncPreparedPlan!;
    if (active.totalFiles == 0) {
      syncMessage = 'No hay cambios para sincronizar.';
      notifyListeners();
      return;
    }
    final String host = _syncHostUrl;
    if (host.isEmpty) {
      error = 'Escribe una IP válida (por ejemplo 192.168.1.20:8765).';
      syncMessage = 'Dirección del PC no válida.';
      notifyListeners();
      return;
    }
    error = null;
    syncBusy = true;
    final Directory localDir = await _syncLocalDir();
    if (!await localDir.exists()) await localDir.create(recursive: true);
    int done = 0;
    try {
      for (final SyncFileItem f in active.toPull) {
        syncProgress = 'Recibiendo ${f.name} (${done + 1}/${active.totalFiles})';
        notifyListeners();
        await syncClient.download(
          host,
          token: syncToken,
          deviceId: syncDeviceId,
          scope: syncScope,
          file: f,
          destinationPath: p.join(localDir.path, f.name),
        );
        done++;
      }
      for (final SyncFileItem f in active.toPush) {
        syncProgress = 'Enviando ${f.name} (${done + 1}/${active.totalFiles})';
        notifyListeners();
        await syncClient.upload(
          host,
          token: syncToken,
          deviceId: syncDeviceId,
          scope: syncScope,
          file: f,
        );
        done++;
      }
      final List<String> paths = active.toPull
          .map((SyncFileItem f) => p.join(localDir.path, f.name))
          .toList();
      if (paths.isNotEmpty) {
        final List<Track> added = await _lib.importPaths(paths);
        if (added.isNotEmpty) {
          tracks = <Track>[...added, ...tracks];
          _refreshPlaylistCounts();
        }
      }
      await _persist();
      syncMessage =
          'Sincronización completada: ${active.toPull.length} recibidos, ${active.toPush.length} enviados.';
    } catch (e) {
      error = 'Sincronización incompleta: $e';
      syncMessage = 'Sincronización incompleta.';
    } finally {
      syncBusy = false;
      syncProgress = '';
      _syncPreparedPlan = null;
      notifyListeners();
    }
  }

  Future<void> openFolder(String path) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', <String>[path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', <String>[path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', <String>[path]);
      }
    } catch (_) {}
  }

  Future<void> retryJob(String id) async {
    final MediaJob? j = jobs
        .where((j) => j.id == id)
        .cast<MediaJob?>()
        .firstWhere((e) => true, orElse: () => null);
    if (j == null) return;
    if (j.type == JobType.download && j.source != null) {
      jobs = jobs.where((x) => x.id != id).toList();
      await startDownload(j.source!, confirmedPermission: true);
    } else if (j.type == JobType.convert && j.source != null) {
      final Track src = await _lib.trackFromPath(j.source!);
      jobs = jobs.where((x) => x.id != id).toList();
      await convertTrack(src, j.formatTo.toLowerCase());
    }
  }

  @override
  void dispose() {
    _ytDebounce?.cancel();
    _watchScanTimer?.cancel();
    _yt.dispose();
    _posSub?.cancel();
    _durSub?.cancel();
    _playSub?.cancel();
    _compSub?.cancel();
    _errorSub?.cancel();
    if (_syncService != null) unawaited(_syncService!.stop());
    player.dispose();
    super.dispose();
  }
}
