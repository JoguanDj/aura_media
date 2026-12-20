import 'dart:io';

import 'package:aura_media/src/services/library_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('lee letras del archivo .lrc junto al audio', () async {
    final Directory dir = await Directory.systemTemp.createTemp('aura_lrc_');
    addTearDown(() => dir.delete(recursive: true));
    final String audio = p.join(dir.path, 'tema.mp3');
    await File(audio).writeAsBytes(<int>[0]);
    await File(p.join(dir.path, 'tema.lrc')).writeAsString(
      '[00:01.00] Primera linea\n[00:05.50] Segunda linea\n',
    );

    final String? lyrics = await LibraryService().readSidecarLyrics(audio);

    expect(lyrics, contains('Primera linea'));
    expect(lyrics, contains('Segunda linea'));
  });

  test('sin archivo .lrc devuelve null', () async {
    final Directory dir = await Directory.systemTemp.createTemp('aura_lrc_');
    addTearDown(() => dir.delete(recursive: true));
    final String audio = p.join(dir.path, 'solo.mp3');
    await File(audio).writeAsBytes(<int>[0]);

    expect(await LibraryService().readSidecarLyrics(audio), isNull);
  });
}
