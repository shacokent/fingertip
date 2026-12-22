import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Draw in the orientation of the tray, with slot zero at the left. The
/// texture used on a hand has its free edge at y=0, hence the half-turn.
void paintGemTip(Canvas canvas, String kit, int slot) {
  RangeError.checkValueInInterval(slot, 0, 4, 'slot');
  final tip = _GemTip(canvas, slot);
  canvas.save();
  canvas.translate(100, 150);
  canvas.scale(-1, -1);
  try {
    switch (kit) {
      case 'lagoon':
        tip.lagoon();
      case 'butter':
        tip.butter();
      default:
        throw ArgumentError.value(kit, 'kit');
    }
  } finally {
    canvas.restore();
  }
}

const _full = Rect.fromLTWH(0, 0, 100, 150);
const _white = Color(0xffffffff);
const _gold = Color(0xffffd370);
const _silver = Color(0xffdceaf2);
const _shadow = Color(0x88312320);

Paint _fill(Color color) => Paint()..color = color;

Paint _blend(Offset start, Offset end, List<Color> colors) => Paint()
  ..shader = Gradient.linear(
    start,
    end,
    colors,
    List.generate(colors.length, (i) => i / (colors.length - 1)),
  );

Paint _edge(Paint paint, double width) => paint
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width;

// Reflect the seams between stones as well as their bright faces.
Paint _metal(Offset a, Offset b, {bool gold = false}) => _blend(
  a,
  b,
  gold
      ? const [
          Color(0xff6b3d0e),
          Color(0xffefb548),
          Color(0xffffffe0),
          Color(0xffae6823),
          _gold,
          _white,
          Color(0xff935420),
        ]
      : const [
          Color(0xff45404b),
          _silver,
          _white,
          Color(0xff5f636c),
          Color(0xffefe7d5),
          _white,
          Color(0xff696372),
        ],
);

class _GemTip {
  _GemTip(this.c, this.slot);
  final Canvas c;
  final int slot;

  void _coat(List<Color> colors) =>
      c.drawRect(_full, _blend(Offset.zero, const Offset(0, 150), colors));

  void _halo(
    double x,
    double y,
    double rx,
    double ry,
    Color color, {
    double angle = 0,
  }) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    c.scale(rx, ry);
    c.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = Gradient.radial(
          Offset.zero,
          1,
          [color, color.withAlpha((color.a * 117).round()), color.withAlpha(0)],
          const [0, .44, 1],
        ),
    );
    c.restore();
  }

  // Batch the suspended particles into three draws. A fixed seed keeps the
  // same speckles in the preview, hand texture and exported close-up.
  void _mica({Color flash = _white, double size = 1}) {
    final rng = math.Random(101 + slot);
    for (final (n, width, tint) in [
      (5200, .39, const Color(0x45362a36)),
      (6300, .44, flash.withAlpha(88)),
      (970, .73, flash.withAlpha(158)),
    ]) {
      final xy = Float32List(n * 2);
      for (var i = 0; i < xy.length; i += 2) {
        xy[i] = 100 * rng.nextDouble();
        xy[i + 1] = 150 * rng.nextDouble();
      }
      c.drawRawPoints(
        PointMode.points,
        xy,
        _fill(tint)
          ..strokeWidth = width * size
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  // Use a bevel around an octagonal table and a ring of alternating crown
  // facets. Correct for elongation when the 100x150 art maps to a real tip.
  void _stone(
    double x,
    double y,
    double r, {
    Color tint = _silver,
    double aspect = 1.5 / 1.9,
    double angle = 0,
  }) {
    c.save();
    c.translate(x, y);
    c.scale(r, r * aspect);
    _halo(.06, .24, 1.36, 1.36, _shadow);
    c.rotate(angle);
    c.drawCircle(
      Offset.zero,
      1,
      _metal(const Offset(-1, -.65), const Offset(1, .65), gold: tint == _gold),
    );
    final dark = Color.lerp(tint, const Color(0xff211b26), .75)!;
    final light = Color.lerp(tint, _white, .71)!;
    final glints = [dark, light, tint, _white, dark, tint, _white, light];
    final table = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final b = Offset.fromDirection(a, .91);
      final cut = Offset.fromDirection(a + .39, .48);
      final next = Offset.fromDirection(a + math.pi / 4, .91);
      if (i == 0) {
        table.moveTo(cut.dx, cut.dy);
      } else {
        table.lineTo(cut.dx, cut.dy);
      }
      c.drawPath(Path()..addPolygon([b, cut, next], true), _fill(glints[i]));
      c.drawPath(
        Path()..addPolygon([b, cut, Offset.fromDirection(a - .39, .48)], true),
        _fill(glints[(i + 3) % 8]),
      );
    }
    c.drawPath(
      table..close(),
      _blend(const Offset(-.32, -.36), const Offset(.34, .39), [
        light,
        tint,
        dark,
        light,
      ]),
    );
    c.drawOval(const Rect.fromLTWH(-.64, -.63, .36, .22), _fill(_white));
    c.restore();
  }

  void _chain(double y, double tilt, {bool graduated = false}) {
    final band = Path()
      ..moveTo(-4, y - tilt)
      ..quadraticBezierTo(50, y + 7, 104, y + tilt);
    c.drawPath(band.shift(const Offset(0, 2)), _edge(_fill(_shadow), 12));
    c.drawPath(band, _edge(_metal(Offset(0, y - 6), Offset(0, y + 5)), 11));
    for (var i = -2; i <= 2; i++) {
      final x = 50.0 + i * 20;
      final center = y + i * tilt * .38 + 3.5 - .51 * i * i;
      _stone(
        x,
        center,
        graduated ? 12.3 - i.abs() * 1.5 : 10,
        aspect: graduated ? .64 : .79,
        angle: i * .92,
      );
      if (i < 2) {
        for (final side in [-4.1, 4.1]) {
          c.drawCircle(Offset(x + 10, center + side), 1.22, _fill(_white));
        }
      }
    }
  }

  void lagoon() {
    if (slot == 1) {
      _coat(const [Color(0xff0c4153), Color(0xff076079), Color(0xff0a5362)]);
      _halo(27, 46, 60, 72, const Color(0x442db7c3));
      _chain(72, 5);
      return;
    }
    _coat(const [
      Color(0xff07344b),
      Color(0xff0b5061),
      Color(0xff548489),
      Color(0xff80aba8),
    ]);
    final (x, y, angle) = const [
      (39.0, 85.0, .18),
      (0.0, 0.0, 0.0),
      (25.0, 88.0, .23),
      (60.0, 79.0, -.27),
      (38.0, 73.0, .11),
    ][slot];
    _halo(x, y, 87, 42, const Color(0xb0a8e6eb), angle: angle);
    _halo(x, y, 52, 21, const Color(0xf1f0fffb), angle: angle);
    _mica(flash: const Color(0xffb2e8ee));
  }

  // The broad gold wing has a filigree frame. Its opposite wing is a pair
  // of mounted marquise crystals, with a dangling chain on that side.
  void _butterfly() {
    c.save();
    c.translate(50, 58);
    c.scale(slot == 3 ? -1 : 1, .87);
    final wing = Path()
      ..moveTo(-2, 0)
      ..cubicTo(-8, -16, -41, -39, -46, -28)
      ..cubicTo(-52, -16, -43, 1, -34, 5)
      ..cubicTo(-46, 17, -38, 36, -24, 34)
      ..quadraticBezierTo(-10, 34, -2, 0)
      ..close();
    c.drawPath(wing.shift(const Offset(1, 2)), _fill(_shadow));
    c.drawPath(
      wing,
      _blend(const Offset(-40, -13), const Offset(-8, 18), const [
        Color(0xffdda74e),
        Color(0xfffff1b8),
        Color(0xffbc7620),
        Color(0xffffde69),
      ]),
    );
    final veins = Path()
      ..addPath(wing, Offset.zero)
      ..moveTo(-2, 0)
      ..quadraticBezierTo(-29, -20, -46, -28)
      ..moveTo(-2, 0)
      ..quadraticBezierTo(-29, -13, -45, -7)
      ..moveTo(-2, 0)
      ..quadraticBezierTo(-27, -4, -34, 5)
      ..moveTo(-4, 2)
      ..quadraticBezierTo(-21, 6, -31, 32)
      ..moveTo(-7, 3)
      ..quadraticBezierTo(-24, 2, -38, 16);
    c.drawPath(
      veins,
      _edge(
        _metal(const Offset(-36, -32), const Offset(-12, 34), gold: true),
        1.8,
      ),
    );
    final antennae = Path()
      ..moveTo(-7, -24)
      ..quadraticBezierTo(0, -21, 0, -1)
      ..quadraticBezierTo(2, -20, 7, -27);
    c.drawPath(antennae, _edge(_fill(_gold), 1.4));
    for (var i = 0; i < 8; i++) {
      final p = Offset(32 + 3 * math.sin(i * .45), 25.0 + i * 5.3);
      c.drawCircle(
        p,
        1.87,
        _metal(p - const Offset(1, 1), p + const Offset(1, 1), gold: true),
      );
    }
    _stone(32, 67, 3.7, tint: _gold);
    _marquise(21, -14, .9);
    _marquise(19, 16, -.78);
    _stone(0, 2, 7.7, tint: _gold);
    _stone(-2, 11, 3.8);
    c.restore();
  }

  void _marquise(double x, double y, double angle) {
    c.save();
    c.translate(x, y);
    c.rotate(angle);
    final leaf = Path()
      ..moveTo(0, -25)
      ..quadraticBezierTo(-21, 0, 0, 25)
      ..quadraticBezierTo(21, 0, 0, -25)
      ..close();
    c.drawPath(leaf.shift(const Offset(1, 2)), _fill(_shadow));
    c.drawPath(
      leaf,
      _metal(const Offset(-9, 0), const Offset(9, 0), gold: true),
    );
    c.drawPath(
      leaf,
      _edge(
        _metal(const Offset(0, -24), const Offset(0, 24), gold: true),
        1.75,
      ),
    );
    c.drawPath(
      Path()..addPolygon(const [
        Offset(0, -21),
        Offset(-7, -2),
        Offset(2, 15),
        Offset(6, -3),
      ], true),
      _blend(const Offset(0, -12), const Offset(-4, 6), const [
        _white,
        Color(0xffd8a24d),
        Color(0xfffff6c1),
      ]),
    );
    c.restore();
  }

  void butter() {
    _coat(const [
      Color(0xffefd5c0),
      Color(0xffc6917c),
      Color(0xffc89e84),
      Color(0xffeed5b9),
    ]);
    _halo(66, 108, 45, 86, const Color(0xbafff3d7), angle: .16);
    _mica(flash: const Color(0xffffeab4), size: .86);
    if (slot == 0 || slot == 3) {
      _butterfly();
    } else if (slot == 1) {
      _stone(28, 76, 12.8, tint: _gold, angle: .45);
      _stone(42, 54, 10);
      _stone(65, 64, 15.4, angle: .31);
      _stone(71, 47, 5.4, tint: _gold);
      _stone(49, 81, 16.2, angle: .67);
      _stone(27, 60, 7.8);
    } else {
      c.save();
      c.translate(slot == 4 ? 55 : 50, slot == 4 ? 65 : 52);
      c.rotate(slot == 4 ? -.11 : .12);
      _stone(0, -4, 15.5, tint: _gold, angle: .52);
      _stone(-14, -8, 5);
      _stone(12, 0, 6, tint: _gold);
      _marquise(-12, 33, -.18);
      _marquise(13, 32, .17);
      _stone(0, 14, 4.5);
      for (final p in const [Offset(0, 55), Offset(12, 64), Offset(4, 73)]) {
        _stone(p.dx, p.dy, 2.8, tint: _gold);
      }
      c.restore();
    }
  }
}
