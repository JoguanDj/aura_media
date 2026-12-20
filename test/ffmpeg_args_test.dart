import 'package:aura_media/src/services/ffmpeg_args.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('conversionOutputName', () {
    test('cambia la extension y conserva el nombre base', () {
      expect(
        conversionOutputName(r'C:\Music\Malú - A Prueba de Ti.mp3', 'flac'),
        'Malú - A Prueba de Ti.flac',
      );
    });

    test('acepta el formato con punto y mayusculas', () {
      expect(conversionOutputName('/tmp/cancion.ogg', '.WAV'), 'cancion.wav');
    });

    test('no devuelve una ruta ni un nombre vacio', () {
      final String name = conversionOutputName('/tmp/tema.mp3', 'mp3');
      expect(name, 'tema.mp3');
      expect(name.contains('/'), isFalse);
    });
  });

  group('audioCodecArgs', () {
    test('mp3 usa lame a 192k', () {
      expect(
        audioCodecArgs('mp3'),
        containsAllInOrder(<String>['-c:a', 'libmp3lame']),
      );
      expect(audioCodecArgs('MP3'), contains('192k'));
    });

    test('cada formato conocido define un codec', () {
      for (final String fmt in <String>['mp3', 'm4a', 'wav', 'flac', 'ogg']) {
        expect(audioCodecArgs(fmt), contains('-c:a'), reason: fmt);
      }
    });
  });

  group('trackMetadataArgs', () {
    test('incluye los valores reales', () {
      expect(
        trackMetadataArgs(title: 'Rota', artist: 'Malú', album: 'YouTube'),
        <String>[
          '-metadata',
          'title=Rota',
          '-metadata',
          'artist=Malú',
          '-metadata',
          'album=YouTube',
        ],
      );
    });

    test('omite los campos vacios para no borrar etiquetas', () {
      expect(
        trackMetadataArgs(title: 'Rota', artist: '   ', album: null),
        <String>['-metadata', 'title=Rota'],
      );
    });

    test('sin datos no genera argumentos', () {
      expect(trackMetadataArgs(), isEmpty);
    });
  });
}
