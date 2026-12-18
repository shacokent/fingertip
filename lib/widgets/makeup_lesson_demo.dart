import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A practice chart. Its controls never modify a saved look or open the camera.
class MakeupLessonDemo extends StatefulWidget {
  const MakeupLessonDemo({super.key, required this.lesson})
    : assert(lesson >= 0 && lesson < 3);

  final int lesson;

  @override
  State<MakeupLessonDemo> createState() => _MakeupLessonDemoState();
}

class _MakeupLessonDemoState extends State<MakeupLessonDemo> {
  static const _controls = [
    ('腮红位置', '笑肌', '颧骨', ['靠近笑肌', '面颊中段', '颧骨外侧']),
    ('眼影晕染', '睫毛', '眼窝', ['睫毛上方', '眼皮中段', '晕向眼窝']),
    ('唇色过渡', '咬唇', '全唇', ['加深唇心', '柔化唇缘', '勾出唇峰']),
  ];
  final _values = [.35, .55, .4];

  @override
  Widget build(BuildContext context) {
    final i = widget.lesson;
    final (label, start, end, positions) = _controls[i];
    final value = _values[i];
    String describe(double v) => positions[(v * 2).round()];
    const caption = TextStyle(fontSize: 12, color: Color(0xFF73535B));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: SizedBox(
            height: 156,
            width: double.infinity,
            child: CustomPaint(painter: _MakeupChart(i, value)),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(
          child: Row(
            children: [
              Expanded(child: Text(start, style: caption)),
              Expanded(
                flex: 2,
                child: Text(
                  describe(value),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF803E50),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: Text(end, textAlign: TextAlign.end, style: caption),
              ),
            ],
          ),
        ),
        Semantics(
          label: '$label，从$start到$end',
          child: Slider(
            key: ValueKey('makeup-lesson-slider-$i'),
            value: value,
            semanticFormatterCallback: (v) =>
                '${describe(v)}，${(v * 100).round()}%',
            onChanged: (v) => setState(() => _values[i] = v),
          ),
        ),
      ],
    );
  }
}

class _MakeupChart extends CustomPainter {
  const _MakeupChart(this.lesson, this.value);
  final int lesson;
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 234, size.height / 156);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    _wash(canvas, const Offset(0, 1), 116, 77, const Color(0xB0EDBB9D));
    switch (lesson) {
      case 0:
        _cheeks(canvas);
      case 1:
        canvas.translate(0, 15);
        _eye(canvas, blend: value);
      case 2:
        _lips(canvas, value);
    }
    canvas.restore();
  }

  // An elliptical wash avoids a heavy blur layer while dragging the slider.
  void _wash(
    Canvas c,
    Offset center,
    double rx,
    double ry,
    Color color, {
    double tilt = 0,
  }) {
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(tilt);
    c.scale(rx, ry);
    const bounds = Rect.fromLTWH(-1, -1, 2, 2);
    c.drawOval(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color,
            color.withValues(alpha: color.a * .57),
            color.withValues(alpha: 0),
          ],
          stops: const [0, .5, 1],
        ).createShader(bounds),
    );
    c.restore();
  }

  Paint _line(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;

  void _cheeks(Canvas c) {
    _wash(c, Offset.zero, 101, 77, const Color(0xBDF9D2B9));
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      final center = Offset(37 + value * 31, 17 - value * 18);
      final tilt = -.12 - value * .47;
      _wash(
        c,
        center,
        37 + value * 10,
        23,
        const Color(0x91E05F57),
        tilt: tilt,
      );
      _wash(c, center, 24, 16, const Color(0x42CF3758), tilt: tilt);
      _wash(
        c,
        center + const Offset(1, -8),
        21,
        4,
        const Color(0x42FFF3C5),
        tilt: tilt,
      );
      _wash(
        c,
        const Offset(10, 10),
        6,
        22,
        const Color(0x3C9D563B),
        tilt: -.18,
      );
      _wash(c, const Offset(7, 23), 7, 3, const Color(0x618F523E));
      c.drawPath(
        Path()
          ..moveTo(4, 23)
          ..quadraticBezierTo(9, 19, 12, 22),
        _line(const Color(0x9463382C), 1.4),
      );
      c.drawPath(
        Path()
          ..moveTo(14, 22)
          ..quadraticBezierTo(17, 20, 14, 15),
        _line(const Color(0x63B36F52), .85),
      );
      c.translate(39, -24);
      c.scale(.29);
      _eye(c);
      c.restore();
    }
    _wash(c, const Offset(0, 15), 5, 9, const Color(0x91FFF9EA));
    c.save();
    c.translate(0, 46);
    c.scale(.265);
    _lips(c, .25);
    c.restore();
  }

  void _eye(Canvas c, {double? blend}) {
    // Shadow builds outwards from the lash line, with the deepest pigment
    // always on the outer third. The brow and sclera stay clear.
    final extent = blend ?? .25;
    final strength = blend == null ? .25 : 1.0;
    _wash(
      c,
      Offset(8, -20 - 9 * extent),
      101,
      22 + 28 * extent,
      Color.fromRGBO(188, 96, 74, strength * .57),
      tilt: -.09,
    );
    _wash(
      c,
      Offset(54, -14 - 6 * extent),
      50,
      14 + 22 * extent,
      Color.fromRGBO(121, 44, 57, strength * .84),
      tilt: -.26,
    );
    _wash(
      c,
      const Offset(56, 7),
      38,
      11,
      Color.fromRGBO(155, 60, 48, strength * .45),
      tilt: -.34,
    );
    _wash(c, const Offset(-41, -22), 31, 16, const Color(0xA3FFDEAC));
    final brow = Path()
      ..moveTo(-84, -47)
      ..cubicTo(-26, -65, 42, -87, 94, -43)
      ..cubicTo(29, -75, -12, -47, -78, -36)
      ..quadraticBezierTo(-81, -37, -84, -47)
      ..close();
    c.drawPath(
      brow,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x0073493C),
            Color(0x935B392E),
            Color(0xB85B392E),
            Color(0xA7623D31),
          ],
          stops: [0, .24, .64, 1],
        ).createShader(brow.getBounds()),
    );
    for (var i = 0; i < 7; i++) {
      final x = -84.0 + i * 4;
      c.drawPath(
        Path()
          ..moveTo(x, -36.0 - i)
          ..quadraticBezierTo(x + 1, -42.0 - i, x + 7 + i, -47.0 - i * 1.3),
        _line(const Color(0x665B392E), .75),
      );
    }
    final upper = Path()
      ..moveTo(-77, 9)
      ..cubicTo(-43, -33, 12, -40, 79, -6);
    final eye = Path.from(upper)
      ..cubicTo(42, 25, -15, 35, -77, 9)
      ..close();
    c.drawPath(
      eye,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFD6B5AE), Color(0xFFFFFDF7), Color(0xFFFCEBE0)],
        ).createShader(eye.getBounds()),
    );
    c.save();
    c.clipPath(eye);
    const iris = Offset(-3, -2);
    c.drawCircle(
      iris,
      27,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, .25),
          radius: .56,
          colors: [
            Color(0xFF39201A),
            Color(0xFFB77843),
            Color(0xFF76462F),
            Color(0xFF322023),
          ],
          stops: [0, .44, .71, .92],
        ).createShader(Rect.fromCircle(center: iris, radius: 27)),
    );
    c.drawCircle(iris, 26, _line(const Color(0xFF402326), 2));
    _wash(c, const Offset(0, -20), 65, 27, const Color(0xA032171F));
    c.drawCircle(iris, 14, Paint()..color = const Color(0xFF27171A));
    c.drawCircle(
      const Offset(-13, -12),
      5.3,
      Paint()..color = const Color(0xF3FFFBF1),
    );
    c.drawCircle(
      const Offset(11, 6),
      2.1,
      Paint()..color = const Color(0xD1FFDDAB),
    );
    c.restore();
    c.drawPath(
      Path()
        ..moveTo(-75, -7)
        ..cubicTo(-34, -48, 27, -44, 72, -21),
      _line(const Color(0x776B332E), 1.3),
    );
    c.drawPath(
      Path()
        ..moveTo(79, -6)
        ..cubicTo(42, 25, -15, 35, -77, 9),
      _line(const Color(0x92663932), 1.4),
    );
    c.drawPath(
      Path.from(upper)
        ..quadraticBezierTo(88, -7, 95, -14)
        ..cubicTo(75, 8, 21, -68, -77, 9)
        ..close(),
      Paint()..color = const Color(0xFF412327),
    );
    c.drawPath(upper, _line(const Color(0xFF412327), 2.2));
    final metric = upper.computeMetrics().first;
    for (var i = 1; i <= 18; i++) {
      final fraction = i / 19;
      final p = metric.getTangentForOffset(metric.length * fraction)!.position;
      final dx = (fraction - .4) * 23;
      final dy = 6 + fraction * 11 + (i.isOdd ? -2 : 1);
      c.drawPath(
        Path()
          ..moveTo(p.dx - 1.3, p.dy)
          ..quadraticBezierTo(p.dx + dx * .65, p.dy - 3, p.dx + dx, p.dy - dy)
          ..quadraticBezierTo(p.dx + dx * .7, p.dy - 3, p.dx + 1.7, p.dy),
        Paint()..color = const Color(0xE2442825),
      );
    }
  }

  void _lips(Canvas c, double coverage) {
    _wash(c, const Offset(0, 40), 61, 14, const Color(0x65754236));
    final lips = Path()
      ..moveTo(-92, -3)
      ..cubicTo(-55, -4, -36, -44, -10, -33)
      ..quadraticBezierTo(0, -29, 10, -33)
      ..cubicTo(36, -44, 55, -4, 92, -3)
      ..cubicTo(61, 9, 54, 40, 0, 40)
      ..cubicTo(-54, 40, -61, 9, -92, -3)
      ..close();
    final edge = Color.lerp(
      const Color(0xFFE8AA99),
      const Color(0xFFAA2342),
      coverage,
    )!;
    c.drawPath(
      lips,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            edge,
            Color.lerp(edge, const Color(0xFF822238), .36)!,
            edge,
            Color.lerp(edge, const Color(0xFF751D35), .27)!,
          ],
          stops: const [0, .42, .74, 1],
        ).createShader(lips.getBounds()),
    );
    c.save();
    c.clipPath(lips);
    _wash(
      c,
      Offset.zero,
      66 + coverage * 85,
      19 + coverage * 43,
      const Color(0xFFAD173F),
    );
    _wash(c, const Offset(0, 17), 57, 15, const Color(0x74FF99A6));
    c.drawPath(
      Path()
        ..moveTo(-92, -3)
        ..cubicTo(-61, 3, -34, -7, -11, -1)
        ..quadraticBezierTo(0, 2, 11, -1)
        ..cubicTo(34, -7, 61, 3, 92, -3)
        ..cubicTo(30, 0, 30, 0, 0, 2)
        ..cubicTo(-30, 0, -30, 0, -92, -3),
      Paint()..color = const Color(0xCB6A1A2A),
    );
    c.drawPath(
      Path()
        ..moveTo(-41, 16)
        ..quadraticBezierTo(-26, 22, -7, 20)
        ..quadraticBezierTo(-31, 25, -41, 16),
      Paint()..color = const Color(0xA6FFF0DE),
    );
    c.drawOval(
      const Rect.fromLTWH(1, 19, 9, 2.4),
      Paint()..color = const Color(0x7BFFF6ED),
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_MakeupChart oldDelegate) =>
      oldDelegate.lesson != lesson || oldDelegate.value != value;
}
