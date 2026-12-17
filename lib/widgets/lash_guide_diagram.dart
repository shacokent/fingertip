import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/lash_map.dart';

enum LashFigure {
  map('分区排布'),
  unit('单簇拆解'),
  root('根部接法');

  const LashFigure(this.title);
  final String title;
}

/// Draw from the template, never from a client's photo. The screen-left eye
/// is mirrored geometrically, with upright labels in reversed reading order.
class LashGuideDiagram extends StatelessWidget {
  const LashGuideDiagram({
    super.key,
    required this.style,
    required this.right,
    required this.figure,
  });
  final int style;
  final bool right;
  final LashFigure figure;
  static const ratio = 360 / 212;

  @override
  Widget build(BuildContext context) {
    final spec = LashMapSpec.forStyle(style);
    final values = spec.lengths.map((x) => x == 0 ? '留空' : '$x 毫米').join('、');
    final label = switch (figure) {
      LashFigure.map => '画面${right ? "右" : "左"}眼，从内眼角向外依次为$values',
      LashFigure.unit => '${spec.technique}的单元形态和连续排布',
      LashFigure.root => '仅附着于一根原睫，保持与眼皮和相邻原睫的间隔',
    };
    return Semantics(
      image: true,
      label: '${spec.title} · $label',
      child: AspectRatio(
        aspectRatio: ratio,
        child: CustomPaint(
          painter: _DiagramPainter(
            style,
            right,
            figure,
            Theme.of(context).textTheme.bodyMedium?.fontFamily,
          ),
        ),
      ),
    );
  }
}

class _DiagramPainter extends CustomPainter {
  const _DiagramPainter(this.style, this.right, this.figure, this.fontFamily);
  final String? fontFamily;
  final int style;
  final bool right;
  final LashFigure figure;
  LashMapSpec get spec => LashMapSpec.forStyle(style);
  bool get lower => style == 5;
  static const _ink = Color(0xFF38272B);
  static const _rose = Color(0xFF933E57);
  static const _natural = Color(0xFFB88B73);
  static const _light = Color(0xFFF6E3E7);
  static const _weak = Color(0xFF835F62);

  void _text(
    Canvas c,
    String text,
    Offset p, {
    Color color = _ink,
    double size = 14,
    bool strong = false,
  }) {
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          color: color,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(c, p - Offset(t.width / 2, t.height / 2));
    t.dispose();
  }

  Paint _pen(Color color, [double width = 1]) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // Taper along the whole fibre, including the curled distal end.
  void _fibre(
    Canvas c,
    Offset start,
    Offset tip,
    double bend,
    double width,
    Color color,
  ) {
    final d = tip - start;
    final side = Offset(-d.dy, d.dx) / math.max(d.distance, 1);
    final mid = start + d * .5 + side * bend;
    final edge = side * (width / 2);
    final path = Path()
      ..moveTo(start.dx - edge.dx, start.dy - edge.dy)
      ..quadraticBezierTo(mid.dx - edge.dx, mid.dy - edge.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(
        mid.dx + edge.dx,
        mid.dy + edge.dy,
        start.dx + edge.dx,
        start.dy + edge.dy,
      )
      ..close();
    c.drawPath(path, Paint()..color = color);
  }

  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 360, size.height / 212);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 360, 212),
      Paint()..color = const Color(0xFFFFFAF7),
    );
    switch (figure) {
      case LashFigure.map:
        _map(c);
      case LashFigure.unit:
        _unit(c);
      case LashFigure.root:
        _root(c);
    }
    c.restore();
  }

  void _map(Canvas c) {
    final heights = spec.lengths;
    final longest = heights.reduce(math.max);
    // Draw the eye with the inner canthus at the left. Reflect all anatomy
    // together, never the text or measurement units.
    c.save();
    if (!right) {
      c.translate(360, 0);
      c.scale(-1, 1);
    }
    c.translate(0, lower ? -51 : 0);
    const line = Color(0xff9a7265);
    Offset lid(double t, bool bottom) {
      final wave = math.pow(math.sin(t * math.pi).abs(), .85);
      return Offset(36 + 288 * t, 147 - 15 * t + wave * (bottom ? 34 : -40));
    }

    final contour = Path()
      ..addPolygon([
        for (int i = 0; i <= 96; i++) lid(i / 96, false),
        for (int i = 96; i >= 0; i--) lid(i / 96, true),
      ], true);
    c.drawPath(contour, Paint()..color = Colors.white);
    c.save();
    c.clipPath(contour);
    const center = Offset(177, 128);
    c.drawCircle(
      center,
      42,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xff3e2a2e),
            Color(0xff846052),
            Color(0xffaa7e64),
            Color(0xff563e3b),
          ],
          stops: [0, .47, .79, 1],
        ).createShader(Rect.fromCircle(center: center, radius: 42)),
    );
    for (var i = 0; i < 74; i++) {
      final ray = Offset.fromDirection(i * 2.4);
      c.drawLine(
        center + ray * (20 + i % 7),
        center + ray * (39 - i % 5),
        _pen(const Color(0x48f1cb9a)),
      );
    }
    c.drawCircle(center, 21, Paint()..color = _ink);
    c.drawCircle(
      center + const Offset(-13, -8),
      7,
      Paint()..color = Colors.white,
    );
    c.drawCircle(
      center + const Offset(-1, -14),
      3,
      Paint()..color = Colors.white,
    );
    c.drawCircle(
      center + const Offset(16, 16),
      6,
      Paint()..color = Colors.white30,
    );
    c.restore();
    c.drawPath(contour, _pen(line, 1.35));
    c.drawPath(
      Path()
        ..addPolygon([for (int i = 0; i <= 96; i++) lid(i / 96, false)], false),
      _pen(_ink, 2.3),
    );
    c.drawPath(
      Path()..addPolygon([
        for (int i = 7; i < 91; i++) lid(i / 96, false) + const Offset(-1, -10),
      ], false),
      _pen(const Color(0xffefd7c9), 1.5),
    );

    final count = switch (spec.bundle) {
      LashBundle.spike => 17,
      LashBundle.fan => 32,
      LashBundle.mixed => 25,
      _ => 50,
    };
    for (var i = 1; i < count; i++) {
      final t = i / count;
      final mm = heights[(t * 6).floor()];
      if (mm == 0) continue;
      final base = lid(t, lower);
      final direction = lower ? 1 : -1;
      final accent =
          spec.bundle == LashBundle.spike && i.isEven ||
          spec.bundle == LashBundle.mixed && i % 3 == 0;
      final h =
          mm *
          (lower ? 5.2 : 4.75) *
          (.93 + math.sin(i * 3.91) * .06) *
          (accent ? 1.12 : 1.0);
      final spread = (t - .36) * .82;
      final x = switch (spec.bundle) {
        LashBundle.cross => i.isEven ? .25 : -.25,
        _ => .045 * math.sin(i * 1.4),
      };
      final tip = base + Offset((spread + x) * h, h * direction);
      final wide =
          spec.bundle == LashBundle.fan ||
          spec.bundle == LashBundle.mixed && !accent;
      final clustered = spec.bundle == LashBundle.spike || wide || accent;
      final bend = (lower ? 1 : -1) * (2 + spread * 8);
      _fibre(c, base, tip, bend, clustered ? 2.9 : 2.1, _ink);
      if (clustered) {
        for (final side in [-1, 1]) {
          _fibre(
            c,
            base,
            tip + Offset(side * (wide ? 7 : 2.5), -direction * 4.0),
            bend - side * .6,
            1.75,
            _ink,
          );
        }
      }
    }
    c.restore();
    for (int i = 0; i < 6; i++) {
      final zone = right ? i : 5 - i;
      final n = heights[zone];
      final peak = n == longest;
      final x = 60 + i * 48.0;
      final y = lower ? 187.0 : 24.0;
      final target =
          lid((zone + .5) / 6, lower).dy +
          (lower ? -51 : 0) +
          (lower ? 1 : -1) * (n * (lower ? 5.2 : 4.75) + 5);
      for (double d = 18; d < (y - target).abs(); d += 5) {
        final a = Offset(x, y + (lower ? -d : d));
        c.drawLine(
          a,
          a + Offset(0, lower ? -2 : 2),
          _pen(const Color(0x99bc7789)),
        );
      }
      final p = Offset(x, y);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: p, width: 35, height: 27),
          const Radius.circular(10),
        ),
        Paint()..color = peak ? _rose : _light,
      );
      _text(
        c,
        n == 0 ? '—' : '$n',
        p,
        color: peak ? Colors.white : _rose,
        size: 16,
        strong: true,
      );
    }
    final y = lower ? 22.0 : 191.0;
    _text(c, right ? '内眼角' : '外眼角', Offset(44, y), size: 13, color: _weak);
    _text(c, right ? '外眼角' : '内眼角', Offset(316, y), size: 13, color: _weak);
    _text(
      c,
      lower ? '下睫毛' : '上睫毛',
      Offset(180, y),
      size: 13,
      color: _rose,
      strong: true,
    );
  }

  void _unit(Canvas c) {
    c.drawLine(
      const Offset(143, 24),
      const Offset(143, 183),
      _pen(const Color(0xffefdedd)),
    );
    final bundle = spec.bundle;
    void draw(Offset start, double length, double drift, LashBundle kind) {
      final s = lower ? 1.0 : -1.0;
      final fan = kind == LashBundle.fan;
      final closed = kind == LashBundle.spike;
      final lines = fan || closed ? 3 : 1;
      for (int i = 0; i < lines; i++) {
        final k = i - (lines - 1) / 2;
        final x = k * length * (fan ? (style == 3 ? .17 : .26) : .038);
        final pad = Offset(0, s * length * .18);
        final lift = length * (1 - k.abs() * .07);
        final tip = start + Offset(x + drift * length, s * lift);
        _fibre(
          c,
          start + pad,
          tip,
          -drift * length * .58 * s,
          length * .032,
          _ink,
        );
        c.drawLine(start, start + pad, _pen(_ink, length * .033));
      }
      c.drawCircle(start, 3.5, Paint()..color = _rose);
    }

    final drift = right ? .18 : -.18;
    final root = lower ? 45.0 : 161.0;
    final pair = bundle == LashBundle.cross || bundle == LashBundle.mixed;
    if (pair) {
      final cross = bundle == LashBundle.cross;
      draw(
        Offset(53, root),
        cross ? 107 : 82,
        cross ? .29 : -.1,
        cross ? LashBundle.single : LashBundle.fan,
      );
      draw(
        Offset(89, root),
        110,
        cross ? -.29 : .12,
        cross ? LashBundle.single : LashBundle.spike,
      );
    } else {
      draw(Offset(72 - drift * 50, root), 122, drift, bundle);
    }
    for (var i = 0; i < 7; i++) {
      final spike = bundle == LashBundle.mixed || bundle == LashBundle.spike;
      final gap = spike && i.isEven;
      final h = (gap ? 67.0 : 92.0) + math.sin(i * .56) * 13;
      draw(
        Offset(174 + 25.0 * i, root + math.cos(i * 1.04) * (lower ? -8 : 8)),
        h,
        bundle == LashBundle.cross
            ? (i.isEven ? .21 : -.21)
            : (i - 3) * .034 + drift * .46,
        bundle == LashBundle.mixed
            ? (gap ? LashBundle.fan : LashBundle.spike)
            : bundle,
      );
    }
    _text(
      c,
      pair ? '两组独立根部' : '一组独立根部',
      const Offset(71, 190),
      size: 14,
      color: _rose,
      strong: true,
    );
    _text(
      c,
      '连续排布',
      const Offset(251, 190),
      size: 14,
      color: _rose,
      strong: true,
    );
    _text(
      c,
      lower ? '向下延伸' : '尖端朝上',
      const Offset(180, 16),
      size: 12,
      color: _weak,
    );
  }

  void _root(Canvas c) {
    c.drawLine(
      const Offset(180, 14),
      const Offset(180, 171),
      _pen(const Color(0xffefdedd)),
    );
    for (final valid in [true, false]) {
      final x = valid ? 89.0 : 271.0;
      final tint = valid ? const Color(0xFF3B745F) : _rose;
      _text(
        c,
        valid ? '单根隔离' : '避免粘连',
        Offset(x, 21),
        color: tint,
        strong: true,
        size: 15,
      );
      c.save();
      c.translate(x, 0);
      if (lower) {
        c.translate(0, 212);
        c.scale(1, -1);
      }
      c.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-72, 151, 144, 14),
          const Radius.circular(7),
        ),
        Paint()..color = const Color(0xfff1d4c6),
      );
      for (final i in [-1, 0, 1]) {
        final root = Offset(i * (valid ? 28.0 : 18.0), 151);
        _fibre(
          c,
          root,
          root + Offset(i * (valid ? 24.0 : 8.0) + 15, -78.0 + i * 6),
          -9,
          4.2,
          _natural,
        );
      }
      c.drawLine(
        const Offset(-1, 130),
        Offset(valid ? 2 : 25, 106),
        _pen(valid ? const Color(0x553B745F) : const Color(0x77C3475C), 10),
      );
      _fibre(
        c,
        const Offset(-1, 130),
        Offset(valid ? 27 : 56, 46),
        valid ? -16 : 15,
        4.3,
        _ink,
      );
      if (valid) {
        c.drawLine(
          const Offset(-28, 138),
          const Offset(-7, 138),
          _pen(tint, 1.6),
        );
        c.drawLine(
          const Offset(-7, 134),
          const Offset(-7, 146),
          _pen(tint, 1.6),
        );
      } else {
        c.drawCircle(const Offset(12, 116), 22, _pen(tint, 1.5));
      }
      c.restore();
      if (valid) {
        _text(c, '留隙', Offset(x - 48, lower ? 75 : 137), color: tint, size: 11);
      }
      _text(c, valid ? '贴合原睫' : '跨接两根', Offset(x, 190), color: tint, size: 14);
    }
  }

  @override
  bool shouldRepaint(_DiagramPainter old) =>
      old.style != style ||
      old.right != right ||
      old.figure != figure ||
      old.fontFamily != fontFamily;
}
