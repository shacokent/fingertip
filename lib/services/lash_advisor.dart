import 'dart:math' as math;
import 'dart:ui';

import 'lash_map.dart';
import 'photo_makeup.dart';

enum LashGoal {
  natural('日常自然'),
  open('圆润放大'),
  extend('拉长眼尾'),
  volume('浓密卷翘'),
  texture('清晰束感');

  const LashGoal(this.label);
  final String label;
}

class LashAdvice {
  LashAdvice._(this.summary, this.personalized, List<LashChoice> choices)
    : choices = List.unmodifiable(choices);

  final String summary;
  final bool personalized;
  final List<LashChoice> choices;
}

class LashChoice {
  const LashChoice._(this.left, this.right, this.reason);

  /// Left and right refer to the photograph, independent of detector order.
  final MakeupLayer left, right;
  final String reason;
  int get style => left.style;

  MakeupDesign apply(MakeupDesign base, {bool? onlyRight}) {
    if (onlyRight != null) {
      return base.setLash(onlyRight, onlyRight ? right : left);
    }
    return base.setLash(false, left).setLash(true, right);
  }
}

// All geometry here describes a single frame. Ratios are preview heuristics,
// never physical measurements or an assessment of hair strength.
typedef _Eye = ({double width, double opening, double lift});
typedef _Pair = ({_Eye left, _Eye right});

const _retake = '眼部轮廓不完整，请露出两侧眼角，平视镜头再拍。';
const _frontal = '两眼角度不易比较，请正对镜头，保持双眼自然睁开。';
const _blink = '眼睑轮廓太接近，请自然睁眼，避开眨眼瞬间再拍。';

LashAdvice adviseLashes(
  MakeupFaceGeometry face,
  LashGoal goal, {
  String? qualityIssue,
}) {
  final issue = qualityIssue?.trim() ?? '';
  final (_Pair? pair, String summary) = issue.isNotEmpty
      ? (null, issue)
      : _measure(face);
  return LashAdvice._(summary, pair != null, [
    for (final style in _rank(goal, pair))
      LashChoice._(
        _effect(style, goal, pair?.left),
        _effect(style, goal, pair?.right),
        _reason(style, pair),
      ),
  ]);
}

Offset _center(List<Offset> points) =>
    points.reduce((a, b) => a + b) / points.length.toDouble();

bool _inFrame(Offset p) =>
    p.isFinite && p.dx > 0 && p.dx < 1 && p.dy > 0 && p.dy < 1;

(_Pair?, String) _measure(MakeupFaceGeometry face) {
  final aspect = face.aspect;
  if (!aspect.isFinite || aspect <= 0) return (null, _retake);
  // Normalized image x and y have different units. Work in image-width units
  // before constructing the eye-centre axis, including on portrait crops.
  Offset metric(Offset p) => Offset(p.dx, p.dy / aspect);
  final eyes = [
    for (final key in ['eyeA', 'eyeB']) face.region(key),
  ];
  for (final eye in eyes) {
    if (eye.length < 6 || eye.length > 64 || !eye.every(_inFrame)) {
      return (null, _retake);
    }
  }
  final loops = [
    for (final eye in eyes)
      (eye.first == eye.last ? eye.take(eye.length - 1) : eye)
          .map(metric)
          .toList(),
  ];
  if (loops.any((eye) => eye.toSet().length != eye.length)) {
    return (null, _retake);
  }
  if (_center(loops.first).dx > _center(loops.last).dx) {
    loops.add(loops.removeAt(0));
  }
  final a = _center(loops.first), b = _center(loops.last);
  final span = b - a;
  final separation = span.distance;
  if (!separation.isFinite || separation < .018) return (null, _retake);
  final axis = span / separation;
  if (axis.dx < .72) return (null, _frontal);
  final origin = (a + b) / 2;
  Offset project(Offset p) {
    final d = (p - origin) / separation;
    return Offset(
      d.dx * axis.dx + d.dy * axis.dy,
      d.dy * axis.dx - d.dx * axis.dy,
    );
  }

  // A pronounced sideways turn can shorten one eye or displace the mouth
  // relative to the axis, even with both landmark loops present.
  final lips = face.region('outerLips');
  if (lips.isNotEmpty) {
    final mouth = project(_center(lips.map(metric).toList()));
    if (!mouth.isFinite ||
        mouth.dx.abs() > .30 ||
        mouth.dy < .33 ||
        mouth.dy > 2.35) {
      return (null, _frontal);
    }
  }
  final left = _eye(loops.first.map(project).toList(), right: false);
  final right = _eye(loops.last.map(project).toList(), right: true);
  if (left == null || right == null) return (null, _retake);
  if (math.min(left.opening, right.opening) < .13) return (null, _blink);
  if (math.min(left.width, right.width) <
          .76 * math.max(left.width, right.width) ||
      math.min(left.opening, right.opening) <
          .62 * math.max(left.opening, right.opening) ||
      (left.lift - right.lift).abs() > .22) {
    return (null, _frontal);
  }

  final pair = (left: left, right: right);
  final shape = switch (_opening(pair)) {
    < .245 => '眼部轮廓偏修长',
    > .355 => '眼部轮廓偏圆润',
    _ => '眼部轮廓呈柔和弧形',
  };
  final tail = switch (_lift(pair)) {
    < -.075 => '眼尾略向下',
    > .075 => '眼尾略上扬',
    _ => '眼头与眼尾高度相近',
  };
  return (pair, '这张照片里，$shape，$tail。');
}

/// Walk the two lid arcs in either winding order. Interpolate both at the
/// same horizontal fractions. This gives sparse Vision loops and denser
/// mesh contours comparable gap estimates without assuming landmark indices.
_Eye? _eye(List<Offset> loop, {required bool right}) {
  int lo = 0, hi = 0;
  for (var i = 1; i < loop.length; i++) {
    if (loop[i].dx < loop[lo].dx) lo = i;
    if (loop[i].dx > loop[hi].dx) hi = i;
  }
  final width = loop[hi].dx - loop[lo].dx;
  if (width < .22 || width > .76) return null;
  final rise = (loop[hi].dy - loop[lo].dy) / width;
  if (rise.abs() > .41) return null;
  List<Offset> arc(int direction) {
    final line = <Offset>[Offset.zero];
    for (var i = lo; i != hi;) {
      i = (i + direction) % loop.length;
      final p = (loop[i] - loop[lo]) / width;
      if (p.dx < line.last.dx - .035 || (p.dy - rise * p.dx).abs() > .62) {
        return const [];
      }
      line.add(p);
    }
    return line;
  }

  final a = arc(1), b = arc(-1);
  if (a.length < 4 || b.length < 4) return null;
  double height(List<Offset> line, double x) {
    final i = line.indexWhere((p) => p.dx >= x);
    return Offset.lerp(
      line[i - 1],
      line[i],
      (x - line[i - 1].dx) / (line[i].dx - line[i - 1].dx),
    )!.dy;
  }

  double gap(double t) => height(a, t) - height(b, t);
  final mid = gap(.5), l = gap(.3), r = gap(.7);
  if (mid * l < 0 || mid * r < 0 || mid.abs() > .66) return null;
  final opening = (l + 2 * mid + r).abs() / 4;
  if (opening > .62 || (l - r).abs() > .29) return null;
  return (width: width, opening: opening, lift: right ? -rise : rise);
}

double _opening(_Pair pair) => (pair.left.opening + pair.right.opening) / 2;
double _lift(_Pair pair) => (pair.left.lift + pair.right.lift) / 2;

// Entries refer to the same six-zone templates as LashMapSpec and the
// renderer. Never insert the lower-lid style (5) into an upper-lid trial.
List<int> _rank(LashGoal goal, _Pair? pair) {
  final narrow = pair != null && _opening(pair) < .245;
  final round = pair != null && _opening(pair) > .355;
  final low = pair != null && _lift(pair) < -.075;
  return switch (goal) {
    LashGoal.natural when narrow => const [6, 0, 9],
    LashGoal.natural when round => const [0, 12, 9],
    LashGoal.natural => const [0, 6, 9],
    LashGoal.open when round => const [6, 4, 0],
    LashGoal.open => const [4, 6, 0],
    LashGoal.extend when low => const [10, 8, 11],
    LashGoal.extend when narrow => const [10, 1, 7],
    LashGoal.extend => const [1, 7, 10],
    LashGoal.volume when narrow || low => const [11, 13, 3],
    LashGoal.volume => const [3, 11, 12],
    LashGoal.texture when low => const [13, 2, 8],
    LashGoal.texture when narrow => const [8, 2, 13],
    LashGoal.texture => const [2, 8, 13],
  };
}

MakeupLayer _effect(int style, LashGoal goal, _Eye? eye) {
  final (length, curl, sweep, amount) = switch (goal) {
    LashGoal.natural => (.94, .97, .025, .61),
    LashGoal.open => (1.04, 1.09, .0, .69),
    LashGoal.extend => (1.03, 1.01, .16, .70),
    LashGoal.volume => (1.02, 1.04, .05, .86),
    LashGoal.texture => (1.05, 1.01, .04, .77),
  };
  final palette = MakeupPart.lashes.palette;
  final tint = switch (style) {
    9 => 3,
    6 || 0 => 1,
    12 when goal == LashGoal.natural => 1,
    _ => 0,
  };
  // Quantized bands avoid assigning different settings to the two eyes for
  // subpixel detector noise. Keep the small changes independently editable.
  final slim = eye != null && eye.opening < .245;
  final round = eye != null && eye.opening > .355;
  final low = eye != null && eye.lift < -.075;
  final high = eye != null && eye.lift > .075;
  final strongCurl = LashMapSpec.forStyle(style).curl == 'D';
  return MakeupLayer(
    style: style,
    color: palette[tint],
    length:
        length +
        (slim
            ? -.04
            : round
            ? .02
            : 0),
    curl:
        curl +
        (low
            ? .08
            : high
            ? -.03
            : 0) +
        (slim ? .04 : 0) -
        (strongCurl ? .04 : 0),
    sweep:
        sweep +
        (low
            ? -.06
            : high
            ? .025
            : 0),
    amount:
        amount +
        (slim
            ? -.055
            : round
            ? .025
            : 0),
  );
}

String _reason(int style, _Pair? pair) {
  final low = pair != null && _lift(pair) < -.075;
  final narrow = pair != null && _opening(pair) < .245;
  final round = pair != null && _opening(pair) > .355;
  return switch (style) {
    0 when round => '眼部轮廓偏圆润，短毛沿中段轻轻加长，用可可棕柔化根部。',
    0 => '眼中稍长，两端逐渐收短。可可棕让根部过渡更柔和。',
    1 => '最长段放在外侧倒数第二区，末端回短，横向延伸更明显。',
    2 => '中外段排出清晰尖峰，短毛穿插在长束之间，保留间隙。',
    3 => '用窄扇增加浓度，搭配更卷的弧线，突出眼中到外侧的轮廓。',
    4 when narrow => '轮廓偏修长，把最长两区放在中央，向上打开视线。',
    4 => '中央两区等长，两端逐级收短，强调圆润的上弧线。',
    6 when round => '眼部轮廓偏圆润，用轻透长毛提亮眼中，保留原有弧线。',
    6 when narrow => '轮廓偏修长，减少根部浓度，靠长短交替突出眼中弧线。',
    6 => '长短毛交替，眼中向上舒展，留出轻透的间隙。',
    7 => '只加深外半段，保留眼头原貌，突出眼尾线条。',
    8 when narrow => '轮廓偏修长，减淡根部和束间浓度，让毛尖保持清晰。',
    8 => '合拢窄束，长短错落，把清晰的毛尖集中在中外段。',
    9 => '灰棕色短毛顺着原有弧度排开，轮廓更轻柔。',
    10 when low => '眼尾略向下，最长段提前到第四区，逐级收尾，减少末端重量感。',
    10 => '第四区达到峰值，最后两区逐步收短，拉长时保留上扬感。',
    11 when low => '眼尾略向下，浓度集中在中外段，最后一区收短。',
    11 when narrow => '轮廓偏修长，用轻扇增加层次，减淡根部，保留透光感。',
    11 => '用轻扇铺出柔和层次，眼中到外侧自然过渡。',
    12 => '相邻毛尖轻微交叠，让睫毛显得蓬松又有层次。',
    13 when low => '眼尾略向下，用中段长束突出毛尖，外角逐渐变轻。',
    13 => '长束形成尖峰，短扇填补空隙，兼顾束感与浓度。',
    _ => LashMapSpec.forStyle(style).tip,
  };
}
