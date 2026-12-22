import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Slot order follows the display card. The card shows the free edge at the
/// bottom, so draw in card space after rotating the tip-to-root canvas.
void paintStudioTip(Canvas canvas, String kit, int slot) {
  RangeError.checkValueInInterval(slot, 0, 4, 'slot');
  canvas.save();
  canvas.translate(100, 150);
  canvas.scale(-1, -1);
  try {
    switch (kit) {
      case 'starlight':
        _starlight(canvas, slot);
      case 'duet':
      case 'azure':
        _polka(canvas, slot, blue: kit == 'azure');
      default:
        throw ArgumentError.value(kit, 'kit');
    }
  } finally {
    canvas.restore();
  }
}

const _nail = Rect.fromLTWH(0, 0, 100, 150);
const _black = Color(0xff130e14);
const _ivory = Color(0xfffffbf7);

// Compress ornaments along the local y-axis before mapping to a longer tip.
const _long = 1.5 / 2.25;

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

/// Fine, fixed mica suspended in the polish. Batch grains of the same size
/// together so a full set needs only a few point draws per tip.
void _mica(Canvas c, int seed, {bool glitter = false}) {
  final random = math.Random(seed);
  for (final (size, color, count) in const [
    (.35, 0x51ffffff, 1180),
    (.45, 0x29906658, 690),
    (.59, 0x78fff6de, 240),
    (.72, 0x95e4f3ff, 72),
  ]) {
    final grains = Float32List(count * 2);
    for (var i = 0; i < grains.length; i += 2) {
      grains[i] = random.nextDouble() * 100;
      grains[i + 1] = random.nextDouble() * 150;
    }
    c.drawRawPoints(
      PointMode.points,
      grains,
      _ink(Color(color))
        ..strokeCap = StrokeCap.round
        ..strokeWidth = size * (glitter ? 2.4 : 1),
    );
  }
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
  _halo(c, .06, .19, 1.38, 1.38, const Color(0xa5362025));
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
  c.drawCircle(
    Offset.zero,
    .49,
    Paint()
      ..shader = Gradient.linear(
        const Offset(-.32, -.3),
        const Offset(.34, .34),
        const [_ivory, Color(0xff929eae), Color(0xffeef7fd)],
        const [0, .68, 1],
      ),
  );
  _halo(c, -.43, -.5, .45, .45, const Color(0xf0ffffff));
  c.drawCircle(const Offset(-.43, -.5), .132, _ink(_ivory));
  c.restore();
}

void _starlight(Canvas c, int slot) {
  _coat(
    c,
    const [
      Color(0xffcc9f90),
      Color(0xffad7062),
      Color(0xffc49582),
      Color(0xffdfbcab),
    ],
    const [0, .29, .59, 1],
  );
  _halo(c, 23, 34, 72, 62, const Color(0x62a25650));
  _dots(
    c,
    switch (slot) {
      0 => const [
        Offset(13, 17),
        Offset(67, 39),
        Offset(12, 64),
        Offset(67, 95),
        Offset(18, 111),
      ],
      1 => const [
        Offset(68, 43),
        Offset(10, 62),
        Offset(68, 95),
        Offset(21, 113),
      ],
      2 => const [
        Offset(14, 14),
        Offset(78, 47),
        Offset(11, 65),
        Offset(76, 103),
        Offset(23, 121),
      ],
      3 => const [
        Offset(60, 19),
        Offset(56, 64),
        Offset(12, 91),
        Offset(56, 118),
      ],
      _ => const [
        Offset(20, 15),
        Offset(73, 47),
        Offset(14, 63),
        Offset(73, 95),
        Offset(20, 116),
      ],
    },
    slot == 0 ? 3.1 : 3.65,
    _black,
    _long,
  );
  switch (slot) {
    case 0:
      _star(c, 27, 33, 28, .41, _black, aspect: _long);
    case 1:
      _stone(c, 27, 30, 15.5, _long);
    case 2:
      _star(c, 23, 34, 27, .48, _black, aspect: _long);
    case 3:
      _stone(c, 33, 92, 15, _long);
    case 4:
      _star(c, 35, 35, 28, .66, _black, aspect: _long);
  }
}

Path _tip(double center, double depth) => Path()
  ..moveTo(0, center - depth)
  ..quadraticBezierTo(50, center + depth, 100, center - depth)
  ..lineTo(100, 150)
  ..lineTo(0, 150)
  ..close();

void _polka(Canvas c, int slot, {required bool blue}) {
  const wine = Color(0xff480f1c);
  final dark = blue ? slot == 1 || slot == 4 : slot == 2 || slot == 4;
  final silver = slot == 3 || (blue && slot == 1);
  if (dark) {
    _coat(
      c,
      const [Color(0xff621523), wine, Color(0xff310b18)],
      const [0, .5, 1],
    );
  } else if (blue) {
    _coat(
      c,
      const [Color(0xffb1d9e6), Color(0xff9bcbdc), Color(0xffb9e0e6)],
      const [0, .49, 1],
    );
  } else {
    _coat(
      c,
      const [Color(0xfff1b9b7), Color(0xffe5a5a4), Color(0xfff4bdbc)],
      const [0, .57, 1],
    );
  }
  if (silver) {
    // The silver magnetic gel is confined to the cuticle half. The dot
    // colours continue unchanged across the curved join.
    c.save();
    c.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(_nail),
        _tip(83, 8),
      ),
    );
    _coat(
      c,
      const [Color(0xffced3d0), Color(0xffe1e2dc), Color(0xffbcc0bc)],
      const [0, .43, .56],
    );
    _halo(c, 70, 29, 69, 42, const Color(0xc7f9feff));
    _mica(c, 153 + slot);
    c.restore();
  }
  final points = switch (slot) {
    0 => const [
      Offset(64, 3),
      Offset(16, 23),
      Offset(93, 21),
      Offset(66, 36),
      Offset(17, 65),
      Offset(68, 83),
      Offset(24, 111),
      Offset(69, 133),
    ],
    1 => const [
      Offset(55, 6),
      Offset(16, 29),
      Offset(65, 46),
      Offset(17, 69),
      Offset(65, 92),
      Offset(24, 108),
      Offset(65, 136),
    ],
    2 => const [
      Offset(64, 7),
      Offset(19, 31),
      Offset(68, 47),
      Offset(18, 71),
      Offset(68, 87),
      Offset(23, 109),
      Offset(67, 134),
    ],
    3 => const [
      Offset(58, 5),
      Offset(13, 33),
      Offset(64, 43),
      Offset(17, 82),
      Offset(65, 96),
      Offset(23, 119),
      Offset(62, 137),
    ],
    4 when blue => const [
      Offset(47, 4),
      Offset(12, 25),
      Offset(69, 49),
      Offset(18, 67),
      Offset(64, 92),
      Offset(24, 111),
      Offset(59, 136),
    ],
    _ => const [
      Offset(43, 5),
      Offset(9, 30),
      Offset(66, 40),
      Offset(12, 68),
      Offset(63, 88),
      Offset(22, 111),
      Offset(61, 133),
    ],
  };
  _dots(
    c,
    points,
    slot == 0
        ? 3.25
        : slot == 4
        ? 4.6
        : 4.1,
    dark ? _ivory : wine,
    _long,
  );
}
