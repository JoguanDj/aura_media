import 'dart:io';

import 'package:aura_media/src/services/library_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('Rutas de la aplicación', () {
    test('encuentra la raíz del proyecto desde dist/windows', () async {
      final Directory tmp = await Directory.systemTemp.createTemp('aura-root-');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });
      final Directory nested = Directory(
        p.join(tmp.path, 'dist', 'windows'),
      )..createSync(recursive: true);
      File(p.join(tmp.path, 'pubspec.yaml')).writeAsStringSync(
        'name: aura_media',
      );

      final Directory? root = await findProjectRoot(nested);

      expect(root?.path, tmp.path);
    });

    test('migra la configuración antigua y limpia la carpeta legacy', () async {
      final Directory tmp = await Directory.systemTemp.createTemp('aura-data-');
      addTearDown(() async {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      });
      final Directory legacy = Directory(p.join(tmp.path, 'legacy'))
        ..createSync(recursive: true);
      final Directory target = Directory(p.join(tmp.path, 'project', 'data'))
        ..createSync(recursive: true);
      File(p.join(legacy.path, 'settings.json')).writeAsStringSync(
        '{"skin":"wave"}',
      );
      final Directory artwork = Directory(p.join(legacy.path, 'artwork'))
        ..createSync(recursive: true);
      File(p.join(artwork.path, 'yt_test.jpg')).writeAsStringSync('x');

      await migrateLegacyData(legacy, target);

      expect(
        File(p.join(target.path, 'settings.json')).readAsStringSync(),
        '{"skin":"wave"}',
      );
      expect(
        File(p.join(target.path, 'artwork', 'yt_test.jpg')).existsSync(),
        isTrue,
      );
      expect(legacy.existsSync(), isFalse);
    });
  });
}
