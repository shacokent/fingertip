import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/nail_surface.dart';

/// A local practice surface. Nothing here writes to the user's try-on.
class NailLessonDemo extends StatefulWidget {
  const NailLessonDemo({super.key, required this.lesson})
    : assert(lesson >= 0 && lesson < 3);

  final int lesson;

  @override
  State<NailLessonDemo> createState() => _NailLessonDemoState();
}

class _NailLessonDemoState extends State<NailLessonDemo> {
  final _values = [-2.0, 100.0, -135.0];

  @override
  Widget build(BuildContext context) {
    final index = widget.lesson;
    final value = _values[index];
    final (label, start, end, low, high, steps) = switch (index) {
      0 => ('扩边', '收窄', '外扩', -3.0, 3.0, 12),
      1 => ('涂层厚薄', '薄涂', '厚涂', 0.0, 200.0, 40),
      _ => ('灯光方向', '−180°', '180°', -180.0, 180.0, 72),
    };
    String describe(double v) {
      const angles = ['右', '右下', '下', '左下', '左', '左上', '上', '右上'];
      return switch (index) {
        0 =>
          v == 0
              ? '恰好贴合'
              : v < 0
              ? '漏涂  ${v.toStringAsFixed(1)}'
              : '溢出  +${v.toStringAsFixed(1)}',
        1 => '厚薄  ${v.round()}%',
        _ => '${angles[(v / 45).round() % 8]}方光  ${v.round()}°',
      };
    }

    const edge = TextStyle(fontSize: 12, color: Color(0xFF73535B));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, 156),
            painter: _NailStudy(index, value),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: Row(
            children: [
              Text(start, style: edge),
              Expanded(
                child: Text(
                  describe(value),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF803E50),
                  ),
                ),
              ),
              Text(end, style: edge),
            ],
          ),
        ),
        Semantics(
          label: '$label，从$start到$end',
          child: Slider(
            key: ValueKey('nail-lesson-slider-$index'),
            value: value,
            min: low,
            max: high,
            divisions: steps,
            semanticFormatterCallback: describe,
            onChanged: (v) => setState(() => _values[index] = v),
          ),
        ),
      ],
    );
  }
}

class _NailStudy extends CustomPainter {
  const _NailStudy(this.lesson, this.value);

  final int lesson;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 252, size.height / 150);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    switch (lesson) {
      case 0:
        _edgeStudy(canvas);
      case 1:
        // Keep two samples unchanged as the eye compares the middle nail.
        for (final side in [-1, 0, 1]) {
          canvas.save();
          canvas.translate(side * 84, 0);
          if (side != 0) {
            canvas.rotate(.1 * side);
            canvas.scale(.71);
          }
          _nail(canvas, amount: side == 0 ? value / 100 : 1.0 + side);
          canvas.restore();
        }
      case 2:
        final light = Offset.fromDirection(value * math.pi / 180);
        final ring = Paint()
          ..color = const Color(0xFFD4AAAF)
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(Offset.zero, 63, ring);
        for (var i = 0; i < 24; i++) {
          final p = Offset.fromDirection(math.pi * i / 12);
          canvas.drawLine(p * 63, p * (i.isEven ? 58 : 61), ring);
        }
        canvas.save();
        canvas.scale(.82);
        _nail(canvas, light: light);
        canvas.restore();
        final sun = light * 63;
        canvas.drawCircle(sun, 11, Paint()..color = const Color(0xFFFFFBED));
        canvas.drawCircle(sun, 5, Paint()..color = const Color(0xFFC47827));
        ring.color = const Color(0xFFC47827);
        for (var i = 0; i < 8; i++) {
          final p = Offset.fromDirection(i * math.pi / 4);
          canvas.drawLine(sun + p * 7, sun + p * 9, ring);
        }
    }
    canvas.restore();
  }

  void _edgeStudy(Canvas canvas) {
    const center = Offset(-66, 0);
    const detail = Offset(65, 0);
    final sample = center + const Offset(36, 6);
    const lens = Rect.fromLTWH(11, -54, 108, 108);
    final ring = Paint()
      ..color = const Color(0xFFA46775)
      ..style = PaintingStyle.stroke;
    canvas.drawLine(sample, detail, ring);
    void drawTip() {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      const skin = Rect.fromLTWH(-51, -71, 102, 142);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          skin,
          topLeft: const Radius.circular(46),
          topRight: const Radius.circular(46),
          bottomLeft: const Radius.circular(20),
          bottomRight: const Radius.circular(20),
        ),
        Paint()
          ..shader = const LinearGradient(
            colors: [
              Color(0xFFD89579),
              Color(0xFFF7C6A9),
              Color(0xFFEEB79F),
              Color(0xFFD98A70),
            ],
            stops: [0, .27, .72, 1],
          ).createShader(skin),
      );
      _nail(canvas, expansion: value);
      canvas.restore();
    }

    drawTip();
    ring
      ..color = Colors.white
      ..strokeWidth = 1.8;
    canvas.drawCircle(sample, 14, ring);
    final outline = Path()..addOval(lens);
    canvas.drawShadow(outline, const Color(0x736A2738), 5, false);
    canvas.save();
    canvas.clipPath(outline);
    canvas.translate(detail.dx, detail.dy);
    canvas.scale(4);
    canvas.translate(-sample.dx, -sample.dy);
    drawTip();
    canvas.restore();
    canvas.drawPath(outline, ring..strokeWidth = 3);
  }

  void _nail(
    Canvas canvas, {
    double? expansion,
    double amount = 1,
    Offset? light,
  }) {
    const bounds = Rect.fromLTWH(-43, -60, 86, 120);
    final shape = standardNailPath(bounds.size).shift(bounds.topLeft);
    canvas.drawShadow(shape, const Color(0x88681D2C), 4, false);
    void glaze(Path path, List<Color> colors) => canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: colors,
          stops: const [0, .19, .52, .85, 1],
        ).createShader(bounds),
    );
    glaze(shape, const [
      Color(0xFFC08376),
      Color(0xFFFFDCD3),
      Color(0xFFF4BCAC),
      Color(0xFFE7A496),
      Color(0xFFAE706C),
    ]);
    canvas.save();
    canvas.clipPath(shape);
    final ivory = Paint()..color = const Color(0xACFFF6EA);
    canvas.drawPath(
      Path()
        ..moveTo(-43, -60)
        ..lineTo(43, -60)
        ..lineTo(43, -30)
        ..quadraticBezierTo(0, -50, -43, -30)
        ..close(),
      ivory,
    );
    canvas.drawOval(const Rect.fromLTWH(-21, 41, 42, 26), ivory);
    canvas.restore();

    final area = bounds.inflate((expansion ?? 0) * 2.7);
    final polish = standardNailPath(area.size).shift(area.topLeft);
    if (light == null) {
      // The same two-stage coverage curve as the try-on shader for a jelly tint.
      const coverage = .70;
      final alpha =
          (coverage + math.max(0, amount - 1) * coverage * (1 - coverage)) *
          (.32 + .68 * math.min(1, amount));
      glaze(polish, [
        for (final c in const [
          Color(0xFF591329),
          Color(0xFFB53359),
          Color(0xFFC54568),
          Color(0xFF8A1B44),
          Color(0xFF53102C),
        ])
          c.withValues(alpha: expansion == null ? alpha : .93),
      ]);
    } else {
      glaze(polish, const [
        Color(0xFF271333),
        Color(0xFF631640),
        Color(0xFF832756),
        Color(0xFF511033),
        Color(0xFF210F2D),
      ]);
    }
    canvas.save();
    canvas.clipPath(polish);
    if (light != null) _beam(canvas, light);
    canvas.translate((light?.dx ?? -1) * 19, (light?.dy ?? -1) * 14);
    canvas.rotate(-.08);
    canvas.drawOval(
      const Rect.fromLTWH(-4, -24, 8, 45),
      Paint()
        ..color = const Color(0x45FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-2, -20, 4, 27),
      Paint()..color = const Color(0xADFFFFFF),
    );
    canvas.drawCircle(
      const Offset(0, 12),
      1.8,
      Paint()..color = Colors.white70,
    );
    canvas.restore();
    if (expansion != null) {
      canvas.drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = .95,
      );
    }
  }

  void _beam(Canvas canvas, Offset light) {
    // Light moves the reflection across the fixed orientation of the pigment.
    const axis = Offset(.86, .51);
    final shift = (axis.dx * light.dx + axis.dy * light.dy) * 19;
    canvas.rotate(axis.direction);
    canvas.translate(shift, 0);
    const band = Rect.fromLTWH(-29, -88, 58, 176);
    canvas.drawRect(
      band,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x00FFA066),
            Color(0x88FF8584),
            Color(0xFFFCE6BB),
            Color(0x88FF8584),
            Color(0x00FFA066),
          ],
          stops: [0, .38, .50, .62, 1],
        ).createShader(band),
    );
    final grain = math.Random(13);
    final sparkle = Paint();
    for (var i = 0; i < 380; i++) {
      final p = Offset(
        grain.nextDouble() * 122 - 61,
        grain.nextDouble() * 128 - 64,
      );
      sparkle.color = (p.dx - shift).abs() < 14
          ? const Color(0xADFFFCF4)
          : const Color(0x54FBD5A6);
      canvas.drawCircle(p - Offset(shift, 0), grain.nextDouble() * .7, sparkle);
    }
    canvas.translate(-shift, 0);
    canvas.rotate(-axis.direction);
  }

  @override
  bool shouldRepaint(_NailStudy oldDelegate) =>
      lesson != oldDelegate.lesson || value != oldDelegate.value;
}
