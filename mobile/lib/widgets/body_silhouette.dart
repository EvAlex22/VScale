import 'package:flutter/material.dart';

enum BodySilhouetteKind { male, female, child }

/// Select the figure from the measurement owner's profile, never from weight.
class BodySilhouette extends StatelessWidget {
  const BodySilhouette({
    super.key,
    required this.waterPercent,
    this.sex = 'M',
    this.age,
  });

  final double waterPercent;
  final String sex;
  final int? age;

  static BodySilhouetteKind kindFor(String sex, int? age) {
    if (age != null && age >= 0 && age < 18) {
      return BodySilhouetteKind.child;
    }
    return sex.toUpperCase() == 'F'
        ? BodySilhouetteKind.female
        : BodySilhouetteKind.male;
  }

  static String? assetFor(BodySilhouetteKind kind) => switch (kind) {
    BodySilhouetteKind.male => 'assets/images/silhouette_homem.png',
    BodySilhouetteKind.female => 'assets/images/silhouette_mulher.png',
    BodySilhouetteKind.child => null,
  };

  static const _fillColor = Color(0xFF4A90D9);

  @override
  Widget build(BuildContext context) {
    final kind = kindFor(sex, age);
    final fillFraction = waterPercent.isFinite
        ? (waterPercent / 100.0).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final assetPath = assetFor(kind);
    // Preserve the existing adult PNGs and water-level overlay exactly.
    // Child uses the same blue palette, drawn at child proportions.
    if (assetPath == null) {
      return CustomPaint(
        key: const ValueKey('silhouette-child'),
        painter: ChildSilhouettePainter(fillFraction: fillFraction),
        child: const SizedBox.expand(),
      );
    }
    return Stack(
      key: ValueKey('silhouette-${kind.name}'),
      children: [
        Positioned.fill(child: Image.asset(assetPath, fit: BoxFit.contain)),
        Positioned.fill(
          child: ClipRect(
            clipper: _WaterLevelClipper(fillFraction: fillFraction),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                _fillColor.withValues(alpha: 0.35),
                BlendMode.srcATop,
              ),
              child: Image.asset(assetPath, fit: BoxFit.contain),
            ),
          ),
        ),
      ],
    );
  }
}

/// Neutral child outline with a larger head, shorter limbs and a softer torso.
/// Coordinates are normalized in a 120 x 220 canvas. No extra image dependency.
class ChildSilhouettePainter extends CustomPainter {
  const ChildSilhouettePainter({required this.fillFraction});

  final double fillFraction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const w = 120.0;
    const h = 220.0;
    final scale = (size.width / w < size.height / h)
        ? size.width / w
        : size.height / h;
    canvas.save();
    canvas.translate((size.width - w * scale) / 2,
        (size.height - h * scale) / 2);
    canvas.scale(scale);

    final outline = Path()
      ..moveTo(60, 11)
      ..cubicTo(43, 11, 35, 23, 36, 39)
      ..cubicTo(31, 39, 32, 49, 38, 52)
      ..cubicTo(40, 61, 46, 67, 51, 69)
      ..lineTo(51, 76)
      ..cubicTo(44, 78, 34, 79, 29, 87)
      ..cubicTo(24, 96, 22, 111, 19, 123)
      ..lineTo(13, 138)
      ..cubicTo(10, 145, 13, 150, 18, 148)
      ..cubicTo(20, 152, 26, 150, 27, 145)
      ..lineTo(35, 126)
      ..lineTo(40, 108)
      ..cubicTo(42, 120, 39, 132, 39, 142)
      ..cubicTo(39, 154, 44, 170, 45, 181)
      ..lineTo(44, 197)
      ..cubicTo(44, 202, 37, 205, 37, 209)
      ..cubicTo(37, 215, 51, 214, 55, 212)
      ..cubicTo(57, 210, 56, 204, 56, 198)
      ..lineTo(58, 158)
      ..quadraticBezierTo(60, 154, 62, 158)
      ..lineTo(64, 198)
      ..cubicTo(64, 204, 63, 210, 65, 212)
      ..cubicTo(69, 214, 83, 215, 83, 209)
      ..cubicTo(83, 205, 76, 202, 76, 197)
      ..lineTo(75, 181)
      ..cubicTo(76, 170, 81, 154, 81, 142)
      ..cubicTo(81, 132, 78, 120, 80, 108)
      ..lineTo(85, 126)
      ..lineTo(93, 145)
      ..cubicTo(94, 150, 100, 152, 102, 148)
      ..cubicTo(107, 150, 110, 145, 107, 138)
      ..lineTo(101, 123)
      ..cubicTo(98, 111, 96, 96, 91, 87)
      ..cubicTo(86, 79, 76, 78, 69, 76)
      ..lineTo(69, 69)
      ..cubicTo(74, 67, 80, 61, 82, 52)
      ..cubicTo(88, 49, 89, 39, 84, 39)
      ..cubicTo(85, 23, 77, 11, 60, 11)
      ..close();
    final bounds = outline.getBounds();
    final base = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF4A90D9), Color(0xFF7BB3E0), Color(0xFFB3D4F0)],
      ).createShader(bounds);
    canvas.drawPath(outline, base);
    canvas.save();
    canvas.clipPath(outline);
    final fillTop = h * (1 - fillFraction.clamp(0.0, 1.0));
    canvas.drawRect(Rect.fromLTRB(0, fillTop, w, h),
        Paint()..color = const Color(0xFF4A90D9).withValues(alpha: 0.35));
    canvas.restore();
    canvas.drawPath(outline, Paint()
      ..color = const Color(0xFF2C6BAD).withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..strokeJoin = StrokeJoin.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ChildSilhouettePainter oldDelegate) =>
      oldDelegate.fillFraction != fillFraction;
}

class _WaterLevelClipper extends CustomClipper<Rect> {
  _WaterLevelClipper({required this.fillFraction});
  final double fillFraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, size.height * (1.0 - fillFraction), size.width, size.height);

  @override
  bool shouldReclip(covariant _WaterLevelClipper oldClipper) =>
      oldClipper.fillFraction != fillFraction;
}
