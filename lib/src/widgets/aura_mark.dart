import 'package:material_ui/material_ui.dart';

import '../theme/aura_theme.dart';

/// Aura Wave mark (Opción 01) — ícono de marca vectorial.
class AuraMark extends StatelessWidget {
  const AuraMark({super.key, this.size = 36, this.showGlow = false});

  final double size;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _AuraMarkPainter(showGlow: showGlow)),
    );
  }
}

class _AuraMarkPainter extends CustomPainter {
  const _AuraMarkPainter({required this.showGlow});
  final bool showGlow;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    final Offset c = Offset(size.width / 2, size.height / 2);
    final double r = s * 0.44;

    if (showGlow) {
      final Paint glow = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            AuraColors.teal.withValues(alpha: 0.28),
            AuraColors.teal.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: s * 0.55));
      canvas.drawCircle(c, s * 0.55, glow);
    }

    final Rect ringRect = Rect.fromCircle(center: c, radius: r);
    final Paint ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.055
      ..shader = SweepGradient(
        colors: <Color>[AuraColors.teal, AuraColors.indigo, AuraColors.teal],
      ).createShader(ringRect);
    canvas.drawCircle(c, r, ringPaint);

    final Paint mid = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.022
      ..color = AuraColors.indigo.withValues(alpha: 0.35);
    canvas.drawCircle(c, r * 0.74, mid);

    final Paint inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.018
      ..color = AuraColors.teal.withValues(alpha: 0.24);
    canvas.drawCircle(c, r * 0.50, inner);

    // Waveform
    final Path wave = Path();
    final List<Offset> pts = <Offset>[
      Offset(c.dx - r * 0.70, c.dy),
      Offset(c.dx - r * 0.56, c.dy),
      Offset(c.dx - r * 0.46, c.dy - r * 0.30),
      Offset(c.dx - r * 0.30, c.dy - r * 0.30),
      Offset(c.dx - r * 0.20, c.dy + r * 0.30),
      Offset(c.dx - r * 0.04, c.dy + r * 0.56),
      Offset(c.dx + r * 0.04, c.dy - r * 0.56),
      Offset(c.dx + r * 0.20, c.dy - r * 0.30),
      Offset(c.dx + r * 0.30, c.dy + r * 0.30),
      Offset(c.dx + r * 0.46, c.dy + r * 0.30),
      Offset(c.dx + r * 0.56, c.dy),
      Offset(c.dx + r * 0.70, c.dy),
    ];
    wave.moveTo(pts.first.dx, pts.first.dy);
    for (int i = 0; i < pts.length - 1; i++) {
      final Offset p0 = pts[i == 0 ? i : i - 1];
      final Offset p1 = pts[i];
      final Offset p2 = pts[i + 1];
      final Offset p3 = pts[i + 2 < pts.length ? i + 2 : i + 1];
      final Offset cp1 = Offset(
        p1.dx + (p2.dx - p0.dx) / 6,
        p1.dy + (p2.dy - p0.dy) / 6,
      );
      final Offset cp2 = Offset(
        p2.dx - (p3.dx - p1.dx) / 6,
        p2.dy - (p3.dy - p1.dy) / 6,
      );
      wave.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
    }

    final Paint wavePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.058
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = LinearGradient(
        colors: <Color>[AuraColors.teal, AuraColors.indigo],
      ).createShader(Rect.fromLTWH(c.dx - r, c.dy - r, r * 2, r * 2));
    canvas.drawPath(wave, wavePaint);

    final double dotR = s * 0.028;
    canvas.drawCircle(
      Offset(c.dx - r * 0.70, c.dy),
      dotR,
      Paint()..color = AuraColors.teal,
    );
    canvas.drawCircle(
      Offset(c.dx + r * 0.70, c.dy),
      dotR,
      Paint()..color = AuraColors.indigo,
    );
  }

  @override
  bool shouldRepaint(covariant _AuraMarkPainter oldDelegate) =>
      oldDelegate.showGlow != showGlow;
}
