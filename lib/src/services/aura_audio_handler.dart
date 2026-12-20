import 'package:audio_service/audio_service.dart';

import '../models/media_models.dart';
import '../state/app_state.dart';

/// Handler de sesión de medios: conecta los botones de los auriculares
/// Bluetooth (play/pausa, siguiente, anterior) y la notificación de
/// reproducción con el estado real de AuraMedia.
class AuraAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  AuraAudioHandler(this.state) {
    state.addListener(_sync);
  }

  final AppState state;
  String? _lastMediaId;
  bool? _lastPlaying;
  bool _stopped = false;
  bool _metadataRefreshScheduled = false;

  /// Sincroniza la sesión de medios con el estado real de la app.
  void _sync() {
    try {
      final bool playing = state.playing;
      // Tras un stop (cierre de app o notificación descartada) no republicamos
      // un estado "ready" sin sonido. Si el usuario vuelve a dar play desde la
      // interfaz, la sesión se reactiva automáticamente.
      if (_stopped && !playing) return;
      if (playing) _stopped = false;
      final track = state.current;
      final String? id = track?.id;

      // Solo republica el MediaItem cuando cambia la pista (evita ruido).
      if (id != _lastMediaId) {
        _lastMediaId = id;
        mediaItem.add(track == null ? null : _buildMediaItem(track));
      }

      // audio_service crea la notificación al entrar en reproducción; si el
      // MediaItem llegó antes, se queda con el título genérico. Republicarlo
      // poco después fuerza el MediaStyle con título, carátula y controles.
      if (playing && _lastPlaying != true && !_metadataRefreshScheduled) {
        _metadataRefreshScheduled = true;
        Future<void>.delayed(const Duration(milliseconds: 500), () {
          _metadataRefreshScheduled = false;
          if (_stopped || !state.playing) return;
          final track = state.current;
          if (track != null) mediaItem.add(_buildMediaItem(track));
        });
      }

      // Actualiza el estado de reproducción (posición/playing) cuando cambia.
      if (playing != _lastPlaying || id != null) {
        _lastPlaying = playing;
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.ready,
            playing: playing,
            updatePosition: state.position,
            bufferedPosition: state.duration,
            speed: 1.0,
            controls: <MediaControl>[
              MediaControl.skipToPrevious,
              if (playing) MediaControl.pause else MediaControl.play,
              MediaControl.skipToNext,
            ],
            systemActions: const <MediaAction>{
              MediaAction.seek,
            },
            androidCompactActionIndices: const <int>[0, 1, 2],
          ),
        );
      }
    } catch (_) {
      // Nunca romper notifyListeners() de la app por un fallo de notificación.
    }
  }

  MediaItem _buildMediaItem(Track track) {
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist.isEmpty ? 'Desconocido' : track.artist,
      album: track.album,
      duration: track.duration,
      artUri: _artUri(track.artworkPath),
    );
  }

  Uri? _artUri(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final Uri? parsed = Uri.tryParse(path);
    if (parsed != null && parsed.hasScheme) return parsed;
    return Uri.file(path);
  }

  // ---- Botones de auriculares / notificación ----
  @override
  Future<void> play() async {
    _stopped = false;
    await state.togglePlay();
  }

  @override
  Future<void> pause() async => state.player.pause();

  /// Detiene el sonido y desactiva la notificación/servicio en primer plano.
  @override
  Future<void> stop() async {
    _stopped = true;
    await state.stopPlayback();
    _lastMediaId = null;
    mediaItem.add(null);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.idle,
        playing: false,
        updatePosition: Duration.zero,
        bufferedPosition: Duration.zero,
        controls: const <MediaControl>[],
        systemActions: const <MediaAction>{},
        androidCompactActionIndices: const <int>[],
      ),
    );
  }

  /// El usuario cerró la app desde el gestor de tareas: detiene la música.
  @override
  Future<void> onTaskRemoved() => stop();

  /// El usuario descartó la notificación: detiene la música.
  @override
  Future<void> onNotificationDeleted() => stop();

  @override
  Future<void> skipToNext() => state.next();

  @override
  Future<void> skipToPrevious() => state.prev();

  @override
  Future<void> seek(Duration position) => state.seek(position);
}
