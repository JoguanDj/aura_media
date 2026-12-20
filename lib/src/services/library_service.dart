import 'dart:convert';
import 'dart:io';

import 'package:audiotags/audiotags.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/media_models.dart';

/// Finds the project root from a nested deployment directory.
/// Windows releases live in `<project>/dist/windows`, so the nearest ancestor
/// with `pubspec.yaml` is the portable data root.
Future<Directory?> findProjectRoot(Directory start) async {
  Directory dir = start;
  for (int i = 0; i < 4; i++) {
    if (await File(p.join(dir.path, 'pubspec.yaml')).exists()) return dir;
    final Directory parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// Copies legacy AppData settings/library files into the project `data` dir
/// and removes the old directory once the migration is complete.
Future<void> migrateLegacyData(Directory legacy, Directory target) async {
  if (!await legacy.exists() || legacy.path == target.path) return;
  await target.create(recursive: true);
  await for (final FileSystemEntity ent in legacy.list(
    recursive: true,
    followLinks: false,
  )) {
    if (ent is! File) continue;
    final String rel = p.relative(ent.path, from: legacy.path);
    final File dest = File(p.join(target.path, rel));
    if (await dest.exists()) continue;
    await dest.parent.create(recursive: true);
    await ent.copy(dest.path);
  }
  final File settings = File(p.join(target.path, 'settings.json'));
  if (await settings.exists()) {
    try {
      await legacy.delete(recursive: true);
      final Directory parent = legacy.parent;
      if (await parent.exists() && await parent.list().isEmpty) {
        await parent.delete();
      }
    } catch (_) {}
  }
}

class LibraryService {
  static const Set<String> audioExts = <String>{
    'mp3',
    'm4a',
    'wav',
    'flac',
    'aac',
    'ogg',
    'opus',
    'wma',
    'aiff',
  };

  Future<Directory> appDir() async {
    if (Platform.isWindows) {
      final Directory? root = await findProjectRoot(
        Directory(p.dirname(Platform.resolvedExecutable)),
      );
      if (root != null) {
        final Directory data = Directory(p.join(root.path, 'data'));
        if (!await data.exists()) await data.create(recursive: true);
        final String? appData = Platform.environment['APPDATA'];
        if (appData != null && appData.isNotEmpty) {
          final Directory legacy = Directory(
            p.join(appData, 'com.aurastream', 'AuraMedia', 'AuraMedia'),
          );
          await migrateLegacyData(legacy, data);
        }
        return data;
      }
    }
    final Directory base = await getApplicationSupportDirectory();
    final Directory dir = Directory(p.join(base.path, 'AuraMedia'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> downloadsDir() async {
    Directory? base;
    try {
      base = await getDownloadsDirectory();
    } catch (_) {}
    base ??= await getApplicationDocumentsDirectory();
    final Directory dir = Directory(p.join(base.path, 'AuraMedia'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _storeFile(String name) async {
    final Directory dir = await appDir();
    return File(p.join(dir.path, name));
  }

  Future<List<Track>> loadTracks() async {
    try {
      final File f = await _storeFile('library.json');
      if (!await f.exists()) return <Track>[];
      final dynamic j = jsonDecode(await f.readAsString());
      if (j is! List) return <Track>[];
      return j
          .whereType<Map>()
          .map((e) => Track.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return <Track>[];
    }
  }

  Future<void> saveTracks(List<Track> tracks) async {
    final File f = await _storeFile('library.json');
    await f.writeAsString(jsonEncode(tracks.map((t) => t.toJson()).toList()));
  }

  Future<List<MediaJob>> loadJobs() async {
    try {
      final File f = await _storeFile('jobs.json');
      if (!await f.exists()) return <MediaJob>[];
      final dynamic j = jsonDecode(await f.readAsString());
      if (j is! List) return <MediaJob>[];
      return j
          .whereType<Map>()
          .map((e) => MediaJob.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return <MediaJob>[];
    }
  }

  Future<void> saveJobs(List<MediaJob> jobs) async {
    final File f = await _storeFile('jobs.json');
    await f.writeAsString(jsonEncode(jobs.map((j) => j.toJson()).toList()));
  }

  Future<List<PlaylistCard>> loadPlaylists() async {
    try {
      final File f = await _storeFile('playlists.json');
      if (!await f.exists()) return defaultPlaylists();
      final dynamic j = jsonDecode(await f.readAsString());
      if (j is! List) return defaultPlaylists();
      return j
          .whereType<Map>()
          .map((e) => PlaylistCard.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return defaultPlaylists();
    }
  }

  Future<void> savePlaylists(List<PlaylistCard> pls) async {
    final File f = await _storeFile('playlists.json');
    await f.writeAsString(jsonEncode(pls.map((p) => p.toJson()).toList()));
  }

  Future<Map<String, dynamic>> loadSession() async {
    try {
      final File f = await _storeFile('session.json');
      if (!await f.exists()) return <String, dynamic>{};
      final dynamic j = jsonDecode(await f.readAsString());
      if (j is Map<String, dynamic>) return j;
      if (j is Map) return j.cast<String, dynamic>();
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> saveSession(Map<String, dynamic> s) async {
    final File f = await _storeFile('session.json');
    await f.writeAsString(jsonEncode(s));
  }

  Future<Map<String, dynamic>> loadSettings() async {
    try {
      final File f = await _storeFile('settings.json');
      if (!await f.exists()) return <String, dynamic>{};
      final dynamic j = jsonDecode(await f.readAsString());
      if (j is Map<String, dynamic>) return j;
      if (j is Map) return j.cast<String, dynamic>();
    } catch (_) {}
    return <String, dynamic>{};
  }

  Future<void> saveSettings(Map<String, dynamic> s) async {
    final File f = await _storeFile('settings.json');
    await f.writeAsString(jsonEncode(s));
  }

  List<PlaylistCard> defaultPlaylists() => const <PlaylistCard>[
    PlaylistCard(
      id: 'p_fav',
      name: 'Favoritas',
      count: 0,
      accentIndex: 0,
      description: 'Lo que más escuchas',
    ),
    PlaylistCard(
      id: 'p_work',
      name: 'Para trabajar',
      count: 0,
      accentIndex: 1,
      description: 'Enfoque sin distracciones',
    ),
    PlaylistCard(
      id: 'p_rec',
      name: 'Grabaciones',
      count: 0,
      accentIndex: 2,
      description: 'Notas y borradores',
    ),
  ];

  Future<List<Track>> pickAndImportFiles() async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: audioExts.toList(),
    );
    if (result == null) return <Track>[];
    final List<Track> out = <Track>[];
    for (final PlatformFile pf in result.files) {
      final String? path = pf.path;
      if (path == null) continue;
      out.add(await trackFromPath(path));
    }
    return out;
  }

  Future<List<Track>> importPaths(List<String> paths) async {
    final List<Track> out = <Track>[];
    for (final String path in paths) {
      final File f = File(path);
      if (!await f.exists()) continue;
      out.add(await trackFromPath(path));
    }
    return out;
  }

  Future<List<Track>> scanFolder() async {
    final String? dirPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Elige tu carpeta de música',
    );
    if (dirPath == null) return <Track>[];
    final Directory dir = Directory(dirPath);
    if (!await dir.exists()) return <Track>[];
    final List<Track> out = <Track>[];
    await for (final FileSystemEntity ent in dir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (ent is! File) continue;
      final String ext = p
          .extension(ent.path)
          .toLowerCase()
          .replaceFirst('.', '');
      if (!audioExts.contains(ext)) continue;
      out.add(await trackFromPath(ent.path));
    }
    return out;
  }

  Future<Track> trackFromPath(String path) async {
    // Nunca guardes rutas relativas: cambian según el directorio de trabajo
    // y el reproductor no puede volver a abrirlas.
    path = p.isAbsolute(path)
        ? p.normalize(path)
        : p.normalize(p.join(Directory.current.path, path));
    final String ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    final String base = p.basenameWithoutExtension(path);
    final _Meta m = _parseName(base);
    final int now = DateTime.now().millisecondsSinceEpoch;
    String title = m.title;
    String artist = m.artist;
    String album = p.basename(p.dirname(path));
    Duration duration = Duration.zero;
    String? artworkPath;
    String? lyrics;
    try {
      final Tag? tag = await AudioTags.read(path);
      if (tag != null) {
        final String? tt = tag.title?.trim();
        final String? ta = tag.trackArtist?.trim();
        final String? al = tag.album?.trim();
        final String? ly = tag.lyrics?.trim();
        if (tt != null && tt.isNotEmpty) title = tt;
        if (ta != null && ta.isNotEmpty) artist = ta;
        if (al != null && al.isNotEmpty) album = al;
        if (ly != null && ly.isNotEmpty) lyrics = ly;
        final int? sec = tag.duration;
        if (sec != null && sec > 0) duration = Duration(seconds: sec);
        final List<Picture> pics = tag.pictures;
        if (pics.isNotEmpty) {
          artworkPath = await _extractArtwork(path, pics.first.bytes);
        }
      }
    } catch (_) {}
    if (lyrics == null || lyrics.isEmpty) {
      lyrics = await readSidecarLyrics(path);
    }
    return Track(
      id: 't_${path.hashCode}_${now % 100000}',
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      format: ext.toUpperCase(),
      kind: _kindFor(ext, path),
      mood: '',
      localPath: path,
      isFavorite: false,
      artworkPath: artworkPath,
      lyrics: lyrics,
      addedAtMs: now,
    );
  }

  Future<String?> readSidecarLyrics(String audioPath) async {
    for (final String ext in <String>['.lrc', '.LRC']) {
      try {
        final File lrc = File(p.setExtension(audioPath, ext));
        if (!await lrc.exists()) continue;
        final String text = (await lrc.readAsString()).trim();
        if (text.isNotEmpty) return text;
      } catch (_) {}
    }
    return null;
  }

  Future<String?> _extractArtwork(String audioPath, List<int> bytes) async {
    if (bytes.isEmpty) return null;
    try {
      final Directory dir = await appDir();
      final Directory artDir = Directory(p.join(dir.path, 'artwork'));
      if (!await artDir.exists()) await artDir.create(recursive: true);
      final String name = '${audioPath.hashCode}.jpg';
      final File f = File(p.join(artDir.path, name));
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    } catch (_) {
      return null;
    }
  }

  MediaKind _kindFor(String ext, String path) {
    final String lower = path.toLowerCase();
    if (lower.contains('podcast') || lower.contains('episod')) {
      return MediaKind.podcast;
    }
    if (lower.contains('grabac') ||
        lower.contains('voice') ||
        lower.contains('nota')) {
      return MediaKind.recording;
    }
    return MediaKind.music;
  }

  _Meta _parseName(String base) {
    final String clean = base.replaceAll('_', ' ').trim();
    final List<String> parts = clean.split(' - ');
    if (parts.length >= 2) {
      return _Meta(
        artist: parts[0].trim(),
        title: parts.sublist(1).join(' - ').trim(),
      );
    }
    return _Meta(
      artist: 'Desconocido',
      title: clean.isEmpty ? 'Sin titulo' : clean,
    );
  }
}

class _Meta {
  final String artist;
  final String title;
  const _Meta({required this.artist, required this.title});
}
