import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'segmentation_geometry.dart';

typedef TipProposal = ({Offset tip, Offset down, double length});

/// Search windows for a spread hand when the native hand locator returns
/// nothing. A warm foreground silhouette is only a cheap proposal source:
/// this method cannot create any masks or vote for any nail. Two independent
/// segmentations of the local pixels are still required. Other lighting and
/// poses keep the normal full-frame detector.
List<TipProposal> silhouetteProposals(Float32List rgb, Size size) {
  const n = 128, pixels = n * n;
  final field = List.filled(pixels, 0.0);
  for (int i = 0; i < pixels; i++) {
    final r = rgb[i], g = rgb[i + pixels], b = rgb[i + pixels * 2];
    if (r - g > .066 && r - b > .035 && b - g < .165 && g - b < .45 && r > -.8) {
      field[i] = 1;
    }
  }
  final groups = connectedComponents(field, n, n, minArea: pixels ~/ 16)
    ..sort((a, b) => b.length.compareTo(a.length));
  final result = <TipProposal>[];
  final dx = size.width / n, dy = size.height / n;
  Offset point(int i) => Offset((i % n + .5) * dx, (i ~/ n + .5) * dy);
  for (final group in groups.take(2)) {
    if (group.length > pixels * .72) continue;
    var center = Offset.zero;
    for (final i in group) {
      center += point(i);
    }
    center /= group.length.toDouble();
    final lengths = Float64List(pixels);
    var farthest = 0.0;
    for (final i in group) {
      lengths[i] = (point(i) - center).distanceSquared;
      farthest = math.max(farthest, lengths[i]);
    }
    final radius = (math.sqrt(group.length * dx * dy) * .072).clamp(
      size.longestSide * .022,
      size.longestSide * .040,
    );
    final outer = radius * 2.1;
    final extrema = <int>[];
    final rx = (radius / dx).ceil(), ry = (radius / dy).ceil();
    for (final i in group) {
      if (lengths[i] < farthest * .26) continue;
      final x = i % n, y = i ~/ n;
      bool peak = true;
      for (
        var yy = math.max(0, y - ry);
        yy <= math.min(n - 1, y + ry) && peak;
        yy++
      ) {
        for (
          var xx = math.max(0, x - rx);
          xx <= math.min(n - 1, x + rx);
          xx++
        ) {
          final j = yy * n + xx;
          if (lengths[j] <= lengths[i]) continue;
          if ((xx - x) * (xx - x) * dx * dx + (yy - y) * (yy - y) * dy * dy <=
              radius * radius) {
            peak = false;
            break;
          }
        }
      }
      if (peak) extrema.add(i);
    }
    extrema.sort((a, b) => lengths[b].compareTo(lengths[a]));
    final candidates = <TipProposal>[];
    for (final i in extrema.take(16)) {
      final tip = point(i);
      if (candidates.any((v) => (v.tip - tip).distance < radius * 1.65)) {
        continue;
      }
      // Walk connected neighbours only. A nearby finger across a narrow
      // gap must not pull this tip's direction sideways.
      final seen = <int>{i};
      final queue = [i];
      var total = Offset.zero;
      for (int k = 0; k < queue.length; k++) {
        final j = queue[k];
        total += point(j) - tip;
        for (final q in [
          j - n,
          j + n,
          if (j % n > 0) j - 1,
          if (j % n < n - 1) j + 1,
        ]) {
          if (q < 0 || q >= pixels || lengths[q] == 0 || !seen.add(q)) continue;
          if ((point(q) - tip).distanceSquared < outer * outer) queue.add(q);
        }
      }
      final occupancy = queue.length * dx * dy / (math.pi * outer * outer);
      if (occupancy < .09 ||
          occupancy > .49 ||
          total.distance / queue.length < radius * .53) {
        continue;
      }
      final down = total / total.distance;
      // Keep only ends with a continuous finger behind the search point.
      var supported = 0;
      for (final t in [1.0, 1.25, 1.50, 1.75, 2.0]) {
        final p = tip + down * (outer * t);
        if ((Offset.zero & size).contains(p) &&
            lengths[(p.dy / dy).floor() * n + (p.dx / dx).floor()] > 0) {
          supported++;
        }
      }
      if (supported < 3) continue;
      candidates.add((tip: tip, down: down, length: outer));
    }
    if (candidates.length >= 3) result.addAll(candidates.take(7));
  }
  return result.take(10).toList();
}
