import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../models/polish_shape.dart';
import '../services/nail_renderer.dart';

/// The brackets live in the viewport, so their weight and clearance stay
/// constant under zoom. They never participate in hit testing or export.
class PolishSelectionFrame extends StatelessWidget {
  const PolishSelectionFrame({
    super.key,
    required this.nail,
    required this.shape,
    required this.length,
    required this.renderer,
    required this.view,
    required this.origin,
    required this.scale,
  });

  final NailRegion nail;
  final PolishShape shape;
  final double length;
  final NailRenderer renderer;
  final TransformationController view;
  final Offset origin;
  final double scale;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: Listenable.merge([view, renderer]),
      builder: (context, _) {
        final bounds = renderer.polishBounds(nail, shape, length);
        final matrix = view.value.clone()
          ..translateByDouble(
            origin.dx + nail.center.dx * scale,
            origin.dy + nail.center.dy * scale,
            0,
            1,
          )
          ..rotateZ(nail.angle)
          ..scaleByDouble(scale, scale, 1, 1);
        final center = MatrixUtils.transformPoint(matrix, bounds.center);
        final axis = Offset(matrix.entry(0, 0), matrix.entry(1, 0));
        final frame = Rect.fromCenter(
          center: center,
          width: bounds.width * axis.distance,
          height: bounds.height * axis.distance,
        ).inflate(4);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: frame,
              child: Transform.rotate(
                angle: axis.direction,
                child: const CustomPaint(
                  key: ValueKey('polish-selection-frame'),
                  painter: PolishCorners(),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Shared with the single-finger example in the usage guide.
class PolishCorners extends CustomPainter {
  const PolishCorners();

  @override
  void paint(Canvas canvas, Size size) {
    final arm = math.min(14.0, size.shortestSide * .3);
    final radius = math.min(5.0, arm * .6);
    final path = Path();
    for (final dx in [-1, 1]) {
      for (final dy in [-1, 1]) {
        final x = dx == 1 ? 0.0 : size.width;
        final y = dy == 1 ? 0.0 : size.height;
        path
          ..moveTo(x + dx * arm, y)
          ..lineTo(x + dx * radius, y)
          ..quadraticBezierTo(x, y, x, y + dy * radius)
          ..lineTo(x, y + dy * arm);
      }
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4
      ..color = const Color(0xff803e50);
    canvas.drawPath(path, stroke);
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(PolishCorners oldDelegate) => false;
}
