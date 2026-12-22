import 'dart:math' as math;
import 'dart:ui';

import 'nail_models.dart';

/// A virtual free edge. Never changes the measured nail or its edit handles.
enum PolishShape {
  natural('原甲', 0, 2, 0),
  round('短圆', .12, 2.15, 0),
  squoval('方圆', .23, 4.6, 0),
  // Zero power selects a straight edge with rounded corners in nail.frag.
  square('平头', .44, 0, 0),
  oval('椭圆', .36, 2, .07),
  almond('杏仁', .58, 1.65, .22),
  ballerina('芭蕾', .62, 9, .36);

  const PolishShape(this.label, this.length, this.power, this.taper);
  final String label;
  final double length, power, taper;

  /// From the full-width shoulder (0) to the tip (1).
  /// The shader uses these same parameters for color and texture placement.
  double radiusAt(double t) {
    if (this == square) {
      // Straight sides, then a small quarter-ellipse at each outer corner.
      final corner = ((t - .95) * 20).clamp(0.0, 1.0);
      return .90 + .10 * math.sqrt(1 - corner * corner);
    }
    return math.pow(1 - math.pow(t, power), 1 / power) * (1 - taper * t * t);
  }
}

/// Immutable so undo, comparisons and different plans can share a selection.
/// A newly detected nail inherits the hand setting, never a single-finger edit.
class PolishShapes {
  const PolishShapes([this._hand = PolishShape.natural])
    : _fingers = const {},
      _handLength = null,
      _lengths = const {};
  const PolishShapes._(
    this._hand,
    this._fingers,
    this._handLength,
    this._lengths,
  );

  /// Extensions are fractions of the fitted nail width. A positive minimum
  /// retains the selected shape at the short end of a slider gesture.
  static const minLength = .01;
  static const maxLength = 1.20;

  final PolishShape _hand;
  final Map<int, PolishShape> _fingers;
  final double? _handLength;
  // An explicit null means that this nail was reset to its natural shape.
  // When styled again it starts at the preset, even on a lengthened hand.
  final Map<int, double?> _lengths;

  PolishShape operator [](int id) => _fingers[id] ?? _hand;

  double lengthOf(int id) {
    final shape = this[id];
    if (shape == PolishShape.natural) return 0;
    final custom = _lengths.containsKey(id) ? _lengths[id] : _handLength;
    return custom ?? shape.length;
  }

  PolishShapes setHand(PolishShape shape) {
    if (shape == PolishShape.natural) return const PolishShapes();
    if (_hand == shape && _fingers.isEmpty) return this;
    return PolishShapes._(shape, const {}, _handLength, _lengths);
  }

  PolishShapes setFinger(int id, PolishShape shape) {
    if (this[id] == shape) return this;
    return PolishShapes._(
      _hand,
      {..._fingers, id: shape},
      _handLength,
      shape == PolishShape.natural ? {..._lengths, id: null} : _lengths,
    );
  }

  /// Length changes preserve a mixed set of profiles. Pulling a bare nail
  /// outward gives it a round edge. Only the original preset clears a fit.
  PolishShapes setLength(double value, {int? id}) {
    if (!value.isFinite) return this;
    PolishShape extend(PolishShape shape) =>
        shape == PolishShape.natural ? PolishShape.round : shape;
    final next = value.clamp(minLength, maxLength);
    if (id != null) {
      final current = lengthOf(id);
      if (current == next || (value <= 0 && current == 0)) return this;
      return PolishShapes._(
        _hand,
        {..._fingers, id: extend(this[id])},
        _handLength,
        {..._lengths, id: next},
      );
    }
    if (value <= 0 &&
        _hand == PolishShape.natural &&
        _fingers.values.every((s) => s == PolishShape.natural)) {
      return this;
    }
    if (_handLength == next && _lengths.isEmpty) return this;
    return PolishShapes._(
      extend(_hand),
      _fingers.map((id, shape) => MapEntry(id, extend(shape))),
      next,
      const {},
    );
  }

  Map<int, PolishShape> forNails(List<NailRegion> nails) => {
    for (final n in nails)
      if (n.enabled && this[n.id] != PolishShape.natural) n.id: this[n.id],
  };

  Map<int, double> lengthsForNails(List<NailRegion> nails) => {
    for (final n in nails)
      if (n.enabled && this[n.id] != PolishShape.natural) n.id: lengthOf(n.id),
  };
}

/// Shape coordinates are relative to the original padded mask, +Y toward
/// the cuticle. The shoulder uses actual sidewalls, even for off-center nails.
class PolishProfile {
  const PolishProfile(this.shape, this.bed, this.growth);

  final PolishShape shape;
  final Rect bed;
  final double growth;
  static const shoulder = .40;

  static PolishProfile? fit(
    NailRegion nail,
    Rect? bed,
    PolishShape? shape, {
    double? length,
  }) {
    if (shape == null ||
        shape == PolishShape.natural ||
        bed == null ||
        bed.isEmpty ||
        nail.height <= 0) {
      return null;
    }
    // Scale relative to width, but cap the extension on a foreshortened nail.
    final unit = math.min(bed.width * nail.width / nail.height, bed.height);
    final amount = length != null && length.isFinite
        ? length.clamp(PolishShapes.minLength, PolishShapes.maxLength)
        : shape.length;
    return PolishProfile(shape, bed, unit * amount);
  }

  bool hits(NailRegion nail, Offset point) {
    final p = nail.toLocal(point);
    final y = p.dy / nail.height + .5;
    final start = bed.top + shoulder * bed.height;
    final t = (start - y) / (shoulder * bed.height + growth);
    if (t < 0 || t > 1) return false;
    final dx = p.dx / nail.width + .5 - bed.center.dx;
    return dx.abs() <= shape.radiusAt(t) * bed.width / 2;
  }
}
