import 'dart:ui';

import '../models/nail_models.dart';

/// Local coordinates run from the tip at y=0 to the cuticle at y=150.
void paintSalonArt(Canvas canvas, NailStyle style) {
  final alt = style.variant >= .5;
  final ink = style.accent;
  switch (style.pattern) {
    case NailPattern.roseGarden:
      _flowers(canvas, ink, alt, rose: true);
    case NailPattern.butterflyWing:
      _wing(canvas, ink, alt);
    case NailPattern.pastelPop:
      _pop(canvas, ink, alt);
    case NailPattern.pondFlower:
      _flowers(canvas, ink, alt, rose: false);
    case NailPattern.oceanPlume:
      _plume(canvas, ink, alt);
    case NailPattern.stainedGlass:
      _glass(canvas, style.color, ink, alt);
    default:
      throw ArgumentError.value(style.pattern, 'pattern');
  }
}

const _cream = Color(0xfffff9ed);
const _gold = Color(0xffe8b252);

Paint _solid(Color color) => Paint()..color = color;
Paint _line(Color color, double width) => _solid(color)
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width;

Paint _wash(double x, double y, List<Color> colors) =>
    Paint()
      ..shader = Gradient.linear(
        Offset.zero,
        Offset(x, y),
        colors,
        List.generate(colors.length, (i) => i / (colors.length - 1)),
      );

void _aura(Canvas c, double x, double y, double radius, Color color) {
  final p = Offset(x, y);
  c.drawCircle(
    p,
    radius,
    Paint()..shader = Gradient.radial(p, radius, [color, color.withAlpha(0)]),
  );
}

void _flowers(Canvas c, Color ink, bool alt, {required bool rose}) {
  c.save();
  if (alt) {
    c.translate(100, 0);
    c.scale(-1, 1);
  }
  _aura(c, 20, 16, 80, rose ? ink.withAlpha(57) : const Color(0xa5f2e6a1));
  _aura(c, 62, 104, 65, const Color(0x61215742));
  _aura(c, 92, 135, 62, const Color(0x89ffebbd));

  final leaf = Path()
    ..moveTo(0, -14)
    ..cubicTo(-12, -21, -14, -33, -5, -53)
    ..cubicTo(6, -41, 20, -20, 0, -14);
  final vein = Path()
    ..moveTo(0, -17)
    ..quadraticBezierTo(1, -33, -5, -50);
  final green = _wash(-9, -48, [
    const Color(0xe014483e),
    rose ? const Color(0xcc5e9068) : const Color(0xff1a4b3c),
    const Color(0x6fb7ce87),
  ]);
  final highlights = _line(const Color(0x98fff4c8), .8);
  final blooms = alt
      ? const [
          (81.0, 17.0, .61, -.4),
          (21.0, 114.0, .68, .65),
          (55.0, 67.0, 1.13, .1),
        ]
      : const [
          (82.0, 30.0, .63, .6),
          (67.0, 103.0, .81, -.38),
          (24.0, 57.0, 1.0, .92),
        ];
  // Lay down all three sprigs before painting any of the petals.
  for (final foliage in const [true, false]) {
    for (final (x, y, scale, angle) in blooms) {
      c.save();
      c.translate(x, y);
      c.rotate(angle);
      c.scale(scale);
      if (foliage) {
        for (final turn in const [.4, .79, 1.81, .64, 1.53]) {
          c.rotate(turn);
          c.drawPath(leaf, green);
          c.drawPath(vein, highlights);
        }
      } else if (rose) {
        _rose(c, ink);
      } else {
        _daisy(c, ink, alt);
      }
      c.restore();
    }
  }
  c.restore();
}

void _rose(Canvas c, Color ink) {
  _aura(c, 0, 0, 39, ink);
  final fold = Path()
    ..moveTo(-26, 4)
    ..cubicTo(-32, -12, -16, -26, -8, -26)
    ..cubicTo(8, -35, 24, -19, 23, -6)
    ..cubicTo(14, -20, -14, -18, -26, 4);
  final rim = Path()
    ..moveTo(-26, 2)
    ..cubicTo(-22, -19, 9, -23, 20, -10);
  final paint = _wash(0, -30, [
    const Color(0xed7b183e),
    ink.withAlpha(221),
    const Color(0xcffff0e7),
  ]);
  // Tighten and overlap the folds toward the darker bud.
  c.save();
  for (var i = 0; i < 14; i++) {
    c.drawPath(fold, paint);
    c.drawPath(rim, _line(const Color(0xbafff4e9), 1.75));
    c.rotate(1.92 + i * .04);
    c.scale(i < 4 ? .96 : .83);
  }
  c.restore();
}

void _daisy(Canvas c, Color ink, bool narrow) {
  final n = narrow ? 9 : 5;
  final petal = Path()
    ..moveTo(0, 0)
    ..cubicTo(-14, -6, -18, -27, -4, -30)
    ..cubicTo(14, -34, 19, -13, 0, 0);
  final paint = _wash(-5, -21, [
    const Color(0xffcb9852),
    const Color(0xffe6dcca),
    ink,
  ]);
  for (var i = 0; i < n; i++) {
    c.rotate(6.283 / n);
    c.save();
    c.scale(narrow ? .54 : .93, .98 - (i % 3) * .06);
    c.drawPath(
      petal.shift(const Offset(2, -2)),
      _solid(const Color(0x45042823)),
    );
    c.drawPath(petal, paint);
    c.drawPath(
      Path()
        ..moveTo(-2, -6)
        ..quadraticBezierTo(-9, -17, -3, -26),
      _line(const Color(0xafffffff), 1.6),
    );
    c.restore();
  }
  c.drawCircle(Offset.zero, 7, _wash(4, 4, [_gold, const Color(0xff874321)]));
  for (var i = 0; i < 10; i++) {
    c.rotate(.63);
    c.drawCircle(const Offset(5.1, 0), 1.15, _solid(_gold));
  }
  c.drawCircle(const Offset(-2, -2), 1.75, _solid(_cream));
}

void _wing(Canvas c, Color ink, bool alt) {
  const dark = Color(0xff151728);
  final light = alt ? const Color(0xff7ae1fc) : const Color(0xffecffbb);
  c.save();
  if (alt) {
    c.translate(107, -15);
    c.scale(-1.13, 1.16);
    c.rotate(.14);
  }
  _aura(c, 35, 78, 75, ink);
  final wing = Path()
    ..moveTo(-6, 87)
    ..cubicTo(3, 58, 57, 5, 93, 7)
    ..cubicTo(108, 8, 99, 34, 94, 42)
    ..quadraticBezierTo(96, 56, 80, 68)
    ..quadraticBezierTo(74, 77, 60, 77)
    ..cubicTo(95, 89, 84, 110, 75, 111)
    ..quadraticBezierTo(70, 127, 51, 124)
    ..cubicTo(27, 130, 6, 99, -6, 87);
  c.drawPath(wing, _solid(dark));
  final cells = Path()
    ..moveTo(0, 83)
    ..cubicTo(7, 60, 82, -1, 78, 24)
    ..cubicTo(75, 39, 14, 58, 0, 83)
    ..moveTo(4, 83)
    ..cubicTo(20, 60, 94, 21, 78, 49)
    ..cubicTo(72, 61, 29, 60, 4, 83)
    ..moveTo(9, 83)
    ..cubicTo(27, 67, 81, 52, 65, 68)
    ..cubicTo(56, 78, 35, 71, 9, 83)
    ..moveTo(4, 87)
    ..cubicTo(15, 79, 55, 72, 67, 84)
    ..cubicTo(86, 107, 28, 85, 4, 87)
    ..moveTo(7, 89)
    ..cubicTo(35, 89, 78, 99, 63, 109)
    ..cubicTo(50, 117, 45, 99, 7, 89)
    ..moveTo(8, 92)
    ..cubicTo(21, 94, 49, 106, 44, 113)
    ..cubicTo(39, 121, 18, 101, 8, 92);
  c.drawPath(
    cells,
    Paint()
      ..shader = Gradient.radial(
        const Offset(4, 86),
        98,
        [dark, ink, light, ink],
        const [0, .34, .67, 1],
      ),
  );
  for (final (x, y, r) in const <(double, double, double)>[
    (88, 16, 3),
    (91, 25, 1.7),
    (86, 34, 2),
    (85, 46, 3.5),
    (79, 56, 1.4),
    (73, 62, 2),
    (74, 84, 1.8),
    (76, 99, 3),
    (71, 106, 1.5),
    (57, 117, 2.6),
    (48, 118, 1.4),
  ]) {
    c.drawCircle(Offset(x, y), r, _solid(_cream));
  }
  c.restore();
}

void _pop(Canvas c, Color ink, bool star) {
  const yellow = Color(0xffffd679);
  const lilac = Color(0xffb797e4);
  c.save();
  if (star) {
    c.translate(0, 150);
    c.scale(1, -1);
  }
  final band = Path()
    ..moveTo(-20, 66)
    ..cubicTo(8, 117, 65, 140, 124, 60);
  c.drawPath(band.shift(const Offset(0, 46)), _line(lilac, 68));
  c.drawPath(band.shift(const Offset(0, 18)), _line(_cream, 39));
  c.drawPath(band.shift(const Offset(0, 18)), _line(yellow, 32));
  c.restore();

  final flare = Path()
    ..moveTo(0, -41)
    ..quadraticBezierTo(6, -5, 38, 0)
    ..quadraticBezierTo(6, 5, 0, 41)
    ..quadraticBezierTo(-6, 5, -38, 0)
    ..quadraticBezierTo(-6, -5, 0, -41);
  final heart = Path()
    ..moveTo(0, 33)
    ..cubicTo(-11, 21, -45, 4, -31, -20)
    ..cubicTo(-24, -32, -8, -30, 0, -16)
    ..cubicTo(10, -32, 28, -31, 33, -15)
    ..cubicTo(39, 4, 10, 24, 0, 33);
  void charm(Path shape, double x, double y, double size, Color color) {
    c.save();
    c.translate(x, y);
    c.scale(size);
    c.rotate(star ? .18 : -.15);
    c.drawPath(
      shape.shift(const Offset(0, 2)),
      _line(const Color(0x56874969), 8),
    );
    c.drawPath(shape, _line(_cream, 6));
    c.drawPath(shape, _wash(5, -30, [color, Color.lerp(color, _cream, .45)!]));
    c.restore();
  }

  charm(star ? flare : heart, 49, star ? 83 : 65, 1, ink);
  charm(star ? heart : flare, 75, star ? 37 : 111, .36, star ? lilac : yellow);
  charm(flare, 20, star ? 56 : 28, .24, star ? yellow : lilac);
}

void _plume(Canvas c, Color ink, bool alt) {
  c.save();
  if (alt) {
    c.translate(101, 24);
    c.scale(-1, .87);
  }
  final sea = alt ? const Color(0xff45b8d3) : const Color(0xff73c0ce);
  _aura(c, 59, 77, 80, sea.withAlpha(165));
  final spine = Path()
    ..moveTo(12, 165)
    ..quadraticBezierTo(96, 44, 35, 2);
  c.drawPath(spine, _line(ink, 3));
  final curl = Path()
    ..moveTo(0, 0)
    ..cubicTo(8, -40, 44, -20, 43, -52)
    ..cubicTo(52, -21, 16, -34, 0, 0);
  final filament = Path()
    ..moveTo(0, 0)
    ..cubicTo(13, -32, 52, -17, 45, -53);
  final paint = _wash(34, -37, [ink, sea, ink]);
  // Anchor each barbed stroke directly on the quadratic shaft.
  for (var i = 0; i < 8; i++) {
    final t = .10 + i * .104;
    final x = 12 + 168 * t - 145 * t * t;
    final y = 165 - 242 * t + 79 * t * t;
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(x, y);
      c.scale(side * (.72 + t * (1 - t)), .94 - t * .36);
      c.rotate(side * .18 + .2);
      c.drawPath(curl, paint);
      c.drawPath(filament, _line(const Color(0xd5ffffff), 1.28));
      c.rotate(-.18);
      c.drawPath(filament, _line(ink.withAlpha(155), 1.4));
      c.restore();
    }
  }
  c.drawPath(spine.shift(const Offset(-1, 0)), _line(_cream, 1));
  for (final p in const [
    Offset(80, 122),
    Offset(74, 130),
    Offset(18, 72),
    Offset(21, 66),
    Offset(67, 24),
  ]) {
    c.drawCircle(p, 2, _solid(ink));
    c.drawCircle(p - const Offset(.6, .6), .8, _solid(_cream));
  }
  c.restore();
}

void _glass(Canvas c, Color base, Color ink, bool alt) {
  const dark = Color(0xff211429);
  final jewel = alt ? const Color(0xff469fa8) : const Color(0xff993872);
  c.save();
  if (alt) {
    c.translate(100, 150);
    c.scale(-1, -1);
  }
  void pane(Color color, List<Offset> points) {
    final path = Path()..addPolygon(points, true);
    final box = path.getBounds();
    final glow = Color.lerp(color, _cream, .32)!;
    final shade = Color.lerp(color, dark, .5)!;
    c.drawPath(
      path,
      Paint()
        ..shader = Gradient.linear(
          box.topLeft,
          box.bottomRight,
          [shade, color, glow, color, shade],
          [0, .46, .48, .60, 1],
        ),
    );
    c.drawPath(path, _line(dark, 4));
    c.drawPath(path, _line(alt ? const Color(0xffcfdaee) : _gold, 1));
  }

  const a = Offset(-6, -6), b = Offset(42, -6), d = Offset(106, -6);
  const e = Offset(-6, 34), g = Offset(106, 51);
  final f = alt ? const Offset(62, 18) : const Offset(39, 29);
  final h = alt ? const Offset(26, 54) : const Offset(18, 82);
  final j = alt ? const Offset(89, 85) : const Offset(73, 63);
  final k = alt ? const Offset(43, 127) : const Offset(58, 108);
  const l = Offset(-6, 129), m = Offset(106, 116);
  const n = Offset(-6, 156), p = Offset(68, 156), q = Offset(106, 156);
  pane(jewel, [a, b, f, e]);
  pane(base, [b, d, g, j, f]);
  pane(base, [e, f, h, l]);
  pane(ink, [f, j, k, h]);
  pane(jewel, [g, m, k, j]);
  pane(base, [l, h, k, p, n]);
  pane(ink, [k, m, q, p]);
  c.restore();
}
