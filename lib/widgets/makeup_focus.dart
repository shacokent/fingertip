import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/photo_makeup.dart';

enum MakeupFocus {
  face('看全妆'),
  eyes('看眼妆'),
  lips('看唇色');

  const MakeupFocus(this.label);
  final String label;

  static MakeupFocus forPart(MakeupPart? part) => switch (part) {
    MakeupPart.brows ||
    MakeupPart.shadow ||
    MakeupPart.liner ||
    MakeupPart.lashes ||
    MakeupPart.eyeCorner ||
    MakeupPart.doubleLid => eyes,
    MakeupPart.lipstick => lips,
    _ => face,
  };

  /// Frame an area of interest without changing the image or its point map.
  /// A user-rotated photo stays rotated. Both Vision's half-face outline and
  /// the full Android outline use the same eye/lip centre for whole looks.
  Matrix4 transform(
    MakeupFaceGeometry face,
    MakeupDesign design,
    Size bounds,
    Matrix4 previous,
  ) {
    if (bounds.isEmpty) return previous;
    final rect = Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, Size(face.aspect, 1), bounds).destination,
      Offset.zero & bounds,
    );
    final turn = math.atan2(previous.entry(1, 0), previous.entry(0, 0));
    final rotation = Matrix4.rotationZ(turn);
    Rect span(List<Offset> points) {
      if (points.isEmpty) return Rect.zero;
      final path = Path()
        ..addPolygon([
          for (final point in points)
            MatrixUtils.transformPoint(
              rotation,
              Offset(
                rect.left + point.dx * rect.width,
                rect.top + point.dy * rect.height,
              ),
            ),
        ], false);
      return path.getBounds();
    }

    final eyeBox = span([...face.region('eyeA'), ...face.region('eyeB')]);
    final mouth = span(makeupPoints(face, design, MakeupPart.lipstick));
    final width = face.faceWidth * rect.width;
    if (width <= 0 || eyeBox.isEmpty || mouth.isEmpty) return previous;
    final (target, scale) = switch (this) {
      MakeupFocus.face => (
        Offset.lerp(eyeBox.center, mouth.center, .34)!,
        math.min(bounds.width * .79 / width, bounds.height * .52 / width),
      ),
      MakeupFocus.eyes => (
        eyeBox.center,
        math.min(
          bounds.width * .74 / eyeBox.width,
          bounds.height * .62 / math.max(eyeBox.height, width * .38),
        ),
      ),
      MakeupFocus.lips => (
        mouth.center,
        math.min(
          bounds.width * .66 / mouth.width,
          bounds.height * .54 / mouth.height,
        ),
      ),
    };
    final factor = scale.clamp(1.0, 7.0);
    final center = bounds.center(Offset.zero) - target * factor;
    return Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(factor, factor, 1, 1)
      ..rotateZ(turn);
  }
}
