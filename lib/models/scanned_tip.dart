import 'dart:math' as math;
import 'dart:ui';

/// Distances in a motif are relative to the width of the whole nail.
/// Positions are fractions of the upright nail, with its root at the top.
typedef ScannedMotif = ({
  double x,
  double y,
  double diameter,
  double ratio,
  Color color,
  bool heart,
});

/// A compact, photo-independent front drawing. The fitted chain heights are
/// kept even when hidden so that erasing and restoring a chain is lossless.
class ScannedTip {
  ScannedTip({
    required this.aspect,
    required List<Color> colors,
    this.shoulder = .2,
    this.rail = .75,
    this.toe = .29,
    List<ScannedMotif> motifs = const [],
    this.hasChain = false,
    List<double> heights = defaultChainHeights,
    this.brightness = 1,
    this.warning = '',
  }) : colors = List.unmodifiable(colors),
       motifs = List.unmodifiable(motifs),
       heights = List.unmodifiable(heights) {
    if (colors.length != stops.length ||
        heights.length != chainSettings.length ||
        motifs.length > 48 ||
        warning.length > 150 ||
        !_within(aspect, 1, 5) ||
        !_within(shoulder, .1, .4) ||
        !_within(rail, .5, .98) ||
        !_within(toe, .1, .5) ||
        !_within(brightness, .7, 1.4) ||
        !heights.every((h) => _within(h, .15, .82)) ||
        motifs.any(
          (m) =>
              !_within(m.x, 0, 1) ||
              !_within(m.y, 0, 1) ||
              !_within(m.diameter, .01, .5) ||
              !_within(m.ratio, .4, 1.5),
        )) {
      throw const FormatException('甲片绘制参数不完整');
    }
  }

  factory ScannedTip.solid(Color color, {double aspect = 2.3}) =>
      ScannedTip(aspect: aspect, colors: List.filled(stops.length, color));

  static bool _within(double v, double low, double high) =>
      v >= low && v <= high;
  static const stops = [.06, .15, .26, .35, .45, .55, .65, .75, .84, .922];
  static const defaultChainHeights = [.38, .49, .56, .6, .56, .49, .38];

  /// Normalized horizontal centres and radii of a 7-stone setting.
  static const chainSettings = [
    (.11, .049),
    (.042, .1),
    (.208, .119),
    (.5, .139),
    (.792, .119),
    (.958, .1),
    (.89, .049),
  ];

  final double aspect, shoulder, rail, toe, brightness;
  final List<Color> colors;
  final List<ScannedMotif> motifs;
  final bool hasChain;
  final List<double> heights;
  final String warning;

  bool get needsReview => warning.isNotEmpty || hasChain;
  String get reviewNote => [
    if (warning.isNotEmpty) warning,
    if (hasChain) '钻链为估算，请核对钻数、弧度和遮挡处的花纹。',
  ].join();

  Color _lit(Color c) {
    int channel(double value) =>
        (255 * value * brightness).round().clamp(0, 255);
    return Color.fromARGB(255, channel(c.r), channel(c.g), channel(c.b));
  }

  Color get color => _lit(colors[4]);

  ScannedTip adjusted({bool? chain, double? brightness}) => ScannedTip(
    aspect: aspect,
    shoulder: shoulder,
    rail: rail,
    toe: toe,
    colors: colors,
    motifs: motifs,
    hasChain: chain ?? hasChain,
    heights: heights,
    brightness: (brightness ?? this.brightness).clamp(.7, 1.4),
    warning: warning,
  );

  Map<String, dynamic> toJson() => {
    'aspect': aspect,
    'shoulder': shoulder,
    'rail': rail,
    'toe': toe,
    'colors': [for (final c in colors) c.toARGB32()],
    'motifs': [
      for (final m in motifs)
        [m.x, m.y, m.diameter, m.ratio, m.color.toARGB32(), m.heart],
    ],
    'chain': hasChain,
    'heights': heights,
    'brightness': brightness,
    'warning': warning,
  };

  factory ScannedTip.fromJson(Map<String, dynamic> json) {
    double value(dynamic v) => (v as num).toDouble();
    ScannedMotif motif(List<dynamic> a) {
      if (a.length != 6) throw const FormatException('甲片纹样数据损坏');
      return (
        x: value(a[0]),
        y: value(a[1]),
        diameter: value(a[2]),
        ratio: value(a[3]),
        color: Color(a[4] as int),
        heart: a[5] as bool,
      );
    }

    try {
      return ScannedTip(
        aspect: value(json['aspect']),
        shoulder: value(json['shoulder']),
        rail: value(json['rail']),
        toe: value(json['toe']),
        colors: [for (final c in json['colors'] as List) Color(c as int)],
        motifs: [for (final m in json['motifs'] as List) motif(m as List)],
        hasChain: json['chain'] as bool,
        heights: [for (final h in json['heights'] as List) value(h)],
        brightness: value(json['brightness']),
        warning: json['warning'] as String,
      );
    } on TypeError {
      throw const FormatException('甲片数据损坏');
    }
  }

  Path get outline => Path()
    ..moveTo(50, 0)
    ..cubicTo(12, 0, 0, 3.9, 0, 150 * shoulder)
    ..cubicTo(0, 150 * rail, 50 - 100 * toe, 150, 50, 150)
    ..cubicTo(50 + 100 * toe, 150, 100, 150 * rail, 100, 150 * shoulder)
    ..cubicTo(100, 3.9, 88, 0, 50, 0)
    ..close();

  /// Paint in the 100 x 150 coordinates used by the placement editor.
  /// Compensate for the display aspect so individual gems stay circular.
  void paint(Canvas canvas, {double gloss = .65, double direction = 0}) {
    final path = outline;
    const bounds = Rect.fromLTWH(0, 0, 100, 150);
    final light = direction.clamp(-1.0, 1.0);
    final strength = gloss.clamp(0.0, 1.0);
    canvas.save();
    canvas.clipPath(path);
    canvas.saveLayer(bounds, Paint());
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = Gradient.linear(
          Offset.zero,
          const Offset(0, 150),
          colors.map(_lit).toList(),
          stops,
        ),
    );
    for (final m in motifs) {
      final d = 100 * m.diameter;
      canvas.save();
      canvas.translate(m.x * 100, m.y * 150);
      canvas.scale(d, d * 1.5 / aspect);
      final ink = _lit(m.color);
      if (m.heart) {
        canvas.rotate(m.x - .5);
        canvas.drawPath(
          Path()
            ..moveTo(0, .5)
            ..cubicTo(-.2, .25, -.54, .012, -.49, -.22)
            ..quadraticBezierTo(-.43, -.57, -.13, -.4)
            ..lineTo(0, -.27)
            ..cubicTo(.19, -.61, .55, -.44, .49, -.15)
            ..quadraticBezierTo(.472, .049, 0, .5)
            ..close(),
          Paint()
            ..shader = Gradient.linear(
              const Offset(-.49, -.45),
              const Offset(-.22, .5),
              [ink, Color.lerp(ink, const Color(0xffb01b32), .35)!, ink],
              const [0, .7, 1],
            ),
        );
      } else {
        final sx = math.sqrt(m.ratio);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: .954 * sx,
            height: .95 / sx,
          ),
          Paint()..color = ink,
        );
      }
      canvas.restore();
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = Gradient.linear(
          Offset.zero,
          const Offset(100, 0),
          const [
            Color(0x4d3d100c),
            Color(0x175d231d),
            Color(0x1fffede1),
            Color(0x08ffffff),
            Color(0x0dffffff),
            Color(0x36360c09),
            Color(0x6b3d0606),
          ],
          [0, .06, .24 + light * .12, .53 + light * .1, .72, .96, 1],
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x4d432119),
    );
    if (strength > 0) {
      canvas.save();
      canvas.translate(24 + light * 17, 33);
      canvas.scale(1, 3.2);
      canvas.drawCircle(
        Offset.zero,
        10,
        Paint()
          ..shader = Gradient.radial(Offset.zero, 10, [
            Color.fromRGBO(255, 255, 255, strength * .42),
            const Color(0x00ffffff),
          ]),
      );
      canvas.restore();
      canvas.drawPath(
        Path()
          ..moveTo(16 + light * 13, 33)
          ..quadraticBezierTo(14 + light * 13, 14, 23 + light * 13, 11)
          ..moveTo(32, 3)
          ..quadraticBezierTo(54, 1, 70, 3)
          ..moveTo(41, 147)
          ..quadraticBezierTo(52, 150, 62, 146),
        Paint()
          ..strokeWidth = 1.7
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..color = Color.fromRGBO(255, 255, 255, strength * .77),
      );
    }
    canvas.restore();
    canvas.restore();
    if (hasChain) {
      // Render the raised gems over the edge, but inside the texture bounds.
      canvas.save();
      canvas.clipRect(bounds);
      canvas.scale(1, 1.5 / aspect);
      final centers = [
        for (final (j, setting) in chainSettings.indexed)
          Offset(50 + (setting.$1 - .5) * 90, heights[j] * 100 * aspect),
      ];
      final links = Path()..addPolygon(centers, false);
      for (final (width, color) in const [
        (4.0, 0xff4e3731),
        (2.6, 0xffe6ceb2),
      ]) {
        canvas.drawPath(
          links,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..color = Color(color),
        );
      }
      for (final (j, center) in centers.indexed) {
        final size = chainSettings[j].$2 * 92;
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.scale(size);
        _jewel(canvas, j, light, strength);
        canvas.restore();
      }
      canvas.restore();
    }
  }
}

void _jewel(Canvas canvas, int index, double light, double gloss) {
  const facets = [
    0xffddcfc8,
    0xfffffefa,
    0xff766c69,
    0xff544948,
    0xffeae0d6,
    0xfffbfdff,
    0xffd4c9c0,
    0xffbaafa9,
  ];
  canvas.drawCircle(
    const Offset(.06, .16),
    1.1,
    Paint()..color = const Color(0x47280900),
  );
  canvas.rotate(light * .72);
  canvas.drawCircle(
    Offset.zero,
    1,
    Paint()
      ..shader = Gradient.linear(
        const Offset(-1, -1),
        const Offset(-.24, 1),
        const [
          Color(0xff725c4d),
          Color(0xfffff8df),
          Color(0xff655044),
          Color(0xfffff7e9),
          Color(0xff684734),
        ],
        const [0, .23, .48, .85, 1],
      ),
  );
  canvas.drawCircle(Offset.zero, .85, Paint()..color = const Color(0xff877676));
  Offset point(int i, double r, [double offset = 0]) =>
      Offset.fromDirection(i * math.pi / 4 + offset, r);
  for (var i = 0; i < 8; i++) {
    final a = point(i, .82), b = point(i + 1, .82);
    final c = point(i + 1, .42, -.36), d = point(i, .42, -.36);
    canvas.drawPath(
      Path()..addPolygon([a, b, c], true),
      Paint()..color = Color(facets[(i + index) % 8]),
    );
    canvas.drawPath(
      Path()..addPolygon([a, c, d], true),
      Paint()..color = Color(facets[(i + 4) % 8]),
    );
  }
  canvas.drawPath(
    Path()..addPolygon(List.generate(8, (i) => point(i, .44, -.36)), true),
    Paint()
      ..shader = Gradient.linear(
        const Offset(-.42, -.42),
        const Offset(.42, .3),
        const [
          Color(0xffffffff),
          Color(0xffeeddd5),
          Color(0xffafabae),
          Color(0xfffeffff),
        ],
        const [0, .37, .47, 1],
      ),
  );
  canvas.drawPath(
    Path()
      ..moveTo(-.67, -.24)
      ..quadraticBezierTo(-.45, -.80, .16, -.67),
    Paint()
      ..strokeWidth = .096
      ..style = PaintingStyle.stroke
      ..color = Color.fromRGBO(255, 255, 255, math.sqrt(gloss)),
  );
  canvas.drawCircle(
    const Offset(-.22, -.35),
    .145,
    Paint()..color = const Color(0xffffffff),
  );
  canvas.drawCircle(
    const Offset(.32, .29),
    .095,
    Paint()..color = const Color(0xffffffff),
  );
}
