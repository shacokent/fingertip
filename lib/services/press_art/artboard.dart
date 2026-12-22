import 'dart:ui';

import 'press_on_gems.dart';
import 'press_on_studio.dart';
import 'salon_ribbon_art.dart';

// Approved front-view drawings. The photo catalogue is never
// loaded by this library and there are no raw image coordinates here.
enum Profile {
  // Each side enters the widest point with a vertical tangent. The
  // horizontal tangents at the root and at the tip avoid a centre cusp.
  // 'taper' moves the second control point inwards, narrowing the tip.
  velvet(39, 8, 114, 6),
  narrow(30, 13, 69, 27),
  cloud(41, 9, 108, 6),
  lip(32, 15, 93, 15),
  jewel(38, 12, 101, 11),
  peach(52, 21, 107, 8),
  berry(28, 4, 101, 8),
  ice(41, 13, 106, 8),
  veil(28, 8, 71, 29),
  snow(38, 15, 97, 15),
  cherry(24, 3, 111, 7),
  milk(37, 12, 106, 12),
  crystal(31, 12, 82, 22);

  const Profile(this.shoulder, this.crown, this.rail, this.taper);
  final double shoulder, crown, rail, taper;
  Path get outline => Path()
    ..moveTo(50, 0)
    ..cubicTo(9, 0, 0, crown, 0, shoulder)
    ..cubicTo(0, rail, taper, 150, 50, 150)
    ..cubicTo(100 - taper, 150, 100, rail, 100, shoulder)
    ..cubicTo(100, crown, 91, 0, 50, 0)
    ..close();
}

enum FrontDesign {
  garnet('01', '红丝绒法式', Profile.velvet, [2.02, 2.40, 2.38, 2.42, 2.66]),
  silk('03', '珍珠缎带', Profile.narrow, [2.38, 3.05, 2.97, 3.08, 3.32]),
  sky('04', '晴空可可', Profile.cloud, [1.56, 1.81, 1.78, 1.8, 1.99]),
  kiss('05', '酒红唇印', Profile.lip, [2.14, 2.58, 2.51, 2.56, 2.94]),
  ruby('06', '红宝石冰钻', Profile.jewel, [1.92, 2.10, 2.13, 2.13, 2.41]),
  blush('07', '蜜桃白星', Profile.peach, [1.64, 1.91, 1.86, 1.88, 2.02]),
  lace('08', '莓果蕾丝', Profile.berry, [1.58, 1.97, 1.90, 1.96, 2.14]),
  opal('09', '冰蓝星轨', Profile.ice, [2.01, 2.39, 2.20, 2.29, 2.57]),
  tulle('11', '白纱舞会', Profile.veil, [2.88, 3.33, 3.27, 3.39, 3.68]),
  frost('13', '雪蝶飞花', Profile.snow, [1.98, 2.23, 2.21, 2.22, 2.47]),
  bow('14', '樱桃点点', Profile.cherry, [1.92, 2.35, 2.26, 2.35, 2.72]),
  glaze('15', '奶白渐隐', Profile.milk, [2.33, 2.57, 2.66, 2.86, 3.09]),
  pearl('18', '粉晶钻带', Profile.crystal, [2.45, 2.81, 2.83, 2.91, 3.19]);

  const FrontDesign(this.id, this.label, this.profile, this.aspects);
  final String id, label;
  final Profile profile;
  final List<double> aspects;

  bool get isJewel =>
      const [garnet, silk, kiss, lace, tulle, bow].contains(this);
  bool get isStudio => const [sky, blush, frost].contains(this);
  bool hasRelief(int pos) => switch (this) {
    silk => pos % 5 == 1 || pos % 5 == 3,
    kiss => pos == 3 || pos == 7,
    tulle => pos % 5 == 0 || pos % 5 == 2 || pos % 5 == 3,
    _ => false,
  };
  bool respondsToLight(int pos) => switch (this) {
    sky => const [0, 2, 3].contains(pos % 5),
    silk || ruby => true,
    _ => hasRelief(pos),
  };
  double margin(int pos) =>
      this == tulle && pos % 5 == 3 ? .62 : (hasRelief(pos) ? .29 : .025);
  double height(int pos) => aspects[pos % 5];
}

void _paintFrontSheen(Canvas canvas, Path clip, double d, double gloss) {
  const whole = Rect.fromLTWH(0, 0, 100, 150);
  // Applying the tint source-atop preserves the alpha of the clear edge.
  canvas.drawRect(
    whole,
    Paint()
      ..blendMode = BlendMode.srcATop
      ..shader = Gradient.linear(
        const Offset(0, 75),
        const Offset(100, 75),
        const [
          Color(0x5824091b),
          Color(0x202a1015),
          Color(0x00ffffff),
          Color(0x12ffefe4),
          Color(0x1f2d111d),
          Color(0x602a1022),
        ],
        [0, .1, .38 + d * .07, .63 + d * .11, .87, 1],
      ),
  );
  canvas.drawPath(
    clip,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..blendMode = BlendMode.srcATop
      ..color = const Color(0x4438201c),
  );
  if (gloss <= 0) return;
  final intensity = (gloss / .65).clamp(0.0, 1.7);
  canvas.save();
  canvas.translate(50 + d * 24, 50 - d * 6);
  canvas.rotate(.055 * d);
  canvas.scale(1, 2.35);
  canvas.drawCircle(
    Offset.zero,
    14,
    Paint()
      ..blendMode = BlendMode.srcATop
      ..shader = Gradient.radial(
        Offset.zero,
        14,
        [
          Color(0x38ffffff).withAlpha((56 * intensity).round()),
          Color(0x18fffefc).withAlpha((24 * intensity).round()),
          const Color(0x00ffffff),
        ],
        const [0, .4, 1],
      ),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-2, -6, 3.1, 10),
      const Radius.circular(1.55),
    ),
    Paint()
      ..blendMode = BlendMode.srcATop
      ..color = const Color(0x92fffaf7).withAlpha((146 * intensity).round())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .74),
  );
  canvas.restore();
}

/// Origin is the upper left of the nail body. Raised ornaments can extend
/// outside that rectangle. Direction is from -1 (left) to +1 (right).
void drawFrontDesign(
  Canvas canvas,
  FrontDesign draft,
  int pos,
  double width, {
  double direction = 0,
  double gloss = .65,
}) {
  RangeError.checkValueInInterval(pos, 0, 9);
  final slot = pos % 5, lower = pos >= 5;
  final aspect = draft.aspects[slot];
  final light = draft.respondsToLight(pos) ? direction.clamp(-1.0, 1.0) : 0.0;
  final path = draft.profile.outline;
  void art({bool raised = false}) {
    canvas.save();
    canvas.translate(100, 150);
    canvas.scale(-1, -1);
    if (draft.isJewel) {
      paintJewelTip(
        canvas,
        draft.name,
        slot,
        lower: lower,
        light: light,
        aspect: aspect,
        raised: raised,
      );
    } else if (draft.isStudio) {
      paintStudioTip(
        canvas,
        draft.name,
        slot,
        lower: lower,
        light: light,
        aspect: aspect,
      );
    } else {
      paintGemTip(
        canvas,
        draft.name,
        slot,
        lower: lower,
        light: light,
        aspect: aspect,
      );
    }
    canvas.restore();
  }

  canvas.save();
  canvas.scale(width / 100, width * aspect / 150);
  canvas.save();
  canvas.clipPath(path);
  canvas.saveLayer(const Rect.fromLTWH(0, 0, 100, 150), Paint());
  art();
  // Metallic powder only shifts on magnetic designs. The gloss on the
  // transparent top coat follows the lamp on every finished tip.
  _paintFrontSheen(canvas, path, direction.clamp(-1.0, 1.0) * .58 - .32, gloss);
  canvas.restore();
  canvas.restore();
  if (draft.isJewel) art(raised: true);
  canvas.restore();
}
