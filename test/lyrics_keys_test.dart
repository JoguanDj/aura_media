import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aura_media/src/screens/home_shell.dart';
import 'package:aura_media/src/state/app_state.dart';

void main() {
  test('ensureLyricLineKeys amplía la lista sin insertar claves nulas', () {
    final List<GlobalKey> keys = <GlobalKey>[GlobalKey(), GlobalKey()];
    final List<GlobalKey> out = ensureLyricLineKeys(keys, 4);

    expect(out.length, 4);
    expect(out[0], same(keys[0]));
    expect(out[1], same(keys[1]));
    expect(out[2], isNotNull);
    expect(out[3], isNotNull);
    expect(out[2], isNot(same(out[3])));
  });

  test('ensureLyricLineKeys recorta la lista al cambiar de pista', () {
    final List<GlobalKey> keys = <GlobalKey>[
      GlobalKey(),
      GlobalKey(),
      GlobalKey(),
    ];

    final List<GlobalKey> out = ensureLyricLineKeys(keys, 1);

    expect(out.length, 1);
    expect(out.single, same(keys[0]));
  });

  test('el karaoke recibe posiciones cada 100 ms', () {
    expect(positionNotifyBucket(Duration.zero), 0);
    expect(positionNotifyBucket(const Duration(milliseconds: 99)), 0);
    expect(positionNotifyBucket(const Duration(milliseconds: 100)), 1);
    expect(positionNotifyBucket(const Duration(milliseconds: 459)), 4);
  });
}
