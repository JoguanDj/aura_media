import 'dart:convert';

import 'package:aura_media/src/services/sync_pair.dart';
import 'package:aura_media/src/services/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Sincronización Wi-Fi', () {
    test('normaliza la dirección del servidor', () {
      expect(
        normalizeSyncHost('192.168.1.20'),
        'http://192.168.1.20:8765',
      );
      expect(
        normalizeSyncHost('http://192.168.1.20:9000'),
        'http://192.168.1.20:9000',
      );
      expect(
        normalizeSyncHost('192.168.1.129:56651'),
        'http://192.168.1.129:56651',
      );
      expect(normalizeSyncHost('  '), '');
    });

    test('el QR de emparejamiento conserva dirección y código', () {
      final String qr = buildSyncPairQr('192.168.1.20:8765', '123456');
      final ({String host, String code})? pair = parseSyncPairQr(qr);

      expect(pair, isNotNull);
      expect(pair!.host, '192.168.1.20:8765');
      expect(pair.code, '123456');
    });

    test('acepta también una URL con el código como parámetro', () {
      final ({String host, String code})? pair =
          parseSyncPairQr('http://192.168.1.20:9000/?code=654321');

      expect(pair, isNotNull);
      expect(pair!.host, '192.168.1.20:9000');
      expect(pair.code, '654321');
    });

    test('rechaza códigos QR que no son de emparejamiento', () {
      expect(parseSyncPairQr('https://example.com'), isNull);
      expect(parseSyncPairQr('auramedia://pair?host=1.2.3.4&code=abc'), isNull);
      expect(parseSyncPairQr('auramedia://pair?code=123456'), isNull);
    });

    test('rechaza nombres de archivo inseguros', () {
      expect(sanitizeSyncFileName('../secreto.mp3'), '');
      expect(sanitizeSyncFileName('C:\\music\\cancion.mp3'), '');
      expect(sanitizeSyncFileName('cancion.txt'), '');
      expect(sanitizeSyncFileName('cancion.mp3'), 'cancion.mp3');
    });

    test('calcula qué archivos enviar y recibir', () {
      final List<SyncFileItem> local = <SyncFileItem>[
        const SyncFileItem(name: 'a.mp3', size: 10, modifiedMs: 1),
        const SyncFileItem(name: 'b.mp3', size: 20, modifiedMs: 2),
      ];
      final List<SyncFileItem> remote = <SyncFileItem>[
        const SyncFileItem(name: 'b.mp3', size: 20, modifiedMs: 3),
        const SyncFileItem(name: 'c.mp3', size: 30, modifiedMs: 4),
        const SyncFileItem(name: 'a.mp3', size: 11, modifiedMs: 5),
      ];

      final SyncPlan plan = buildSyncPlan(local, remote);

      expect(plan.toPull.map((SyncFileItem f) => f.name), <String>['c.mp3']);
      expect(plan.toPush, isEmpty);
      expect(plan.conflicts, <String>['a.mp3']);
      expect(plan.totalFiles, 1);
      expect(plan.totalBytes, 30);
    });

    test('parsea el manifiesto enviado por el servidor', () {
      final String body = jsonEncode(<String, dynamic>{
        'items': <Map<String, dynamic>>[
          const SyncFileItem(
            name: 'a.mp3',
            size: 10,
            modifiedMs: 1,
          ).toJson(),
        ],
      });
      final List<SyncFileItem> items = parseSyncManifest(body);
      expect(items.length, 1);
      expect(items.first.name, 'a.mp3');
      expect(items.first.size, 10);
    });
  });
}
