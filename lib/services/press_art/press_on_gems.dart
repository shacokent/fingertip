import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Draw in the orientation of the tray, with slot zero at the left. The
/// texture used on a hand has its free edge at y=0, hence the half-turn.
void paintGemTip(
  Canvas canvas,
  String kit,
  int slot, {
  required bool lower,
  required double light,
  required double aspect,
}) {
  RangeError.checkValueInInterval(slot, 0, 4, 'slot');
  final tip = _GemTip(canvas, slot, lower, light, aspect);
  canvas.save();
  canvas.translate(100, 150);
  canvas.scale(-1, -1);
  try {
    switch (kit) {
      case 'ruby':
        tip.ruby();
      case 'opal':
        tip.opal();
      case 'glaze':
        tip.glaze();
      case 'pearl':
        tip.pearl();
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
const _ruby = Color(0xff9c0728);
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
  _GemTip(this.c, this.slot, this.lower, this.light, this.aspect);
  final bool lower;
  final double light;
  final double aspect;

  double get _flat => 1.5 / aspect;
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
    final rng = math.Random(101 + slot + (lower ? 97 : 0));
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
    double elongation = 1,
    double angle = 0,
  }) {
    c.save();
    c.translate(x, y);
    c.scale(r, r * _flat * elongation);
    _halo(.06 - light * .21, .24, 1.36, 1.36, _shadow);
    c.rotate(angle);
    c.drawCircle(
      Offset.zero,
      1,
      tint == _ruby
          ? _blend(const Offset(-1, -.5), const Offset(1, .6), const [
              Color(0xff461228),
              Color(0xffd86266),
              Color(0xff740820),
              Color(0xff440e24),
              Color(0xffbc2348),
              Color(0xff540b1c),
            ])
          : _metal(
              const Offset(-1, -.65),
              const Offset(1, .65),
              gold: tint == _gold,
            ),
    );
    final dark = Color.lerp(tint, const Color(0xff211b26), .75)!;
    final isRuby = tint == _ruby;
    final glow = Color.lerp(tint, _white, isRuby ? .20 : .71)!;
    final sheen = isRuby ? const Color(0xffdf3953) : _white;
    final glints = [dark, glow, tint, sheen, dark, tint, sheen, glow];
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
      final loc = (i + (light * 1.9).round()) % 8;
      c.drawPath(Path()..addPolygon([b, cut, next], true), _fill(glints[loc]));
      c.drawPath(
        Path()..addPolygon([b, cut, Offset.fromDirection(a - .39, .48)], true),
        _fill(glints[(loc + 3) % 8]),
      );
    }
    c.drawPath(
      table..close(),
      _blend(Offset(-.32 + light * .27, -.36), Offset(.34 + light * .27, .39), [
        glow,
        tint,
        dark,
        glow,
      ]),
    );
    c.drawOval(
      Rect.fromLTWH(-.59 + light * .38, -.63, .32, .20),
      _fill(_white),
    );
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
      _stone(x, center, graduated ? 12.3 - i.abs() * 1.5 : 10, angle: i * .92);
      if (i < 2) {
        for (final side in [-4.1, 4.1]) {
          c.drawCircle(Offset(x + 10, center + side), 1.22, _fill(_white));
        }
      }
    }
  }

  // The red flower is a cluster of small stones on the upper right of
  // the second nail. A narrow red facet is visible at its outer edge.
  void _petals() {
    final (cx, cy, angle) = lower ? (77.0, 32.0, .27) : (80.0, 30.0, -.22);
    for (var i = 0; i < 5; ++i) {
      final p = Offset.fromDirection(angle + i * math.pi * .4, 10.2);
      _stone(
        cx + p.dx,
        cy + p.dy * _flat,
        5.35,
        tint: _ruby,
        angle: angle + i * .35,
      );
    }
    _stone(cx, cy, 3.4, tint: _gold, angle: .2);
    if (lower) {
      _stone(41, 84, 7.7, tint: _ruby, angle: .33);
      _stone(85, 103, 4.5, tint: _ruby, angle: .7);
    } else {
      _stone(40, 77, 6.9, tint: _ruby, angle: .56);
      _stone(84, 99, 3.8, tint: _ruby, angle: -.52);
    }
  }

  void _foil() {
    _coat(const [Color(0xffe6dcd6), Color(0xffc7b6ac), Color(0xffede2dc)]);
    _mica(size: 2.05);
    final rng = math.Random(lower ? 223 : 31);
    for (var i = 0; i < 143; ++i) {
      final p = Offset(rng.nextDouble() * 100, rng.nextDouble() * 150);
      final u = Offset.fromDirection(
        rng.nextDouble() * math.pi,
        .72 + rng.nextDouble() * 2.75,
      );
      final v = Offset(-u.dy, u.dx) * .64;
      final flake = Path()
        ..addPolygon([p - u, p + v, p + u * .72, p - v * .87], true);
      // Flecks have fixed positions. Only their reflection changes as the
      // light moves, so a single foil stays aligned in all review frames.
      final flint = const [
        Color(0xfff2ebda),
        Color(0xff877986),
        Color(0xffebcfad),
        Color(0xffcbdee6),
        Color(0xffefd6ed),
      ][i % 5];
      final intensity = .5 + .5 * math.cos(i * 1.68 + light * 2.8);
      c.drawPath(
        flake,
        _blend(p - u, p + u, [
          Color.lerp(flint, _shadow, .38)!,
          Color.lerp(flint, _white, intensity)!,
          flint,
        ]),
      );
    }
    if (lower) {
      _stone(78, 57, 6.5, angle: -.16);
      _stone(57, 73, 11.5, tint: _gold, elongation: 1.64, angle: -.22);
      _stone(74, 82, 5.8, angle: .63);
    } else {
      _stone(57, 50, 6.1, angle: .32);
      _stone(71, 74, 11.4, tint: _gold, elongation: 1.62, angle: .24);
      _stone(53, 80, 6.3, angle: -.45);
    }
  }

  void ruby() {
    if (slot == 1) {
      // Neutral, denser magnetic silver. Keep the fine powder visibly
      // darker than the coarse champagne foil on the fourth tip.
      _coat(const [Color(0xff757678), Color(0xff929395), Color(0xffaaa8a6)]);
      final (x, y, tilt) = lower ? (49.0, 114.0, -.37) : (79.0, 107.0, .29);
      final axis = x + light * 29;
      _halo(axis, y, 44, 56, const Color(0x98f7f8fb), angle: tilt);
      _halo(
        axis,
        y,
        lower ? 24 : 15,
        lower ? 27 : 38,
        const Color(0xf2ffffff),
        angle: tilt,
      );
      _mica(size: .75);
      _petals();
      return;
    }
    if (slot == 3) {
      _foil();
      return;
    }
    _coat(const [Color(0xff440513), Color(0xff650414), Color(0xff380415)]);
    // A cat eye is a reflection in the magnetic powder, not a white stripe.
    // Translate its soft envelope with the lamp but keep particles fixed.
    final (x, y, angle) = switch ((lower, slot)) {
      (false, 0) => (42.0, 109.0, -.54),
      (true, 0) => (62.0, 104.0, .61),
      (false, 2) => (83.0, 79.0, .23),
      (true, 2) => (80.0, 109.0, .42),
      (false, _) => (71.0, 74.0, .31),
      (true, _) => (58.0, 116.0, .17),
    };
    final ax = x + light * 24, ay = y + light * 9;
    _halo(ax, ay, 39, 73, const Color(0xafe40020), angle: angle);
    _halo(
      ax,
      ay,
      slot == 0 ? 22 : 14,
      slot == 0 || (lower && slot == 4) ? 27 : 43,
      const Color(0xffff3029),
      angle: angle,
    );
    _mica(flash: const Color(0xffff5060));
    if (slot == 2) {
      _stone(
        lower ? 60 : 58,
        lower ? 120 : 115,
        lower ? 5.0 : 4.4,
        tint: _gold,
        angle: lower ? .28 : -.63,
      );
    }
    if (slot == 4 && !lower) _stone(55, 25, 3.6, tint: _gold);
  }

  // Start and end heights and the two control heights, in card order.
  // The fine silver threads sweep in different directions on each finger.
  static const _orbits = [
    [(53, 77, 72, 56), (72, 100, 91, 78), (84, 104, 98, 85)],
    [(76, 100, 90, 72), (83, 103, 95, 81), (91, 112, 106, 87)],
    [(50, 96, 92, 51), (68, 88, 91, 65), (76, 101, 97, 69)],
    [(68, 93, 87, 54), (71, 102, 96, 71), (79, 102, 114, 89)],
    [(72, 84, 82, 61), (78, 104, 94, 72), (82, 107, 103, 90)],
    [(61, 91, 91, 65), (69, 94, 90, 68), (81, 102, 101, 83)],
    [(68, 99, 75, 66), (91, 90, 102, 76), (94, 115, 90, 101)],
    [(52, 98, 103, 61), (77, 97, 86, 87), (89, 100, 106, 81)],
    [(57, 92, 105, 73), (77, 90, 105, 68), (88, 101, 114, 82)],
    [(49, 89, 82, 57), (69, 93, 80, 76), (80, 94, 115, 87)],
  ];
  static const _wine = Color(0xff6d233d);
  static const _pink = Color(0xff993350);
  static const _plum = Color(0xff724981);
  static const _pale = Color(0xffdb9d4a);
  // One list per nail, with independent positions, radii, rotation and foil.
  // On the upper thumb only the two unobscured stars are identifiable.
  static const _stars = [
    [(41, 80, 7.5, .33, _wine), (78, 64, 6.8, .07, _pink)],
    [
      (30, 88, 7.7, .52, _wine),
      (75, 64, 7.3, .11, _pale),
      (77, 106, 6.4, .24, _pink),
    ],
    [
      (34, 79, 7.4, .45, _plum),
      (77, 58, 7.0, .67, _pink),
      (72, 106, 6.9, .28, _plum),
    ],
    [
      (29, 84, 7.9, .71, _pink),
      (84, 66, 7.4, -.2, _wine),
      (73, 99, 7.6, .07, _pale),
    ],
    [
      (47, 87, 8.1, .38, _wine),
      (79, 60, 7.3, .22, _pale),
      (75, 111, 6.9, .66, _pink),
    ],
    [
      (31, 81, 7.5, .14, _wine),
      (77, 52, 7.9, .56, _pink),
      (77, 93, 7.1, -.24, _wine),
    ],
    [
      (37, 87, 7.6, .49, _pink),
      (81, 64, 7.4, .22, _wine),
      (76, 99, 7.0, .31, _plum),
    ],
    [
      (44, 82, 7.8, .19, _pink),
      (77, 67, 8.0, .36, _wine),
      (82, 96, 6.4, .61, _plum),
    ],
    [
      (29, 80, 8.2, -.31, _wine),
      (76, 64, 7.5, .47, _pink),
      (75, 108, 6.7, -.18, _plum),
    ],
    [
      (32, 76, 8.0, .54, _pink),
      (83, 61, 7.6, .41, _wine),
      (72, 96, 7.3, .16, _wine),
    ],
  ];
  void _star(double x, double y, double r, double angle, Color foil) {
    c.save();
    c.translate(x, y);
    c.scale(r, r * _flat);
    c.rotate(angle);
    final star = Path()
      ..addPolygon(
        List.generate(
          10,
          (i) => Offset.fromDirection(i * math.pi / 5, i.isEven ? 1 : .41),
        ),
        true,
      );
    c.drawPath(star.shift(const Offset(.07, .1)), _fill(_shadow));
    final flash = light * .46;
    c.drawPath(
      star,
      _blend(Offset(flash - .75, .24), Offset(flash + .65, -.16), [
        foil,
        Color.lerp(foil, _white, .14)!,
        Color.lerp(foil, _white, foil == _pale ? .82 : .50)!,
        foil,
        Color.lerp(foil, _shadow, .44)!,
      ]),
    );
    c.drawPath(
      star,
      _edge(_metal(const Offset(-.74, -.6), const Offset(.6, .7)), .056),
    );
    c.restore();
  }

  void opal() {
    _coat(const [
      Color(0xffb8c9cb),
      Color(0xff849ea6),
      Color(0xff69949d),
      Color(0xff3b6974),
    ]);
    final index = slot + (lower ? 5 : 0);
    final (x, y, tilt) = const [
      (49.0, 36.0, .21),
      (61.0, 43.0, -.15),
      (51.0, 49.0, .24),
      (49.0, 53.0, .16),
      (55.0, 46.0, .15),
      (52.0, 54.0, .06),
      (58.0, 42.0, .45),
      (56.0, 45.0, -.32),
      (63.0, 61.0, -.25),
      (66.0, 52.0, -.19),
    ][index];
    _halo(x + light * 24, y, 41, 49, const Color(0xd8f9ffff), angle: tilt);
    _halo(
      86 - x * .6 + light * 19,
      lower ? 118 : 109,
      35,
      47,
      const Color(0xcfd2fdff),
      angle: -tilt,
    );
    _mica(size: 1.19);
    for (final (a, b, d, e) in _orbits[index]) {
      final thread = Path()
        ..moveTo(-3, a.toDouble())
        ..cubicTo(28, b.toDouble(), 69, d.toDouble(), 103, e.toDouble());
      c.drawPath(
        thread.shift(const Offset(0, .6)),
        _edge(_fill(const Color(0x68636b7b)), 1.3),
      );
      c.drawPath(
        thread,
        _edge(
          _blend(const Offset(4, 70), const Offset(96, 70), const [
            Color(0x9fffeef5),
            Color(0xabacc1c8),
            Color(0xd8fffaff),
            Color(0xabeceaeb),
            Color(0xb69bafb5),
          ]),
          .82,
        ),
      );
    }
    for (final (x, y, r, angle, foil) in _stars[index]) {
      _star(x.toDouble(), y.toDouble(), r, angle, foil);
    }
  }

  void _scattered() {
    for (final (x, y, r) in const [
      (53.0, 12.0, 8.9),
      (16.0, 40.0, 6.7),
      (84.0, 43.0, 6.5),
      (49.0, 67.0, 9.7),
      (21.0, 99.0, 6.5),
      (79.0, 98.0, 6.8),
      (50.0, 127.0, 8.4),
    ]) {
      _stone(x, y, r, angle: x * .12);
    }
  }

  void _baguetteBand() {
    for (var i = -2; i <= 2; i++) {
      c.save();
      c.translate(50 + i * 21.0, 45.0 + i * i * 1.6);
      c.scale(1, _flat / .79);
      c.rotate(i * .14);
      const rect = Rect.fromLTRB(-10.5, -11, 10.5, 11);
      c.drawRect(rect.shift(const Offset(0, 2)), _fill(_shadow));
      c.drawRect(rect, _metal(rect.topLeft, rect.topRight));
      final edges = [
        rect.topLeft,
        rect.topRight,
        rect.bottomRight,
        rect.bottomLeft,
      ];
      for (var j = 0; j < 4; j++) {
        final a = edges[j], b = edges[(j + 1) % 4];
        c.drawPath(
          Path()..addPolygon([a, b, b * .67, a * .67], true),
          _metal(a, b),
        );
      }
      c.drawRect(
        rect.deflate(3.6),
        _blend(rect.topLeft, rect.bottomRight, const [
          _white,
          Color(0xff95abb6),
          Color(0xffeefbff),
          Color(0xff877d77),
          _white,
        ]),
      );
      c.drawRect(rect, _edge(_fill(const Color(0xff726664)), .8));
      c.restore();
    }
  }

  void glaze() {
    _coat(const [
      Color(0xffe1b5a5),
      Color(0xffd5978d),
      Color(0xffe8beb1),
      Color(0xfff4e3d8),
      Color(0xfffffcf7),
    ]);
    final (x, y) = const [
      (41.0, 39.0),
      (43.0, 33.0),
      (52.0, 37.0),
      (48.0, 35.0),
      (56.0, 29.0),
    ][slot];
    _halo(x, y, 55, 49, const Color(0x43c76163));
    if (slot == 1) _scattered();
    if (slot == 3) _baguetteBand();
  }

  void pearl() {
    _coat(const [
      Color(0xffdcae9e),
      Color(0xffc18a81),
      Color(0xffca948a),
      Color(0xffdda998),
    ]);
    final x = const [39.0, 62.0, 44.0, 51.0, 59.0][slot];
    final y = const [39.0, 46.0, 35.0, 49.0, 31.0][slot];
    _halo(x, y, 66, 40, const Color(0xb4ffe7f4), angle: -.16);
    _halo(x, y, 31, 20, const Color(0xeefffdff), angle: -.16);
    _mica(flash: const Color(0xffffe8e3), size: .77);
    if (slot == 1) _scattered();
    if (slot == 3) _chain(75, -5, graduated: true);
  }
}
