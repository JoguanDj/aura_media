import 'package:aura_media/src/models/media_models.dart';
import 'package:aura_media/src/services/playback_guard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

MediaJob _job(JobState state, String path) => MediaJob(
  id: 'job',
  title: 'Canción',
  subtitle: '',
  type: JobType.download,
  state: state,
  progress: 0,
  formatFrom: 'mp3',
  formatTo: 'mp3',
  outputPath: path,
);

void main() {
  group('PlaybackGuard', () {
    test('normaliza rutas locales para compararlas', () {
      expect(
        normalizePlaybackPath(r'C:\Music\.\Cancion.mp3'),
        normalizePlaybackPath(r'C:\Music\Cancion.mp3'),
      );
      expect(normalizePlaybackPath(r'C:\MUSIC\cancion.mp3'),
          normalizePlaybackPath(r'C:\Music\Cancion.mp3'));
    });

    test('convierte rutas relativas en absolutas', () {
      final String absolute = absoluteMediaPath(
        'Cancion.mp3',
        r'C:\Users\Usuario\Downloads\AuraMedia',
      );
      expect(p.isAbsolute(absolute), isTrue);
      expect(absolute.endsWith('Cancion.mp3'), isTrue);
      expect(
        absoluteMediaPath(r'C:\Music\Cancion.mp3', r'C:\Temp'),
        p.normalize(r'C:\Music\Cancion.mp3'),
      );
    });

    test('el volumen efectivo es cero al silenciar', () {
      expect(effectiveVolume(muted: true, volume: 80), 0);
      expect(effectiveVolume(muted: false, volume: 80), 80);
    });

    test('el fundido baja y sube el volumen de forma gradual', () {
      expect(fadeVolume(80, 0, 4), 80);
      expect(fadeVolume(80, 2, 4), 40);
      expect(fadeVolume(80, 4, 4), 0);
      expect(fadeVolume(80, 4 - 1, 4), 20);
    });

    test('detecta descargas y conversiones en curso sobre el mismo archivo', () {
      final List<MediaJob> jobs = <MediaJob>[
        _job(JobState.running, r'C:\Music\Cancion.mp3'),
      ];

      expect(isPathBeingWritten(jobs, r'C:\MUSIC\cancion.mp3'), isTrue);
      expect(isPathBeingWritten(jobs, r'C:\Music\Otra.mp3'), isFalse);
    });

    test('tiene en cuenta trabajos en cola', () {
      final List<MediaJob> jobs = <MediaJob>[
        _job(JobState.queued, r'C:\Music\Cancion.mp3'),
      ];

      expect(isPathBeingWritten(jobs, r'C:\Music\Cancion.mp3'), isTrue);
    });

    test('permite reproducir trabajos terminados, fallidos o cancelados', () {
      for (final JobState state in <JobState>[
        JobState.done,
        JobState.failed,
        JobState.canceled,
      ]) {
        expect(
          isPathBeingWritten(
            <MediaJob>[_job(state, r'C:\Music\Cancion.mp3')],
            r'C:\Music\Cancion.mp3',
          ),
          isFalse,
        );
      }
    });
  });
}
