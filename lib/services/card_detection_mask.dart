import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

const _side = 1024;
const _plane = _side * _side;
const _maskSide = 256;

/// MobileSAM expects planar RGB. Pad the right and bottom with zeros *after*
/// applying the channel normalization to the actual pixels.
Float32List cardImageTensor(Uint8List rgba, int width, int height) {
  final scale = _side / math.max(width, height);
  final w = (width * scale).round();
  final h = (height * scale).round();
  final result = Float32List(3 * _plane);
  const mean = [123.675, 116.28, 103.53];
  const deviation = [58.395, 57.12, 57.375];
  for (var y = 0; y < h; y++) {
    final sy = ((y + .5) * height / h - .5).clamp(0.0, height - 1.0);
    final top = sy.floor();
    final bottom = math.min(height - 1, top + 1);
    final dy = sy - top;
    for (var x = 0; x < w; x++) {
      final sx = ((x + .5) * width / w - .5).clamp(0.0, width - 1.0);
      final left = sx.floor();
      final right = math.min(width - 1, left + 1);
      final dx = sx - left;
      for (var c = 0; c < 3; c++) {
        final a =
            rgba[4 * (top * width + left) + c] * (1 - dx) +
            rgba[4 * (top * width + right) + c] * dx;
        final b =
            rgba[4 * (bottom * width + left) + c] * (1 - dx) +
            rgba[4 * (bottom * width + right) + c] * dx;
        result[c * _plane + y * _side + x] =
            (a * (1 - dy) + b * dy - mean[c]) / deviation[c];
      }
    }
  }
  return result;
}

/// Allow a few pixels for the rounded cuticle and raised decorations.
Float32List cardBoxPrompt(Rect box, int width, int height) {
  final scale = _side / math.max(width, height);
  final sx = (width * scale).round() / width;
  final sy = (height * scale).round() / height;
  final padding = math.min(box.width * .075, box.height * .035);
  final padded = box
      .inflate(padding)
      .intersect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  return Float32List.fromList([
    padded.left * sx,
    padded.top * sy,
    padded.right * sx,
    padded.bottom * sy,
  ]);
}

/// Decode only the selected piece and a narrow margin. Reject the backing
/// card, a neighbouring piece, and tiny isolated glints instead of passing
/// them on to the artwork reconstruction.
Uint8List restoreCardMask(Float32List logits, int width, int height, Rect box) {
  if (logits.length != _maskSide * _maskSide) return Uint8List(0);
  final scale = _maskSide / math.max(width, height);
  final sx = (width * scale * 4).round() / (4 * width);
  final sy = (height * scale * 4).round() / (4 * height);
  final left = math.max((box.left - box.width * .20).floor(), 0);
  final right = math.min((box.right + box.width * .20).ceil(), width);
  final top = math.max((box.top - box.height * .10).floor(), 0);
  final bottom = math.min((box.bottom + box.height * .10).ceil(), height);
  final w = right - left;
  final h = bottom - top;
  if (w <= 0 || h <= 0) return Uint8List(0);
  final binary = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final py = ((top + y + .5) * sy - .5).clamp(0.0, _maskSide - 1.001);
    final dy = py - py.floor();
    for (var x = 0; x < w; x++) {
      final px = ((left + x + .5) * sx - .5).clamp(0.0, _maskSide - 1.001);
      final dx = px - px.floor();
      final i = py.floor() * _maskSide + px.floor();
      final a = logits[i] * (1 - dx) + logits[i + 1] * dx;
      final b =
          logits[i + _maskSide] * (1 - dx) + logits[i + _maskSide + 1] * dx;
      if (a * (1 - dy) + b * dy > 0) binary[y * w + x] = 1;
    }
  }

  final ids = Int32List(w * h);
  var best = 0;
  var bestEnd = 0;
  var end = 0;
  var bestOverlap = .30;
  for (var start = 0; start < binary.length; start++) {
    if (binary[start] == 0) continue;
    final head = end;
    binary[start] = 0;
    ids[end++] = start;
    var inside = 0;
    for (var j = head; j < end; j++) {
      final p = ids[j];
      final x = p % w;
      final y = p ~/ w;
      if (x + left + .5 >= box.left &&
          x + left + .5 < box.right &&
          y + top + .5 >= box.top &&
          y + top + .5 < box.bottom) {
        inside++;
      }
      for (var ny = math.max(y - 1, 0); ny <= math.min(y + 1, h - 1); ny++) {
        for (var nx = math.max(x - 1, 0); nx <= math.min(x + 1, w - 1); nx++) {
          final i = ny * w + nx;
          if (binary[i] == 0) continue;
          binary[i] = 0;
          ids[end++] = i;
        }
      }
    }
    final count = end - head;
    final overlap = inside / (box.width * box.height + count - inside);
    if (overlap > bestOverlap && inside >= count * .77) {
      bestOverlap = overlap;
      best = head;
      bestEnd = end;
    }
  }
  if (bestEnd == best) return Uint8List(0);
  final output = Uint8List(width * height);
  for (var j = best; j < bestEnd; j++) {
    final p = ids[j];
    output[(top + p ~/ w) * width + left + p % w] = 1;
  }
  return output;
}
