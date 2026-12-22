import 'dart:math' as math;
import 'dart:ui';

import '../services/press_art/artboard.dart';
import 'nail_models.dart';
import 'nail_sets.dart';
import 'scanned_tip.dart';

enum TipShape {
  short('短圆', 1.45),
  oval('椭圆', 1.9),
  almond('杏仁', 2.25),
  ballerina('芭蕾', 2.35);

  const TipShape(this.label, this.aspect);
  final String label;
  final double aspect;
}

enum TipCollection { jewels, studio, gems }

enum TipHand {
  left('左手'),
  right('右手');

  const TipHand(this.label);
  final String label;
  int position(int slot) => slot + (this == right ? 5 : 0);
}

/// Stable kit identifiers. Which hand is active determines the artwork,
/// independent of the order in which the visible nails are arranged.
final class PressOnKit {
  static const garnet = PressOnKit._(
    'garnet',
    '红丝绒法式',
    TipShape.oval,
    0xB86669,
    TipCollection.jewels,
  );
  static const lagoon = PressOnKit._(
    'lagoon',
    '孔雀蓝银环',
    TipShape.oval,
    0x167484,
    TipCollection.gems,
  );
  static const silk = PressOnKit._(
    'silk',
    '珍珠缎带',
    TipShape.almond,
    0xD9ACAC,
    TipCollection.jewels,
  );
  static const sky = PressOnKit._(
    'sky',
    '晴空可可',
    TipShape.short,
    0xA9DDEE,
    TipCollection.studio,
  );
  static const kiss = PressOnKit._(
    'kiss',
    '酒红唇印',
    TipShape.oval,
    0x860C20,
    TipCollection.jewels,
  );
  static const ruby = PressOnKit._(
    'ruby',
    '红宝石冰钻',
    TipShape.oval,
    0xA50D21,
    TipCollection.gems,
  );
  static const blush = PressOnKit._(
    'blush',
    '蜜桃白星',
    TipShape.short,
    0xE99293,
    TipCollection.studio,
  );
  static const lace = PressOnKit._(
    'lace',
    '莓果蕾丝',
    TipShape.short,
    0xAD2849,
    TipCollection.jewels,
  );
  static const opal = PressOnKit._(
    'opal',
    '冰蓝星轨',
    TipShape.oval,
    0x99BBBE,
    TipCollection.gems,
  );
  static const starlight = PressOnKit._(
    'starlight',
    '星夜裸茶',
    TipShape.almond,
    0xC48B78,
    TipCollection.studio,
  );
  static const tulle = PressOnKit._(
    'tulle',
    '白纱舞会',
    TipShape.almond,
    0xD5A79F,
    TipCollection.jewels,
  );
  static const butter = PressOnKit._(
    'butter',
    '金蝶流苏',
    TipShape.oval,
    0xC69D7B,
    TipCollection.gems,
  );
  static const frost = PressOnKit._(
    'frost',
    '雪蝶飞花',
    TipShape.oval,
    0xD59B92,
    TipCollection.studio,
  );
  static const bow = PressOnKit._(
    'bow',
    '樱桃点点',
    TipShape.oval,
    0xDB9F9B,
    TipCollection.jewels,
  );
  static const glaze = PressOnKit._(
    'glaze',
    '奶白渐隐',
    TipShape.oval,
    0xE9BBB2,
    TipCollection.gems,
  );
  static const duet = PressOnKit._(
    'duet',
    '粉糖可可',
    TipShape.almond,
    0xE7ABB1,
    TipCollection.studio,
  );
  static const azure = PressOnKit._(
    'azure',
    '蓝糖可可',
    TipShape.almond,
    0x9DBEC9,
    TipCollection.studio,
  );
  static const pearl = PressOnKit._(
    'pearl',
    '粉晶钻带',
    TipShape.almond,
    0xC28F89,
    TipCollection.gems,
  );

  static const values = [
    garnet,
    lagoon,
    silk,
    sky,
    kiss,
    ruby,
    blush,
    lace,
    opal,
    starlight,
    tulle,
    butter,
    frost,
    bow,
    glaze,
    duet,
    azure,
    pearl,
  ];
  int get index => values.indexOf(this);

  const PressOnKit._(
    this.name,
    this.title,
    this.shape,
    this.rgb,
    this.collection, [
    this.tips,
  ]);

  /// Two rows of five, already reviewed and assigned to left and right hands.
  /// The photographed card never enters a kit, a plan or the renderer.
  factory PressOnKit.scanned(String id, String title, List<ScannedTip> tips) {
    if (!RegExp(r'^scan_[0-9]{1,20}_[0-9]{1,10}$').hasMatch(id) ||
        title.trim().isEmpty ||
        tips.length != 10 ||
        tips.any((t) => !t.aspect.isFinite || t.aspect < .5 || t.aspect > 6)) {
      throw const FormatException('套系数据不完整');
    }
    final ratios = tips.map((t) => t.aspect).toList()..sort();
    final shape = switch (ratios[4]) {
      < 1.68 => TipShape.short,
      < 2.12 => TipShape.oval,
      _ => TipShape.almond,
    };
    return PressOnKit._(
      id,
      title,
      shape,
      tips.first.color.toARGB32() & 0xffffff,
      TipCollection.studio,
      List.unmodifiable(tips),
    );
  }

  final List<ScannedTip>? tips;
  bool get isScanned => tips != null;
  ScannedTip? piece(int slot, TipHand hand) => tips?[hand.position(slot)];
  final String name, title;
  final TipShape shape;
  final int rgb;
  final TipCollection collection;

  FrontDesign? get design => _designs[name];
  static final _designs = {
    for (final item in FrontDesign.values) item.name: item,
  };
  double aspect(int slot, {TipHand hand = TipHand.left}) =>
      piece(slot, hand)?.aspect ?? design?.height(slot) ?? shape.aspect;

  // The pink and blue rows share a single physical set.
  PressOnKit forHand(TipHand hand) => switch (this) {
    duet || azure => hand == TipHand.left ? duet : azure,
    _ => this,
  };

  Map<int, PressOnStyle> arrange(List<NailRegion> nails, {TipHand? hand}) {
    final visible = NailSet.ordered(nails);
    final result = <int, PressOnStyle>{};
    for (int i = 0; i < visible.length; i += 5) {
      final group = visible.skip(i).take(5).toList();
      // Start with the wider end. Occlusion can make this ambiguous, so
      // allow reversing or choosing any individual piece in the editor.
      final flip = group.first.width < group.last.width;
      for (final (j, nail) in group.indexed) {
        final slot = group.length == 1
            ? 0
            : (j * 4 / (group.length - 1)).round();
        result[nail.id] = PressOnStyle(
          this,
          flip ? 4 - slot : slot,
          hand: hand,
        );
      }
    }
    return result;
  }
}

typedef TipFit = ({Offset shift, double scale, double degrees, bool flipped});
const defaultTipFit = (
  shift: Offset.zero,
  scale: 1.0,
  degrees: 0.0,
  flipped: false,
);

extension TipFitAdjustments on TipFit {
  static const minPercent = 55;
  static const maxPercent = 175;

  TipFit resized(double scale) => (
    shift: shift,
    scale: scale.clamp(minPercent / 100, maxPercent / 100),
    degrees: degrees,
    flipped: flipped,
  );

  TipFit rotated(double degrees) {
    final angle = degrees.remainder(360);
    return (
      shift: shift,
      scale: scale,
      degrees: angle > 180
          ? angle - 360
          : angle < -180
          ? angle + 360
          : angle,
      flipped: flipped,
    );
  }

  /// Correct the direction of the free edge as well as the artwork. A
  /// rotation gesture, in contrast, always turns about the current centre.
  TipFit flip() => (
    shift: shift,
    scale: scale,
    degrees: degrees > 0 ? degrees - 180 : degrees + 180,
    flipped: !flipped,
  );
}

/// Placement belongs to the look, never to the shared segmentation mask.
class PressOnStyle extends NailStyle {
  factory PressOnStyle(
    PressOnKit kit,
    int slot, {
    TipFit fit = defaultTipFit,
    TipHand? hand,
  }) {
    final side =
        hand ?? (kit == PressOnKit.azure ? TipHand.right : TipHand.left);
    final row = kit.forHand(side);
    return PressOnStyle._(
      row,
      slot,
      side,
      fit,
      row.shape,
      row.aspect(slot, hand: side),
    );
  }

  PressOnStyle._(
    this.kit,
    this.slot,
    this.hand,
    this.fit,
    this._fitShape,
    this._fitAspect,
  ) : assert(slot >= 0 && slot < 5),
      super(
        'press_${kit.name}_${hand.name}_$slot',
        '${kit.title} · ${hand.label} ${slot + 1}',
        '穿戴甲 · ${kit.shape.label}',
        kit.piece(slot, hand)?.color ?? Color(0xff000000 | kit.rgb),
        NailPattern.solid,
      );
  final PressOnKit kit;
  final int slot;
  final TipHand hand;
  final TipFit fit;

  // The original shape determines both the width at 100% and the distance
  // from the nail bed to the tip centre. Carry that calibration through
  // swaps so a different aspect ratio only changes the new tip's length.
  final TipShape _fitShape;
  final double _fitAspect;

  bool get hasManualFit =>
      fit != defaultTipFit ||
      _fitShape != kit.shape ||
      _fitAspect != kit.aspect(slot, hand: hand);

  bool samePlacement(PressOnStyle other) =>
      fit == other.fit &&
      _fitShape == other._fitShape &&
      _fitAspect == other._fitAspect;

  /// Always take manual adjustments from the destination finger. The new
  /// design may itself be from another edited nail when reversing a set.
  PressOnStyle replacing(PressOnStyle? previous) {
    if (previous == null || !previous.hasManualFit) return resetFit();
    return PressOnStyle._(
      kit,
      slot,
      hand,
      previous.fit,
      previous._fitShape,
      previous._fitAspect,
    );
  }

  PressOnStyle resetFit() =>
      hasManualFit ? PressOnStyle(kit, slot, hand: hand) : this;

  PressOnStyle change({int? slot, TipFit? fit, TipHand? hand}) {
    final side = hand ?? this.hand;
    return PressOnStyle._(
      kit.forHand(side),
      slot ?? this.slot,
      side,
      fit ?? this.fit,
      _fitShape,
      _fitAspect,
    );
  }

  PressOnStyle move(Offset photoDelta, NailRegion nail) {
    final shifted = fit.shift + photoDelta / nail.width;
    return change(
      fit: (
        shift: Offset(shifted.dx.clamp(-3, 3), shifted.dy.clamp(-3, 3)),
        scale: fit.scale,
        degrees: fit.degrees,
        flipped: fit.flipped,
      ),
    );
  }

  /// Fit the original shape once, then resize and rotate about its centre.
  /// The cuticle anchors the initial placement and the explicit flip only.
  NailRegion place(NailRegion nail, Rect bounds) {
    final width = bounds.width * nail.width;
    final height = bounds.height * nail.height;
    // Allow for rounded edges while limiting sideways overhang for unusually
    // narrow masks. A short style may need manual sizing on a very long nail.
    final taper = _fitShape == TipShape.short ? 1.03 : 1.085;
    final nativeWidth = (height * taper / _fitAspect).clamp(
      width * 1.045,
      width * 1.20,
    );
    final overhang = math.max(0.0, nativeWidth * _fitAspect - height);
    final placedWidth = nativeWidth * fit.scale;
    final local = bounds.center - const Offset(.5, .5);
    final anchor = Offset(
      local.dx * nail.width,
      local.dy * nail.height + (fit.flipped ? .5 : -.5) * overhang,
    ).rotateBy(nail.angle);
    return nail.copyWith(
      center: nail.center + anchor + fit.shift * nail.width,
      angle: nail.angle + fit.degrees * math.pi / 180,
      width: placedWidth,
      height: placedWidth * kit.aspect(slot, hand: hand),
    );
  }
}

extension on Offset {
  Offset rotateBy(double a) => Offset(
    dx * math.cos(a) - dy * math.sin(a),
    dx * math.sin(a) + dy * math.cos(a),
  );
}
