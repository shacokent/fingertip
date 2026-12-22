import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Find a consistent pair of rows on a light display card. Work at most at
/// 512 px on the long edge. Final prompts are in full-resolution coordinates.
List<Rect> detectCardLayout(Uint8List rgba, int width, int height) {
  final scale = math.min(1.0, 512 / math.max(width, height));
  final w = (width * scale).round();
  final h = (height * scale).round();
  final chroma = Uint8List(w * h);
  final brightness = Uint8List(w * h);
  final histogram = Int32List(256);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final px = ((x + .5) * width / w).floor();
      final py = ((y + .5) * height / h).floor();
      final i = (py * width + px) * 4;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final p = y * w + x;
      chroma[p] = math.max(r, math.max(g, b)) - math.min(r, math.min(g, b));
      brightness[p] = (r + 2 * g + b) ~/ 4;
      histogram[brightness[p]]++;
    }
  }

  // Saturated designs separate from their backing even under shadow. The
  // second pass includes neutral dark designs and mixed sets on white cards.
  var white = 0;
  var count = 0;
  while (white < 255 && (count += histogram[white]) < w * h * .72) {
    white++;
  }
  for (final (threshold, includeDark) in const [
    (16, false),
    (19, true),
    (12, true),
    (11, false),
    (8, false),
    (27, true),
  ]) {
    final signal = Uint8List(w * h);
    for (var i = 0; i < signal.length; i++) {
      final contrast = includeDark ? (white - brightness[i]) ~/ 2 : 0;
      final level = math.max(contrast, chroma[i]);
      if (level > threshold) signal[i] = math.min(35, level - threshold + 4);
    }
    final rows = _regions(signal, w, h);
    final pieces = <Rect>[];
    _Region? previous;
    for (final row in rows) {
      final boxes = _split(signal, brightness, w, row);
      if (boxes.isEmpty) continue;
      if (previous != null) {
        final heightRatio = previous.height / row.height;
        final widthRatio = previous.width / row.width;
        final gap = row.top - previous.bottom;
        if (heightRatio < .57 ||
            heightRatio > 1.75 ||
            widthRatio < .88 ||
            widthRatio > 1.14 ||
            (row.left - previous.left).abs() > row.width * .38 ||
            gap < -row.height * .23 ||
            gap > row.height * 1.15) {
          pieces.clear();
          break;
        }
      }
      previous = row;
      pieces.addAll(boxes);
    }
    if (pieces.length == 10) {
      return [
        for (final b in pieces)
          Rect.fromLTRB(
            b.left * width / w,
            b.top * height / h,
            b.right * width / w,
            b.bottom * height / h,
          ),
      ];
    }
  }
  return const [];
}

class _Region {
  _Region(this.left, this.top, this.right, this.bottom);
  int left, top, right, bottom;
  int get width => right - left;
  int get height => bottom - top;
}

/// Bridge small horizontal gaps between neighbouring tips without closing the
/// vertical space between rows. Use the original signal for individual boxes.
List<_Region> _regions(Uint8List signal, int w, int h) {
  final mask = Uint8List(w * h);
  final gap = math.max(3, (w * .059).round());
  for (var y = 0; y < h; y++) {
    var last = -gap - 1;
    for (var x = 0; x < w; x++) {
      final p = y * w + x;
      if (signal[p] == 0) continue;
      if (x - last <= gap) mask.fillRange(y * w + last + 1, p, 1);
      mask[p] = 1;
      last = x;
    }
  }

  final queue = Int32List(w * h);
  final rows = <_Region>[];
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] == 0) continue;
    final row = _Region(w, start ~/ w, 0, 0);
    var size = 0, end = 1;
    queue[0] = start;
    mask[start] = 0;
    for (var j = 0; j < end; j++) {
      final p = queue[j], x = p % w, y = p ~/ w;
      if (signal[p] > 0) size++;
      row.left = math.min(row.left, x);
      row.right = math.max(row.right, x + 1);
      row.bottom = math.max(row.bottom, y + 1);
      for (var ny = math.max(0, y - 1); ny <= math.min(h - 1, y + 1); ny++) {
        for (var nx = math.max(0, x - 1); nx <= math.min(w - 1, x + 1); nx++) {
          final i = ny * w + nx;
          if (mask[i] == 0) continue;
          mask[i] = 0;
          queue[end++] = i;
        }
      }
    }
    if (row.width < math.max(35, w * .2) ||
        row.height < h * .065 ||
        row.width > row.height * 5 ||
        size < row.width * row.height * .25) {
      continue;
    }
    // Adjacent rows sometimes touch at a single point or decoration.
    // Split only at a pronounced drop in occupied columns near the middle.
    if (row.height > row.width * .85 && row.height > h * .40) {
      final counts = Int32List(row.height);
      for (var j = 0; j < end; j++) {
        final p = queue[j];
        if (signal[p] > 0) counts[p ~/ w - row.top]++;
      }
      var cut = counts.length ~/ 2;
      for (
        var y = (counts.length * .39).round();
        y < counts.length * .61;
        y++
      ) {
        if (counts[y] < counts[cut]) cut = y;
      }
      if (counts[cut] < size / row.height * .52) {
        final yMid = cut + row.top;
        final upper = _Region(w, row.top, 0, yMid);
        final lower = _Region(w, yMid, 0, row.bottom);
        for (var j = 0; j < end; j++) {
          final x = queue[j] % w;
          final part = queue[j] ~/ w < yMid ? upper : lower;
          part.left = math.min(part.left, x);
          part.right = math.max(part.right, x + 1);
        }
        rows.addAll([upper, lower]);
        continue;
      }
    }
    if (row.width > row.height) rows.add(row);
  }
  return rows;
}

/// Dynamic programming over four interior cuts. Weak valleys and implausible
/// proportions are sent back to manual alignment, never forced into a grid.
List<Rect> _split(Uint8List signal, Uint8List brightness, int w, _Region row) {
  // Reject incidental lettering that intersects a tip at the join
  // between rows. It has little support along the length of the piece.
  bool supported(int x) {
    var count = 0;
    for (var y = row.top; y < row.bottom; y++) {
      if (signal[y * w + x] > 0) count++;
    }
    return count > row.height * .24;
  }

  while (row.left < row.right && !supported(row.left)) {
    row.left++;
  }
  while (row.left < row.right && !supported(row.right - 1)) {
    row.right--;
  }
  final n = row.width;
  if (n < 35 || row.height < 8) return const [];
  final sums = Float64List(n);
  final support = Int32List(n);
  final start = row.top + (row.height * .11).round();
  final stop = row.top + (row.height * .67).round();
  for (var x = 0; x < n; x++) {
    for (var y = start; y < stop; y++) {
      final value = signal[y * w + row.left + x];
      sums[x] += value;
      if (value > 0) support[x]++;
    }
    sums[x] /= stop - start;
  }
  final reference = (sums.toList()..sort())[(n * .65).floor()];
  if (reference < 5) return const [];
  // Sidewall gradients and gaps between rounded ends remain visible on
  // close-packed cards, even where the central sections touch.
  final cuts = Float64List(n);
  final reach = math.max(1, (n * .012).round());
  for (var x = reach; x < n - reach; x++) {
    var gap = 0.0, edge = 0.0;
    for (var y = row.top; y < row.bottom; y++) {
      final p = y * w + x + row.left;
      if (signal[p] == 0) gap++;
      edge += math.min(
        1,
        (brightness[p - reach] - brightness[p + reach]).abs() / 36,
      );
    }
    final valley = (1 - (sums[x - 1] + sums[x] + sums[x + 1]) / (3 * reference))
        .clamp(0.0, 1.0);
    cuts[x] = (gap * .70 + edge * .85) / row.height + valley * .32;
  }
  final costs = List.generate(6, (_) => List.filled(n + 1, double.infinity));
  final prev = List.generate(6, (_) => Int32List(n + 1));
  costs[0][0] = 0;
  final minWidth = (n * .12).ceil();
  final maxWidth = (n * .31).floor();
  for (var step = 1; step <= 5; step++) {
    for (var r = step * minWidth; r <= n - (5 - step) * minWidth; r++) {
      if (step == 5 && r != n) continue;
      if (r < n && cuts[r] < .19) continue;
      final cut = r == n ? 0.0 : -cuts[r];
      for (var l = math.max(0, r - maxWidth); l <= r - minWidth; l++) {
        final target = switch (step) {
          1 => .225,
          5 => .17,
          _ => .202,
        };
        final delta = (r - l) / n - target;
        final score = costs[step - 1][l] + cut + delta * delta * 132;
        if (score < costs[step][r]) {
          costs[step][r] = score;
          prev[step][r] = l;
        }
      }
    }
  }
  if (!costs.last.last.isFinite) return const [];
  final boxes = <Rect>[];
  var r = n;
  for (var step = 5; step >= 1; step--) {
    final l = prev[step][r];
    var x0 = l, x1 = r;
    final minimum = math.min(12.0, reference * .36);
    while (x0 < r && sums[x0] < minimum && support[x0] < (stop - start) * .58) {
      x0++;
    }
    while (x1 > l &&
        sums[x1 - 1] < minimum &&
        support[x1 - 1] < (stop - start) * .58) {
      x1--;
    }
    if (x1 - x0 < n * .07) return const [];
    var top = row.bottom, bottom = row.top;
    for (var y = row.top; y < row.bottom; y++) {
      var count = 0;
      for (var x = l; x < r; x++) {
        if (signal[y * w + x + row.left] > 0) count++;
      }
      if (count > (r - l) * .43) top = math.min(top, y);
      if (count > (r - l) * .22) bottom = y + 1;
    }
    if (bottom - top < row.height * .5 || bottom - top < (x1 - x0) * .75) {
      return const [];
    }
    boxes.add(
      Rect.fromLTRB(
        (x0 + row.left).toDouble(),
        top.toDouble(),
        (x1 + row.left).toDouble(),
        bottom.toDouble(),
      ),
    );
    r = l;
  }
  return boxes.reversed.toList();
}
