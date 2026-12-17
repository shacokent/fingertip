part of 'photo_makeup.dart';

List<Offset> _sample(List<Offset> points, int count, {double aspect = 1}) {
  if (points.length < 2 || count < 2) return points;
  final distance = <double>[0];
  for (var i = 1; i < points.length; i++) {
    final d = points[i] - points[i - 1];
    distance.add(distance.last + Offset(d.dx * aspect, d.dy).distance);
  }
  if (distance.last == 0) return List.filled(count, points.first);
  var segment = 1;
  return List.generate(count, (i) {
    final target = distance.last * i / (count - 1);
    while (segment < points.length - 1 && distance[segment] < target) {
      segment++;
    }
    final length = distance[segment] - distance[segment - 1];
    final t = length == 0 ? 0.0 : (target - distance[segment - 1]) / length;
    return Offset.lerp(points[segment - 1], points[segment], t)!;
  });
}

Offset _center(List<Offset> points) =>
    points.fold(Offset.zero, (sum, p) => sum + p) / points.length.toDouble();

class _Eye {
  _Eye(this.loop, this.brow, this.onRight, this.axis, this.aspect);
  final List<Offset> loop, brow;
  final bool onRight;
  final Offset axis;
  final double aspect;

  // Work in face coordinates. Screen-left is not the eye corner under roll.
  double _along(Offset p) => p.dx * axis.dx + p.dy * axis.dy / aspect;
  double _below(Offset p) => p.dy * axis.dx / aspect - p.dx * axis.dy;
  late final Offset center = _center(loop);
  late final int _left = _extreme(-1);
  late final int _right = _extreme(1);
  late final double width = _along(loop[_right]) - _along(loop[_left]);

  int _extreme(int sign) {
    var best = 0;
    for (var i = 1; i < loop.length; i++) {
      if (sign * _along(loop[i]) > sign * _along(loop[best])) best = i;
    }
    return best;
  }

  late final _lids = _split();
  late final double openness = _fade(
    (_below(_center(_lids.$2)) - _below(_center(_lids.$1))) /
        math.max(.00001, width),
    .02,
    .16,
  );
  List<Offset> arc({bool lower = false}) => lower ? _lids.$2 : _lids.$1;

  (List<Offset>, List<Offset>) _split() {
    if (_left == _right) return (loop, loop);
    List<Offset> walk(int direction) {
      final points = <Offset>[loop[_left]];
      var i = _left;
      while (i != _right) {
        i = (i + direction) % loop.length;
        points.add(loop[i]);
      }
      return points;
    }

    final forward = walk(1), backward = walk(-1);
    final forwardUpper = _below(_center(forward)) < _below(_center(backward));
    return forwardUpper ? (forward, backward) : (backward, forward);
  }

  Offset corner(bool outer) {
    final upper = arc();
    return onRight == outer ? upper.last : upper.first;
  }
}

List<_Eye> _eyes(MakeupFaceGeometry photo) {
  final a = photo.region('eyeA'), b = photo.region('eyeB');
  final browsA = photo.region('browA'), browsB = photo.region('browB');
  if (a.length < 2 || b.length < 2) return const [];
  final span = _center(b) - _center(a);
  final dir = _unit(Offset(span.dx * photo.aspect, span.dy));
  final axis = dir == Offset.zero
      ? const Offset(1, 0)
      : dir.dx < 0
      ? -dir
      : dir;
  return span.dx >= 0
      ? [
          _Eye(a, browsA, false, axis, photo.aspect),
          _Eye(b, browsB, true, axis, photo.aspect),
        ]
      : [
          _Eye(b, browsB, false, axis, photo.aspect),
          _Eye(a, browsA, true, axis, photo.aspect),
        ];
}

List<Offset> _controls(
  MakeupFaceGeometry photo,
  MakeupDesign design,
  MakeupPart part, [
  List<_Eye>? resolvedEyes,
]) {
  final eyes = resolvedEyes ?? _eyes(photo);
  final style = design.layer(part).style;
  final right = eyes.isEmpty ? const Offset(1, 0) : eyes.first.axis;
  final down = Offset(-right.dy, right.dx);
  Offset faceOffset(double eyeWidth, double along, double below) {
    final value = (right * along + down * below) * (eyeWidth * photo.aspect);
    return Offset(value.dx / photo.aspect, value.dy);
  }

  return switch (part) {
    MakeupPart.foundation || MakeupPart.powder => _sample([
      ...photo.region('outline'),
      photo.region('outline').first,
    ], 17).take(16).toList(),
    MakeupPart.lipstick => _sample([
      ...photo.region('outerLips'),
      photo.region('outerLips').first,
    ], 13).take(12).toList(),
    MakeupPart.eyeCorner => [for (final eye in eyes) eye.corner(style == 1)],
    MakeupPart.brows => [
      for (final eye in eyes)
        if (eye.brow.length >= 4)
          ..._sample([...eye.brow, eye.brow.first], 7).take(6),
    ],
    MakeupPart.lashes ||
    MakeupPart.liner ||
    MakeupPart.shadow ||
    MakeupPart.doubleLid => [
      for (final eye in eyes)
        ..._sample(
          eye.arc(lower: part == MakeupPart.lashes && style == 5),
          5,
          aspect: photo.aspect,
        ).asMap().entries.map((entry) {
          final t = math.sin(math.pi * entry.key / 4);
          final offset = switch (part) {
            MakeupPart.shadow => .12,
            MakeupPart.doubleLid => style == 1 ? .28 : .19,
            _ => 0.0,
          };
          return entry.value + faceOffset(eye.width, 0, -offset * t);
        }),
    ],
    MakeupPart.concealer ||
    MakeupPart.blush ||
    MakeupPart.contour ||
    MakeupPart.highlight => [
      for (final eye in eyes)
        eye.center +
            faceOffset(
              (eyes[0].width + eyes[1].width) * .5,
              (eye.onRight ? 1 : -1) * (part == MakeupPart.concealer ? 0 : .39),
              switch (part) {
                MakeupPart.concealer => .39,
                MakeupPart.blush => 1.04,
                MakeupPart.contour => 1.19,
                _ => .68,
              },
            ),
    ],
  };
}

List<Offset> makeupPoints(
  MakeupFaceGeometry photo,
  MakeupDesign design,
  MakeupPart part,
) => _adjustedPoints(_controls(photo, design, part), design, part);

List<Offset> _adjustedPoints(
  List<Offset> points,
  MakeupDesign design,
  MakeupPart part,
) {
  final offsets = design._points[part];
  if (offsets == null) return points;
  return [
    for (var i = 0; i < points.length; i++)
      points[i] + (offsets[i] ?? Offset.zero),
  ];
}

Path _curve(List<Offset> points, {bool closed = false}) {
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy);
  final size = points.length;
  Offset at(int i) => points[closed ? i % size : i.clamp(0, size - 1)];
  for (var i = 0; i < size - (closed ? 0 : 1); i++) {
    final a = at(i), b = at(i + 1);
    final controlA = a + (b - at(i - 1)) / 6;
    final controlB = b - (at(i + 2) - a) / 6;
    path.cubicTo(
      controlA.dx,
      controlA.dy,
      controlB.dx,
      controlB.dy,
      b.dx,
      b.dy,
    );
  }
  if (closed) path.close();
  return path;
}

Offset _unit(Offset vector) =>
    vector.distance > .0001 ? vector / vector.distance : Offset.zero;

double _fade(double value, double start, double end) {
  final t = ((value - start) / (end - start)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

void _softOval(
  Canvas canvas,
  Offset center,
  double rx,
  double ry,
  double angle,
  Color color,
  double opacity,
) {
  if (rx <= 0 || ry <= 0 || opacity <= 0) return;
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.rotate(angle);
  canvas.scale(rx, ry);
  final paint = Paint()
    ..shader = RadialGradient(
      colors: [
        color.withValues(alpha: opacity),
        color.withValues(alpha: opacity * .88),
        color.withValues(alpha: opacity * .51),
        color.withValues(alpha: opacity * .15),
        color.withValues(alpha: opacity * .035),
        color.withValues(alpha: 0),
      ],
      stops: const [0, .22, .50, .75, .89, 1],
    ).createShader(const Rect.fromLTWH(-1, -1, 2, 2));
  canvas.drawCircle(Offset.zero, 1, paint);
  paint.shader?.dispose();
  canvas.restore();
}

void _warpEye(
  Canvas canvas,
  Rect rect,
  MakeupPhoto photo,
  _Eye eye,
  Offset anchor,
  MakeupLayer effect,
) {
  final image = photo.image;
  final center = Offset(anchor.dx * image.width, anchor.dy * image.height);
  final width = eye.width * image.width;
  final radius = width * .47;
  if (radius < 3) return;
  final direction = (eye.onRight == (effect.style == 1) ? 1 : -1).toDouble();
  final source = <Offset>[], target = <Offset>[];
  final indices = <int>[];
  const grid = 12;
  for (var y = 0; y <= grid; y++) {
    for (var x = 0; x <= grid; x++) {
      final local = Offset(
        (x / grid * 2 - 1) * radius,
        (y / grid * 2 - 1) * radius,
      );
      final src = center + local;
      final envelope = (1 - local.distance / radius).clamp(0.0, 1.0);
      source.add(src);
      target.add(
        src +
            eye.axis *
                (direction * width * .10 * effect.amount * envelope * envelope),
      );
      if (x < grid && y < grid) {
        final a = y * (grid + 1) + x, b = a + grid + 1;
        indices.addAll([a, a + 1, b, b, a + 1, b + 1]);
      }
    }
  }
  final vertices = ui.Vertices(
    ui.VertexMode.triangles,
    target,
    textureCoordinates: source,
    indices: indices,
  );
  final shader = ui.ImageShader(
    image,
    TileMode.clamp,
    TileMode.clamp,
    Matrix4.identity().storage,
    filterQuality: FilterQuality.low,
  );
  canvas.save();
  canvas.translate(rect.left, rect.top);
  canvas.scale(rect.width / image.width, rect.height / image.height);
  canvas.drawVertices(vertices, BlendMode.src, Paint()..shader = shader);
  canvas.restore();
  vertices.dispose();
  shader.dispose();
}

void _drawLashes(
  Canvas canvas,
  List<Offset> controls,
  double width,
  _Eye eye,
  MakeupLayer effect,
) {
  final onRight = eye.onRight;
  final lower = effect.style == 5;
  final count = switch (effect.style) {
    2 => 13,
    3 => 31,
    5 => 16,
    6 => 18,
    7 => 24,
    8 => 19,
    9 => 26,
    _ => 22,
  };
  final metrics = _curve(controls).computeMetrics().iterator;
  if (!metrics.moveNext()) return;
  final curve = metrics.current;
  final outerDirection = onRight ? 1.0 : -1.0;
  // Tuck the upper lash fan down on a blink. Anchor each strand's variation
  // to its position on the lid, never to the current frame or screen pixels.
  final lift = lower ? 1.0 : .30 + .70 * eye.openness;
  final paint = Paint();
  for (var i = 1; i < count - 1; i++) {
    final index = onRight ? i : count - i - 1;
    final phase = math.sin(index * 2.4);
    final t = (i + phase * outerDirection * .19) / (count - 1);
    final location = curve.getTangentForOffset(curve.length * t);
    if (location == null) continue;
    final towardOuter = onRight ? t : 1 - t;
    if (effect.style == 7 && towardOuter < .48) continue;
    final mid = math.sin(t * math.pi);
    final length =
        width *
        lift *
        (.79 + .12 * phase + .09 * math.cos(index * .91)) *
        (.52 + .48 * _fade(towardOuter, 0, .32)) *
        (.55 + .45 * effect.amount) *
        switch (effect.style) {
          1 => .07 + .28 * math.pow(towardOuter, 1.5),
          2 => .10 + .19 * mid * (index.isEven ? 1 : .44),
          3 => .13 + .25 * mid,
          4 => .08 + .31 * mid * mid,
          5 => .07 + .09 * mid,
          6 => .11 + .25 * mid * (index % 3 == 0 ? .78 : 1),
          7 => .08 + .25 * math.pow(towardOuter, 1.6),
          8 => .11 + .25 * mid * (index % 3 == 1 ? 1 : .56),
          9 => .07 + .09 * mid,
          _ => .09 + .15 * mid,
        };
    final root = location.position;
    final tangent = location.vector;
    final lashDirection = Offset(tangent.dy, -tangent.dx) * (lower ? -1 : 1);
    final swept =
        (t - .5) * .48 + outerDirection * (.24 + .11 * math.sin(index * 1.53));
    final tip = root + (tangent * swept + lashDirection) * length;
    final middle =
        root + (tangent * swept * .19 + lashDirection * .58) * length;
    final thickness =
        width *
        switch (effect.style) {
          3 => .018,
          2 || 8 => .014,
          6 => .007,
          9 => .008,
          _ => .010,
        } *
        (.44 + effect.amount * .56);
    final normal = _unit(Offset(-(tip - root).dy, (tip - root).dx)) * thickness;
    final path = Path()
      ..moveTo(root.dx - normal.dx, root.dy - normal.dy)
      ..quadraticBezierTo(
        middle.dx - normal.dx * .58,
        middle.dy - normal.dy * .58,
        tip.dx,
        tip.dy,
      )
      ..quadraticBezierTo(
        middle.dx + normal.dx * .64,
        middle.dy + normal.dy * .64,
        root.dx + normal.dx,
        root.dy + normal.dy,
      )
      ..close();
    canvas.drawPath(
      path,
      paint
        ..color = effect.color.withValues(
          alpha:
              effect.amount *
              (lower ? .59 : .76) *
              (.55 + .45 * lift) *
              (.84 + .16 * phase) *
              (.50 + .50 * _fade(towardOuter, 0, .42)),
        ),
    );
  }
}

void paintMakeup(
  Canvas canvas,
  Rect photoRect,
  MakeupPhoto photo,
  MakeupDesign design,
) {
  final image = photo.image;
  final imageRect = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  canvas.save();
  canvas.clipRect(photoRect);
  canvas.drawImageRect(
    image,
    imageRect,
    photoRect,
    Paint()..filterQuality = FilterQuality.medium,
  );
  final corner = design.layer(MakeupPart.eyeCorner);
  if (corner.amount > 0) {
    final eyes = _eyes(photo);
    final anchors = makeupPoints(photo, design, MakeupPart.eyeCorner);
    for (var i = 0; i < eyes.length; i++) {
      _warpEye(canvas, photoRect, photo, eyes[i], anchors[i], corner);
    }
  }
  _paintCosmetics(canvas, photoRect, photo, design);
  canvas.restore();
}

/// Renders pigment only. A platform camera preview remains below the canvas.
/// Reflection is applied to all cosmetic geometry in one operation.
void paintLiveMakeup(
  Canvas canvas,
  Rect photoRect,
  MakeupFaceGeometry geometry,
  MakeupDesign design, {
  required bool mirrored,
}) {
  if (photoRect.isEmpty) return;
  canvas.save();
  canvas.clipRect(photoRect);
  if (mirrored) {
    canvas.translate(photoRect.left + photoRect.right, 0);
    canvas.scale(-1, 1);
  }
  _paintCosmetics(canvas, photoRect, geometry, design);
  canvas.restore();
}

void _paintCosmetics(
  Canvas canvas,
  Rect photoRect,
  MakeupFaceGeometry photo,
  MakeupDesign design,
) {
  if (MakeupPart.values.every((part) => design.layer(part).amount == 0)) return;
  MakeupLayer pigment(MakeupPart part) {
    final layer = design.layer(part);
    final tone = photo._tone;
    if (layer.amount == 0 || tone == null) return layer;
    final sample = tone.color;
    final luma = .2126 * sample.r + .7152 * sample.g + .0722 * sample.b;
    final base = HSLColor.fromColor(layer.color);
    final shift = ((luma - .62) * .57).clamp(-.23, .13) * tone.confidence;
    var color = base
        .withLightness((base.lightness + shift).clamp(.045, .94))
        .toColor();
    if (part == MakeupPart.foundation ||
        part == MakeupPart.concealer ||
        part == MakeupPart.powder) {
      color = Color.lerp(color, sample, .18 * tone.confidence)!;
    }
    return layer.copyWith(color: color);
  }

  Offset display(Offset p) => Offset(
    photoRect.left + p.dx * photoRect.width,
    photoRect.top + p.dy * photoRect.height,
  );
  final eyes = _eyes(photo);
  List<Offset> points(MakeupPart part) => _adjustedPoints(
    _controls(photo, design, part, eyes),
    design,
    part,
  ).map(display).toList();
  final faceWidth = photo.faceWidth * photoRect.width;
  final outline = photo.region('outline').map(display).toList();
  Path skinMask(List<Offset> boundary) {
    final face = _curve(boundary, closed: true);
    for (final region in ['eyeA', 'eyeB', 'browA', 'browB', 'outerLips']) {
      final hole = photo.region(region).map(display).toList();
      if (hole.length > 2) {
        face.addPath(_curve(hole, closed: true), Offset.zero);
      }
    }
    return face..fillType = PathFillType.evenOdd;
  }

  final eyeRoll = eyes.length == 2
      ? (display(eyes[1].center) - display(eyes[0].center)).direction
      : 0.0;
  final faceDown = Offset(-math.sin(eyeRoll), math.cos(eyeRoll));
  late final skin = skinMask(outline);
  for (final part in [
    MakeupPart.foundation,
    MakeupPart.concealer,
    MakeupPart.powder,
    MakeupPart.contour,
    MakeupPart.blush,
    MakeupPart.highlight,
  ]) {
    final layer = pigment(part);
    if (layer.amount == 0) continue;
    final anchors = points(part);
    if (part == MakeupPart.foundation || part == MakeupPart.powder) {
      final mask = skinMask(anchors);
      final bounds = mask.getBounds();
      canvas.save();
      canvas.clipPath(mask);
      final opacity =
          layer.amount * (part == MakeupPart.foundation ? .23 : .13);
      _softOval(
        canvas,
        bounds.center,
        bounds.width * .54,
        bounds.height * .59,
        eyeRoll,
        layer.color,
        opacity,
      );
      canvas.restore();
    } else {
      canvas.save();
      canvas.clipPath(skin);
      final (width, height, opacity) = switch (part) {
        MakeupPart.concealer => (.16, .075, .24),
        MakeupPart.contour => (.20, .085, .28),
        MakeupPart.blush => (.21, .135, .34),
        _ => (.135, .054, .25),
      };
      for (var i = 0; i < anchors.length; i++) {
        final angle = eyeRoll + (i == 0 ? .29 : -.29);
        // Scale the far cheek down with its measured eye during a turn.
        final sideScale =
            (2 *
                    eyes[i].width /
                    math.max(.0001, eyes.first.width + eyes.last.width))
                .clamp(.68, 1.10);
        _softOval(
          canvas,
          anchors[i],
          faceWidth * width * sideScale,
          faceWidth * height,
          angle,
          layer.color,
          opacity * layer.amount,
        );
        if (part == MakeupPart.blush) {
          // Sweep a translucent second wash up along the cheekbone.
          final sweep = eyeRoll + (i == 0 ? .54 : -.54);
          final outward =
              Offset(math.cos(sweep), math.sin(sweep)) * (i == 0 ? -1 : 1);
          _softOval(
            canvas,
            anchors[i] + outward * (faceWidth * .065 * sideScale),
            faceWidth * .185 * sideScale,
            faceWidth * .073,
            sweep,
            layer.color,
            layer.amount * .14,
          );
        }
      }
      canvas.restore();
    }
  }

  final brows = pigment(MakeupPart.brows);
  if (brows.amount > 0) {
    final anchors = points(MakeupPart.brows);
    for (var i = 0; i + 6 <= anchors.length; i += 6) {
      canvas.drawPath(
        _curve(anchors.sublist(i, i + 6), closed: true),
        Paint()
          ..color = brows.color.withValues(alpha: .37 * brows.amount)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            math.max(.25, faceWidth * .003),
          ),
      );
    }
  }

  for (final part in [
    MakeupPart.shadow,
    MakeupPart.doubleLid,
    MakeupPart.liner,
    MakeupPart.lashes,
  ]) {
    final layer = pigment(part);
    if (layer.amount == 0) continue;
    final anchors = points(part);
    for (var i = 0; i < eyes.length; i++) {
      final eye = eyes[i];
      final width = eye.width * photoRect.width;
      final arc = anchors.sublist(i * 5, i * 5 + 5);
      if (width < 3) continue;
      if (part == MakeupPart.lashes) {
        _drawLashes(canvas, arc, width, eye, layer);
      } else if (part == MakeupPart.shadow) {
        canvas.save();
        canvas.clipPath(skin);
        for (var j = 0; j < arc.length; j++) {
          final outward = eye.onRight ? j : arc.length - 1 - j;
          final intensity = switch (outward) {
            0 => .042,
            1 => .145,
            2 => .215,
            3 => layer.style == 1 ? .34 : .225,
            _ => layer.style == 1 ? .16 : .09,
          };
          final tangent = arc[math.min(j + 1, 4)] - arc[math.max(j - 1, 0)];
          _softOval(
            canvas,
            arc[j] - faceDown * (width * (.045 + .047 * (1 - eye.openness))),
            width * (outward == 0 || outward == 4 ? .225 : .36),
            width * (outward == 0 || outward == 4 ? .13 : .217),
            tangent.direction,
            layer.color,
            layer.amount * intensity,
          );
        }
        if (layer.style == 2) {
          _softOval(
            canvas,
            arc[2] - faceDown * (width * .045),
            width * .21,
            width * .10,
            eyeRoll,
            const Color(0xffecd1b6),
            layer.amount * .18,
          );
        }
        canvas.restore();
      } else {
        final isFold = part == MakeupPart.doubleLid;
        final stroke = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = math.max(
            .48,
            width * (isFold ? .015 : .018 + layer.amount * .024),
          )
          ..color = layer.color.withValues(
            alpha: layer.amount * (isFold ? .58 : .89),
          );
        if (isFold) {
          stroke.maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            math.max(.3, width * .013),
          );
          final fold = _curve(arc);
          final shader = LinearGradient(
            colors: [
              stroke.color.withValues(alpha: 0),
              stroke.color,
              stroke.color.withValues(alpha: 0),
            ],
            stops: const [0, .50, 1],
          ).createShader(fold.getBounds().inflate(.5));
          canvas.drawPath(fold, stroke..shader = shader);
          shader.dispose();
        } else {
          final path = _curve(arc);
          final outer = eye.onRight ? arc.last : arc.first;
          final inner = eye.onRight ? arc.first : arc.last;
          final ink = ui.Gradient.linear(
            inner,
            outer,
            [
              stroke.color.withValues(alpha: 0),
              stroke.color.withValues(alpha: stroke.color.a * .56),
              stroke.color,
              stroke.color.withValues(alpha: stroke.color.a * .84),
            ],
            const [0, .25, .68, 1],
          );
          canvas.drawPath(path, stroke..shader = ink);
          ink.dispose();
          if (layer.style != 0) {
            final tip =
                outer +
                Offset(math.cos(eyeRoll), math.sin(eyeRoll)) *
                    (width * (eye.onRight ? 1 : -1) * .24 * layer.amount) -
                faceDown *
                    (width * (layer.style == 1 ? .13 : .05) * layer.amount);
            final start = outer - faceDown * (stroke.strokeWidth * .47);
            final end = outer + faceDown * (stroke.strokeWidth * .53);
            final wing = Path()
              ..moveTo(start.dx, start.dy)
              ..lineTo(tip.dx, tip.dy)
              ..lineTo(end.dx, end.dy)
              ..close();
            canvas.drawPath(wing, Paint()..color = stroke.color);
          }
        }
      }
    }
  }

  final lipstick = pigment(MakeupPart.lipstick);
  if (lipstick.amount > 0) {
    _drawLipstick(
      canvas,
      _lipContour(photo, design).map(display).toList(),
      photo.region('innerLips').map(display).toList(),
      Offset(math.cos(eyeRoll), math.sin(eyeRoll)),
      lipstick,
      photo._tone?.color,
    );
  }
}

// Keep the measured corners and cupid's bow between the editor's 12 handles.
// Interpolate manual corrections along the same closed arc as _controls.
List<Offset> _lipContour(MakeupFaceGeometry photo, MakeupDesign design) {
  final contour = photo.region('outerLips');
  final deltas = design._points[MakeupPart.lipstick];
  if (deltas == null || contour.length < 3) return contour;
  const count = 12;
  final lengths = <double>[0];
  for (var i = 0; i < contour.length; i++) {
    lengths.add(
      lengths.last + (contour[i] - contour[(i + 1) % contour.length]).distance,
    );
  }
  if (lengths.last <= 0) return contour;
  final edited = <Offset>[];
  for (var i = 0; i < contour.length; i++) {
    final start = lengths[i] * count / lengths.last;
    final end = lengths[i + 1] * count / lengths.last;
    final index = start.floor();
    final delta = Offset.lerp(
      deltas[index % count] ?? Offset.zero,
      deltas[(index + 1) % count] ?? Offset.zero,
      start - index,
    )!;
    edited.add(contour[i] + delta);
    for (var j = index + 1; j < end; j++) {
      final adjustment = deltas[j];
      if (adjustment != null && j - start > .01 && end - j > .01) {
        edited.add(
          Offset.lerp(
                contour[i],
                contour[(i + 1) % contour.length],
                (j - start) / (end - start),
              )! +
              adjustment,
        );
      }
    }
  }
  return edited;
}

// Independent strips keep the mouth and teeth transparent even at small
// apertures. Geometry is computed from landmarks only, never a camera readback.
const _lipColumns = 33;
const _lipRows = [0.0, .13, .31, .49, .63, .77, .91, 1.0];
// Reuse the triangle order and keep the per-frame buffers packed.
final _lipIndices = () {
  final indices = <int>[];
  for (var side = 0; side < 2; side++) {
    for (var col = 0; col < _lipColumns - 1; col++) {
      for (var row = 0; row < _lipRows.length - 1; row++) {
        final a = (side * _lipColumns + col) * _lipRows.length + row;
        final b = a + _lipRows.length;
        indices.addAll([a, a + 1, b, b, a + 1, b + 1]);
      }
    }
  }
  return ByteData(indices.length * 2).buffer.asUint16List()..setAll(0, indices);
}();

(double, double)? _crossSection(List<Offset> ring, double x) {
  var top = double.infinity, bottom = double.negativeInfinity;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    if ((a.dx > x) == (b.dx > x)) continue;
    final y = a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx);
    top = math.min(top, y);
    bottom = math.max(bottom, y);
  }
  return top <= bottom ? (top, bottom) : null;
}

void _drawLipstick(
  Canvas canvas,
  List<Offset> outline,
  List<Offset> opening,
  Offset faceRight,
  MakeupLayer layer,
  Color? skin,
) {
  if (outline.length < 3) return;
  double dot(Offset p, Offset axis) => p.dx * axis.dx + p.dy * axis.dy;
  final left = outline.reduce(
    (a, b) => dot(a, faceRight) < dot(b, faceRight) ? a : b,
  );
  final right = outline.reduce(
    (a, b) => dot(a, faceRight) > dot(b, faceRight) ? a : b,
  );
  final width = (right - left).distance;
  if (width < 2) return;
  final across = (right - left) / width, down = Offset(-across.dy, across.dx);
  Offset local(Offset p) => Offset(dot(p - left, across), dot(p - left, down));
  final outer = outline.map(local).toList();
  final inner = opening.map(local).toList();
  // Vision may only measure the central portion of a closed mouth. Extend
  // the wet seam gently to both corners without extending the opening.
  final first = inner.isEmpty
      ? null
      : inner.reduce((a, b) => a.dx < b.dx ? a : b);
  final last = inner.isEmpty
      ? null
      : inner.reduce((a, b) => a.dx > b.dx ? a : b);
  double seamAt(double x, double fallback) {
    if (first != null && x < first.dx) return first.dy * x / first.dx;
    if (last != null && x >= last.dx && last.dx < width) {
      return last.dy * (width - x) / (width - last.dx);
    }
    return fallback;
  }

  final light = skin == null ? 1.0 : .60 + .40 * skin.g;
  final (band, shine) = switch (layer.style) {
    1 => (.32, .36),
    3 => (.50, .19),
    4 => (.21, .59),
    5 => (.35, .22),
    _ => (1.0, 0.0),
  };
  final upper = Color.lerp(layer.color, const Color(0xff1d080e), .115)!;
  final lower = layer.color;
  final gloss = Color.lerp(lower, const Color(0xffffe6d9), .80)!;
  const count = _lipColumns * 2;
  final size = count * _lipRows.length;
  final vertices = Float32List(size * 2);
  final colors = Int32List(size);
  final upperRgb = upper.toARGB32() & 0xffffff;
  final lowerRgb = lower.toARGB32() & 0xffffff;
  for (var col = 0; col < _lipColumns; col++) {
    final t = col / (_lipColumns - 1);
    final x = t * width;
    final (top, bottom) = _crossSection(outer, x) ?? (0.0, 0.0);
    final seam = seamAt(x, top + (bottom - top) * .44);
    final (a, b) = _crossSection(inner, x) ?? (seam, seam);
    final corners = _fade(math.min(t, 1 - t), 0, .21);
    final strength = layer.amount * corners;
    for (var side = 0; side < 2; side++) {
      final start = side == 0 ? top : bottom;
      final stop = (side == 0 ? a : b).clamp(top, bottom);
      for (var row = 0; row < _lipRows.length; row++) {
        final u = _lipRows[row];
        final i = (side * _lipColumns + col) * _lipRows.length + row;
        vertices[i * 2] = x;
        vertices[i * 2 + 1] = start + (stop - start) * u;
        // Pigment recedes at the lip line, corners and wet contact seam.
        // Keep local contrast and original lip texture even at full strength.
        final coverage = layer.style == 2
            ? .65 *
                  _fade(u, 0, .72) *
                  (.45 + .55 * _fade(math.min(t, 1 - t), .12, .42))
            : .59 * _fade(u, 0, .31);
        final alpha = strength * coverage * (1 - _fade(u, .78, 1));
        var rgb = side == 0 ? upperRgb : lowerRgb;
        if (side == 1 && shine > 0 && alpha > 0) {
          final dx = (t - .435) / .265, dy = (u - .49) / band;
          var reflection = 1 - _fade(dx * dx + dy * dy, 0, 1);
          if (layer.style == 4) {
            final sx = (t - .68) / .093, sy = (u - .56) / .19;
            reflection += .57 * (1 - _fade(sx * sx + sy * sy, 0, 1));
          }
          if (reflection > 0) {
            rgb =
                Color.lerp(
                  lower,
                  gloss,
                  reflection * shine * light,
                )!.toARGB32() &
                0xffffff;
          }
        }
        colors[i] = (alpha * 255).round() << 24 | rgb;
      }
    }
  }

  canvas.save();
  canvas.translate(left.dx, left.dy);
  canvas.rotate(across.direction);
  final mask = _curve(outer, closed: true);
  canvas.clipPath(mask);
  if (inner.length >= 3) {
    final gap = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(mask.getBounds().inflate(1))
      ..addPath(_curve(inner, closed: true), Offset.zero);
    canvas.clipPath(gap);
  }
  final strips = ui.Vertices.raw(
    ui.VertexMode.triangles,
    vertices,
    colors: colors,
    indices: _lipIndices,
  );
  canvas.drawVertices(strips, BlendMode.dst, Paint());
  strips.dispose();
  if (layer.style == 5) {
    final sparkle = Paint()
      ..color = gloss.withValues(alpha: layer.amount * .49 * light);
    // Place each fleck on its own lip, so opening the mouth cannot pull
    // glitter onto the teeth. Coordinates stay constant across frames.
    for (final (col, row, radius) in const [
      (7, 3, .006),
      (10, 5, .010),
      (13, 2, .008),
      (16, 4, .006),
      (20, 3, .010),
      (23, 5, .007),
      (26, 3, .008),
      (39, 4, .008),
      (42, 2, .010),
      (45, 4, .007),
      (48, 3, .012),
      (51, 5, .008),
      (54, 3, .011),
      (57, 4, .008),
    ]) {
      final index = col * _lipRows.length;
      final height =
          (vertices[2 * index + 1] -
                  vertices[2 * (index + _lipRows.length - 1) + 1])
              .abs();
      final p = 2 * (index + row);
      canvas.drawCircle(
        Offset(vertices[p], vertices[p + 1]),
        math.min(width * radius, height * .13),
        sparkle,
      );
    }
  }
  canvas.restore();
}
