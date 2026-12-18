import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../services/photo_makeup.dart';
import 'photo_viewport.dart';

/// Place a single eye in the middle of the viewport using its *detected*
/// geometry. Deriving the camera from the edited points would cancel a drag.
Rect eyeFrame(
  MakeupPhoto photo,
  Size bounds,
  bool right, {
  double coverage = .67,
}) {
  final eyes = _eyeBoxes(photo);
  final src = Size(photo.image.width.toDouble(), photo.image.height.toDouble());
  if (eyes == null || bounds.isEmpty) {
    return Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, src, bounds).destination,
      Offset.zero & bounds,
    );
  }
  final center = right ? eyes.$2 : eyes.$1;
  final eyeWidth = math.max(center.width, photo.faceWidth * .10);
  final w =
      math.min(bounds.width * coverage, bounds.height * 1.13) /
      math.max(.008, eyeWidth);
  final h = w / photo.aspect;
  return Rect.fromLTWH(
    bounds.width / 2 - w * center.center.dx,
    bounds.height * .52 - h * center.center.dy,
    w,
    h,
  );
}

/// Fit both *detected* eyes into one continuous detail strip. Every edit
/// reuses the same geometry so lengths can be judged against the other eye.
Rect lashPairFrame(MakeupPhoto photo, Size size) {
  final eyes = _eyeBoxes(photo);
  if (eyes == null || size.isEmpty) return eyeFrame(photo, size, false);
  final pair = eyes.$1.expandToInclude(eyes.$2);
  final w = math.min(
    size.width * .84 / math.max(.01, pair.width),
    size.height * .61 * photo.aspect / math.max(.01, pair.height),
  );
  final h = w / photo.aspect;
  return Rect.fromLTWH(
    size.width / 2 - pair.center.dx * w,
    size.height * .51 - pair.center.dy * h,
    w,
    h,
  );
}

(Rect, Rect)? _eyeBoxes(MakeupPhoto photo) {
  final a = photo.region('eyeA'), b = photo.region('eyeB');
  if (a.isEmpty || b.isEmpty) return null;
  Rect box(List<Offset> p) => (Path()..addPolygon(p, false)).getBounds();
  final ba = box(a), bb = box(b);
  return ba.center.dx <= bb.center.dx ? (ba, bb) : (bb, ba);
}

/// The hit area is in untransformed scene coordinates. A tap on skin
/// outside either eye has no effect, even after zooming or rotating.
bool? _eyeAt((Rect, Rect)? boxes, Rect frame, Offset point) {
  if (boxes == null) return null;
  double score(Rect eye) {
    final center =
        frame.topLeft +
        Offset(eye.center.dx * frame.width, eye.center.dy * frame.height);
    final delta = point - center;
    final width = eye.width * frame.width;
    return Offset(
      delta.dx / math.max(22, width * .73),
      delta.dy / math.max(22, math.max(eye.height * frame.height, width * .49)),
    ).distanceSquared;
  }

  final left = score(boxes.$1), right = score(boxes.$2);
  if (math.min(left, right) > 1) return null;
  return left > right;
}

class LashEyePainter extends CustomPainter {
  const LashEyePainter(this.photo, this.design, this.frame);

  final MakeupPhoto photo;
  final MakeupDesign? design;
  final Rect frame;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || frame.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (design case final look?) {
      paintMakeup(canvas, frame, photo, look);
    } else {
      final img = photo.image;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        frame,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LashEyePainter old) =>
      old.design != design || old.frame != frame || old.photo != photo;
}

enum LashTool { move, curve, view }

List<Offset> _lashRoots(
  MakeupPhoto photo,
  MakeupDesign design,
  bool right,
  Rect frame,
) => makeupPoints(photo, design, MakeupPart.lashes)
    .skip(right ? 5 : 0)
    .take(5)
    .map((p) => frame.topLeft + Offset(frame.width * p.dx, frame.height * p.dy))
    .toList();

Offset _pinOffset(Size size) =>
    Offset(0, (size.height * .16).clamp(26.0, 52.0));

/// Keep the cutout on the edited eye even in a rotated or magnified pair.
/// The pins are offset in screen space, just like the actual hit targets.
Rect? lashPracticeBounds(
  MakeupPhoto photo,
  MakeupDesign design,
  TransformationController viewport,
  Size size, {
  required bool right,
  required bool pair,
  required bool curve,
}) {
  if (size.isEmpty) return null;
  final frame = pair
      ? lashPairFrame(photo, size)
      : eyeFrame(photo, size, right);
  final roots = _lashRoots(photo, design, right, frame);
  if (roots.length != 5) return null;
  Rect? bounds;
  for (final point in roots) {
    final root = MatrixUtils.transformPoint(viewport.value, point);
    final area = curve
        ? Rect.fromPoints(root, root + _pinOffset(size)).inflate(19)
        : Rect.fromCenter(center: root, width: 44, height: 86);
    bounds = bounds?.expandToInclude(area) ?? area;
  }
  final visible = bounds!.intersect(Offset.zero & size);
  return visible.isEmpty ? null : visible;
}

class LashStage extends StatefulWidget {
  const LashStage({
    super.key,
    required this.photo,
    required this.design,
    required this.right,
    required this.tool,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onStart,
    this.onEditEnd,
    required this.onInspect,
    required this.viewport,
    required this.pair,
    required this.onPair,
    required this.onEye,
  });
  final MakeupPhoto photo;
  final MakeupDesign design;
  final bool right, pair;
  final VoidCallback onPair;
  final ValueChanged<bool> onEye;
  final LashTool tool;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<Offset> onEdit;
  final VoidCallback onStart, onInspect;
  final VoidCallback? onEditEnd;
  final TransformationController viewport;

  @override
  State<LashStage> createState() => _LashStageState();
}

class _LashStageState extends State<LashStage> {
  int? _held;
  int? _pointer;
  bool _moving = false;
  bool _panInstead = false;
  static const _accent = Color(0xff77374c);

  void _release(PointerEvent e) {
    if (_held == e.pointer) setState(() => _held = null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (size.isEmpty) return const SizedBox.shrink();
      final frame = widget.pair
          ? lashPairFrame(widget.photo, size)
          : eyeFrame(widget.photo, size, widget.right);
      final eyes = widget.pair ? _eyeBoxes(widget.photo) : null;
      final original = _held != null;
      final control = widget.viewport;
      final pointMode = widget.tool == LashTool.curve && !original;
      final points = pointMode
          ? _lashRoots(widget.photo, widget.design, widget.right, frame)
          : const <Offset>[];
      final handles = _pinOffset(size);
      Offset screen(Offset p) => MatrixUtils.transformPoint(control.value, p);
      void touch(PointerDownEvent event) {
        if (_pointer != null) return;
        _pointer = event.pointer;
        _panInstead = false;
        if (!pointMode) {
          // Dragging over the reference eye must never displace the active one.
          _panInstead =
              widget.pair &&
              _eyeAt(eyes, frame, control.toScene(event.localPosition)) !=
                  widget.right;
          return;
        }
        double best = 31;
        int? index;
        for (var i = 0; i < points.length; i++) {
          final d = screen(points[i]) - event.localPosition;
          final distance = math.min(d.distance, (d + handles).distance);
          if (distance < best) {
            index = i;
            best = distance;
          }
        }
        if (index != null) {
          widget.onSelect(index);
        } else {
          _panInstead = true;
        }
      }

      void end(PointerEvent e) {
        if (_pointer != e.pointer) return;
        _pointer = null;
        if (_moving) {
          setState(() => _moving = false);
          if (e is PointerUpEvent) widget.onEditEnd?.call();
        }
      }

      final inEdit = widget.tool != LashTool.view && !original;
      final hint = original
          ? '原图'
          : widget.pair
          ? '画面${widget.right ? "右" : "左"}眼 · 轻点换眼'
          : switch (widget.tool) {
              LashTool.move => '拖动整排睫毛 · 双指缩放',
              LashTool.curve => '拖动下方圆点修弧线',
              LashTool.view => '双指缩放 · 单指平移',
            };
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ColoredBox(
          color: const Color(0xFFF2EAE7),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: touch,
                onPointerUp: end,
                onPointerCancel: end,
                child: PhotoViewport(
                  controller: control,
                  onTap: !widget.pair || original
                      ? null
                      : (point) {
                          final target = _eyeAt(eyes, frame, point);
                          if (target != null && target != widget.right) {
                            widget.onEye(target);
                          }
                        },
                  minScale: .5,
                  maxScale: 5,
                  onSceneDragStart: !inEdit
                      ? null
                      : () {
                          if (_panInstead) return;
                          widget.onStart();
                          setState(() => _moving = true);
                        },
                  onSceneDrag: !inEdit
                      ? null
                      : (delta) {
                          if (_panInstead) {
                            control.value = control.value.clone()
                              ..translateByDouble(delta.dx, delta.dy, 0, 1);
                            return;
                          }
                          widget.onEdit(
                            Offset(
                              delta.dx / frame.width,
                              delta.dy / frame.height,
                            ),
                          );
                        },
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: const ValueKey('lash-canvas'),
                      painter: LashEyePainter(
                        widget.photo,
                        original ? null : widget.design,
                        frame,
                      ),
                    ),
                  ),
                ),
              ),
              if (pointMode)
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: control,
                    builder: (_, _) => CustomPaint(
                      painter: _GuidePainter(
                        points.map(screen).toList(),
                        handles,
                        widget.selected,
                        _moving,
                      ),
                    ),
                  ),
                ),
              if (!_moving && size.height >= 190)
                Positioned(
                  top: 12,
                  left: 12,
                  right: MediaQuery.textScalerOf(context).scale(13) * 4 + 61,
                  child: IgnorePointer(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xAA30262B),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            hint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (!_moving && size.height > 128)
                Positioned(
                  top: 7,
                  right: 8,
                  child: Semantics(
                    selected: widget.pair,
                    child: _hud(
                      widget.pair ? '单眼放大' : '双眼同看',
                      widget.pair
                          ? Icons.zoom_in_rounded
                          : Icons.visibility_outlined,
                      widget.onPair,
                      key: const ValueKey('lash-pair'),
                    ),
                  ),
                ),
              if (!_moving && size.height > 128)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 7,
                  child: Row(
                    children: [
                      Flexible(
                        child: Semantics(
                          button: true,
                          label: '按住看原图',
                          onLongPress: widget.onInspect,
                          child: Listener(
                            onPointerDown: (e) {
                              if (_held == null) {
                                setState(() => _held = e.pointer);
                              }
                            },
                            onPointerUp: _release,
                            onPointerCancel: _release,
                            child: _hud(
                              original ? '原图' : '按住原图',
                              Icons.compare_outlined,
                              null,
                              key: const ValueKey('lash-hold'),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: const Color(0xF5FFFFFF),
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: '画面回正',
                          onPressed: () => control.value = Matrix4.identity(),
                          style: IconButton.styleFrom(
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(
                            Icons.center_focus_strong_outlined,
                            size: 20,
                            color: _accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: _hud(
                          '看大图',
                          Icons.fullscreen_rounded,
                          widget.onInspect,
                          key: const ValueKey('lash-inspect'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _hud(String text, IconData icon, VoidCallback? action, {Key? key}) =>
      Material(
        key: key,
        color: const Color(0xF5FFFFFF),
        clipBehavior: Clip.antiAlias,
        shape: const StadiumBorder(),
        child: InkWell(
          onTap: action,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: _accent, size: 19),
                  const SizedBox(width: 4),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// The pins sit away from the lash line, so a finger doesn't obscure the roots.
class _GuidePainter extends CustomPainter {
  _GuidePainter(this.roots, this.offset, this.selected, this.moving);
  final List<Offset> roots;
  final Offset offset;
  final int selected;
  final bool moving;
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1.15;
    final white = Paint()..color = Colors.white;
    final ink = Paint()..color = const Color(0xff843d54);
    final halo = Paint()..color = const Color(0x4D703344);
    for (final (index, root) in roots.indexed) {
      final center = root + offset;
      final active = selected == index;
      if (moving && !active) continue;
      canvas.drawLine(root, center, line);
      canvas.drawCircle(root, 2.3, white);
      canvas.drawCircle(root, 1.4, ink);
      if (active) canvas.drawCircle(center, 14, halo);
      canvas.drawCircle(center, active ? 9 : 6.5, white);
      canvas.drawCircle(center, active ? 6.4 : 4.4, ink);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => true;
}
