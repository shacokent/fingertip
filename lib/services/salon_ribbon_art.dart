import 'dart:math' as math;
import 'dart:ui';

import '../models/nail_models.dart';

void paintRibbonArt(Canvas canvas, NailStyle style) {
  final art = _Ribbon(
    canvas,
    style.accent,
    style.color,
    alt: style.variant > .5,
  );
  canvas.save();
  switch (style.pattern) {
    case NailPattern.pearlBow:
      art.bow();
    case NailPattern.jeweledTip:
      art.tip();
    case NailPattern.kissPrint:
      art.kisses();
    case NailPattern.heartChain:
      art.necklace();
    case NailPattern.starBlush:
      art.stars();
    case NailPattern.laceDots:
      art.lace();
    default:
      throw ArgumentError.value(style.pattern, 'pattern');
  }
  canvas.restore();
}

const _white = Color(0xFFFFFFFF);
const _shade = Color(0xFF42132B);
const _silver = Color(0xFF736678);
const _cream = Color(0xFFFFECDD);

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

Paint _silk(Offset start, Offset end, List<Color> colors) => Paint()
  ..shader = Gradient.linear(
    start,
    end,
    colors,
    List.generate(colors.length, (i) => i / (colors.length - 1)),
  );

class _Ribbon {
  _Ribbon(this.c, this.ink, this.base, {this.alt = false});

  final Canvas c;
  final Color ink, base;
  final bool alt;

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

  void _blush(Offset center, double radius, Color color) {
    c.drawCircle(
      center,
      radius,
      Paint()
        ..shader = Gradient.radial(
          center,
          radius,
          [color, color.withValues(alpha: .52), color.withValues(alpha: 0)],
          [0, .52, 1],
        ),
    );
  }

  void _shadow(Path path) => c.drawPath(
    path.shift(const Offset(.8, 2)),
    Paint()
      ..color = const Color(0x70381421)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
  );

  void _pearl(Offset p, double r, {bool gold = false}) {
    final rim = gold ? const Color(0xFF96551C) : _silver;
    final tint = gold ? const Color(0xFFFFCE63) : _cream;
    _dot(p.translate(.45, r * .24), r * 1.07, const Color(0x60321A25));
    c.drawCircle(
      p,
      r,
      Paint()
        ..shader = Gradient.radial(
          p.translate(-.29 * r, -.38 * r),
          1.51 * r,
          [_white, tint, rim, tint],
          [0, .32, .78, 1],
        ),
    );
    _dot(p.translate(-r * .27, -r * .39), .23 * r, _white);
  }

  void _crystal(Offset p, double r) {
    const facets = [
      _silver,
      _white,
      Color(0xFF9CB5C6),
      _cream,
      Color(0xFF534654),
      _white,
      Color(0xFFB89AA7),
      _white,
    ];
    _dot(p.translate(.4, 1), 1.12 * r, const Color(0x88412F39));
    _dot(p, r * 1.07, _cream);
    Offset corner(int i) => p + Offset.fromDirection(i * math.pi / 4, r);
    for (var i = 0; i < 8; i++) {
      final facet = Path()..addPolygon([p, corner(i), corner(i + 1)], true);
      c.drawPath(facet, Paint()..color = facets[i]);
    }
    final table = Path()
      ..addPolygon([
        for (var i = 0; i < 8; i++) Offset.lerp(p, corner(i), .56)!,
      ], true);
    c.drawPath(
      table,
      _silk(corner(5), corner(1), [_silver, _white, const Color(0xFF8EB6D7)]),
    );
    _dot(p.translate(-r * .36, -.54 * r), .18 * r, _white);
  }

  void bow() {
    if (alt) {
      for (final p in const [
        Offset(31, 32),
        Offset(70, 21),
        Offset(85, 59),
        Offset(17, 94),
        Offset(56, 115),
        Offset(79, 94),
      ]) {
        _dot(p, 2.3, ink);
      }
      c.translate(44, 64);
      c.rotate(-.29);
      c.scale(.79);
    } else {
      _blush(const Offset(48, 66), 71, const Color(0xFFB96578));
      c.translate(50, 60);
      c.rotate(.08);
    }

    final shadow = _mix(ink, _shade, alt ? .68 : .41);
    final light = _mix(ink, _white, alt ? .42 : 1);
    final tail = Path()
      ..moveTo(0, -3)
      ..cubicTo(20, 10, 8, 25, 30, 45)
      ..lineTo(20, 42)
      ..lineTo(20, 51)
      ..cubicTo(2, 39, 10, 20, -4, 3)
      ..close();
    final loop = Path()
      ..moveTo(0, 1)
      ..cubicTo(18, -17, 33, -27, 35, -9)
      ..cubicTo(40, 17, 24, 13, 0, 4)
      ..close();
    final fold = Path()
      ..moveTo(3, 2)
      ..cubicTo(19, -1, 27, -10, 33, 1)
      ..cubicTo(32, 11, 20, 9, 3, 2);
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, side < 0 ? 1.08 : .95);
      _shadow(tail);
      c.drawPath(
        tail,
        _silk(Offset.zero, const Offset(15, 44), [
          shadow,
          ink,
          light,
          ink,
          shadow,
          light,
          ink,
        ]),
      );
      _shadow(loop);
      c.drawPath(
        loop,
        _silk(Offset.zero, const Offset(36, 0), [
          shadow,
          ink,
          light,
          ink,
          shadow,
        ]),
      );
      c.drawPath(
        fold,
        _silk(const Offset(18, -3), const Offset(21, 10), [ink, shadow, light]),
      );
      _line(
        Path()
          ..moveTo(7, -3)
          ..quadraticBezierTo(26, -22, 31, -15),
        light,
        .9,
      );
      c.restore();
    }
    _pearl(Offset.zero, 7.8);
  }

  void tip() {
    final edge = Path()
      ..moveTo(0, alt ? 76 : 56)
      ..quadraticBezierTo(50, alt ? 12 : 9, 100, alt ? 34 : 56);
    final cap = Path.from(edge)
      ..lineTo(100, 0)
      ..lineTo(0, 0)
      ..close();
    c.drawPath(
      cap,
      _silk(Offset.zero, const Offset(100, 12), [
        _mix(ink, _shade, .22),
        _mix(ink, _white, .09),
        ink,
        _mix(ink, _shade, .21),
      ]),
    );
    final curve = edge.computeMetrics().first;
    Offset point(double t) =>
        curve.getTangentForOffset(curve.length * t)!.position;
    _line(edge, alt ? _cream : _white, 1.3);
    if (alt) {
      for (var i = 0; i < 18; i++) {
        _pearl(point((i + .5) / 18), 2.65);
      }
      _crystal(point(.39), 6);
      _crystal(point(.62), 6.5);
      _crystal(point(.5), 9.5);
    } else {
      _crystal(point(.71), 8);
      _crystal(point(.82), 4.9);
      _pearl(point(.61), 3.7);
      _pearl(point(.73).translate(2, 12), 2.6);
    }
  }

  void _stamp(double x, double y, double angle, double scale) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(scale);
    final print = Path()
      ..moveTo(-32, 0)
      ..cubicTo(-19, -5, -15, -24, 0, -13)
      ..cubicTo(11, -24, 21, -6, 32, -2)
      ..cubicTo(21, 4, 9, -5, 1, -1)
      ..cubicTo(-10, -4, -17, 3, -32, 0)
      ..close()
      ..moveTo(-29, 3)
      ..cubicTo(-15, 5, -9, 1, 0, 4)
      ..cubicTo(8, 1, 15, 6, 29, 1)
      ..cubicTo(18, 24, -16, 26, -29, 3)
      ..close();
    c.drawPath(
      print,
      _silk(const Offset(0, -19), const Offset(3, 20), [
        _mix(base, ink, .7),
        ink,
        _mix(ink, _shade, .19),
        ink,
        _mix(base, ink, .62),
      ]),
    );
    // Vary the length and angle of the creases in the lipstick impression.
    c.clipPath(print);
    for (var i = -11; i <= 11; i++) {
      final x = i * 2.45;
      final y = i.isEven ? -18.0 : 19.0;
      final gap = 2.0 + (i * 7 % 9);
      final crease = Path()
        ..moveTo(x, y)
        ..lineTo(x * .85 + (i % 3), y.sign * gap)
        ..lineTo(x + 1.6, y)
        ..close();
      c.drawPath(crease, Paint()..color = base.withValues(alpha: .65));
    }
    c.restore();
  }

  void kisses() {
    if (alt) {
      _stamp(37, 45, .32, .8);
      _stamp(59, 96, -.42, .94);
    } else {
      _stamp(50, 73, -.29, 1.04);
    }
  }

  void necklace() {
    c.translate(alt ? 43 : 50, alt ? 82 : 69);
    if (alt) c.rotate(-.28);
    final metal = alt ? const Color(0xFFC18943) : _silver;
    final chain = Path()
      ..moveTo(-84, -59)
      ..quadraticBezierTo(0, 45, 84, -59);
    _line(chain, metal, 2.2);
    final strand = chain.computeMetrics().first;
    for (var i = 1; i < 30; i++) {
      final p = strand.getTangentForOffset(strand.length * i / 30)!.position;
      if (p.dx.abs() < 18) continue;
      if (i % 4 == 0) {
        _crystal(p, 4.6);
      } else {
        _pearl(p, 2.75, gold: alt);
      }
    }
    final heart = Path()
      ..moveTo(0, -11)
      ..cubicTo(-12, -28, -32, -10, -17, 5)
      ..quadraticBezierTo(-13, 10, 0, 20)
      ..quadraticBezierTo(13, 10, 17, 5)
      ..cubicTo(32, -10, 12, -28, 0, -11)
      ..close();
    _shadow(heart);
    _line(heart, metal, 5);
    _line(heart, _cream, 2.5);
    final dark = _mix(ink, alt ? _shade : _silver, .78);
    c.drawPath(
      heart,
      Paint()
        ..shader = Gradient.radial(
          const Offset(-6, -9),
          32,
          [_mix(ink, _white, .55), ink, dark, _mix(ink, _white, .65)],
          [0, .43, .78, 1],
        ),
    );
    _line(
      Path()
        ..moveTo(-16, -6)
        ..quadraticBezierTo(-14, -14, -7, -11),
      _white,
      2.8,
    );
    _dot(const Offset(10, -10), 1.5, _white);
    if (alt) {
      _pearl(const Offset(0, 24), 2.6, gold: true);
      _crystal(const Offset(0, 32), 5);
    }
  }

  void stars() {
    _blush(
      const Offset(49, 71),
      71,
      alt ? const Color(0xFF75AFCF) : const Color(0xFFD63D63),
    );
    void star(double x, double y, double radius, double angle) {
      final shape = Path()
        ..addPolygon([
          for (var i = 0; i < 10; i++)
            Offset(x, y) +
                Offset.fromDirection(
                  angle + (i - 2.5) * math.pi / 5,
                  radius * (i.isEven ? 1 : .45),
                ),
        ], true);
      _line(shape, ink, 1.5);
      c.drawPath(
        shape,
        _silk(Offset(x, y - radius), Offset(x, y + radius), [
          ink,
          _mix(ink, _white, .19),
          ink,
        ]),
      );
    }

    if (alt) {
      star(35, 51, 23, -.28);
      star(68, 87, 14, .26);
      _crystal(const Offset(30, 97), 5);
      _pearl(const Offset(72, 39), 3);
    } else {
      star(49, 70, 29, -.12);
      _crystal(const Offset(73, 37), 4.5);
      _pearl(const Offset(28, 107), 3.8);
    }
  }

  void lace() {
    for (var row = 0; row < 7; row++) {
      for (var col = 0; col < 4; col++) {
        final p = Offset(
          11 + col * 26.0 + (row.isOdd ? 13 : 0),
          12 + row * 21.0,
        );
        if (alt ? p.dy < 78 - .38 * p.dx : p.dy < 47) continue;
        _dot(p, alt ? 2.1 : 2.7, ink);
      }
    }
    c.translate(50, alt ? 39 : 24);
    if (alt) c.rotate(-.36);
    c.drawRect(
      const Rect.fromLTRB(-80, -90, 80, 0),
      Paint()..color = ink.withValues(alpha: .26),
    );
    for (var i = -9; i <= 9; i++) {
      final x = i * 10.0;
      for (final dx in [-70, 70]) {
        c.drawLine(
          Offset(x, 0),
          Offset(x + dx, -80),
          Paint()
            ..color = ink.withValues(alpha: .52)
            ..strokeWidth = .85,
        );
      }
    }
    _line(
      Path()
        ..moveTo(-75, -4)
        ..lineTo(75, -4)
        ..moveTo(-75, 0)
        ..lineTo(75, 0),
      ink,
      1.7,
    );
    for (var i = -3; i <= 3; i++) {
      final x = i * 20.0;
      final loop = Path()
        ..moveTo(x - 10, 0)
        ..cubicTo(x - 10, 15, x + 10, 15, x + 10, 0);
      _line(loop, ink, 1.8);
      _dot(Offset(x, 4.7), 2.35, ink);
      _dot(Offset(x, 14.6), 1.2, ink);
      _pearl(Offset(x + 10, -.5), 2.4);
    }
  }
}
