import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../models/nail_models.dart';
import 'camera_frame.dart';
import 'live_nail_detection.dart';

/// Verify the last *detected* frame against fresh pixels. Never feed the
/// returned frame back as an anchor: small offsets must not accumulate.
/// In a continuous stream keep independently verified plates when one moves
/// out of view. A caller checking an entire locked set needs every match.
LiveNailFrame? trackLiveNails(
  LiveNailFrame anchor,
  CameraFrameData latest, {
  bool allowPartial = false,
}) {
  final first = anchor.frame;
  if (anchor.nails.isEmpty ||
      anchor.nails.length > 12 ||
      first.width != latest.width ||
      first.height != latest.height ||
      first.format != latest.format ||
      first.clockwiseQuarterTurns != latest.clockwiseQuarterTurns ||
      first.mirror != latest.mirror ||
      first.yuvFullRange != latest.yuvFullRange) {
    return null;
  }
  final from = _Luma.read(first), to = _Luma.read(latest);
  if (from == null || to == null) return null;
  final tracked = <NailRegion>[];
  for (final nail in anchor.nails) {
    if (!nail.enabled ||
        !nail.center.isFinite ||
        !nail.angle.isFinite ||
        !nail.width.isFinite ||
        !nail.height.isFinite ||
        nail.width < 6 ||
        nail.height < 6 ||
        nail.width > anchor.width ||
        nail.height > anchor.height) {
      return null;
    }
    final shift = _match(nail, from, to, anchor.width, anchor.height);
    if (shift == null) {
      if (!allowPartial) return null;
      continue;
    }
    final center = nail.center + shift;
    for (final other in tracked) {
      final separation = math.min(nail.width, other.width) * .55;
      if (other.id == nail.id ||
          (center - other.center).distanceSquared < separation * separation) {
        return null;
      }
    }
    tracked.add(nail.copyWith(center: center));
  }
  if (tracked.isEmpty) return null;
  return LiveNailFrame(latest, tracked, handAvailable: anchor.handAvailable);
}

/// Signed strides let the search run entirely in upright preview coordinates.
/// Use Y for Android and green for BGRA, without decoding either full frame.
class _Luma {
  const _Luma(this.bytes, this.origin, this.dx, this.dy);
  final Uint8List bytes;
  final int origin, dx, dy;
  int at(int x, int y) => origin + x * dx + y * dy;

  static _Luma? read(CameraFrameData f) {
    final bgra = f.format == CameraFrameFormat.bgra8888;
    final w = f.width, h = f.height;
    if (w <= 0 || h <= 0 || f.planes.length != (bgra ? 1 : 3)) return null;
    for (final (i, p) in f.planes.indexed) {
      final cols = i == 0 ? w : (w + 1) ~/ 2;
      final rows = i == 0 ? h : (h + 1) ~/ 2;
      final bpp = bgra ? 4 : 1;
      final used = (cols - 1) * p.pixelStride + bpp;
      if (p.pixelStride < bpp ||
          p.rowStride < used ||
          (rows - 1) * p.rowStride + used > p.bytes.length) {
        return null;
      }
    }
    final p = f.planes.first;
    final x = p.pixelStride, y = p.rowStride;
    final right = (w - 1) * x, bottom = (h - 1) * y;
    final (origin, dx, dy) = switch (f.clockwiseQuarterTurns) {
      0 => (0, x, y),
      1 => (bottom, -y, x),
      2 => (right + bottom, -x, -y),
      3 => (right, y, -x),
      _ => (0, 0, 0),
    };
    if (dx == 0) return null;
    final width = f.clockwiseQuarterTurns.isOdd ? h : w;
    final start = origin + (bgra ? 1 : 0) + (f.mirror ? (width - 1) * dx : 0);
    return _Luma(p.bytes, start, f.mirror ? -dx : dx, dy);
  }
}

Offset? _match(NailRegion n, _Luma a, _Luma b, int w, int h) {
  final cx = n.center.dx, cy = n.center.dy;
  if (cx < 0 || cy < 0 || cx >= w || cy >= h) return null;
  final cos = math.cos(n.angle), sin = math.sin(n.angle);
  final indices = Int32List(81), samples = Uint8List(81);
  var left = w, top = h, right = 0, bottom = 0;
  var count = 0, core = 0, sum = 0;
  // Sample the plate first, then the cuticle and adjacent skin. Keeping the
  // groups separate lets us reject a covered plate on an unchanged finger.
  for (var ring = 0; ring <= 4; ring++) {
    for (var y = -ring; y <= ring; y++) {
      for (var x = -ring; x <= ring; x++) {
        if (x.abs() != ring && y.abs() != ring) continue;
        final u = x * .19 * n.width, v = y * .19 * n.height;
        final px = (cx + u * cos - v * sin).round();
        final py = (cy + u * sin + v * cos).round();
        if (px < 0 || py < 0 || px >= w || py >= h) continue;
        left = math.min(left, px);
        right = math.max(right, px);
        top = math.min(top, py);
        bottom = math.max(bottom, py);
        indices[count] = b.at(px, py);
        sum += samples[count++] = a.bytes[a.at(px, py)];
      }
    }
    if (ring == 2) core = count;
  }
  if (core < 21 || count < 54) return null;
  final mean = sum ~/ count;
  var contrast = 0;
  for (var i = 0; i < count; i++) {
    contrast += (samples[i] - mean).abs();
  }
  if (contrast < 6 * count) return null;

  // Coarse search bounded by the nail itself. Refine only the winning cell.
  final short = math.min(n.width, n.height);
  final step = (short / 10).round().clamp(1, 8);
  const halfGrid = 8, grid = 2 * halfGrid + 1;
  final radius = math.min(halfGrid * step, (short * .84).round());
  var best = 256 * count, bestX = 0, bestY = 0, bestBias = 0;
  final scores = Int32List(grid * grid);
  var k = 0;
  int score(int x, int y) {
    if (x.abs() > radius ||
        y.abs() > radius ||
        left + x < 0 ||
        right + x >= w ||
        top + y < 0 ||
        bottom + y >= h) {
      return 256 * count;
    }
    final offset = x * b.dx + y * b.dy;
    // AE can brighten all plates at once. Estimate a bounded, additive
    // exposure change from the plate itself and verify the surrounding skin
    // with the SAME correction, so a finger covering it cannot match by mean.
    var change = 0;
    for (var i = 0; i < core; i++) {
      change += b.bytes[indices[i] + offset] - samples[i];
    }
    final bias = (change ~/ core).clamp(-22, 22);
    var error = 0;
    for (var i = 0; i < count; i++) {
      error += (samples[i] + bias - b.bytes[indices[i] + offset]).abs();
    }
    if (error < best) {
      best = error;
      bestX = x;
      bestY = y;
      bestBias = bias;
    }
    return error;
  }

  score(0, 0);
  for (var y = -halfGrid; y <= halfGrid; y++) {
    for (var x = -halfGrid; x <= halfGrid; x++) {
      scores[k++] = score(x * step, y * step);
    }
  }
  for (var stride = step; stride > 1;) {
    stride = (stride + 1) ~/ 2;
    final x = bestX, y = bestY;
    for (var j = -1; j <= 1; j++) {
      for (var i = -1; i <= 1; i++) {
        score(x + i * stride, y + j * stride);
      }
    }
  }
  if (best > 17 * count || best > contrast * .70 + 3 * count) return null;
  // Repetitive backgrounds or competing matches are unsafe to lock.
  for (var i = 0; i < k; i++) {
    if (scores[i] > best + count) continue;
    final dx = (i % grid - halfGrid) * step - bestX;
    final dy = (i ~/ grid - halfGrid) * step - bestY;
    if (dx * dx + dy * dy > short * short * .09) return null;
  }
  final offset = bestX * b.dx + bestY * b.dy;
  var innerError = 0, innerMean = 0;
  for (var i = 0; i < core; i++) {
    innerError += (samples[i] + bestBias - b.bytes[indices[i] + offset]).abs();
    innerMean += samples[i];
  }
  if (innerError > core * 13 || best - innerError > (count - core) * 21) {
    return null;
  }
  var detail = 0;
  for (var i = 0; i < core; i++) {
    detail += (samples[i] - innerMean ~/ core).abs();
  }
  if (detail < 4 * core &&
      (bestX.abs() > 1 ||
          bestY.abs() > 1 ||
          contrast < 11 * count ||
          innerError > 6 * core)) {
    return null;
  }
  return Offset(bestX.toDouble(), bestY.toDouble());
}
