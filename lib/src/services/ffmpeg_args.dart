import 'package:path/path.dart' as p;

/// Nombre de archivo de salida al convertir [sourcePath] al formato [format].
///
/// Conserva el nombre base del origen y le aplica la extensión del formato
/// destino. No comprueba colisiones; de eso se encarga `_uniquePath`.
String conversionOutputName(String sourcePath, String format) {
  final String fmt = format.toLowerCase().replaceAll('.', '');
  final String base = p.basenameWithoutExtension(sourcePath);
  return '$base.$fmt';
}

/// Argumentos de códec de audio para el formato destino.
List<String> audioCodecArgs(String format) {
  switch (format.toLowerCase()) {
    case 'mp3':
      return <String>[
        '-c:a',
        'libmp3lame',
        '-b:a',
        '192k',
        '-id3v2_version',
        '3',
      ];
    case 'm4a':
    case 'aac':
      return <String>['-c:a', 'aac', '-b:a', '192k'];
    case 'wav':
      return <String>['-c:a', 'pcm_s16le'];
    case 'flac':
      return <String>['-c:a', 'flac'];
    case 'ogg':
      return <String>['-c:a', 'libvorbis', '-q:a', '5'];
    default:
      return <String>['-c:a', 'libmp3lame', '-b:a', '192k'];
  }
}

/// Argumentos para incrustar la portada en el formato destino.
List<String> coverArgs(String format) {
  switch (format.toLowerCase()) {
    case 'mp3':
      return <String>[
        '-c:v',
        'copy',
        '-metadata:s:v',
        'title=Album cover',
        '-metadata:s:v',
        'comment=Cover (front)',
      ];
    case 'm4a':
    case 'aac':
    case 'flac':
      return <String>['-c:v', 'copy', '-disposition:v', 'attached_pic'];
    case 'ogg':
      return <String>[]; // ogg cover embedding via ffmpeg is limited; skip
    default:
      return <String>['-c:v', 'copy'];
  }
}

/// Argumentos `-metadata` para título, artista y álbum.
///
/// Los valores vacíos o en blanco se omiten para no borrar las etiquetas
/// existentes del archivo de origen.
List<String> trackMetadataArgs({String? title, String? artist, String? album}) {
  final List<String> out = <String>[];
  void add(String key, String? value) {
    final String trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return;
    out.addAll(<String>['-metadata', '$key=$trimmed']);
  }

  add('title', title);
  add('artist', artist);
  add('album', album);
  return out;
}
