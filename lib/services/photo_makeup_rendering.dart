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
    MakeupPart.lashes => [
      for (final eye in eyes)
        if (design.lash(eye.onRight).style == 5)
          ..._sample(eye.arc(lower: true), 5, aspect: photo.aspect)
        else if (photo is MakeupPhoto && photo._upperLashes.length == 10)
          ...photo._upperLashes.skip(eye.onRight ? 5 : 0).take(5)
        else
          ..._sample(eye.arc(), 5, aspect: photo.aspect),
    ],
    MakeupPart.liner || MakeupPart.shadow || MakeupPart.doubleLid => [
      for (final eye in eyes)
        ..._sample(eye.arc(), 5, aspect: photo.aspect).asMap().entries.map((
          entry,
        ) {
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
      points[i] + (offsets[design._pointKey(part, i)] ?? Offset.zero),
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

// Six-point Vision contours can cut across the edge of a curved lid. Inspect
// two small patches once at photo import, never during dragging or live
// preview. Only an edge darker than adjacent skin across several neighbours
// can pull an upper lash root down. Flat, dark and closed eyes keep the fit.
Future<List<Offset>> _fitSparseLashes(
  ui.Image image,
  MakeupFaceGeometry face,
) async {
  final eyes = _eyes(face);
  if (eyes.length != 2 || eyes.any((e) => e.width * image.width < 35)) {
    return const [];
  }
  const tile = 144, span = 108.0;
  final dimensions = Offset(image.width.toDouble(), image.height.toDouble());
  Offset pixel(Offset p) => Offset(p.dx * dimensions.dx, p.dy * dimensions.dy);
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  for (final (i, eye) in eyes.indexed) {
    final center = pixel(eye.center);
    c.save();
    c.translate(i * tile + tile * .5, tile * .5);
    c.clipRect(const Rect.fromLTWH(-72, -72, 144, 144));
    c.scale(span / (eye.width * image.width));
    c.rotate(-eye.axis.direction);
    c.translate(-center.dx, -center.dy);
    c.drawImage(image, Offset.zero, Paint()..filterQuality = FilterQuality.low);
    c.restore();
  }
  final picture = recorder.endRecording();
  ui.Image? patches;
  try {
    patches = await picture.toImage(tile * 2, tile);
    final data = await patches.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return const [];
    double green(Offset p, int offset) {
      final row = p.dy.round() + offset;
      if (row < 0 || row >= tile) return double.nan;
      final i = p.dx.round() + row * (tile * 2);
      final j = i * 4;
      if (j < 0 || j + 3 >= data.lengthInBytes || data.getUint8(j + 3) != 255) {
        return double.nan;
      }
      return data.getUint8(j + 1).toDouble();
    }

    final output = <Offset>[];
    for (final (i, eye) in eyes.indexed) {
      final line = _sample(eye.arc(), 5, aspect: face.aspect);
      final pixelScale = span / (eye.width * image.width);
      final down = Offset(-eye.axis.dy, eye.axis.dx);
      Offset local(Offset n) {
        final p = (pixel(n) - pixel(eye.center)) * pixelScale;
        return Offset(
          i * tile + 72 + p.dx * eye.axis.dx + p.dy * eye.axis.dy,
          72 + p.dx * down.dx + p.dy * down.dy,
        );
      }

      for (var k = 0; k < 5; k++) {
        final positions = [
          for (int d = -3; d <= 3; d++)
            if (k * 12 + d >= 0 && k * 12 + d <= 48)
              local(_lashRoot(line, (k * 12 + d) / 48).$1),
        ];
        var best = 0, score = 17.0;
        // Bound movement to 7.4% of the eye width. The lid rim darkens
        // abruptly, unlike the slow changes from a crease or eyeshadow.
        if (eye.openness > .48) {
          for (var y = 0; y <= 8; y++) {
            double confidence = 0;
            for (final p in positions) {
              final upper = green(p, y - 4);
              final lower = green(p, y);
              if (upper > 35 && upper < 245 && lower.isFinite) {
                confidence += (upper - lower).clamp(0.0, 75.0);
              }
            }
            confidence = confidence / positions.length - y * 1.35;
            if (confidence > score) {
              score = confidence;
              best = y;
            }
          }
        }
        output.add(
          line[k] +
              Offset(down.dx, down.dy * face.aspect) *
                  (best * eye.width / span),
        );
      }
    }
    return output;
  } catch (_) {
    return const [];
  } finally {
    patches?.dispose();
    picture.dispose();
  }
}

// Evaluate the same spline as _curve directly. Subpixel paths flattened by
// PathMetrics yield discontinuous tangents on small eyes in a live preview.
(Offset, Offset) _lashRoot(List<Offset> points, double position) {
  final f = position * 4;
  final segment = f.floor().clamp(0, 3);
  final t = f - segment;
  final s = 1 - t;
  final a = points[segment], b = points[segment + 1];
  final u = a + (b - points[math.max(0, segment - 1)]) / 6;
  final v = b - (points[math.min(4, segment + 2)] - a) / 6;
  final root =
      a * (s * s * s) +
      u * (3 * t * s * s) +
      v * (3 * t * t * s) +
      b * (t * t * t);
  final tangent = _unit(
    (u - a) * (s * s) + (v - u) * (2 * s * t) + (b - v) * (t * t),
  );
  return (root, tangent);
}

/// Render a five-point lid in display coordinates. Positions run left to
/// right on screen. The style map always runs from the nose to the temple.
/// Photo, live preview and swatches use this same deterministic strand layout.
void paintLashLine(
  Canvas canvas,
  List<Offset> controls, {
  required bool right,
  required MakeupLayer effect,
  double openness = 1,
  Offset? faceAxis,
  double? eyeWidth,
  bool swatch = false,
}) {
  if (controls.length != 5 || effect.amount <= 0) return;
  final baseline = controls.last - controls.first;
  final width = eyeWidth ?? baseline.distance;
  if (width < 1 || !width.isFinite) return;
  final axis = faceAxis ?? _unit(baseline);
  final style = effect.style;
  final map = LashMapSpec.forStyle(style);
  final zones = map.lengths;
  final lower = style == 5;
  final side = right ? 1.0 : -1.0;
  // Keep the shafts attached to the lid during closure. Lift and visibility
  // change separately so that a partial blink doesn't erase a whole strip.
  final lift = lower ? 1.0 : .23 + .77 * openness;
  final curl = effect.curl;
  final curlFactor = switch (map.curl) {
    'J' => .75,
    'B' => .81,
    'CC' => 1.1,
    'D' => 1.17,
    _ => 1.0,
  };
  final density = effect.amount.clamp(0.0, 1.0);
  final scale =
      width *
      lift *
      effect.length *
      curlFactor *
      (.47 + .53 * curl) *
      (.78 + .22 * density) *
      (swatch ? .0295 : .026);
  final (count, weight) = switch (style) {
    0 => (32, .007),
    1 => (30, .008),
    2 => (20, .010),
    3 => (25, .008),
    4 => (30, .0075),
    5 => (22, .006),
    6 => (26, .006),
    7 => (36, .008),
    8 => (18, .0085),
    9 => (31, .006),
    10 => (32, .0075),
    11 => (17, .0065),
    12 => (32, .0075),
    _ => (15, .008),
  };
  final radius = width * weight * (.68 + .32 * density) * (swatch ? 1.55 : 1.0);
  final alpha = density * (lower ? .7 : .9) * (.46 + .54 * lift);
  final paint = Paint();
  final path = Path();

  // A tapered curved ribbon. The centreline leaves the lash bed with a
  // short root, bending outward toward a fine, slightly lifted tip.
  void strand(
    Offset root,
    Offset tangent,
    Offset normal,
    double length,
    double lean,
    double thickness,
    double opacity,
  ) {
    if (length <= 0 || opacity <= 0) return;
    final vector = normal + tangent * lean;
    final tip = root + vector * length;
    final bend = .13 - .21 * (curl - 1);
    final middle =
        root +
        (normal * (.4 + .17 * curl) + tangent * (lean * bend - side * .035)) *
            length;
    final half = tangent * thickness;
    final a = root - half, b = root + half;
    final inner = middle - half * .63, outer = middle + half * .63;
    path
      ..reset()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(inner.dx, inner.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(outer.dx, outer.dy, b.dx, b.dy)
      ..close();
    paint.color = effect.color.withValues(alpha: opacity.clamp(0.0, 1.0));
    canvas.drawPath(path, paint);
  }

  for (int i = 0; i < count; i++) {
    // Index-based variation is stable across frames and device scales.
    final phase = math.sin(2.41 * i + .73);
    final j = math.cos(i * 1.324 + .28 * phase);
    final scatter = math.sin(i * 5.33 + 2.2 * j + .9);
    final u = .126 + .832 * (i + .5 + .19 * phase + .135 * scatter) / count;
    final zone = (u * zones.length).floor();
    if (zones[zone] == 0) continue;
    // Interpolate across non-empty zones but never fill an intentionally
    // bare region such as the inner half of a half-length style.
    final q = (u * zones.length - .5).clamp(0.0, zones.length - 1.0);
    final a = zones[q.floor()], b = zones[q.ceil()];
    final nominal = a == 0 || b == 0
        ? zones[zone].toDouble()
        : a + (b - a) * (q - q.floor());
    final (base, tangent) = _lashRoot(controls, right ? u : 1 - u);
    // The outer lid can drop sharply at the canthus. Follow that drop at
    // the root but ease the shaft back toward face-up before adding sweep.
    // Otherwise the last pointed tuft combines both angles and lies flat.
    final tail = _fade(u, .70, .93);
    final follow = .48 - .26 * tail;
    final along = _unit(tangent * follow + axis * (1 - follow));
    final normal = Offset(along.dy, -along.dx) * (lower ? -1 : 1);
    final root = base - normal * (lower ? 0.0 : width * .012);
    final start = style == 7
        ? .50
        : lower
        ? .16
        : .115;
    final fade =
        (.12 + .88 * _fade(u, start, start + .205)) *
        (1.0 - .38 * _fade(u, lower ? .73 : .87, lower ? .85 : .98));
    final direction = switch (style) {
      1 || 7 => .24 + .36 * u,
      4 => .02,
      10 => .09 + .08 * u,
      5 || 9 => .06,
      _ => .16,
    };
    final splay = (u - .50) * .52 + direction + .105 * j + .058 * scatter;
    final lean = side * (splay * (1 - .23 * tail) + effect.sweep);
    final rhythm = .87 + .088 * phase + .074 * j + .063 * scatter;
    final height = scale * nominal * rhythm * (.56 + .44 * fade);
    final opacity = alpha * fade * (.91 + .09 * phase);
    final w = radius * (.9 + .12 * j + .12 * scatter);
    if (!swatch && !lower) {
      strand(
        root - normal * w,
        along,
        normal,
        height * .42,
        lean * .61,
        w * 1.7,
        opacity * .29,
      );
    }
    // Each family gets its own attachment pattern. The differences remain
    // visible at 1x, while zoom reveals individual shafts within each tuft.
    final bundle = map.bundle == LashBundle.mixed
        ? (i.isEven ? LashBundle.spike : LashBundle.fan)
        : map.bundle;
    final filler = style == 2 && i.isOdd;
    if (bundle == LashBundle.spike && !filler) {
      final heightScale = style == 8 ? 1.0 : 1.14;
      final h = height * heightScale;
      for (final direction in [-1.0, 1.0]) {
        final spread = direction * width * (style == 8 ? .008 : .013);
        strand(
          root + tangent * spread,
          along,
          normal,
          .87 * h,
          lean - spread / math.max(.1, h),
          w * .72,
          opacity * .75,
        );
      }
      strand(root, along, normal, h, lean, w, opacity);
    } else if (bundle == LashBundle.fan) {
      final spread = style == 3 ? .105 : .22;
      final h = height * (style == 13 ? .65 : 1.0);
      strand(
        root,
        along,
        normal,
        h * .84,
        lean - spread,
        w * .70,
        opacity * .73,
      );
      strand(
        root,
        along,
        normal,
        h * .91,
        lean + spread,
        w * .68,
        opacity * .69,
      );
      strand(root, along, normal, h, lean, w, opacity);
    } else {
      final cross = bundle == LashBundle.cross
          ? .18 * (i.isEven ? 1 : -1)
          : 0.0;
      final h =
          height *
          (filler
              ? .58
              : style == 6 && i.isEven
              ? .68
              : 1.0);
      strand(root, along, normal, h, lean + cross, w, opacity);
      if (!lower && (i.isEven || filler) && style != 9) {
        strand(
          root + tangent * (width * .009 * side),
          along,
          normal,
          h * .67,
          lean + .12 * side * phase,
          w * .58,
          opacity * .6,
        );
      }
    }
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
  // Mirror geometry with the camera, but keep a saved one-eye recipe on
  // the side of the preview that was chosen by the user.
  if (mirrored && design.hasSplitLashes) {
    design = design
        .setLash(false, design.lash(true))
        .setLash(true, design.lash(false));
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
  if (design.lash(true).amount == 0 &&
      MakeupPart.values.every((part) => design.layer(part).amount == 0)) {
    return;
  }
  MakeupLayer pigment(MakeupPart part, {bool right = false}) {
    final layer = part == MakeupPart.lashes
        ? design.lash(right)
        : design.layer(part);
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
    final first = pigment(part);
    final second = part == MakeupPart.lashes && design.hasSplitLashes
        ? pigment(part, right: true)
        : first;
    if (first.amount == 0 && second.amount == 0) continue;
    final anchors = points(part);
    for (var i = 0; i < eyes.length; i++) {
      final eye = eyes[i];
      final layer = eye.onRight ? second : first;
      if (layer.amount == 0) continue;
      final width = eye.width * photoRect.width;
      final arc = anchors.sublist(i * 5, i * 5 + 5);
      if (width < 3) continue;
      if (part == MakeupPart.lashes) {
        // Match the optical softness of small source eyes once per lid. The
        // radius uses source pixels, so zoom and export agree. A sharp high-
        // resolution eye or a live camera feed never needs this layer.
        final sourceWidth = photo is MakeupPhoto
            ? eye.width * photo.image.width
            : 0.0;
        // Below 35 source pixels the shaft is already subpixel at the
        // root. Further filtering there would erase the sparse styles.
        final blur = sourceWidth > 0
            ? width /
                  sourceWidth *
                  .34 *
                  _fade(sourceWidth, 35, 50) *
                  (1 - _fade(sourceWidth, 50, 125))
            : 0.0;
        if (blur > 0) {
          final bounds = (Path()..addPolygon(arc, false)).getBounds().inflate(
            width * 1.65,
          );
          canvas.saveLayer(
            bounds,
            Paint()
              ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          );
        }
        paintLashLine(
          canvas,
          arc,
          right: eye.onRight,
          effect: layer,
          openness: eye.openness,
          faceAxis: eye.axis,
          eyeWidth: width,
        );
        if (blur > 0) canvas.restore();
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
