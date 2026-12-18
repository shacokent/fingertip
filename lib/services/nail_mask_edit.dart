import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/nail_models.dart';
import 'nail_photo_edge_snap.dart';
import 'nail_segmentation.dart';
import 'nail_photo_refinement.dart';
import 'probability_contour.dart';

/// Only evaluate distances in the narrow band affected by the sliders.
/// An early binary threshold would erase the fitted subpixel edge as soon as
/// the user touches a control, even when it returns to its neutral value.
NailRegion tuneMask(
  NailRegion original, {
  required double expansion,
  required double feather,
}) {
  if (!expansion.isFinite || !feather.isFinite) {
    throw ArgumentError('Invalid edge controls.');
  }
  final amount = expansion.clamp(-5.0, 5.0);
  final softness = feather.clamp(.15, 5.0);
  if (amount.abs() < 1e-8 && (softness - .35).abs() < 1e-8) return original;
  final width = original.maskWidth, height = original.maskHeight;
  final contours = nailMaskContours(original);
  if (contours.isEmpty) return original;
  final transition = math.sqrt(1 + softness * softness - .35 * .35);
  final band = amount.abs() + transition * .5 + 1;
  final distances = Float32List(width * height)
    ..fillRange(0, width * height, band * band);
  for (final path in contours) {
    for (var i = 0; i < path.length; i++) {
      final a = path[i], b = path[(i + 1) % path.length];
      final d = b - a, length2 = d.distanceSquared;
      if (length2 < 1e-12) continue;
      final left = math.max(0, (math.min(a.dx, b.dx) - band).floor());
      final right = math.min(width, (math.max(a.dx, b.dx) + band).ceil());
      final top = math.max(0, (math.min(a.dy, b.dy) - band).floor());
      final bottom = math.min(height, (math.max(a.dy, b.dy) + band).ceil());
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final dx = x + .5 - a.dx, dy = y + .5 - a.dy;
          final t = ((dx * d.dx + dy * d.dy) / length2).clamp(0.0, 1.0);
          final ox = dx - t * d.dx, oy = dy - t * d.dy;
          final index = y * width + x;
          distances[index] = math.min(distances[index], ox * ox + oy * oy);
        }
      }
    }
  }
  final rgba = Uint8List(original.maskRgba.length);
  for (var i = 0; i < distances.length; i++) {
    final j = i * 4;
    final sign = original.maskRgba[j + 3] >= 128 ? 1 : -1;
    final t = ((sign * math.sqrt(distances[i]) + amount) / transition + .5)
        .clamp(0.0, 1.0);
    final alpha = (t * 255).round();
    rgba[j] = rgba[j + 1] = rgba[j + 2] = rgba[j + 3] = alpha;
  }
  return original.copyWith(maskRgba: rgba);
}

/// Local UV points, clockwise from the nail tip. They follow the actual mask
/// rather than forcing every manually corrected nail into the same ellipse.
List<Offset> contourFromMask(
  NailRegion region, {
  int points = 8,
  List<List<Offset>>? paths,
}) {
  if (points < 4 || points > 32) throw ArgumentError.value(points, 'points');
  final w = region.maskWidth, h = region.maskHeight;
  var weight = 0.0, sx = 0.0, sy = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final a = region.maskRgba[(y * w + x) * 4 + 3] / 255;
      weight += a;
      sx += (x + .5) / w * a;
      sy += (y + .5) / h * a;
    }
  }
  final center = weight > 0
      ? Offset(sx / weight, sy / weight)
      : const Offset(.5, .5);
  final outlines = paths ?? nailMaskContours(region);
  double cross(Offset p, Offset q) => p.dx * q.dy - p.dy * q.dx;
  return List.generate(points, (index) {
    final angle = -math.pi / 2 + index * math.pi * 2 / points;
    final direction = Offset(math.cos(angle), math.sin(angle));
    final ray = Offset(direction.dx * w, direction.dy * h);
    final origin = Offset(center.dx * w, center.dy * h);
    var reach = 0.0;
    for (final path in outlines) {
      for (var i = 0; i < path.length; i++) {
        final a = path[i], segment = path[(i + 1) % path.length] - a;
        final det = cross(ray, segment);
        if (det.abs() < 1e-10) continue;
        final u = cross(a - origin, ray) / det;
        if (u < 0 || u > 1) continue;
        reach = math.max(reach, cross(a - origin, segment) / det);
      }
    }
    var edge = center + direction * reach;
    if (reach < .02) {
      edge = center + Offset(direction.dx * .42, direction.dy * .45);
    }
    return Offset(edge.dx.clamp(.005, .995), edge.dy.clamp(.005, .995));
  });
}

NailRegion applyContour(
  NailRegion original,
  List<Offset> normalizedPoints, {
  double expansion = 0,
  double feather = .35,
}) {
  if (normalizedPoints.length < 4 ||
      normalizedPoints.length > 32 ||
      normalizedPoints.any((p) => !p.dx.isFinite || !p.dy.isFinite)) {
    throw ArgumentError('A nail contour needs 4–32 finite control points.');
  }
  final controls = normalizedPoints
      .map((p) => Offset(p.dx.clamp(0.0, 1.0), p.dy.clamp(0.0, 1.0)))
      .toList();
  final curve = <Offset>[];
  for (var index = 0; index < controls.length; index++) {
    final count = controls.length;
    final p0 = controls[(index + count - 1) % count];
    final p1 = controls[index], p2 = controls[(index + 1) % count];
    final p3 = controls[(index + 2) % count];
    for (var step = 0; step < 16; step++) {
      final t = step / 16, t2 = t * t, t3 = t2 * t;
      final p =
          (p1 * 2 +
              (p2 - p0) * t +
              (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 +
              (p0 * -1 + p1 * 3 - p2 * 3 + p3) * t3) *
          .5;
      curve.add(Offset(p.dx.clamp(0.0, 1.0), p.dy.clamp(0.0, 1.0)));
    }
  }
  final rgba = rasterizeNailPaths(
    [curve],
    original.maskWidth,
    original.maskHeight,
  );
  if (!rgba.contains(255)) return original;
  return tuneMask(
    original.copyWith(maskRgba: rgba),
    expansion: expansion,
    feather: feather,
  );
}

/// Refit updates coverage in photo space while keeping the user's chosen
/// texture axes. Replacing [fitted.angle] alone would rotate the new mask away
/// from the photographed nail, especially after a 90/180-degree correction.
NailRegion preserveRefitOrientation(NailRegion fitted, NailRegion previous) {
  // A heuristic fallback carries no reliable new segmentation information.
  // Keep the user's corrected shape instead of replacing it with a template.
  if (fitted.label == '手动甲面') return previous;
  for (final region in [fitted, previous]) {
    if (!region.angle.isFinite ||
        !region.center.dx.isFinite ||
        !region.center.dy.isFinite ||
        !region.width.isFinite ||
        !region.height.isFinite ||
        region.width <= 0 ||
        region.height <= 0 ||
        region.maskWidth <= 0 ||
        region.maskHeight <= 0 ||
        region.maskRgba.length != region.maskWidth * region.maskHeight * 4) {
      throw ArgumentError('Refit geometry and mask must be valid.');
    }
  }

  // Transform the actual edge into the chosen material frame. Interpolating
  // an already rasterized mask here would both soften and stair-step the edge.
  final outlines = nailMaskContours(fitted);
  if (outlines.isEmpty) return previous;
  final c = math.cos(fitted.angle - previous.angle);
  final s = math.sin(fitted.angle - previous.angle);
  final origin = previous.toLocal(fitted.center);
  var maxX = 0.0, maxY = 0.0;
  Offset project(Offset p) {
    final x = (p.dx / fitted.maskWidth - .5) * fitted.width;
    final y = (p.dy / fitted.maskHeight - .5) * fitted.height;
    final q = origin + Offset(c * x - s * y, s * x + c * y);
    maxX = math.max(maxX, q.dx.abs());
    maxY = math.max(maxY, q.dy.abs());
    return q;
  }

  final paths = [for (final contour in outlines) contour.map(project).toList()];
  // A rotated or enlarged frame needs enough texels across the long side.
  // The density depends on the fresh fit, so repeated refits cannot inflate it.
  final density = math.min(
    fitted.maskWidth / fitted.width,
    fitted.maskHeight / fitted.height,
  );
  int resolution(double side, int floor, int prior) =>
      math.max(prior, (side * density).ceil().clamp(floor, 320));
  final mw = resolution(
    math.max(previous.width, maxX * 2),
    128,
    previous.maskWidth,
  );
  final mh = resolution(
    math.max(previous.height, maxY * 2),
    192,
    previous.maskHeight,
  );
  double contain(double oldSize, double requiredSize, int pixels) =>
      requiredSize <= oldSize ? oldSize : requiredSize * pixels / (pixels - 2);
  final width = contain(previous.width, maxX * 2, mw);
  final height = contain(previous.height, maxY * 2, mh);
  final rgba = rasterizeNailPaths(
    [
      for (final path in paths)
        [for (final p in path) Offset(.5 + p.dx / width, .5 + p.dy / height)],
    ],
    mw,
    mh,
  );
  if (!rgba.any((a) => a > 0)) return previous;
  return previous.copyWith(
    width: width,
    height: height,
    maskWidth: mw,
    maskHeight: mh,
    maskRgba: rgba,
  );
}

/// The tap is an explicit user seed. Crop inference can recover a small nail
/// lost at the full-image resolution; it must actually cover that seed before
/// being accepted. Otherwise return an honestly labelled, editable proposal.
Future<NailRegion> fitManualNail({
  required Uint8List pngBytes,
  required int id,
  required Offset center,
  required int imageWidth,
  required int imageHeight,
  NailSegmentationEngine? engine,
}) async {
  if (!center.dx.isFinite ||
      !center.dy.isFinite ||
      imageWidth <= 0 ||
      imageHeight <= 0) {
    throw ArgumentError('Manual nail dimensions and position must be valid.');
  }
  final prepared = await compute(
    _prepareManualCrop,
    _ManualRequest(pngBytes, center, id, imageWidth, imageHeight),
  );
  final detector = engine ?? NailSegmentationEngine();
  try {
    final candidates = await detector.detect(
      prepared.tensor,
      width: prepared.width,
      height: prepared.height,
    );
    NailRegion? best;
    var bestDistance = double.infinity;
    final seed = prepared.center - prepared.origin;
    bool coversSeed(NailRegion nail) {
      final local = nail.toLocal(seed);
      final u = local.dx / nail.width + .5, v = local.dy / nail.height + .5;
      if (u < 0 || v < 0 || u >= 1 || v >= 1) return false;
      final index =
          ((v * nail.maskHeight).floor() * nail.maskWidth +
                  (u * nail.maskWidth).floor()) *
              4 +
          3;
      return nail.maskRgba[index] >= 64;
    }

    for (final nail in candidates) {
      if (!coversSeed(nail)) continue;
      final distance =
          (nail.center - seed).distance /
          math.max(1, math.sqrt(nail.width * nail.height));
      if (distance < bestDistance) {
        best = nail;
        bestDistance = distance;
      }
    }
    if (best != null) {
      var local = best;
      try {
        final candidate = await refineSeededNail(
          prepared.photo,
          best,
          detector.predictPhotoCrop,
        );
        if (coversSeed(candidate)) local = candidate;
      } catch (_) {
        // If the closer pass fails, still finish the accepted tap component.
      }
      final finished = await compute(_finishLocal, (
        prepared.photo,
        local,
        candidates,
      ));
      if (coversSeed(finished)) local = finished;
      return NailRegion(
        id: id,
        label: '局部贴合',
        center: local.center + prepared.origin,
        width: local.width,
        height: local.height,
        angle: local.angle,
        maskRgba: local.maskRgba,
        maskWidth: local.maskWidth,
        maskHeight: local.maskHeight,
        isManual: true,
      );
    }
  } catch (_) {
    // An optional local inference failure must not prevent manual correction.
  } finally {
    if (engine == null) {
      try {
        await detector.close();
      } catch (_) {
        // A native cleanup error must not discard a usable manual proposal.
      }
    }
  }
  return prepared.fallback;
}

NailRegion _finishLocal((img.Image, NailRegion, List<NailRegion>) input) {
  final (photo, local, neighbors) = input;
  final finished = finishDetectedNailContour(local);
  try {
    return snapDetectedNailEdge(photo, finished, neighbors);
  } catch (_) {
    return finished;
  }
}

class _ManualRequest {
  const _ManualRequest(
    this.bytes,
    this.center,
    this.id,
    this.width,
    this.height,
  );
  final Uint8List bytes;
  final Offset center;
  final int id, width, height;
}

class _ManualCrop {
  const _ManualCrop(
    this.photo,
    this.tensor,
    this.width,
    this.height,
    this.origin,
    this.center,
    this.fallback,
  );
  final img.Image photo;
  final Float32List tensor;
  final int width, height;
  final Offset origin, center;
  final NailRegion fallback;
}

_ManualCrop _prepareManualCrop(_ManualRequest request) {
  final decoded = img.decodeImage(request.bytes);
  if (decoded == null) throw const FormatException('无法读取甲面照片。');
  var image = img.bakeOrientation(decoded);
  if (image.width != request.width || image.height != request.height) {
    image = img.copyResize(image, width: request.width, height: request.height);
  }
  final w = image.width, h = image.height;
  final center = Offset(
    request.center.dx.clamp(0.0, w - 1.0),
    request.center.dy.clamp(0.0, h - 1.0),
  );
  final edge = math.max(
    1,
    math.min(math.min(w, h), math.max(128, (math.min(w, h) * .52).round())),
  );
  final left = (center.dx - edge / 2).round().clamp(0, w - edge);
  final top = (center.dy - edge / 2).round().clamp(0, h - edge);
  final crop = img.copyCrop(image, x: left, y: top, width: edge, height: edge);
  final input = img.copyResize(
    crop,
    width: 128,
    height: 128,
    interpolation: img.Interpolation.average,
  );
  final tensor = Float32List(3 * 128 * 128);
  for (var y = 0; y < 128; y++) {
    for (var x = 0; x < 128; x++) {
      final p = input.getPixel(x, y), i = y * 128 + x;
      tensor[i] = p.r / 127.5 - 1;
      tensor[16384 + i] = p.g / 127.5 - 1;
      tensor[32768 + i] = p.b / 127.5 - 1;
    }
  }
  final fallback = _proposePhotoContour(image, request.id, center);
  return _ManualCrop(
    crop,
    tensor,
    edge,
    edge,
    Offset(left.toDouble(), top.toDouble()),
    center,
    fallback,
  );
}

NailRegion _proposePhotoContour(img.Image image, int id, Offset center) {
  final dimension = math.min(image.width, image.height).toDouble();
  final width = math.max(8.0, dimension * .075);
  final height = math.max(12.0, dimension * .115);
  double luminance(double x, double y) {
    final p = image.getPixel(
      x.round().clamp(0, image.width - 1),
      y.round().clamp(0, image.height - 1),
    );
    return p.r * .299 + p.g * .587 + p.b * .114;
  }

  var xx = 0.0, yy = 0.0, xy = 0.0;
  final radius = (width * .72).round();
  for (var y = -radius; y <= radius; y += 2) {
    for (var x = -radius; x <= radius; x += 2) {
      final px = center.dx + x, py = center.dy + y;
      final gx = luminance(px + 1, py) - luminance(px - 1, py);
      final gy = luminance(px, py + 1) - luminance(px, py - 1);
      final weight = math.exp(-(x * x + y * y) / (width * width * .42));
      xx += gx * gx * weight;
      yy += gy * gy * weight;
      xy += gx * gy * weight;
    }
  }
  final anisotropy =
      math.sqrt((xx - yy) * (xx - yy) + 4 * xy * xy) / math.max(1, xx + yy);
  final angle = anisotropy > .14 ? .5 * math.atan2(2 * xy, xx - yy) : 0.0;
  final ca = math.cos(angle), sa = math.sin(angle);
  const template = [
    Offset(.5, .035),
    Offset(.85, .15),
    Offset(.96, .47),
    Offset(.89, .86),
    Offset(.5, .97),
    Offset(.11, .86),
    Offset(.04, .47),
    Offset(.15, .15),
  ];
  final controls = <Offset>[];
  for (final uv in template) {
    final local = Offset((uv.dx - .5) * width, (uv.dy - .5) * height);
    final direction = Offset(
      ca * local.dx - sa * local.dy,
      sa * local.dx + ca * local.dy,
    );
    var bestScale = 1.0, bestScore = 3.5;
    // Modest, prior-bounded edge adjustment. This is only an editable proposal,
    // not a claim that image gradients are a reliable nail segmentation model.
    for (var step = 7; step <= 13; step++) {
      final scale = step / 10;
      final point = center + direction * scale;
      final unit = direction / math.max(1, direction.distance);
      final gradient =
          (luminance(point.dx + unit.dx, point.dy + unit.dy) -
                  luminance(point.dx - unit.dx, point.dy - unit.dy))
              .abs();
      final score = gradient * math.exp(-math.pow((scale - 1) / .42, 2));
      if (score > bestScore) {
        bestScore = score;
        bestScale = scale;
      }
    }
    controls.add(
      Offset(.5 + (uv.dx - .5) * bestScale, .5 + (uv.dy - .5) * bestScale),
    );
  }
  final original = NailRegion.manual(
    id,
    center,
    image.width.toDouble(),
  ).copyWith(width: width, height: height, angle: angle);
  return applyContour(original, controls, feather: .35);
}
