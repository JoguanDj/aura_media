import 'package:aura_media/src/services/queue_nav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('stepQueueIndex', () {
    test('avanza y vuelve al principio al final', () {
      expect(stepQueueIndex(0, 3), 1);
      expect(stepQueueIndex(1, 3), 2);
      expect(stepQueueIndex(2, 3), 0);
    });

    test('retrocede y salta a la ultima desde la primera', () {
      expect(stepQueueIndex(2, 3, forward: false), 1);
      expect(stepQueueIndex(0, 3, forward: false), 2);
    });

    test('una sola pista se queda en cero', () {
      expect(stepQueueIndex(0, 1), 0);
      expect(stepQueueIndex(0, 1, forward: false), 0);
    });

    test('cola vacia devuelve -1', () {
      expect(stepQueueIndex(0, 0), -1);
      expect(stepQueueIndex(4, 0, forward: false), -1);
    });

    test('indice fuera de rango se normaliza', () {
      expect(stepQueueIndex(7, 3), 2);
      expect(stepQueueIndex(-2, 3), 1);
    });
  });
}
