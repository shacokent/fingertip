import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Rotate to card coordinates before painting the approved artwork.
void paintStudioTip(
  Canvas canvas,
  String kit,
  int slot, {
  required bool lower,
  required double light,
  required double aspect,
}) {
  RangeError.checkValueInInterval(slot, 0, 4, 'slot');
  canvas.save();
  canvas.translate(100, 150);
  canvas.scale(-1, -1);
  final correction = 1.5 / aspect;
  final lamp = light.clamp(-1.0, 1.0);
  try {
    switch (kit) {
      case 'sky':
        _sky(canvas, slot, lower, lamp, correction);
      case 'frost':
        _frost(canvas, slot, lower, lamp, correction);
      case 'blush':
        _blush(canvas, slot, lower, lamp, correction);
      default:
        throw ArgumentError.value(kit, 'kit');
    }
  } finally {
    canvas.restore();
  }
}

const _nail = Rect.fromLTWH(0, 0, 100, 150);
const _black = Color(0xff170e12);
const _ivory = Color(0xfffffbf7);
Paint _ink(Color color) => Paint()..color = color;

void _coat(Canvas c, List<Color> colors, List<double> stops) {
  c.drawRect(
    _nail,
    Paint()
      ..shader = Gradient.linear(
        const Offset(50, 0),
        const Offset(50, 150),
        colors,
        stops,
      ),
  );
}

void _halo(Canvas c, double x, double y, double rx, double ry, Color color) {
  c.save();
  c.translate(x, y);
  c.scale(rx, ry);
  c.drawCircle(
    Offset.zero,
    1,
    Paint()
      ..shader = Gradient.radial(Offset.zero, 1, [color, color.withAlpha(0)]),
  );
  c.restore();
}

void _dots(
  Canvas c,
  List<Offset> points,
  double radius,
  Color color,
  double aspect,
) {
  final ink = _ink(color);
  for (final point in points) {
    c.drawOval(
      Rect.fromCenter(
        center: point,
        width: radius * 2,
        height: radius * 2 * aspect,
      ),
      ink,
    );
  }
}

void _star(
  Canvas c,
  double x,
  double y,
  double r,
  double angle,
  Color color, {
  double aspect = 1,
  bool foil = false,
}) {
  c.save();
  c.translate(x, y);
  c.scale(1, aspect);
  c.rotate(angle);
  final star = Path()
    ..addPolygon(
      List.generate(
        10,
        (i) => Offset.fromDirection(
          (i / 5 - .5) * math.pi,
          r * (i.isEven ? 1 : .435),
        ),
      ),
      true,
    );
  if (foil) {
    c.drawPath(
      star,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..shader = Gradient.linear(
          Offset(-r, -r),
          Offset(r, r),
          const [Color(0xff4f4046), _ivory, Color(0xff705c61), _ivory],
          const [0, .3, .61, 1],
        ),
    );
  }
  c.drawPath(star, _ink(color));
  c.restore();
}

/// A silver setting, alternating crown facets, and an offset white reflection.
void _stone(Canvas c, double x, double y, double radius, double aspect) {
  c.save();
  c.translate(x, y);
  c.scale(radius, radius * aspect);
  _halo(c, .08, .24, 1.5, 1.5, const Color(0xb4362025));
  c.drawCircle(const Offset(.04, .07), 1.02, _ink(const Color(0xb04d3731)));
  c.rotate(math.sin(x * 2.13 + y * .87) * .32);
  c.drawCircle(
    Offset.zero,
    1,
    Paint()
      ..shader = Gradient.linear(
        const Offset(-.8, -.75),
        const Offset(.75, .85),
        const [Color(0xff544842), _ivory, Color(0xff7c7572), Color(0xffebecdf)],
        const [0, .31, .61, 1],
      ),
  );
  const faces = [
    0xff697680,
    0xfffcf3da,
    0xffb7babd,
    0xff363537,
    0xffeaf6ff,
    0xff70676a,
    0xffddcfbd,
    0xffffffff,
    0xff7f8689,
    0xff333943,
    0xffece9db,
    0xff8c8680,
  ];
  const step = math.pi / 6;
  for (var i = 0; i < 12; i++) {
    final angle = i * step;
    final edge = Offset.fromDirection(angle, .91);
    final cut = Offset.fromDirection(angle + step / 2, .49);
    c.drawPath(
      Path()..addPolygon([
        edge,
        cut,
        Offset.fromDirection(angle + step, .91),
      ], true),
      _ink(Color(faces[i])),
    );
    c.drawPath(
      Path()..addPolygon([
        edge,
        Offset.fromDirection(angle - step / 2, .49),
        cut,
      ], true),
      _ink(Color(faces[(i + 5) % 12])),
    );
  }
  for (var i = 0; i < 12; i++) {
    c.drawPath(
      Path()..addPolygon([
        const Offset(.08, -.06),
        Offset.fromDirection(step * (i - .5), .50),
        Offset.fromDirection(step * (i + .5), .50),
      ], true),
      _ink(Color(faces[(i + 8) % faces.length])),
    );
  }
  c.drawOval(
    const Rect.fromLTRB(-.5, -.5, .5, .5),
    Paint()
      ..shader = Gradient.linear(
        const Offset(-.4, -.32),
        const Offset(.2, .49),
        const [Color(0xeafffbf6), Color(0x85d9dde7), Color(0x50424c50)],
        const [0, .52, 1],
      ),
  );
  _halo(c, -.43, -.5, .45, .45, const Color(0xf0ffffff));
  c.drawCircle(const Offset(-.43, -.5), .132, _ink(_ivory));
  c.restore();
}

/// The specular lobe follows the lamp. The mica grains stay in the gel:
/// moving the light changes their brightness without moving the grains.
void _magneticBand(Canvas c, int slot, bool lower, double light) {
  final (cx, cy, angle) = switch ((lower, slot)) {
    (false, 0) => (64.0, 100.0, -.46),
    (false, 2) => (53.0, 87.0, -.23),
    (false, _) => (74.0, 99.0, .42),
    (true, 0) => (60.0, 116.0, -.3),
    (true, 2) => (56.0, 117.0, .19),
    (true, _) => (72.0, 101.0, .46),
  };
  // Perspective compresses the travel near the side walls.
  final x = cx + light * (light > 0 ? 84 - cx : 42);
  final y = cy + light * 7;
  final a = angle + light * .48;
  c.save();
  c.translate(x, y);
  c.rotate(a);
  _halo(c, -6, -6, 61, 79, const Color(0x55eabda6));
  _halo(c, 0, 0, 35, 68, const Color(0x8bfae6d6));
  _halo(c, 1, 4, 19, 44, const Color(0xa8fffbec));
  _halo(c, 0, 3, 9, 24, const Color(0x9bfffdf3));
  c.restore();
  final rng = math.Random(774 + slot + (lower ? 111 : 0));
  final pens = List.generate(8, (i) => <double>[]);
  final co = math.cos(a), si = math.sin(a);
  for (var i = 0; i < 6700; i++) {
    final u = 100 * rng.nextDouble(), v = 150 * rng.nextDouble();
    final dx = (u - x) * co + (v - y) * si, dy = (v - y) * co - (u - x) * si;
    final lobe = math.exp(-dx * dx / 710 - dy * dy / 2200);
    final tone =
        (.11 * rng.nextDouble() + lobe * (.38 + .69 * rng.nextDouble()));
    final bin = (tone * 7.9).floor().clamp(0, 7);
    pens[bin]
      ..add(u)
      ..add(v);
  }
  for (final (i, p) in pens.indexed) {
    if (p.isEmpty) continue;
    c.drawRawPoints(
      PointMode.points,
      Float32List.fromList(p),
      _ink(const Color(0xfffff5dc).withAlpha(28 + i * 31))
        ..strokeCap = StrokeCap.round
        ..strokeWidth = .4 + i * .079,
    );
  }
}

void _sky(Canvas c, int slot, bool lower, double light, double sy) {
  if (slot == 1 || slot == 4) {
    // The solid blue tips have no mica, even under a moving lamp.
    _coat(
      c,
      slot == 1
          ? const [Color(0xffbdd7dc), Color(0xffa9ccd7), Color(0xffb2d3dc)]
          : const [Color(0xffc8dadb), Color(0xffbad4dc), Color(0xffc5dbe1)],
      const [0, .62, 1],
    );
    _halo(c, lower ? 58 : 66, 48, 48, 123, const Color(0x40ebfbff));
    return;
  }
  _coat(
    c,
    slot == 0
        ? const [
            Color(0xff9a756e),
            Color(0xff77534e),
            Color(0xff865f59),
            Color(0xff774d48),
          ]
        : const [
            Color(0xffa2817a),
            Color(0xff815d58),
            Color(0xff946c62),
            Color(0xff82544e),
          ],
    const [0, .33, .78, 1],
  );
  _magneticBand(c, slot, lower, light);
  if (slot == 2) {
    _star(
      c,
      lower ? 49 : 55,
      lower ? 94 : 99,
      lower ? 18.4 : 19.2,
      lower ? .47 : .67,
      const Color(0xff17191c),
      aspect: sy,
      foil: true,
    );
  } else if (slot == 3) {
    _dots(
      c,
      lower
          ? const [
              Offset(22, 33),
              Offset(60, 26),
              Offset(96, 39),
              Offset(58, 89),
              Offset(18, 118),
              Offset(47, 139),
            ]
          : const [
              Offset(59, 14),
              Offset(20, 41),
              Offset(91, 44),
              Offset(59, 63),
              Offset(16, 106),
              Offset(81, 110),
              Offset(49, 137),
            ],
      lower ? 4.55 : 4.8,
      _black,
      sy,
    );
  }
}

void _blush(Canvas c, int slot, bool lower, double light, double sy) {
  // Transparent rose jelly continues below the white stripe. No opaque
  // underpaint, even at the very edge of the free tip.
  _coat(
    c,
    const [
      Color(0x8dddafa3),
      Color(0xddb66e70),
      Color(0xeda34f53),
      Color(0xc4ad6663),
      Color(0x6ac88f86),
      Color(0x47d6a29b),
    ],
    const [0, .21, .46, .66, .83, 1],
  );
  _halo(c, lower ? 58 : 46, 63, 72, 60, const Color(0x4493383f));
  _halo(c, lower ? 32 : 55, 49, 62, 44, const Color(0x33aa3646));
  if (slot == 1) {
    // A small group of silver foil pieces beneath the single ivory star.
    _star(
      c,
      lower ? 53 : 55,
      lower ? 56 : 47,
      lower ? 41 : 39,
      lower ? .04 : .48,
      const Color(0xfff2e8e8),
      aspect: sy,
    );
    const silver = [
      Color(0xffb7b5bb),
      Color(0xfffff9e7),
      Color(0xfff5ede4),
      Color(0xff988b83),
      Color(0xff7a6964),
    ];
    final rng = math.Random(lower ? 1112 : 334);
    _halo(c, 50, lower ? 119 : 123, 34, 16, const Color(0x92483530));
    for (int i = 0; i < 340; i++) {
      final angle = rng.nextDouble() * math.pi * 2;
      final t = math.sqrt(rng.nextDouble());
      final dx = math.cos(angle) * t;
      final x = 50 + dx * (lower ? 24 : 32);
      final y =
          (lower ? 119 : 125) +
          math.sin(angle) * t * (lower ? 13 : 9) -
          dx * dx * 5;
      final r = .25 + rng.nextDouble() * 1.73;
      c.save();
      c.translate(x, y);
      c.scale(r, r * sy);
      c.rotate(angle);
      final facet = (i + (light * 4).round()) % silver.length;
      c.drawPath(
        Path()..addPolygon(const [
          Offset(-1.4, -.23),
          Offset(.72, -.71),
          Offset(.93, .48),
          Offset(-.32, .82),
        ], true),
        _ink(silver[facet]),
      );
      c.restore();
    }
    for (final p
        in lower
            ? const [Offset(42, 122), Offset(58, 114), Offset(53, 130)]
            : const [Offset(32, 121), Offset(52, 124), Offset(74, 121)]) {
      _stone(c, p.dx, p.dy, 4.0, sy);
    }
  } else if (slot == 3) {
    _dots(
      c,
      lower
          ? const [
              Offset(61, 7),
              Offset(18, 46),
              Offset(70, 68),
              Offset(32, 104),
              Offset(93, 106),
              Offset(64, 123),
            ]
          : const [
              Offset(54, 11),
              Offset(16, 54),
              Offset(62, 64),
              Offset(25, 102),
              Offset(89, 98),
              Offset(61, 125),
            ],
      3.75,
      const Color(0xa2ffeae5),
      sy,
    );
  } else {
    final (upper, thickness, bend) = switch ((slot, lower)) {
      (0, false) => (98.0, 24.0, 11.0),
      (0, true) => (103.0, 25.0, 13.0),
      (2, false) => (100.0, 27.0, 15.0),
      (2, true) => (101.0, 28.0, 15.0),
      (4, false) => (96.0, 25.0, 7.0),
      _ => (97.0, 26.0, 9.0),
    };
    final bottom = upper + thickness;
    final white = Path()
      ..moveTo(-2, upper - bend - 4)
      ..cubicTo(13, upper - 1, 42, upper + 2, 71, upper)
      ..quadraticBezierTo(96, upper - 1, 102, upper - bend + 2)
      ..lineTo(102, bottom - bend)
      ..cubicTo(84, bottom + 3, 35, bottom + 5, -2, bottom - bend - 7)
      ..close();
    c.drawPath(
      white,
      Paint()
        ..shader = Gradient.linear(
          const Offset(2, 115),
          const Offset(98, 115),
          const [
            Color(0xe2dcc8bf),
            Color(0xf6fffaf5),
            Color(0xfafffaf8),
            Color(0xe4dbc5bf),
          ],
          const [0, .32, .71, 1],
        ),
    );
    _stone(
      c,
      slot == 0
          ? (lower ? 55 : 61)
          : slot == 2
          ? (lower ? 54 : 44)
          : 57,
      slot == 2 ? 20 : 15,
      slot == 0 ? 6.4 : 7.1,
      sy,
    );
  }
}

/// Card 13 has two distinct prints. The large butterflies are *openings*
/// in a mist of white pigment, exposing the underlying rose jelly. The
/// smaller opaque silhouettes sit on top. Building the mist in a separate
/// layer keeps the cutouts from erasing the translucent polish itself.
final _frostButterfly = Path()
  ..moveTo(0, -1)
  ..cubicTo(-8, -11, -20, -22, -30, -23)
  ..cubicTo(-34, -23, -29, -11, -29, -9)
  ..quadraticBezierTo(-27, -2, -16, 1)
  ..cubicTo(-23, 4, -17, 12, -18, 15)
  ..cubicTo(-11, 19, -6, 14, -1, 5)
  ..quadraticBezierTo(0, 11, 1, 5)
  ..cubicTo(5, 14, 11, 19, 18, 15)
  ..cubicTo(17, 12, 23, 4, 16, 1)
  ..quadraticBezierTo(27, -2, 29, -9)
  ..cubicTo(29, -11, 34, -23, 30, -23)
  ..cubicTo(20, -22, 8, -11, 0, -1)
  ..close();

void _frost(Canvas c, int slot, bool lower, double light, double sy) {
  _coat(
    c,
    const [
      Color(0xe5b7766c),
      Color(0xf39e574f),
      Color(0xe2b77c72),
      Color(0xb7cfaa9b),
      Color(0x71e5c5b1),
    ],
    const [0, .24, .52, .75, 1],
  );
  _halo(c, 30 + light * 16, 72, 45, 74, const Color(0x36ffe4dc));

  void mist(double x, double y, double rx, double ry) {
    c.save();
    c.translate(x, y);
    c.scale(rx, ry);
    c.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = Gradient.radial(
          Offset.zero,
          1,
          const [
            Color(0xabe1e0ea),
            Color(0x9fe8e8f0),
            Color(0x83e0dfed),
            Color(0x40e5e3ee),
            Color(0x00ffffff),
          ],
          const [0, .38, .62, .82, 1],
        ),
    );
    c.restore();
  }

  void butterfly(
    double x,
    double y,
    double radius,
    double tilt, {
    (double, double, double, double)? spray,
  }) {
    // The glow can sit off centre to frame an adjacent white print.
    if (spray != null) {
      final (cx, cy, rx, ry) = spray;
      c.saveLayer(_nail, Paint());
      mist(cx, cy, rx, ry);
    }
    c.save();
    c.translate(x, y);
    c.scale(radius / 31, radius / 31 * sy);
    c.rotate(tilt);
    c.drawPath(
      _frostButterfly,
      _ink(spray != null ? const Color(0xff000000) : const Color(0xe2fffcf8))
        ..blendMode = spray != null ? BlendMode.dstOut : BlendMode.srcOver
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .58),
    );
    c.restore();
    if (spray != null) c.restore(); // Composite only the remaining spray.
  }

  void stone(double x, double y, double r) {
    _stone(c, x, y, r, sy);
    // A clear table with an off-axis white facet over the silver setting.
    c.save();
    c.translate(x, y);
    c.scale(r, r * sy);
    c.rotate(math.sin(x + y) * 1.6);
    c.drawCircle(
      Offset.zero,
      .92,
      Paint()
        ..shader = Gradient.linear(
          const Offset(-.6, .85),
          const Offset(.65, -.8),
          const [
            Color(0x9023201c),
            Color(0x4436312b),
            Color(0x93fffdf6),
            Color(0xc324231f),
          ],
          const [0, .42, .67, 1],
        ),
    );
    c.drawPath(
      Path()..addPolygon(const [
        Offset(-.84, -.32),
        Offset(-.5, -.71),
        Offset(-.18, -.44),
        Offset(-.31, .06),
        Offset(-.72, .03),
      ], true),
      _ink(const Color(0xebffffff)),
    );
    c.restore();
  }

  void star(double x, double y, double r) =>
      _star(c, x, y, r, .21, const Color(0xe2fffbf3), aspect: sy);
  void glint(double x, double y, double r, [double tilt = -.1]) {
    c.save();
    c.translate(x, y);
    c.scale(r, r * sy);
    c.rotate(tilt);
    final cross = Path()
      ..moveTo(0, -1.36)
      ..quadraticBezierTo(.11, -.2, .21, -.16)
      ..lineTo(1, 0)
      ..quadraticBezierTo(.18, .09, .15, .19)
      ..lineTo(0, 1.36)
      ..quadraticBezierTo(-.12, .23, -.19, .15)
      ..lineTo(-1, 0)
      ..quadraticBezierTo(-.22, -.1, -.16, -.2)
      ..close();
    c.drawPath(cross, _ink(const Color(0xe0fff9ed)));
    c.restore();
  }

  void dots(List<Offset> points) =>
      _dots(c, points, 2.55, const Color(0xbefffaf4), sy);

  // Card order, with a separate layout for each of the ten tips. The
  // side-to-side shifts in IMG_5004 vs IMG_5011/12 are viewing parallax.
  switch ((lower, slot)) {
    case (false, 0):
      butterfly(48, 59, 25, -.08, spray: (49, 58, 36, 30));
      butterfly(63, 34, 13, .47);
      glint(44, 25, 11);
      star(37, 86, 8);
      glint(61, 88, 9);
      dots(const [
        Offset(20, 52),
        Offset(27, 68),
        Offset(55, 42),
        Offset(74, 61),
        Offset(73, 70),
      ]);
      stone(29, 24, 11.6);
      stone(66, 97, 12.1);
    case (false, 1):
      butterfly(48, 68, 25, -.06, spray: (48, 65, 35, 25));
      glint(31, 91, 16);
      dots(const [Offset(49, 51), Offset(53, 91), Offset(27, 74)]);
      stone(44, 26, 15);
    case (false, 2):
      butterfly(49, 69, 31, -.12, spray: (49, 62, 42, 31));
      butterfly(34, 41, 18, -.23);
      glint(48, 18, 12);
      glint(65, 27, 11, .09);
      star(78, 45, 9);
      glint(68, 83, 11);
      dots(const [
        Offset(60, 16),
        Offset(12, 56),
        Offset(25, 80),
        Offset(80, 64),
      ]);
      stone(34, 26, 13);
      stone(69, 94, 14);
    case (false, 3):
      butterfly(50, 61, 28, -.09, spray: (50, 59, 38, 25));
      butterfly(69, 34, 15, .47);
      glint(34, 32, 10);
      glint(50, 25, 11);
      star(41, 82, 9);
      glint(69, 89, 14);
      dots(const [
        Offset(42, 19),
        Offset(28, 69),
        Offset(80, 63),
        Offset(77, 69),
        Offset(58, 94),
      ]);
      stone(50, 107, 12);
    case (false, 4):
      // This tip has a pair of solid butterflies, without a mist stencil.
      glint(35, 36, 11);
      glint(66, 29, 14);
      glint(85, 36, 11);
      glint(74, 49, 14);
      glint(66, 71, 12);
      glint(33, 81, 11);
      butterfly(38, 56, 22, -.31);
      butterfly(67, 90, 22, .2);
      dots(const [
        Offset(24, 40),
        Offset(76, 24),
        Offset(81, 43),
        Offset(55, 54),
        Offset(45, 68),
        Offset(80, 66),
      ]);
      stone(57, 107, 15);
    case (true, 0):
      butterfly(55, 49, 18, -.16, spray: (51, 65, 37, 31));
      butterfly(44, 75, 21, .39);
      glint(26, 40, 12);
      star(58, 29, 9);
      glint(78, 66, 12);
      glint(56, 98, 10);
      dots(const [
        Offset(54, 36),
        Offset(24, 62),
        Offset(19, 72),
        Offset(31, 76),
        Offset(70, 78),
      ]);
      stone(31, 24, 11.6);
      stone(71, 93, 12);
    case (true, 1):
      butterfly(59, 81, 25, -.28, spray: (53, 66, 40, 31));
      butterfly(35, 50, 19, .37);
      glint(48, 36, 10);
      glint(68, 24, 13);
      glint(75, 101, 13);
      star(88, 75, 7);
      dots(const [Offset(35, 91), Offset(74, 56), Offset(65, 106)]);
      stone(47, 23, 15);
    case (true, 2):
      butterfly(57, 75, 26, -.19, spray: (56, 72, 37, 25));
      butterfly(69, 38, 22, -.46);
      glint(48, 17, 11);
      glint(27, 31, 9);
      star(35, 52, 10);
      glint(31, 90, 13);
      dots(const [Offset(23, 65), Offset(83, 56), Offset(41, 92)]);
      stone(38, 26, 13.5);
      stone(71, 96, 14);
    case (true, 3):
      butterfly(51, 62, 28, -.07, spray: (51, 60, 38, 26));
      butterfly(68, 34, 15, .43);
      glint(33, 32, 10);
      glint(49, 25, 11);
      star(42, 82, 9);
      glint(70, 87, 14);
      dots(const [
        Offset(43, 20),
        Offset(27, 68),
        Offset(80, 62),
        Offset(77, 68),
      ]);
      stone(56, 99, 13);
    case (true, 4):
      butterfly(54, 65, 21, -.11, spray: (53, 64, 30, 20));
      glint(59, 44, 14);
      glint(44, 82, 12);
      dots(const [Offset(46, 42), Offset(53, 55), Offset(62, 82)]);
      stone(58, 97, 15);
  }
}
