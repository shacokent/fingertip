import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../models/press_on.dart';
import '../services/nail_surface.dart';
import '../services/press_on_art.dart' show tipOutline;

/// A local practice surface. Nothing here writes to the user's try-on.
class NailLessonDemo extends StatefulWidget {
  const NailLessonDemo({super.key, required this.lesson});

  final NailPractice lesson;

  @override
  State<NailLessonDemo> createState() => _NailLessonDemoState();
}

class _NailLessonDemoState extends State<NailLessonDemo> {
  final _values = <NailPractice, double>{};

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final (label, start, end, low, high, steps, initial) = switch (lesson) {
      NailPractice.edges => ('甲缘留边', '远', '近', 0.0, 4.0, 4, 1.0),
      NailPractice.coat => ('刷甲顺序', '起笔', '叠色', 0.0, 3.0, 3, 0.0),
      NailPractice.catEye => ('磁棒倾角', '左低', '右低', -45.0, 45.0, 6, -30.0),
      NailPractice.pressOn => ('甲片对位', '向左', '向右', -2.0, 2.0, 4, -1.0),
      NailPractice.squareFrench => ('平头法式', '打底', '填白', 0.0, 3.0, 3, 1.0),
    };
    final value = _values[lesson] ?? initial;
    String describe(double v) => switch (lesson) {
      NailPractice.edges => const [
        '留边太宽',
        '再靠近一点',
        '留一线空隙',
        '贴到白线',
        '刷到皮肤',
      ][v.round()],
      NailPractice.coat => const ['先刷中间', '补左侧', '补齐右侧', '再薄涂一层'][v.round()],
      NailPractice.squareFrench => const [
        '平头打底',
        '定三个点',
        '连成弧线',
        '填白甲尖',
      ][v.round()],
      NailPractice.catEye =>
        v == 0 ? '水平光带' : '${v < 0 ? "左低" : "右低"} ${v.abs().round()}°',
      NailPractice.pressOn => const [
        '右侧露甲',
        '稍偏左',
        '中线对齐',
        '稍偏右',
        '左侧露甲',
      ][v.round() + 2],
    };

    const edge = TextStyle(fontSize: 12, color: Color(0xFF73535B));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            size: const Size(double.infinity, 156),
            painter: _NailStudy(lesson, value),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: Row(
            children: [
              Expanded(child: Text(start, style: edge)),
              Expanded(
                flex: 2,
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
              Expanded(
                child: Text(end, textAlign: TextAlign.end, style: edge),
              ),
            ],
          ),
        ),
        Semantics(
          label: '$label，从$start到$end',
          child: Slider(
            key: ValueKey('nail-lesson-slider-${lesson.index}'),
            value: value,
            min: low,
            max: high,
            divisions: steps,
            semanticFormatterCallback: describe,
            onChanged: (v) => setState(() => _values[lesson] = v),
          ),
        ),
      ],
    );
  }
}

class _NailStudy extends CustomPainter {
  const _NailStudy(this.lesson, this.value);

  final NailPractice lesson;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 252, size.height / 150);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    switch (lesson) {
      case NailPractice.edges:
        _edgeStudy(canvas);
      case NailPractice.coat:
        // Keep two samples unchanged as the eye compares the middle nail.
        for (final side in [-1, 0, 1]) {
          canvas.save();
          canvas.translate(side * 84, 0);
          if (side != 0) {
            canvas.rotate(.1 * side);
            canvas.scale(.71);
          }
          final stage = side == 0
              ? value.round()
              : side < 0
              ? 2
              : 3;
          _nail(canvas, stage: stage);
          if (side == 0 && stage < 3) {
            _strokeArrow(canvas, const [0.0, -21.0, 21.0][stage]);
          }
          canvas.restore();
        }
      case NailPractice.catEye:
        final angle = value * math.pi / 180;
        canvas.save();
        canvas.translate(-60, 0);
        _nail(canvas, bandAngle: angle, underWand: true);
        _wand(canvas, angle);
        canvas.restore();
        canvas.translate(60, 0);
        _nail(canvas, bandAngle: angle);
      case NailPractice.pressOn:
        const shapes = [TipShape.short, TipShape.oval, TipShape.almond];
        for (final (i, shape) in shapes.indexed) {
          canvas.save();
          canvas.translate((i - 1) * 84, 0);
          _alignTip(canvas, shape);
          canvas.restore();
        }
      case NailPractice.squareFrench:
        for (final i in [-1, 0, 1]) {
          canvas.save();
          canvas.translate(83.0 * i, 0);
          if (i != 0) canvas.scale(.74);
          _squareFrench(
            canvas,
            i == 0
                ? value.round()
                : i < 0
                ? 0
                : 3,
          );
          canvas.restore();
        }
    }
    canvas.restore();
  }

  void _squareFrench(Canvas canvas, int stage) {
    const bounds = Rect.fromLTRB(-34, -65, 34, 65);
    final outline = RRect.fromRectAndCorners(
      bounds,
      topLeft: const Radius.circular(4),
      topRight: const Radius.circular(4),
      bottomLeft: const Radius.elliptical(34, 26),
      bottomRight: const Radius.elliptical(34, 26),
    );
    canvas.drawRRect(
      outline,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFBC756E), Color(0xFFF3C3B3), Color(0xFFBD786F)],
          stops: [0, .35, 1],
        ).createShader(bounds),
    );
    canvas.clipRRect(outline);
    final white = Paint()..color = const Color(0xFFFFFDF7);
    if (stage == 1) {
      for (final x in [-30.0, 0.0, 30.0]) {
        canvas.drawCircle(Offset(x, x == 0 ? -43 : -30), 2.8, white);
      }
    } else if (stage > 1) {
      final line = Path()
        ..moveTo(-34, -26)
        ..quadraticBezierTo(0, -60, 34, -26);
      if (stage == 2) {
        white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6;
      } else {
        line
          ..lineTo(34, -65)
          ..lineTo(-34, -65)
          ..close();
      }
      canvas.drawPath(line, white);
    }
    canvas.drawRRect(
      RRect.fromLTRBR(-21, -16, -16, 25, const Radius.circular(3)),
      Paint()..color = const Color(0x80ffffff),
    );
  }

  void _alignTip(Canvas canvas, TipShape shape) {
    const finger = Rect.fromLTRB(-34, -34, 34, 71);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        finger,
        topLeft: const Radius.circular(34),
        topRight: const Radius.circular(34),
        bottomLeft: const Radius.circular(10),
        bottomRight: const Radius.circular(10),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFD89579), Color(0xFFFFDAC2), Color(0xFFDA927A)],
        ).createShader(finger),
    );
    final axis = Paint()
      ..color = const Color(0xFF6D253E)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0, 40), const Offset(0, 65), axis);
    canvas.drawRRect(
      RRect.fromLTRBR(-21.5, -22, 21.5, 39, const Radius.circular(20)),
      Paint()..color = const Color(0xFFFFE7DB),
    );

    // The reference stays on the finger while only the press-on moves.
    const width = 46.0;
    final height = width * shape.aspect;
    canvas.translate(value * 4, 40);
    canvas.rotate(value * .045);
    canvas.save();
    canvas.translate(-width / 2, -height);
    canvas.scale(width / 100, height / 150);
    final plate = tipOutline(shape);
    canvas.drawShadow(plate, const Color(0x8C4D152D), 4, false);
    canvas.drawPath(
      plate,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF77223D), Color(0xFFE68498), Color(0xFF93314E)],
          stops: [0, .29, 1],
        ).createShader(plate.getBounds()),
    );
    canvas.restore();
    canvas.drawLine(
      Offset(0, -height + 9),
      const Offset(0, -1),
      axis..color = Colors.white,
    );
  }

  void _strokeArrow(Canvas canvas, double x) {
    final pen = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(x, 31), Offset(x, -30), pen);
    canvas.drawPath(
      Path()
        ..moveTo(x - 5, -23)
        ..lineTo(x, -30)
        ..lineTo(x + 5, -23),
      pen,
    );
    canvas.drawCircle(Offset(x, 31), 4, pen..style = PaintingStyle.fill);
  }

  void _wand(Canvas canvas, double angle) {
    // A top view of the bar suspended above the first sample.
    canvas.save();
    canvas.rotate(angle);
    final handle = RRect.fromLTRBR(-64, -6, -25, 6, const Radius.circular(5));
    final head = RRect.fromLTRBR(-43, -13, 43, 13, const Radius.circular(6));
    final frame = Paint()..color = const Color(0xFF382432);
    canvas.drawShadow(
      Path()..addRRect(head),
      const Color(0xB337152A),
      6,
      false,
    );
    canvas.drawRRect(handle, frame);
    canvas.drawRRect(head, frame);
    final metal = head.deflate(3);
    canvas.drawRRect(
      metal,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF9D98A6), Color(0xFFFAF4F6), Color(0xFFA8A3B7)],
        ).createShader(metal.outerRect),
    );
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
      _nail(canvas, inset: const [10.0, 6.0, 3.0, 0.0, -3.0][value.round()]);
      _strokeArrow(canvas, 0);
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
    double? inset,
    int stage = 2,
    double? bandAngle,
    bool underWand = false,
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

    // Leave room along the skin, keeping the free edge painted.
    final gap = inset ?? 2;
    final area = Rect.fromLTRB(
      bounds.left + gap,
      bounds.top,
      bounds.right - gap,
      bounds.bottom - gap,
    );
    final polish = standardNailPath(area.size).shift(area.topLeft);
    canvas.save();
    if (stage < 2) {
      // Show one pass through the middle, then the first side.
      canvas.clipRect(Rect.fromLTRB(stage == 0 ? -13 : -43, -60, 13, 60));
    }
    if (bandAngle == null) {
      final alpha = inset != null
          ? .93
          : stage == 3
          ? .87
          : .52;
      glaze(polish, [
        for (final c in const [
          Color(0xFF591329),
          Color(0xFFB53359),
          Color(0xFFC54568),
          Color(0xFF8A1B44),
          Color(0xFF53102C),
        ])
          c.withValues(alpha: alpha),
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
    if (bandAngle != null && !underWand) _beam(canvas, bandAngle);
    canvas.translate(-19, -14);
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
    canvas.restore();
    if (inset != null) {
      canvas.drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = .95,
      );
    }
  }

  void _beam(Canvas canvas, double angle) {
    // Rotate the magnetic stripe independently of the fixed surface reflection.
    canvas.save();
    canvas.rotate(angle - math.pi / 2);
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
      sparkle.color = p.dx.abs() < 14
          ? const Color(0xADFFFCF4)
          : const Color(0x54FBD5A6);
      canvas.drawCircle(p, grain.nextDouble() * .7, sparkle);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NailStudy oldDelegate) =>
      lesson != oldDelegate.lesson || value != oldDelegate.value;
}
