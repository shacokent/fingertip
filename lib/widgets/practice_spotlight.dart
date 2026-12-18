import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/guide_preferences.dart';

/// A step describes the real editor control. Advancement belongs to its
/// existing callback, so tapping a picture of a control never counts as editing.
@immutable
class PracticeStep {
  const PracticeStep({
    required this.flow,
    required this.id,
    required this.number,
    required this.total,
    required this.title,
    required this.instruction,
    required this.target,
    this.focusRect,
    this.motion,
    this.clearance = 0,
    this.icon = Icons.touch_app_rounded,
    this.reveal = false,
    this.actionLabel,
    this.onAction,
  }) : assert(number > 0 && number <= total),
       assert((actionLabel == null) == (onAction == null));

  final GuidePractice flow;
  final String id, title, instruction;
  final int number, total;
  final GlobalKey target;
  final Rect? Function(RenderBox box)? focusRect;
  final Listenable? motion;

  /// Leave room for nearby handles beyond the highlighted example.
  final double clearance;
  final IconData icon;
  final bool reveal;
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// The scrim only paints. All gestures, including two-finger zoom, go to the
/// original controls. Hide the guide for the full duration of a gesture.
class PracticeSpotlight extends StatefulWidget {
  const PracticeSpotlight({
    super.key,
    required this.step,
    required this.touching,
    required this.onSkip,
  });

  final PracticeStep step;
  final bool touching;
  final VoidCallback onSkip;

  @override
  State<PracticeSpotlight> createState() => _PracticeSpotlightState();
}

class _PracticeSpotlightState extends State<PracticeSpotlight> {
  Rect? _focus;
  bool _pending = false;
  bool _reveal = true;
  ScrollPosition? _scroll;

  @override
  void initState() {
    super.initState();
    widget.step.motion?.addListener(_measure);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    _reveal = true;
    _measure();
  }

  @override
  void didUpdateWidget(PracticeSpotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.step;
    if (oldWidget.step.motion != next.motion) {
      oldWidget.step.motion?.removeListener(_measure);
      next.motion?.addListener(_measure);
    }
    if (oldWidget.step.id != next.id || oldWidget.step.target != next.target) {
      _focus = null;
      _reveal = true;
    }
    _measure();
  }

  @override
  void dispose() {
    widget.step.motion?.removeListener(_measure);
    _scroll?.removeListener(_measure);
    super.dispose();
  }

  void _measure() {
    if (_pending || !mounted) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!mounted || widget.touching) return;
      final rect = _bounds();
      if (rect != _focus) setState(() => _focus = rect);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Rect? _bounds() {
    final step = widget.step;
    final anchor = step.target.currentContext;
    final surface = context.findRenderObject();
    final box = anchor?.findRenderObject();
    if (anchor == null ||
        box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty ||
        surface is! RenderBox ||
        !surface.hasSize ||
        surface.size.isEmpty) {
      return null;
    }
    final scrollable = Scrollable.maybeOf(anchor);
    final position = scrollable?.position;
    if (_scroll != position) {
      _scroll?.removeListener(_measure);
      _scroll = position;
      _scroll?.addListener(_measure);
    }
    final focus = step.focusRect;
    final local = focus == null ? Offset.zero & box.size : focus(box);
    if (local == null || !local.isFinite || local.isEmpty) return null;
    final rect = MatrixUtils.transformRect(box.getTransformTo(surface), local);
    if (!rect.isFinite || rect.isEmpty) return null;
    var clip = Offset.zero & surface.size;
    final viewport = scrollable?.context.findRenderObject();
    if (viewport is RenderBox && viewport.hasSize) {
      clip = clip.intersect(
        MatrixUtils.transformRect(
          viewport.getTransformTo(surface),
          Offset.zero & viewport.size,
        ),
      );
      if (_reveal &&
          step.reveal &&
          position != null &&
          position.hasContentDimensions &&
          (!clip.inflate(.5).contains(rect.topLeft) ||
              !clip.inflate(.5).contains(rect.bottomRight))) {
        _reveal = false;
        position.ensureVisible(box, alignment: .5);
        _measure();
        return null;
      }
    }
    _reveal = false;
    final shown = rect.intersect(clip);
    if (shown.isEmpty || shown.shortestSide < 2) return null;
    return shown.inflate(5).intersect((Offset.zero & surface.size).deflate(2));
  }

  @override
  Widget build(BuildContext context) {
    final focus = _focus;
    if (focus == null || widget.touching) return const SizedBox.expand();
    return Stack(
      key: const ValueKey('practice-spotlight'),
      fit: StackFit.expand,
      children: [
        IgnorePointer(child: CustomPaint(painter: _SpotlightPainter(focus))),
        CustomSingleChildLayout(
          delegate: _CardPlacement(focus, widget.step.clearance),
          child: _PracticeCard(step: widget.step, onSkip: widget.onSkip),
        ),
      ],
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter(this.focus);
  final Rect focus;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = math.min(18.0, focus.shortestSide / 2);
    final window = RRect.fromRectAndRadius(focus, Radius.circular(radius));
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(window);
    canvas.drawPath(shade, Paint()..color = const Color(0xA21F121A));
    canvas.drawRRect(
      window,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFE3AB),
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter oldDelegate) =>
      focus != oldDelegate.focus;
}

/// A compact sheet sits close to the target. Choose a side column in
/// landscape if there isn't enough vertical room above or below it.
class _CardPlacement extends SingleChildLayoutDelegate {
  const _CardPlacement(this.focus, this.clearance);
  final Rect focus;
  final double clearance;

  Rect _lane(Size size) {
    const gap = 14.0;
    final safe = (Offset.zero & size).deflate(10);
    final above = Rect.fromLTRB(
      safe.left,
      safe.top,
      safe.right,
      focus.top - gap,
    );
    final below = Rect.fromLTRB(
      safe.left,
      focus.bottom + gap,
      safe.right,
      safe.bottom,
    );
    final vertical = above.height >= below.height ? above : below;
    if (vertical.height >= 154) return vertical;
    final left = Rect.fromLTRB(
      safe.left,
      safe.top,
      focus.left - gap,
      safe.bottom,
    );
    final right = Rect.fromLTRB(
      focus.right + gap,
      safe.top,
      safe.right,
      safe.bottom,
    );
    final side = left.width > right.width ? left : right;
    if (side.width >= 250) return side;
    return vertical.height >= 68 ? vertical : safe;
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final lane = _lane(constraints.biggest);
    return BoxConstraints.tightFor(
      width: math.max(0, math.min(lane.width, 356)),
    ).copyWith(maxHeight: math.max(0, lane.height));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final lane = _lane(size);
    final x = (focus.center.dx - childSize.width / 2).clamp(
      lane.left,
      math.max(lane.left, lane.right - childSize.width),
    );
    final double y;
    final space = math.min(
      clearance,
      math.max(0.0, lane.height - childSize.height),
    );
    if (lane.bottom <= focus.top) {
      y = lane.bottom - childSize.height - space;
    } else if (lane.top >= focus.bottom) {
      y = lane.top + space;
    } else {
      y = (focus.center.dy - childSize.height / 2).clamp(
        lane.top,
        math.max(lane.top, lane.bottom - childSize.height),
      );
    }
    return Offset(x.toDouble(), y);
  }

  @override
  bool shouldRelayout(_CardPlacement oldDelegate) =>
      focus != oldDelegate.focus || clearance != oldDelegate.clearance;
}

class _PracticeCard extends StatelessWidget {
  const _PracticeCard({required this.step, required this.onSkip});
  final PracticeStep step;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    const wine = Color(0xFF803E50);
    return Material(
      key: ValueKey(step.id),
      color: const Color(0xFFFFFCFA),
      elevation: 6,
      shadowColor: const Color(0x660E0410),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(15, 6, 10, 14),
        child: Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: const Color(0xFFF6E4E7),
                    child: Icon(step.icon, size: 18, color: wine),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      step.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF39232C),
                      ),
                    ),
                  ),
                  Text(
                    '${step.number}/${step.total}',
                    semanticsLabel: '第 ${step.number} 步，共 ${step.total} 步',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: wine,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('practice-skip'),
                    onPressed: onSkip,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                    ),
                    child: const Text(
                      '跳过',
                      style: TextStyle(color: Color(0xFF735D66), fontSize: 13),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6, left: 1, top: 2),
                child: Text(
                  step.instruction,
                  style: const TextStyle(
                    height: 1.45,
                    color: Color(0xFF55454B),
                    fontSize: 14,
                  ),
                ),
              ),
              if (step.actionLabel case final label?)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: const ValueKey('practice-action'),
                    onPressed: step.onAction,
                    child: Text(label),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
