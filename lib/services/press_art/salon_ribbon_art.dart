import 'dart:math' as math;
import 'dart:ui';

part 'press_on_jewels.dart';

const _white = Color(0xffffffff);
const _chrome = Color(0xff565050);
const _ivory = Color(0xfffff8f0);

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0, 1))!;

Paint _silk(Offset start, Offset end, List<Color> colors) => Paint()
  ..shader = Gradient.linear(
    start,
    end,
    colors,
    List.generate(colors.length, (i) => i / (colors.length - 1)),
  );

/// Ornament measurements are proportional to the width of the nail. Cancel
/// the nail's longitudinal stretch before cutting a stone or folding silk.
class _Ribbon {
  _Ribbon(this.c, this.light, double aspect) : unit = 1.5 / aspect;
  final Canvas c;
  final double light;
  final double unit;

  void _at(
    double x,
    double y,
    double sx,
    double sy,
    double angle,
    void Function() draw,
  ) {
    c.save();
    c.translate(x, y);
    c.scale(1, unit);
    c.rotate(angle);
    c.scale(sx, sy);
    draw();
    c.restore();
  }

  void _dot(Offset p, double r, Color color) =>
      c.drawCircle(p, r, Paint()..color = color);

  void _line(Path path, Color color, double width) => c.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color
      ..strokeWidth = width,
  );

  void _glow(
    double x,
    double y,
    double rx,
    double ry,
    Color color, {
    double slant = 0,
  }) {
    const origin = Offset.zero;
    c.save();
    c.translate(x, y);
    c.rotate(slant);
    c.scale(rx, ry);
    c.drawCircle(
      origin,
      1,
      Paint()
        ..shader = Gradient.radial(
          origin,
          1,
          [color, color.withAlpha((color.a * 120).round()), color.withAlpha(0)],
          [0, .52, 1],
        ),
    );
    c.restore();
  }

  // The attachment has a short hard contact shadow close to the nail and a
  // separate, softer cast shadow which follows the light, not the decoration.
  void _relief(
    Path path,
    double depth, {
    double handed = 1,
    Color side = const Color(0xff867165),
  }) {
    final shift = Offset(
      -handed * light * depth * .95,
      depth * (.82 + .22 * light.abs()),
    );
    c.drawPath(
      path.shift(shift * 1.68),
      Paint()
        ..color = const Color(0x74321920)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, depth * .74),
    );
    c.drawPath(
      path.shift(shift * .55),
      Paint()
        ..color = const Color(0x7f341816)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, depth * .30),
    );
    final b = path.getBounds();
    for (int i = 3; i > 0; i--) {
      c.drawPath(
        path.shift(Offset(-handed * depth * .08, depth * .81) * (i / 3)),
        _silk(b.bottomLeft, b.bottomRight, [
          _mix(side, _chrome, .5),
          side,
          _mix(side, _ivory, .53),
          side,
          _mix(side, _chrome, .76),
        ]),
      );
    }
  }

  // Two crowns of irregular cut facets surround a smaller, slightly tilted
  // table. Facets brighten as their individual normals meet the lamp.
  void _stone(Path outline, {int count = 18, double depth = 3.5}) {
    final metric = outline.computeMetrics().first, b = outline.getBounds();
    final center = Offset(b.center.dx, b.center.dy + b.height * .015);
    final rim = List<Offset>.generate(
      count,
      (i) => metric.getTangentForOffset(metric.length * i / count)!.position,
    );
    final belt = List<Offset>.generate(
      count,
      (i) => Offset.lerp(center, rim[i], .62 + .053 * math.sin(i * 4.1))!,
    );
    final table = List<Offset>.generate(
      count,
      (i) => Offset.lerp(
        center + Offset(-b.width * .045, -b.height * .032),
        rim[i],
        .36 + .028 * math.cos(i * 2.6),
      )!,
    );
    _relief(outline, depth, side: const Color(0xff776b64));
    _line(outline, const Color(0xff665b55), b.width * .059);
    _line(outline, const Color(0xfffbf4e6), b.width * .026);
    c.save();
    c.clipPath(outline);
    c.drawPath(
      outline,
      _silk(b.topLeft, b.bottomRight, const [
        Color(0xff323637),
        Color(0xfff6faf7),
        Color(0xff70665c),
        Color(0xff9caaa6),
        Color(0xffe4dbd2),
      ]),
    );
    final source = math.atan2(-1, light * 1.32);
    void plane(int i, int row, Offset a, Offset d, Offset e) {
      final normal = (Offset.lerp(a, d, .5)! - center).direction;
      final cut = normal + math.sin(i * 5.31 + row * 1.56) * 1.76;
      final reflected = math
          .pow((1 + math.cos(cut - source)) / 2, 5)
          .toDouble();
      final flash = math
          .pow((1 + math.cos(cut - source + math.pi)) / 2, 11)
          .toDouble();
      final shade = _mix(
        const Color(0xff353638),
        const Color(0xffd3d7d1),
        .35 + .34 * math.sin(3.85 * i + row * 3.31),
      );
      final tone = _mix(
        _mix(shade, const Color(0xffffedd2), flash * .56),
        _white,
        reflected * 1.38,
      );
      c.drawPath(Path()..addPolygon([a, d, e], true), Paint()..color = tone);
    }

    for (int i = 0; i < count; i++) {
      final n = (i + 1) % count;
      plane(i, 0, rim[i], rim[n], belt[i]);
      plane(i, 1, rim[n], belt[n], belt[i]);
      plane(i, 2, belt[i], belt[n], table[n]);
      plane(i, 3, belt[i], table[n], table[i]);
    }
    // The pavilion shows through the centre. Its internal reflections shift
    // with the lamp instead of leaving an opaque white patch on the table.
    final pivot =
        center + Offset(b.width * (.045 - light * .051), b.height * .032);
    for (int i = 0; i < count; i++) {
      plane(i, 4, table[i], table[(i + 1) % count], pivot);
    }
    final flat = Path()..addPolygon(table, true);
    c.drawPath(
      flat,
      _silk(
        b.topCenter + Offset(light * b.width * .64, 0),
        b.bottomCenter - Offset(light * b.width * .36, 0),
        const [
          Color(0x7459605e),
          Color(0x97b7c2b7),
          Color(0x99ece9e1),
          Color(0x70797572),
        ],
      ),
    );
    _line(flat, const Color(0x91fff9f4), .45);
    final shineX = b.center.dx + light * b.width * .27;
    _glow(
      shineX,
      b.center.dy - b.height * .15,
      b.width * .17,
      b.height * .49,
      const Color(0x66ffffff),
      slant: light * .29 - .08,
    );
    _glow(
      b.center.dx - light * b.width * .22,
      b.center.dy + b.height * .24,
      b.width * .32,
      b.height * .085,
      const Color(0x486ec4fa),
    );
    final sparkle = Offset(
      b.center.dx + light * b.width * .255,
      b.top + b.height * .218,
    );
    _dot(sparkle, b.width * .047, _white);
    _dot(
      sparkle.translate(-b.width * .072, b.width * .038),
      b.width * .016,
      _ivory,
    );
    c.restore();
  }

  void _heart() {
    _stone(
      Path()
        ..moveTo(0, -12)
        ..cubicTo(-11, -25, -26, -16, -22, -3)
        ..cubicTo(-20, 5, -10, 13, 0, 21)
        ..cubicTo(11, 13, 20, 6, 22, -3)
        ..cubicTo(26, -16, 11, -25, 0, -12)
        ..close(),
      count: 24,
      depth: 4.3,
    );
  }

  void _crystal(Offset p, double r) {
    _stone(
      Path()..addOval(Rect.fromCircle(center: p, radius: r)),
      count: 9,
      depth: r * .25,
    );
  }

  void _satin({
    required bool long,
    required double drape,
    required double curl,
  }) {
    void cloth(
      Path p,
      Offset start,
      Offset end,
      double thickness, {
      double handed = 1,
    }) {
      _relief(p, thickness, handed: handed, side: const Color(0xffb6a59b));
      c.drawPath(
        p,
        _silk(start, end, [
          const Color(0xffa6958d),
          const Color(0xffeae3dc),
          _white,
          _mix(_ivory, const Color(0xffbbb0aa), .42 + .23 * light),
          const Color(0xffd7ccc2),
          _white,
          const Color(0xffcec2b7),
        ]),
      );
      _line(p, const Color(0xbdfff9f4), .85);
    }

    // The long tail twists back towards the centre; the short tail has a
    // turned hem. Both are below the two hollow loops and the knot.
    for (final side in [-1.0, 1.0]) {
      final len =
          (long ? 124.0 : 101.0) * drape * (side < 0 ? 1 : .61 + .06 * curl);
      c.save();
      c.scale(side, 1);
      final bend = side < 0 ? 9.0 + curl * 6 : 6.0 - curl * 3;
      final endX = (side < 0 ? 18.0 : 24.0) + curl * 6;
      final trail = Path()
        ..moveTo(-4, 0)
        ..cubicTo(7, len * .24, bend - 7, len * .31, bend + 1, len * .52)
        ..cubicTo(bend + 8, len * .67, endX - 14, len * .86, endX - 8, len)
        ..lineTo(endX + 10, len - 4)
        ..cubicTo(
          endX + 4,
          len * .85,
          bend + 23,
          len * .69,
          bend + 17,
          len * .50,
        )
        ..cubicTo(bend + 12, len * .29, 24, len * .16, 7, 0)
        ..close();
      cloth(
        trail,
        Offset(-8 + light * 2, 1),
        Offset(endX + 9, len),
        3.3,
        handed: side,
      );
      _line(
        Path()
          ..moveTo(1, 5)
          ..cubicTo(10, len * .24, bend - 3, len * .37, bend + 4, len * .55)
          ..cubicTo(
            bend + 10,
            len * .69,
            endX - 8,
            len * .86,
            endX - 4,
            len - 2,
          ),
        const Color(0xbfffffff),
        1.1,
      );
      c.save();
      c.clipPath(trail);
      _glow(bend + 13, len * .515, 18, 8, const Color(0x94857475), slant: -.38);
      _glow(bend + 5, len * .48, 18, 6, const Color(0xe0fffefa), slant: -.28);
      _glow(bend + 8, len * .285, 14, 7, const Color(0x5388776c), slant: .33);
      _glow(bend + 13, len * .69, 11, 10, const Color(0x48756159), slant: -.5);
      _glow(endX, len * .86, 18, 6, const Color(0xd5fffefa), slant: -.32);
      _line(
        Path()
          ..moveTo(endX - 8, len - 3)
          ..lineTo(endX + 9, len - 7),
        const Color(0x739c8b85),
        .62,
      );
      c.restore();
      if (!long && side > 0) {
        final pleat = Path()
          ..moveTo(7, 8)
          ..cubicTo(15, 19, 24, 30, 31, 37)
          ..lineTo(11, 52)
          ..cubicTo(17, 29, 4, 28, 7, 8)
          ..close();
        cloth(pleat, const Offset(7, 8), const Offset(27, 46), 2.4);
      }
      c.restore();
    }
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      c.rotate(side > 0 ? .64 + curl * .11 : .08 - curl * .14);
      final loop = Path()
        ..moveTo(0, -6)
        ..cubicTo(15, -7, 34, -16, 46, -11)
        ..cubicTo(51, -6, 51, 9, 46, 15)
        ..cubicTo(34, 18, 21, 6, 0, 7)
        ..close();
      cloth(
        loop,
        Offset(12 + light * 5, -14),
        const Offset(20, 17),
        4.3,
        handed: side,
      );
      c.save();
      c.clipPath(loop);
      _glow(
        19 + light * 4 * side,
        -1,
        5,
        19,
        const Color(0x96fffefa),
        slant: .26,
      );
      _glow(4, 1, 12, 15, const Color(0x8c67534e));
      c.restore();
      final fold = Path()
        ..moveTo(4, 3)
        ..cubicTo(17, 1, 37, -3, 46, 9)
        ..cubicTo(47, 17, 30, 10, 23, 7)
        ..quadraticBezierTo(11, 3, 4, 5)
        ..close();
      c.drawPath(
        fold,
        _silk(const Offset(26, 0), const Offset(30, 12), const [
          Color(0xffede6e1),
          Color(0xffa59b9a),
          Color(0xff817675),
          Color(0xffefe6dd),
        ]),
      );
      _line(
        Path()
          ..moveTo(8, -4)
          ..quadraticBezierTo(18, -4, 39, -10),
        _white,
        1,
      );
      c.restore();
    }
    final knot = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-9, -8, 18, 18),
          const Radius.circular(5),
        ),
      );
    cloth(knot, const Offset(-10, -2), const Offset(9, 0), 2);
    _dot(Offset(light * 4, -4), 1.35, _white);
  }
}
