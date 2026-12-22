import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../models/scanned_tip.dart';

/// Convert the selected pieces to drawings, retaining their input order. Raw
/// pixels and model masks live only for the duration of this reconstruction.
Future<List<ScannedTip>> reconstructCardTips(
  Uint8List rgba,
  int width,
  int height,
  List<Rect> boxes,
  List<Uint8List> masks,
) => Isolate.run(() {
  if (width <= 0 || height <= 0 || rgba.length != 4 * width * height) {
    throw const FormatException('无法读取甲片照片');
  }
  final plates = [
    for (final (i, box) in boxes.indexed)
      _Plate(width, height, box, i < masks.length ? masks[i] : null),
  ];
  final white = _cardWhite(rgba, plates);
  return [for (final plate in plates) _recover(plate, rgba, white)];
}, debugName: 'Reconstruct card tips');

/// Read only the mask in the vicinity of the approved box. This excludes
/// distant stray islands, neighbouring nails and packaging graphics.
class _Plate {
  _Plate(this.stride, int height, Rect box, Uint8List? mask) {
    final bounds = box.intersect(
      Rect.fromLTWH(0, 0, stride.toDouble(), height.toDouble()),
    );
    if (!bounds.isFinite || bounds.width < 2 || bounds.height < 3) {
      throw const FormatException('请把选框移回甲片上');
    }
    if (mask != null && mask.length == stride * height) {
      final pad = math.max(5, (bounds.width * .25).round());
      final x1 = math.max(0, bounds.left.floor() - pad);
      final x2 = math.min(stride, bounds.right.ceil() + pad);
      final y1 = math.max(0, bounds.top.floor() - pad);
      final y2 = math.min(height, bounds.bottom.ceil() + pad);
      var area = 0;
      for (var y = y1; y < y2; y++) {
        final row = <int>[];
        for (var x = x1; x < x2; x++) {
          final i = y * stride + x;
          if (mask[i] != 0) row.add(i);
        }
        if (row.isNotEmpty) {
          area += row.length;
          left = math.min(left, row.first % stride);
          right = math.max(right, row.last % stride);
        }
        if (rows.isNotEmpty || row.isNotEmpty) rows.add(row);
      }
      while (rows.isNotEmpty && rows.last.isEmpty) {
        rows.removeLast();
      }
      final coverage = area / (bounds.width * bounds.height);
      if (coverage > .3 &&
          coverage < 1.5 &&
          rows.length > bounds.height * .55 &&
          rows.every((r) => r.isNotEmpty)) {
        return;
      }
    }

    // No usable mask. Sample a conservative rounded interior, rather than
    // reconstructing the packaging visible at the corners of the box.
    approximate = true;
    rows.clear();
    left = bounds.left.floor();
    right = bounds.right.ceil() - 1;
    final count = bounds.height.ceil().clamp(3, height - bounds.top.floor());
    for (var j = 0; j < count; j++) {
      final t = (j + .5) / count;
      final u = (t < .15 ? (.15 - t) / .15 : (t - .15) / .85);
      final inset = ((1 - math.sqrt(1 - u * u)) * .5 * (right - left)).floor();
      final offset = (bounds.top.floor() + j) * stride;
      rows.add([
        for (var x = left + inset; x <= right - inset; x++) offset + x,
      ]);
    }
  }

  final int stride;
  final rows = <List<int>>[];
  bool approximate = false;
  late int left = stride;
  int right = 0;
  int get width => right - left + 1;
  int get height => rows.length;
  int get top => rows.first.first ~/ stride;

  double axis(double fraction) {
    final from = ((fraction - .075) * height).ceil();
    final to = ((fraction + .075) * height).floor();
    final mids = [
      for (var y = from; y <= to; y++)
        (rows[y].first % stride + rows[y].last % stride) / 2,
    ];
    return mids.isEmpty ? (left + right) / 2 : _quantile(mids, .5);
  }
}

T _quantile<T extends num>(List<T> values, double q) {
  values.sort();
  return values[((values.length - 1) * q).floor()];
}

// White cards often photograph grey. Estimate neutral exposure from the strip
// a couple of nail widths away, rejecting coloured or underlit backgrounds.
List<double> _cardWhite(Uint8List rgba, List<_Plate> plates) {
  final channels = [<int>[], <int>[], <int>[]];
  for (final p in plates) {
    for (final x in [p.left - 2 * p.width, p.right + 2 * p.width]) {
      if (x < 0 || x >= p.stride) continue;
      for (var y = p.top; y < p.top + p.height; y++) {
        final i = 4 * (y * p.stride + x);
        final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
        final low = math.min(r, math.min(g, b));
        if (low < 120 || math.max(r, math.max(g, b)) - low >= 16) continue;
        for (var c = 0; c < 3; c++) {
          channels[c].add(rgba[i + c]);
        }
      }
    }
  }
  if (channels.first.length < 24) return [1, 1, 1];
  return [
    for (final channel in channels)
      (1 + .78 * (247 / _quantile(channel, .5) - 1)).clamp(.98, 1.46),
  ];
}

/// Sliding percentile over the nail interior. Using the 60th percentile
/// rejects small printed dots and hard reflections from the cover.
List<List<int>> _tones(_Plate plate, Uint8List rgba) {
  final radius = math.max(1, (plate.height * .05).round());
  final histogram = List.generate(3, (_) => Int32List(256));
  var total = 0;
  void add(int y, int delta) {
    if (y < 0 || y >= plate.height) return;
    final row = plate.rows[y];
    total += row.length * delta;
    for (final i in row) {
      for (var c = 0; c < 3; c++) {
        histogram[c][rgba[4 * i + c]] += delta;
      }
    }
  }

  int tone(Int32List counts) {
    var idx = ((total - 1) * .6).floor();
    for (var k = 0; k < counts.length; k++) {
      idx -= counts[k];
      if (idx < 0) return k;
    }
    return 255;
  }

  for (var y = 0; y < radius; y++) {
    add(y, 1);
  }
  return List.generate(plate.height, (y) {
    add(y - radius - 1, -1);
    add(y + radius, 1);
    return [for (final channel in histogram) tone(channel)];
  });
}

typedef _Blob = ({
  double x,
  double y,
  int w,
  int h,
  int area,
  double massY,
  List<int> rgb,
});

/// Group dark ink and isolated specular glints separately using 8-connectivity.
/// Remove the slope of the photographed card before measuring motif centres.
({List<_Blob> ink, List<_Blob> glints}) _features(
  _Plate plate,
  Uint8List rgba,
  List<List<int>> tones,
  double width,
) {
  final stride = plate.stride;
  final n = plate.height;
  final offset = stride * plate.top;
  final layer = Uint8List(stride * n);
  final start = plate.axis(.1);
  final drift = (plate.axis(.9) - start) / .8;
  for (final (y, row) in plate.rows.indexed) {
    final bg = tones[y];
    for (final i in row) {
      final r = rgba[4 * i], g = rgba[4 * i + 1];
      final dark = (bg[0] - r) * .58 + (bg[1] - g) * .42;
      final blue = bg[2] - rgba[4 * i + 2];
      if (dark > 32 || (bg[2] > bg[0] && .6 * dark + .4 * blue > 32)) {
        layer[i - offset] = 1;
      } else if (g > bg[1] + 48 &&
          r > bg[0] + 12 &&
          y > n * .07 &&
          y < n * .9) {
        layer[i - offset] = 2;
      }
    }
  }
  final ink = <_Blob>[], glints = <_Blob>[];
  for (final row in plate.rows) {
    for (final index in row) {
      final seed = index - offset;
      final kind = layer[seed];
      if (kind == 0) continue;
      final queue = [seed];
      layer[seed] = 0;
      var l = stride, r = 0, t = n, b = 0, ySum = 0;
      for (var j = 0; j < queue.length; j++) {
        final id = queue[j], x = id % stride, y = id ~/ stride;
        ySum += y;
        l = math.min(l, x);
        r = math.max(r, x);
        t = math.min(t, y);
        b = math.max(b, y);
        for (var v = math.max(0, y - 1); v <= math.min(n - 1, y + 1); v++) {
          for (
            var u = math.max(0, x - 1);
            u <= math.min(stride - 1, x + 1);
            u++
          ) {
            final next = v * stride + u;
            if (layer[next] != kind) continue;
            layer[next] = 0;
            queue.add(next);
          }
        }
      }
      if (queue.length < 2) continue;
      final fraction = (t + b + 1) * .5 / n;
      final center = start + drift * (fraction - .1);
      (kind == 1 ? ink : glints).add((
        x: .5 + ((l + r) * .5 - center) / width,
        y: fraction,
        w: r - l + 1,
        h: b - t + 1,
        area: queue.length,
        massY: (ySum / queue.length - t + .5) / (b - t + 1),
        rgb: kind == 1
            ? [
                for (var c = 0; c < 3; c++)
                  _quantile([
                    for (final p in queue) rgba[4 * (p + offset) + c],
                  ], .2),
              ]
            : const <int>[],
      ));
    }
  }
  return (ink: ink, glints: glints);
}

/// A U-shaped chain is just an estimate. Require several highlights
/// spanning both sides and the centre; isolated glare is not jewellery.
List<double>? _chain(List<_Blob> glints, double width) {
  final points = glints
      .where(
        (p) =>
            p.y > .32 &&
            p.y < .7 &&
            p.area >= math.max(3, width * width * .0015),
      )
      .toList();
  if (points.length < 5 ||
      !points.any((p) => p.x < .25) ||
      !points.any((p) => p.x > .75)) {
    return null;
  }
  final middle = [
    for (final p in points)
      if (p.y > .43 && p.x > .29 && p.x < .71) p.y,
  ];
  final side = [
    for (final p in points)
      if (p.y > .43 && (p.x < .12 || p.x > .88)) p.y,
  ];
  if (middle.isEmpty || side.isEmpty) return null;
  final center = _quantile(middle, .5), shoulder = _quantile(side, .5);
  final top = [
    for (final p in points)
      if (p.y <= .43) p.y,
  ];
  final ends = top.isEmpty ? shoulder - .1 : _quantile(top, .5);
  final depth = (center - shoulder).clamp(.085, .165);
  double estimate(double cx, double r) {
    final x = cx - .5;
    final y = r < .05 ? ends : center - depth * x * x / (.458 * .458);
    final close = [
      for (final p in points)
        if ((p.x - .5 - x).abs() < .13 && (p.y - y).abs() < .055) p.y,
    ];
    return close.isEmpty ? y : y * .68 + _quantile(close, .5) * .32;
  }

  return [for (final (x, r) in ScannedTip.chainSettings) estimate(x, r)];
}

bool _nearSetting(_Blob p, double width, int height, List<double> elevations) {
  for (final (i, (x, r)) in ScannedTip.chainSettings.indexed) {
    final dx = (x - p.x) * width;
    final dy = (elevations[i] - p.y) * height;
    if (math.sqrt(dx * dx + dy * dy) < width * r + 1.5) return true;
  }
  return false;
}

/// Regularise the profile into two symmetric cubic sides. Evaluate a short
/// sampled width profile so tall phone photos cost the same as thumbnails.
({double shoulder, double rail, double toe}) _fit(_Plate plate, int w) {
  final step = (plate.height / 85).ceil();
  final samples = [
    for (var i = 0; i < plate.height; i += step)
      ((i + .5) / plate.height, math.min(1.0, plate.rows[i].length / w)),
  ];
  var best = (shoulder: .2, rail: .75, toe: .29);
  var cost = double.infinity;
  final xs = Float64List(51), ys = Float64List(51);
  for (var s = 14; s <= 32; s += 2) {
    final a = s / 100;
    for (var b = 60; b <= 93; b += 3) {
      final rail = b / 100;
      for (var j = 0; j <= 50; j++) {
        final t = j / 50, v = 1 - t;
        ys[j] =
            v * v * v * a + 3 * v * v * t * rail + 3 * v * t * t + t * t * t;
      }
      for (var q = 17; q <= 49; q += 2) {
        final toe = q / 100;
        for (var j = 0; j <= 50; j++) {
          final t = j / 50, v = 1 - t;
          xs[j] = v * v * v + 3 * v * v * t + 6 * v * t * t * toe;
        }
        var loss = 0.0, k = 1;
        for (final (y, w) in samples) {
          if (y < a || y > .985) continue;
          while (ys[k] < y) {
            k++;
          }
          final v = (y - ys[k - 1]) / (ys[k] - ys[k - 1]);
          final e = math.min(.09, (xs[k - 1] * (1 - v) + v * xs[k] - w).abs());
          loss += e * e;
        }
        loss =
            loss / samples.length +
            .005 *
                ((a - .2) * (a - .2) +
                    (rail - .75) * (rail - .75) +
                    (toe - .29) * (toe - .29));
        if (loss < cost) {
          best = (shoulder: a, rail: rail, toe: toe);
          cost = loss;
        }
      }
    }
  }
  return best;
}

ScannedTip _recover(_Plate plate, Uint8List rgba, List<double> white) {
  final n = plate.height;
  final widths = plate.rows.map((r) => r.length).toList();
  final span = _quantile(widths.toList(), .89).toDouble();
  final w = _quantile(
    widths.sublist((n * .12).floor(), math.max(1, (n * .33).floor())),
    .5,
  );
  final aspect = n / w;
  final tones = _tones(plate, rgba);
  final features = _features(plate, rgba, tones, span);
  final chain = _chain(features.glints, span);
  final marks = <ScannedMotif>[];
  var uncertain =
      chain == null &&
      features.glints.any(
        (p) => p.area > span * span * .055 && p.x > .15 && p.x < .85,
      );

  Color correct(List<int> rgb, {bool ink = false}) {
    int channel(int c) => (rgb[c] * white[c] + (white[c] > 1.01 ? 3 : 0))
        .round()
        .clamp(ink ? 8 : 0, 255);
    return Color.fromARGB(255, channel(0), channel(1), channel(2));
  }

  for (final p in features.ink) {
    final x = p.x, y = p.y;
    if (p.area < math.max(4.75, w * w * .004) ||
        x < .04 ||
        x > .96 ||
        y < .04 ||
        y > .968) {
      continue;
    }
    // Hearts have a wider crown than toe. Colour alone cannot tell a
    // burgundy heart from a red polka dot. A gem can obscure the crown.
    final fill = p.area / (p.w * p.h);
    final partlyHidden = chain != null && y > .58 && y < .71 && fill < .62;
    final heart =
        p.area > math.max(19, w * w * .025) &&
        p.rgb[0] - p.rgb[1] >= 19 &&
        p.massY < (partlyHidden ? .5 : .47);
    if (!heart && chain != null && y > .35 && y < .705) {
      // Avoid mistaking the shadows inside small metal settings for ink.
      if (_nearSetting(p, span, n, chain) ||
          p.rgb[1] > 10 ||
          p.area < 5.5 ||
          y > .52 && y < .65 ||
          p.area < 9 && (x - .5).abs() < .23) {
        continue;
      }
    }
    if (p.h > 2.5 * p.w ||
        p.w > 2.5 * p.h ||
        p.w > .52 * span ||
        p.h > .55 * span ||
        fill < .22) {
      uncertain = true;
      continue;
    }
    if (marks.length == 48) {
      uncertain = true;
      break;
    }
    final d = heart ? math.max(p.w, p.h) : 2 * math.sqrt(p.area / math.pi);
    marks.add((
      x: x,
      y: y,
      heart: heart,
      diameter: (d / span).clamp(.075, .33),
      ratio: heart ? 1.0 : (p.w / p.h).clamp(.56, 1.14),
      color: correct(p.rgb, ink: true),
    ));
  }
  final shape = _fit(plate, w);
  final note = switch (plate.approximate) {
    true => '按选框估算，请核对甲型和图案。',
    false when w < 15 || aspect < 1 || aspect > 5 => '甲片较小或角度偏斜，请核对比例。',
    false when uncertain => '部分花纹无法还原，请核对。',
    _ => '',
  };
  return ScannedTip(
    aspect: aspect.clamp(1.0, 5.0),
    shoulder: shape.shoulder,
    rail: shape.rail,
    toe: shape.toe,
    motifs: marks,
    colors: [for (final t in ScannedTip.stops) correct(tones[(n * t).floor()])],
    hasChain: chain != null,
    heights: chain ?? ScannedTip.defaultChainHeights,
    warning: note,
  );
}
