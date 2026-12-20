import 'package:aura_media/src/theme/aura_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Pieles (skins)', () {
    test('hay6 pieles y la primera es Aura Wave', () {
      expect(skinPalettes.length, 6);
      expect(skinPalettes.first.id, 'wave');
      expect(
        skinPalettes.map((SkinPalette p) => p.id).toSet().length,
        skinPalettes.length,
      );
    });

    test('applySkin reemplaza colores, marca, navegación y avisa', () {
      final SkinPalette violet = skinPalettes.firstWhere(
        (SkinPalette p) => p.id == 'violet',
      );
      final int before = skinRevision.value;
      final Color oldTeal = AuraColors.teal;

      AuraColors.applySkin(violet);

      expect(AuraColors.teal, violet.primary);
      expect(AuraColors.indigo, violet.secondary);
      expect(AuraColors.bg, violet.bg);
      expect(AuraColors.surface, violet.surface);
      expect(AuraColors.brand.colors.first, violet.primary);
      expect(auraSections.first.hue, violet.primary);
      expect(skinRevision.value, before + 1);
      expect(oldTeal, isNot(violet.primary));

      // Neutros sin cambios (iguales en todas las pieles).
      expect(AuraColors.text, const Color(0xFFF5F7FB));

      // Restaura la original para no afectar a otros tests.
      AuraColors.applySkin(skinPalettes.first);
    });
  });
}
