import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../models/press_on.dart';
import '../services/nail_renderer.dart';

/// Frame and hit targets are in viewport pixels. Only the placement is in
/// photo space, so zooming does not enlarge the handles or edit the design.
class PressOnFrame extends StatelessWidget {
  const PressOnFrame({
    super.key,
    required this.nail,
    required this.style,
    required this.renderer,
    required this.view,
    required this.viewport,
    required this.origin,
    required this.scale,
    required this.onChange,
  });

  final NailRegion nail;
  final PressOnStyle style;
  final NailRenderer renderer;
  final TransformationController view;
  final Size viewport;
  final Offset origin;
  final double scale;
  final void Function(PressOnStyle next, bool first) onChange;

  _Placement _placement(Matrix4 matrix) {
    final tip = renderer.placedTip(nail, style);
    final center = MatrixUtils.transformPoint(
      matrix,
      origin + tip.center * scale,
    );
    final factor =
        scale *
        math.sqrt(
          math.pow(matrix.entry(0, 0), 2) + math.pow(matrix.entry(1, 0), 2),
        );
    final angle =
        tip.angle + math.atan2(matrix.entry(1, 0), matrix.entry(0, 0));
    return _Placement(
      center,
      Size(
        math.max(38, tip.width * factor + 14),
        math.max(48, tip.height * factor + 14),
      ),
      angle,
      viewport,
    );
  }

  // Capture the starting transform and style once. Every update derives from
  // them, avoiding drift, wrap jumps at ±180° and multiple undo steps.
  ValueChanged<Offset>? pickDrag(Offset down) {
    final frame = _placement(view.value);
    if (!frame.visible) return null;
    final inverse = Matrix4.inverted(view.value);
    Offset photoPoint(Offset p) =>
        (MatrixUtils.transformPoint(inverse, p) - origin) / scale;
    final start = photoPoint(down);
    final anchor = renderer.placedTip(nail, style).center;
    final move = (down - frame.move).distance;
    final turn = (down - frame.turn).distance;
    final rotate = turn <= 23 && turn < move;
    if (!rotate && move > 23 && !renderer.hitsTip(nail, style, start)) {
      return null;
    }
    final startVector = down - frame.center;
    var previous = style.fit;
    var first = true;
    return (now) {
      final PressOnStyle next;
      if (rotate) {
        final vector = now - frame.center;
        if (vector.distance < 8) return;
        final change =
            (vector.direction - startVector.direction) * 180 / math.pi;
        next = style.change(fit: style.fit.rotated(style.fit.degrees + change));
      } else {
        // Leave the centre in the actual photo, even on letterboxed screens.
        final target = anchor + (photoPoint(now) - start);
        final constrained = Offset(
          target.dx.clamp(0.0, renderer.photo.width.toDouble()),
          target.dy.clamp(0.0, renderer.photo.height.toDouble()),
        );
        next = style.move(constrained - anchor, nail);
      }
      if (next.fit == previous) return;
      previous = next.fit;
      onChange(next, first);
      first = false;
    };
  }

  bool onHandle(Offset scenePoint) {
    final frame = _placement(view.value);
    final p = MatrixUtils.transformPoint(view.value, scenePoint);
    return frame.visible &&
        ((p - frame.move).distance <= 15 || (p - frame.turn).distance <= 15);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Matrix4>(
    valueListenable: view,
    builder: (context, matrix, _) {
      final frame = _placement(matrix);
      if (!frame.visible) return const SizedBox.shrink();
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: frame.center,
              width: frame.size.width,
              height: frame.size.height,
            ),
            child: Transform.rotate(
              angle: frame.angle,
              child: DecoratedBox(
                key: const ValueKey('tip-selection-frame'),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: Colors.white, width: 1.4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88351c24),
                      blurRadius: 2,
                      blurStyle: BlurStyle.outer,
                    ),
                  ],
                ),
              ),
            ),
          ),
          _handle(
            frame.move,
            'tip-move-handle',
            '拖动移动甲片',
            Icons.open_with_rounded,
          ),
          _handle(
            frame.turn,
            'tip-rotate-handle',
            '拖动旋转甲片',
            Icons.rotate_right_rounded,
          ),
        ],
      );
    },
  );

  Widget _handle(Offset at, String key, String label, IconData icon) =>
      Positioned(
        left: at.dx - 22,
        top: at.dy - 22,
        child: Semantics(
          label: label,
          child: SizedBox.square(
            key: ValueKey(key),
            dimension: 44,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xff873d52),
                  border: Border.all(color: Colors.white, width: 1.6),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66351c24),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Icon(icon, size: 17, color: Colors.white),
              ),
            ),
          ),
        ),
      );
}

class _Placement {
  _Placement(this.center, this.size, this.angle, this.viewport);

  final Offset center;
  final Size size;
  final double angle;
  final Size viewport;
  bool get visible => (Offset.zero & viewport).inflate(14).contains(center);

  late final _diagonal =
      Offset(
        size.width * math.cos(angle) + size.height * math.sin(angle),
        size.width * math.sin(angle) - size.height * math.cos(angle),
      ) /
      2;
  Offset get move => _pin(center - _diagonal);
  Offset get turn => _pin(center + _diagonal);

  // Shorten a clipped diagonal along its ray. Clamping x and y separately
  // would change the angle between the handle and the user's finger.
  Offset _pin(Offset p) {
    if (viewport.shortestSide < 44) return p;
    final bounds = (Offset.zero & viewport).deflate(20);
    if (bounds.contains(p)) return p;
    if (bounds.contains(center)) {
      final v = p - center;
      final x = v.dx > 0 ? bounds.right : bounds.left;
      final y = v.dy > 0 ? bounds.bottom : bounds.top;
      final t = math.min(
        v.dx == 0 ? 1.0 : (x - center.dx) / v.dx,
        v.dy == 0 ? 1.0 : (y - center.dy) / v.dy,
      );
      if (v.distance * t >= 24) return center + v * t;
    }
    return Offset(
      p.dx.clamp(bounds.left, bounds.right),
      p.dy.clamp(bounds.top, bounds.bottom),
    );
  }
}
