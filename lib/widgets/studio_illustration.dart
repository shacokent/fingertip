import 'package:flutter/material.dart';

/// Two tiny product illustrations. Draw at the device resolution without
/// decoding a photo or starting the try-on renderer on the welcome screen.
class StudioIllustration extends StatelessWidget {
  const StudioIllustration({
    super.key,
    required this.nails,
    required this.width,
  });
  final bool nails;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width * .78),
    painter: _CosmeticsPainter(nails),
  );
}

class _CosmeticsPainter extends CustomPainter {
  const _CosmeticsPainter(this.nails);
  final bool nails;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    final paint = Paint();
    void fill(Color color) {
      paint.shader = null;
      paint.color = color;
    }

    void band(Rect rect, List<Color> colors, double radius) {
      paint.color = Colors.white;
      paint.shader = LinearGradient(colors: colors).createShader(rect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        paint,
      );
    }

    void oval(Rect rect, Color color) {
      fill(color);
      canvas.drawOval(rect, paint);
    }

    const metal = [
      Color(0xFFAB7861),
      Color(0xFFFFFBE8),
      Color(0xFFD4A37D),
      Color(0xFF8D5B47),
    ];
    const lacquer = [
      Color(0xFF432834),
      Color(0xFF816069),
      Color(0xFF482631),
      Color(0xFF2C1921),
    ];
    canvas.drawOval(
      const Rect.fromLTWH(14, 74, 90, 8),
      Paint()
        ..color = const Color(0x457B3E30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    if (nails) {
      void polish(
        double x,
        double y,
        double scale,
        double angle,
        List<Color> colors,
      ) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.scale(scale);
        band(const Rect.fromLTWH(-11, -72, 22, 33), lacquer, 3);
        band(const Rect.fromLTWH(-11, -43, 22, 5), metal, 1);
        band(const Rect.fromLTWH(-23, -39, 46, 40), const [
          Color(0xFFFFF8F9),
          Color(0xFFDBB8B3),
          Color(0xFFFFFFFF),
          Color(0xFFA87A79),
        ], 10);
        band(const Rect.fromLTWH(-21, -38, 42, 35), colors, 9);
        oval(const Rect.fromLTWH(-17, -33, 2.5, 20), const Color(0x77FFFFFF));
        oval(const Rect.fromLTWH(-14, -35, 10, 1.4), const Color(0x66FFFFFF));
        canvas.restore();
      }

      polish(42, 74, .83, -.29, const [
        Color(0xFFC18280),
        Color(0xFFFFD3C4),
        Color(0xFFE7A395),
        Color(0xFFAC6968),
      ]);
      polish(75, 80, 1, .22, const [
        Color(0xFF863C50),
        Color(0xFFBF6478),
        Color(0xFFA34059),
        Color(0xFF692039),
      ]);
    } else {
      oval(const Rect.fromLTWH(12, 37, 72, 43), const Color(0xFF8B5341));
      oval(const Rect.fromLTWH(12, 33, 72, 43), const Color(0xFFDCA976));
      oval(const Rect.fromLTWH(14, 34, 68, 40), const Color(0xFFFFF3D4));
      oval(const Rect.fromLTWH(17, 36, 62, 36), const Color(0xFFBA785A));
      paint.shader = const RadialGradient(
        colors: [Color(0xFFEFADA4), Color(0xFFCA655A)],
        radius: .65,
      ).createShader(const Rect.fromLTWH(19, 29, 58, 58));
      canvas.drawOval(const Rect.fromLTWH(19, 38, 58, 33), paint);
      canvas.save();
      canvas.translate(78, 81);
      canvas.rotate(.29);
      band(const Rect.fromLTWH(-10, -73, 20, 38), const [
        Color(0xFFA43744),
        Color(0xFFD8565B),
        Color(0xFF832231),
      ], 7);
      canvas.save();
      canvas.translate(0, -69);
      canvas.rotate(-.5);
      oval(const Rect.fromLTWH(-10.6, -4.6, 21.2, 10), const Color(0xFFE97772));
      canvas.restore();
      band(const Rect.fromLTWH(-12, -48, 24, 22), metal, 1);
      band(const Rect.fromLTWH(-15, -32, 30, 33), lacquer, 3);
      band(const Rect.fromLTWH(-15, -28, 30, 3), metal, .5);
      canvas.restore();
    }
    void glint(double x, double y, double scale) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);
      fill(const Color(0xFFFFFCF3));
      canvas.drawPath(
        Path()
          ..moveTo(0, -10)
          ..quadraticBezierTo(0, 0, 7, 0)
          ..quadraticBezierTo(0, 0, 0, 10)
          ..quadraticBezierTo(0, 0, -7, 0)
          ..quadraticBezierTo(0, 0, 0, -10),
        paint,
      );
      canvas.restore();
    }

    glint(52, 20, 1.2);
    glint(63, 12, .55);
    glint(nails ? 88 : 29, nails ? 56 : 48, .85);
  }

  @override
  bool shouldRepaint(_CosmeticsPainter oldDelegate) =>
      oldDelegate.nails != nails;
}
