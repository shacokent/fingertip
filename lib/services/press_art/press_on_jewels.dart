part of 'salon_ribbon_art.dart';

const _wine = Color(0xff75051b);
const _berry = Color(0xff950732);
const _velvet = Color(0xff64051a);
const _rect = Rect.fromLTWH(0, 0, 100, 150);

/// Draw in card order, with the base at the top. The surrounding renderer
/// clips the pigment pass and keeps the raised fixtures outside that clip.
void paintJewelTip(
  Canvas canvas,
  String kit,
  int slot, {
  required bool lower,
  required double light,
  required double aspect,
  required bool raised,
}) {
  final tip = _JewelTip(
    canvas,
    slot,
    lower,
    light.clamp(-1.0, 1.0),
    aspect,
    raised,
  );
  canvas.save();
  canvas.translate(100, 150);
  canvas.scale(-1, -1);
  try {
    switch (kit) {
      case 'garnet':
        tip.garnet();
      case 'silk':
        tip.silk();
      case 'kiss':
        tip.kiss();
      case 'lace':
        tip.laceTip();
      case 'tulle':
        tip.tulle();
      case 'bow':
        tip.bowTip();
      default:
        throw ArgumentError.value(kit, 'kit');
    }
  } finally {
    canvas.restore();
  }
}

class _JewelTip extends _Ribbon {
  _JewelTip(
    Canvas c,
    this.slot,
    this.lower,
    double light,
    double aspect,
    this.raised,
  ) : super(c, light, aspect);
  final bool lower, raised;
  final int slot;

  void _coat(Color root, Color tip) {
    c.drawRect(
      _rect,
      _silk(const Offset(50, 0), const Offset(50, 150), [root, tip]),
    );
    c.drawRect(
      _rect,
      _silk(const Offset(0, 75), const Offset(100, 75), const [
        Color(0x30361723),
        Color(0x04ffefe3),
        Color(0x11ffedda),
        Color(0x05000000),
        Color(0x383e1a22),
      ]),
    );
  }

  // Mica position is fixed for each individual nail, including the second row.
  void _mica({bool glitter = false}) {
    final rng = math.Random(791 + slot + (lower ? 113 : 0));
    for (var i = 0; i < 3; i++) {
      final points = List.generate(
        glitter ? 110 : 750,
        (_) => Offset(
          rng.nextDouble() * 100,
          150 - rng.nextDouble() * (glitter ? 84 + rng.nextDouble() * 25 : 150),
        ),
      );
      c.drawPoints(
        PointMode.points,
        points,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = (glitter ? 1.45 : .41) / (i + 1)
          ..color = (glitter
              ? const [Color(0x76ffefdd), Color(0xa7ffffff), Color(0x94442824)]
              : const [
                  Color(0x54fffdf0),
                  Color(0x617e556c),
                  Color(0x8beec8f5),
                ])[i],
      );
    }
  }

  void _dots(Color color, List<Offset> points, double size) {
    for (final p in points) {
      final r = size * (1 - .34 * ((p.dx - 50).abs() / 50));
      c.drawOval(
        Rect.fromCenter(center: p, width: r * 2, height: unit * size * 1.92),
        Paint()..color = color,
      );
    }
  }

  void silk() {
    if (!raised) {
      _coat(const Color(0xffdac1b6), const Color(0xffd3b6b2));
      _glow(48, 40, 48, 68, const Color(0x5cf8decf));
      _glow(
        50 + light * 26,
        82 - light * 15,
        28,
        82,
        const Color(0x94e792c8),
        slant: -.09,
      );
      _glow(
        51 + light * 26,
        78 - light * 14,
        13,
        66,
        const Color(0x89f9b3ee),
        slant: -.09,
      );
      _glow(
        53 + light * 25,
        69 - light * 16,
        5,
        32,
        const Color(0xb9ffe0f1),
        slant: -.09,
      );
      _mica();
      return;
    }
    if (slot != 1 && slot != 3) return;
    final left = slot == 1;
    final x = left ? (lower ? 44.0 : 38.0) : (lower ? 40.0 : 41.0);
    final y = left ? (lower ? 39.0 : 41.0) : (lower ? 40.0 : 36.0);
    final size = left ? (lower ? 1.07 : 1.01) : (lower ? .98 : 1.03);
    _at(
      x - 1,
      y + 17,
      1.04,
      size,
      left ? .11 : -.04,
      () => _satin(
        long: false,
        drape: left ? (lower ? 1.14 : 1.08) : (lower ? 1.19 : 1.02),
        curl: left ? (lower ? .82 : .2) : (lower ? -.45 : -.88),
      ),
    );
    _at(
      x,
      y,
      size * 1.16,
      size * 1.25,
      left ? (lower ? -.05 : -.14) : .085,
      _heart,
    );
  }

  void _stamp() {
    final lips = Path()
      ..moveTo(-32, 0)
      ..cubicTo(-21, -5, -15, -22, 0, -14)
      ..cubicTo(12, -24, 19, -7, 32, -2)
      ..cubicTo(21, 4, 9, -5, 1, -1)
      ..cubicTo(-10, -4, -17, 3, -32, 0)
      ..close()
      ..moveTo(-29, 3)
      ..cubicTo(-15, 5, -9, 1, 0, 4)
      ..cubicTo(8, 1, 15, 6, 29, 1)
      ..cubicTo(18, 24, -16, 26, -29, 3)
      ..close();
    c.drawPath(
      lips,
      _silk(const Offset(0, -19), const Offset(2, 20), const [
        Color(0x9e913239),
        Color(0xe9971634),
        Color(0xf572112c),
        Color(0xd09a1535),
        Color(0x669a2536),
      ]),
    );
    final rng = math.Random(slot + (lower ? 53 : 29));
    c.save();
    c.clipPath(lips);
    for (var i = -13; i <= 13; i++) {
      final x = i * 2.27;
      final y = i.isEven ? -19.0 : 20.0;
      final gap = 2.0 + rng.nextDouble() * 10;
      final crease = Path()
        ..moveTo(x, y)
        ..lineTo(x * .8 + rng.nextDouble() * 3, y.sign * gap)
        ..lineTo(x + .7 + rng.nextDouble() * 2, y)
        ..close();
      c.drawPath(crease, Paint()..color = const Color(0x9fedc8b3));
    }
    for (var i = 0; i < 124; i++) {
      _dot(
        Offset(rng.nextDouble() * 60 - 30, rng.nextDouble() * 36 - 18),
        rng.nextDouble() * .66,
        const Color(0x6df4d9bd),
      );
    }
    c.restore();
  }

  void kiss() {
    final kiss = lower ? (slot == 0 || slot == 4) : slot == 1;
    final jewel = slot == (lower ? 2 : 3);
    if (!raised) {
      if (!kiss && !jewel) {
        _coat(const Color(0xff870821), const Color(0xff4b030f));
        _glow(41, 36, 46, 92, const Color(0x49af1d2b));
      } else {
        _coat(const Color(0xffedd4bc), const Color(0xffe4c5af));
      }
      if (kiss) {
        if (lower && slot == 0) {
          _at(55, 49, 1.13, 1.13, -.37, _stamp);
        } else if (lower) {
          _at(57, 54, .98, .91, -.13, _stamp);
        } else {
          _at(58, 48, 1.01, .96, .08, _stamp);
        }
      }
      return;
    }
    if (jewel) {
      _at(lower ? 53 : 50, lower ? 58 : 57, 1, 1, lower ? -.14 : -.06, () {
        final thread = Path()
          ..moveTo(-49, 7)
          ..quadraticBezierTo(-24, -1, 20, -3);
        _line(thread, const Color(0xff664239), 3.1);
        _line(thread, _ivory, 1.1);
        _crystal(const Offset(-32, 3), lower ? 8 : 6.2);
        _crystal(const Offset(-14, 0), lower ? 8.7 : 7.2);
        c.translate(24, -3);
        c.rotate(lower ? -.05 : .17);
        c.scale(lower ? 1.28 : 1.31);
        _heart();
      });
    }
  }

  void _metalButterfly({bool hanging = false}) {
    for (final s in [-1.0, 1.0]) {
      c.save();
      c.scale(s, 1);
      final wing = Path()
        ..moveTo(0, 1)
        ..cubicTo(4, -10, 25, -24, 29, -18)
        ..cubicTo(34, -9, 27, -1, 17, 3)
        ..cubicTo(24, 10, 27, 21, 19, 22)
        ..cubicTo(8, 24, 5, 10, 0, 5)
        ..close();
      if (hanging) {
        final drop = Path()
          ..moveTo(16, 10)
          ..cubicTo(27, 24, 14, 37, 18, 53)
          ..cubicTo(9, 46, 9, 23, 12, 15)
          ..close();
        _relief(drop, 2.1, handed: s);
        c.drawPath(
          drop,
          _silk(const Offset(10, 26), const Offset(22, 26), const [
            _chrome,
            _ivory,
            Color(0xff575451),
            _white,
            _chrome,
          ]),
        );
      }
      _relief(wing, 2.6, handed: s, side: _chrome);
      c.drawPath(
        wing,
        _silk(Offset(3 + light * s * 8, -19), const Offset(26, 19), const [
          _chrome,
          Color(0xffc1c4bc),
          _ivory,
          Color(0xff676962),
          _white,
          Color(0xffa4a397),
          _chrome,
        ]),
      );
      final vein = Path()
        ..moveTo(2, 3)
        ..quadraticBezierTo(21, 1, 27, -15)
        ..moveTo(4, 5)
        ..quadraticBezierTo(19, 10, 20, 21);
      _line(vein, const Color(0xad494745), 2.1);
      _line(vein.shift(const Offset(.4, .8)), _white, .8);
      _line(wing, const Color(0xcce4e2d9), .95);
      c.restore();
    }
    _crystal(const Offset(0, 2), 4.4);
  }

  void garnet() {
    if (!raised) {
      _coat(const Color(0xffdfb9ad), const Color(0xffe6bfa4));
      _glow(55, 91, 68, 79, const Color(0xc4ae5849));
      _glow(51, 31, 49, 55, const Color(0x8cfff0e0));
      _mica();
      if (slot.isEven) {
        final a = lower ? 113.0 : 110.0;
        final cap = Path()
          ..moveTo(-2, a - 3 + slot)
          ..quadraticBezierTo(51, a + 20 - slot * .8, 102, a - 2)
          ..lineTo(102, 151)
          ..lineTo(-2, 151)
          ..close();
        c.drawPath(
          cap,
          _silk(const Offset(0, 125), const Offset(100, 126), const [
            Color(0xff49040c),
            _wine,
            Color(0xff8a0717),
            _wine,
            Color(0xff4b0717),
          ]),
        );
      } else {
        final dx = lower ? -4.0 : 2.0;
        _dots(_wine, [
          Offset(50 + dx, 10),
          Offset(6 + dx, 43),
          Offset(86 + dx, 46),
          Offset(52 - dx, 81),
          Offset(18 + dx, 104),
          Offset(81 - dx, 109),
          Offset(48 + dx, 128),
        ], 4.7);
      }
    } else if (slot.isEven) {
      _at(slot == 0 ? 72 : 81, lower ? 109 : 106, 1, 1, lower ? -.15 : .21, () {
        _crystal(const Offset(-6, 0), 7.4);
        _crystal(const Offset(5, 3), 7);
        _crystal(const Offset(3, -7), 5.3);
      });
    } else if (slot == 1) {
      _at(
        lower ? 52 : 49,
        lower ? 101 : 102,
        .93,
        .89,
        lower ? -.47 : -.53,
        () {
          for (final side in [-1.0, 1.0]) {
            c.save();
            c.scale(side, side > 0 ? 1.03 : .84);
            final end = Path()
              ..moveTo(0, 0)
              ..lineTo(26, 25)
              ..lineTo(23, 13)
              ..lineTo(34, 14)
              ..lineTo(6, -3)
              ..close();
            final loop = Path()
              ..moveTo(0, -2)
              ..cubicTo(28, -23, 44, -29, 40, -6)
              ..cubicTo(40, 7, 22, 2, 0, 3)
              ..close();
            for (final p in [end, loop]) {
              _relief(p, 2.5, handed: side);
              final b = p.getBounds();
              c.drawPath(
                p,
                _silk(b.topLeft, b.bottomRight, const [
                  _ivory,
                  Color(0xffe1d5cc),
                  _white,
                  Color(0xffb7aba3),
                ]),
              );
            }
            c.restore();
          }
          _dot(Offset.zero, 6.2, _ivory);
          _dot(Offset(light * 2, -2), 1.7, _white);
        },
      );
    } else {
      _at(
        51,
        lower ? 47 : 46,
        lower ? .95 : 1,
        1.07,
        lower ? -.06 : .08,
        _metalButterfly,
      );
    }
  }

  void _redBow({bool painted = false, bool square = false}) {
    final tone = painted ? _berry : _velvet;
    for (final s in [-1.0, 1.0]) {
      c.save();
      c.scale(s, 1);
      if (square) {
        final ribbon = Path()
          ..moveTo(1, -5)
          ..lineTo(22, -12)
          ..quadraticBezierTo(27, -4, 26, 10)
          ..lineTo(6, 6)
          ..lineTo(21, 28)
          ..lineTo(9, 33)
          ..lineTo(0, 5)
          ..close();
        _relief(ribbon, 2.4, handed: s, side: _velvet);
        c.drawPath(
          ribbon,
          _silk(const Offset(0, 2), const Offset(26, 5), const [
            Color(0xff46020b),
            _wine,
            Color(0xff980924),
            Color(0xff640111),
          ]),
        );
        _line(
          Path()
            ..moveTo(6, -1)
            ..quadraticBezierTo(14, -1, 23, 5),
          const Color(0xff4b0310),
          2,
        );
        _dot(Offset(14 + light * s * 4, -5), 1.3, _ivory);
      } else {
        final loop = Path()
          ..moveTo(0, 0)
          ..cubicTo(17, -12, 32, -18, 32, -4)
          ..cubicTo(33, 12, 15, 8, 0, 0);
        final tail = Path()
          ..moveTo(0, 1)
          ..quadraticBezierTo(
            10,
            7,
            painted ? 15 : 18,
            painted ? (s > 0 ? 44 : 33) : 32,
          );
        if (!painted) {
          _line(loop.shift(const Offset(0, 2.4)), const Color(0xa14f0713), 12);
          _line(tail.shift(const Offset(0, 2.4)), const Color(0xa14f0713), 13);
        }
        _line(loop, tone, painted ? 7 : 10);
        _line(tail, tone, painted ? 5.5 : 11.8);
        if (!painted) {
          _line(
            Path()
              ..moveTo(20, -10)
              ..quadraticBezierTo(25, -12, 29, -9),
            const Color(0xabf995a9),
            1.65,
          );
          _line(
            Path()
              ..moveTo(7, 8)
              ..lineTo(10, 13),
            const Color(0x6bffb7cb),
            1.4,
          );
          _dot(Offset(27 + light * 2, -8), 1.1, _white);
        }
      }
      c.restore();
    }
    _dot(Offset.zero, painted ? 5 : 7, tone);
    if (!painted) _dot(Offset(light * 2, -3), 1.5, const Color(0xffefb5bd));
  }

  void laceTip() {
    if (raised) {
      if (slot.isEven || slot == 1) {
        _at(
          slot == 0 ? 75 : 80,
          slot == 1 ? (lower ? 49 : 53) : 83,
          1,
          1,
          .1,
          () => _crystal(Offset.zero, 7),
        );
      }
      return;
    }
    _coat(const Color(0xffecbfaf), const Color(0xffd8a697));
    _glow(44, 63, 74, 75, const Color(0xffbb736c));
    if (slot.isOdd) {
      _mica(glitter: true);
      if (slot == 1) {
        _dots(
          _berry,
          lower
              ? const [
                  Offset(12, 66),
                  Offset(84, 55),
                  Offset(42, 83),
                  Offset(90, 94),
                  Offset(55, 127),
                ]
              : const [
                  Offset(6, 63),
                  Offset(88, 65),
                  Offset(44, 88),
                  Offset(84, 108),
                  Offset(42, 122),
                ],
          6.9,
        );
      } else {
        _at(
          51,
          lower ? 84 : 83,
          .98,
          1,
          lower ? .12 : -.10,
          () => _redBow(painted: true),
        );
      }
      return;
    }
    final edge = Path()
      ..moveTo(-3, lower ? 87 : 91)
      ..quadraticBezierTo(
        lower ? 61 : 47,
        lower ? 149 : 143,
        103,
        lower ? 90 : 82,
      );
    c.drawPath(
      Path.from(edge)
        ..lineTo(103, 152)
        ..lineTo(-3, 152)
        ..close(),
      _silk(const Offset(0, 125), const Offset(101, 125), const [
        Color(0xff620329),
        _berry,
        Color(0xffb10738),
        _berry,
        Color(0xff5c0323),
      ]),
    );
    _line(edge, _ivory, 2.1);
    final curve = edge.computeMetrics().first;
    for (int i = 0; i < 14; i++) {
      final p = curve.getTangentForOffset(curve.length * (i + .5) / 14)!;
      _at(
        p.position.dx,
        p.position.dy,
        1,
        1 + .19 * math.sin(i * 3.73 + slot),
        -p.angle,
        () {
          _line(
            Path()
              ..moveTo(-5, 0)
              ..cubicTo(-5, -7, 0, -9, 0, -5)
              ..cubicTo(1, -8, 5, -6, 5, 0),
            _white,
            1.35,
          );
          _dot(const Offset(0, -7), 1.1, _ivory);
          _dot(const Offset(0, 1), 1.6, _white);
        },
      );
    }
  }

  void _gauze() {
    final strips = [
      Path()
        ..moveTo(0, 0)
        ..cubicTo(-30, -7, -71, -10, -101, -17),
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(23, 29, 25, 72),
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(-17, -22, -39, -58),
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(20, 3, 46, -10),
    ];
    for (final path in strips) {
      final shadow = path.shift(Offset(-light * 3, 3.2));
      c.drawPath(
        shadow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x5528141c)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.7),
      );
      _line(path, const Color(0x67f8f3ec), 27);
      _line(path, const Color(0x54eae3d8), 22);
      final metric = path.computeMetrics().first;
      for (double d = 0; d < metric.length; d += 1.8) {
        final p = metric.getTangentForOffset(d)!;
        final n = Offset(-p.vector.dy, p.vector.dx);
        final crest = n * (1.1 * math.sin(d * .57));
        _line(
          Path()
            ..moveTo((p.position - n * 12).dx, (p.position - n * 12).dy)
            ..lineTo((p.position + n * 12).dx, (p.position + n * 12).dy),
          const Color(0x47fffff6),
          .48,
        );
        _dot(p.position + crest, 1.7, _ivory);
        _dot(p.position - crest + n * 3.5, 1.25, const Color(0xccfffbf1));
        _dot(p.position + n * 12.4, .75, const Color(0xadffffff));
        _dot(p.position - n * 12.4, .75, const Color(0xadffffff));
      }
    }
    _dot(Offset.zero, 8, const Color(0xe8efe8db));
    _dot(Offset(2 * light, -2), 3, _ivory);
  }

  void tulle() {
    if (!raised) {
      _coat(const Color(0xffc18e87), const Color(0xffddb6a1));
      _glow(50, 72, 49, 79, const Color(0x6e884638));
      if (slot == 1 || slot == 4) {
        final dx = lower ? -4.0 : 1.0;
        _dots(const Color(0xff220e18), [
          Offset(62 + dx, 11),
          Offset(10 + dx, 41),
          Offset(89 - dx, 44),
          Offset(57 + dx, 75),
          Offset(24 + dx, 104),
          Offset(81 + dx, 105),
          Offset(53 - dx, 138),
        ], slot == 1 ? 6.25 : 7);
      }
      return;
    }
    switch (slot) {
      case 0:
        _at(
          lower ? 64 : 65,
          lower ? 36 : 35,
          1.14,
          1.3,
          lower ? .05 : -.02,
          () => _satin(
            long: true,
            drape: lower ? 1.09 : 1.12,
            curl: lower ? .54 : -.12,
          ),
        );
      case 2:
        _at(
          lower ? 62 : 63,
          lower ? 48 : 47,
          1.16,
          1.15,
          lower ? -.11 : -.07,
          () => _metalButterfly(hanging: true),
        );
      case 3:
        _at(
          lower ? 59 : 61,
          lower ? 58 : 59,
          1,
          1,
          -.1,
          () => _stone(
            Path()..addOval(const Rect.fromLTWH(-39, -45, 78, 90)),
            count: 28,
            depth: 7.3,
          ),
        );
        _at(lower ? 69 : 71, lower ? 35 : 34, 1, 1, lower ? .05 : -.05, _gauze);
    }
  }

  void bowTip() {
    if (raised) {
      if (slot == 0 || slot == 3) {
        final square = slot == 3;
        _at(
          square ? 49 : 48,
          lower ? 68 : 65,
          square ? 1.04 : .9,
          square ? 1.10 : 1.18,
          lower ? (square ? .02 : .05) : (square ? -.02 : .075),
          () => _redBow(square: square),
        );
        _at(
          square ? 49 : 48,
          lower ? 54 : 51,
          1,
          1,
          0,
          () => _crystal(Offset.zero, square ? 7.4 : 6.4),
        );
      }
      return;
    }
    _coat(const Color(0xffe7b6ad), const Color(0xffdaa39b));
    _glow(47, 66, 75, 94, const Color(0x92c07d7a));
    if (slot == 1 || slot == 4) {
      const tone = Color(0xff4b0716);
      final r = slot == 1 ? 7.8 : 5.8;
      _dots(
        tone,
        lower
            ? const [
                Offset(44, 17),
                Offset(48, 63),
                Offset(48, 108),
                Offset(47, 140),
              ]
            : const [
                Offset(49, 13),
                Offset(47, 61),
                Offset(47, 105),
                Offset(47, 139),
              ],
        r,
      );
      _dots(
        tone,
        lower
            ? const [
                Offset(10, 39),
                Offset(90, 40),
                Offset(7, 86),
                Offset(90, 84),
                Offset(12, 120),
                Offset(87, 122),
              ]
            : const [
                Offset(7, 36),
                Offset(89, 39),
                Offset(8, 80),
                Offset(89, 83),
                Offset(9, 116),
                Offset(84, 120),
              ],
        r * .69,
      );
    }
  }
}
