import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/photo_makeup.dart';

/// Read-only proof of the current design. Both halves use the very same
/// source pixels, camera transform, and measured landmarks as the editor.
class MakeupInspectPage extends StatefulWidget {
  const MakeupInspectPage({
    super.key,
    required this.photo,
    required this.design,
    this.initialFocus = 0,
    this.reference,
    this.editingB = false,
    this.comparisonLabels,
  });

  final MakeupPhoto photo;
  final MakeupDesign design;
  final MakeupDesign? reference;
  final bool editingB;
  final (String, String)? comparisonLabels;

  /// Whole photo, face, both eyes, screen-left eye, screen-right eye, lips.
  final int initialFocus;

  @override
  State<MakeupInspectPage> createState() => _MakeupInspectPageState();
}

class _MakeupInspectPageState extends State<MakeupInspectPage> {
  late int _focus = widget.initialFocus.clamp(0, 5);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xFF171416),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            if (size.isEmpty) return const SizedBox.shrink();
            return _Inspection(
              key: ValueKey((size, widget.photo)),
              size: size,
              photo: widget.photo,
              design: widget.design,
              initialFocus: _focus,
              reference: widget.reference,
              editingB: widget.editingB,
              comparisonLabels: widget.comparisonLabels,
              onFocus: (value) => _focus = value,
            );
          },
        ),
      ),
    ),
  );
}

/// The scene has the size of the viewport with the photo letterboxed inside.
/// Keep its centre reachable even for a subject next to the edge of a shot.
/// A fast fling should never lose the photo in empty space.
class _Camera extends TransformationController {
  _Camera(this.frame, this.photo);
  final Size frame;
  final Rect photo;

  @override
  set value(Matrix4 next) {
    final scale = next.entry(0, 0);
    if (scale <= 0 || !scale.isFinite) return;
    double bound(double shift, double size, double start, double end) {
      final span = (end - start) * scale;
      final center = (size - (end + start) * scale) / 2;
      final range = math.min(span / 2, math.max(0.0, (scale - 1) * size / 2));
      return shift.clamp(center - range, center + range);
    }

    super.value = next.clone()
      ..setEntry(
        0,
        3,
        bound(next.entry(0, 3), frame.width, photo.left, photo.right),
      )
      ..setEntry(
        1,
        3,
        bound(next.entry(1, 3), frame.height, photo.top, photo.bottom),
      );
  }
}

class _Inspection extends StatefulWidget {
  const _Inspection({
    super.key,
    required this.size,
    required this.photo,
    required this.design,
    required this.initialFocus,
    required this.onFocus,
    required this.reference,
    required this.editingB,
    required this.comparisonLabels,
  });

  final Size size;
  final MakeupPhoto photo;
  final MakeupDesign design;
  final MakeupDesign? reference;
  final bool editingB;
  final (String, String)? comparisonLabels;
  final int initialFocus;
  final ValueChanged<int> onFocus;

  @override
  State<_Inspection> createState() => _InspectionState();
}

class _InspectionState extends State<_Inspection>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _targets = ['全图', '全脸', '双眼', '画面左眼', '画面右眼', '唇部'];
  static const _berry = Color(0xFF733249);
  static const _glass = Color(0xCE282126);
  static const _accent = Color(0xFFFFDEE5);
  static const _maximum = 32.0;
  final _tabs = ScrollController();
  final _selection = GlobalKey();
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
      )..addListener(() {
        _camera.value = _transition.transform(
          Curves.easeOutCubic.transform(_motion.value),
        );
      });
  late Matrix4Tween _transition;
  late int _focus = widget.initialFocus;
  bool _tools = true;
  late bool _comparing = widget.reference != null;
  String get _before => widget.reference == null
      ? '原图'
      : widget.comparisonLabels?.$1 ?? (widget.editingB ? '方案 A' : '方案 B');
  String get _after => widget.reference == null
      ? '妆后'
      : widget.comparisonLabels?.$2 ?? (widget.editingB ? '方案 B' : '方案 A');
  int? _heldBy;
  bool _accessibleOriginal = false;
  double _fraction = .5;
  Offset _doubleTap = Offset.zero;
  late final Rect _rect;
  late final _Camera _camera;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final size = widget.size;
    final stage = Size(size.width, math.max(1, size.height - 124));
    _rect = Alignment.center.inscribe(
      applyBoxFit(
        BoxFit.contain,
        Size(widget.photo.aspect, 1),
        stage,
      ).destination,
      Offset.zero & size,
    );
    _camera = _Camera(size, _rect)..value = _target(_focus);
    _reveal();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    _tabs.dispose();
    _camera.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        (_heldBy != null || _accessibleOriginal)) {
      setState(() {
        _heldBy = null;
        _accessibleOriginal = false;
      });
    }
  }

  // Sort in display space rather than assuming Vision and MediaPipe return
  // left and right in the same order. Include any user-moved lash bases.
  Matrix4 _target(int focus) {
    if (focus == 0) return Matrix4.identity();
    final photo = widget.photo;
    Rect box(Iterable<Offset> points) {
      final path = Path()
        ..addPolygon([
          for (final p in points)
            Offset(
              _rect.left + p.dx * _rect.width,
              _rect.top + p.dy * _rect.height,
            ),
        ], false);
      return path.getBounds();
    }

    final a = photo.region('eyeA'), b = photo.region('eyeB');
    if (a.isEmpty || b.isEmpty) return Matrix4.identity();
    final first = box(a), second = box(b);
    final (left, right) = first.center.dx < second.center.dx
        ? (first, second)
        : (second, first);
    Rect target;
    if (focus == 1) {
      final width = photo.faceWidth * _rect.width;
      if (width <= 0) return Matrix4.identity();
      final midEyes = (left.center + right.center) / 2;
      final mouth = box(photo.region('outerLips'));
      target = Rect.fromCenter(
        center: Offset.lerp(midEyes, mouth.center, .35)!,
        width: width * 1.20,
        height: width * 1.62,
      );
    } else if (focus == 5) {
      final lips = photo.region('outerLips');
      if (lips.isEmpty) return Matrix4.identity();
      final mouth = box([
        ...lips,
        ...makeupPoints(photo, widget.design, MakeupPart.lipstick),
      ]);
      target = mouth.inflate(mouth.width * .27);
    } else {
      final anchors = makeupPoints(photo, widget.design, MakeupPart.lashes);
      Rect withLashes(Rect eye, int start) {
        final size = math.max(eye.width, eye.height);
        final area = anchors.length < 10
            ? eye
            : eye.expandToInclude(box(anchors.skip(start).take(5)));
        return Rect.fromLTRB(
          area.left - size * .27,
          area.top - size * .53,
          area.right + size * .27,
          area.bottom + size * .31,
        );
      }

      final l = withLashes(left, 0), r = withLashes(right, 5);
      target = focus == 3
          ? l
          : focus == 4
          ? r
          : l.expandToInclude(r);
    }
    if (target.isEmpty) return Matrix4.identity();
    final size = widget.size;
    final scale = math
        .min(size.width / target.width, (size.height - 124) / target.height)
        .clamp(1.0, _maximum);
    return _centerOn(target.center, scale);
  }

  Matrix4 _centerOn(Offset point, double scale) {
    final shift = widget.size.center(Offset.zero) - point * scale;
    return Matrix4.identity()
      ..translateByDouble(shift.dx, shift.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _move(Matrix4 next) {
    _motion.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _camera.value = next;
      return;
    }
    _transition = Matrix4Tween(begin: _camera.value, end: next);
    _motion.forward(from: 0);
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_tabs.hasClients) return;
      final chip = _selection.currentContext?.findRenderObject();
      if (chip != null && chip.attached) {
        _tabs.position.ensureVisible(chip, alignment: .5);
      }
    });
  }

  void _select(int index) {
    setState(() => _focus = index);
    widget.onFocus(index);
    _move(_target(index));
    _reveal();
  }

  void _release(PointerEvent event) {
    if (_heldBy == event.pointer) setState(() => _heldBy = null);
  }

  void _toggle() {
    if (_heldBy != null) return;
    setState(() => _tools = !_tools);
    if (_tools) _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final holding = _heldBy != null || _accessibleOriginal;
    final compare = _comparing && !holding;
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          label: '妆效大图，双指缩放，双击放大或还原，轻触显示或隐藏工具',
          image: true,
          child: GestureDetector(
            key: const ValueKey('inspect-photo'),
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            onDoubleTapDown: (details) => _doubleTap = details.localPosition,
            onDoubleTap: () {
              final scale = _camera.value.entry(0, 0);
              final current = _target(_focus).entry(0, 0);
              if (scale > current * 1.12 || scale >= _maximum - .1) {
                _select(
                  scale >= _maximum - .1 && current >= _maximum - .1
                      ? 0
                      : _focus,
                );
              } else {
                final position = _camera.toScene(_doubleTap);
                _move(
                  _centerOn(
                    _rect.contains(position) ? position : _rect.center,
                    (scale * 2.6).clamp(1.0, _maximum),
                  ),
                );
              }
            },
            child: InteractiveViewer(
              minScale: 1,
              maxScale: _maximum,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              transformationController: _camera,
              onInteractionStart: (_) => _motion.stop(),
              child: CustomPaint(
                size: widget.size,
                painter: _Proof(widget.photo, widget.design, _rect),
              ),
            ),
          ),
        ),
        if (holding || compare)
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRect(
                key: const ValueKey('inspect-original'),
                clipper: _Split(holding ? 1 : _fraction),
                child: AnimatedBuilder(
                  animation: _camera,
                  builder: (_, child) =>
                      Transform(transform: _camera.value, child: child),
                  child: !holding && widget.reference != null
                      ? CustomPaint(
                          size: widget.size,
                          painter: _Proof(
                            widget.photo,
                            widget.reference!,
                            _rect,
                          ),
                        )
                      : Stack(
                          children: [
                            Positioned.fromRect(
                              rect: _rect,
                              child: RawImage(
                                image: widget.photo.image,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        if (compare) ..._divider(),
        if (_tools) ...[
          Positioned(
            key: const ValueKey('inspect-tools'),
            top: 6,
            left: 10,
            right: 10,
            height: 46,
            child: _toolsRow(holding),
          ),
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            height: 48,
            child: _focusStrip(),
          ),
        ],
      ],
    );
  }

  Widget _toolsRow(bool holding) {
    final compact =
        widget.size.width < 356 ||
        MediaQuery.textScalerOf(context).scale(13) > 17;
    Widget pill(IconData icon, String label, bool active) {
      final foreground = active ? _berry : Colors.white;
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: active ? _accent : _glass,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: foreground),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: foreground,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IconButton(
          key: const ValueKey('inspect-close'),
          tooltip: '退出大图',
          onPressed: () => Navigator.of(context).maybePop(),
          style: IconButton.styleFrom(
            backgroundColor: _glass,
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.close_rounded),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ValueListenableBuilder(
                valueListenable: _camera,
                builder: (_, matrix, _) => DecoratedBox(
                  decoration: const ShapeDecoration(
                    shape: StadiumBorder(),
                    color: _glass,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      '${matrix.entry(0, 0).toStringAsFixed(1)}×',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        Tooltip(
          message: '拖动分隔线对比$_before和$_after',
          child: Semantics(
            label: '滑动对比',
            button: true,
            selected: _comparing,
            child: GestureDetector(
              key: const ValueKey('inspect-compare'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() {
                _accessibleOriginal = false;
                _comparing = !_comparing;
              }),
              child: pill(
                Icons.compare_rounded,
                compact
                    ? widget.size.width >= 320 &&
                              MediaQuery.textScalerOf(context).scale(13) <= 16
                          ? '对比'
                          : ''
                    : _comparing
                    ? '结束对比'
                    : '滑动对比',
                _comparing,
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.size.width * .41),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              button: true,
              excludeSemantics: true,
              label: _accessibleOriginal ? '恢复试妆效果' : '显示原图',
              onTap: () =>
                  setState(() => _accessibleOriginal = !_accessibleOriginal),
              child: Listener(
                key: const ValueKey('inspect-hold'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => setState(() => _heldBy ??= e.pointer),
                onPointerUp: _release,
                onPointerCancel: _release,
                child: SizedBox(
                  height: 46,
                  child: pill(Icons.visibility_outlined, '按住原图', holding),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _focusStrip() {
    return Center(
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          shape: StadiumBorder(),
          color: _glass,
        ),
        child: SingleChildScrollView(
          controller: _tabs,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final (index, label) in _targets.indexed)
                Semantics(
                  selected: index == _focus,
                  button: true,
                  child: GestureDetector(
                    key: ValueKey('inspect-focus-$index'),
                    onTap: () => _select(index),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      key: index == _focus ? _selection : null,
                      duration: const Duration(milliseconds: 160),
                      alignment: Alignment.center,
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.size.width < 360 ? 6 : 10,
                      ),
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: index == _focus ? _accent : Colors.transparent,
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: index == _focus ? _berry : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _moveSplit(double value) =>
      setState(() => _fraction = value.clamp(.04, .96));
  String _percent(double value) => '${(value.clamp(.04, .96) * 100).round()}%';

  List<Widget> _divider() {
    final width = widget.size.width;
    final x = width * _fraction;
    return [
      Positioned(
        top: 0,
        bottom: 0,
        left: x - 1,
        width: 2,
        child: const IgnorePointer(child: ColoredBox(color: Colors.white)),
      ),
      if (_tools)
        for (final left in [true, false])
          if ((left ? x : width - x) > 82)
            Positioned(
              left: left ? 14 : null,
              right: left ? null : 14,
              bottom: 70,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: const ShapeDecoration(
                    shape: StadiumBorder(),
                    color: _glass,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    child: Text(
                      left ? _before : _after,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
      Positioned(
        key: const ValueKey('inspect-slider'),
        top: 56,
        bottom: 60,
        left: (x - 24).clamp(0, math.max(0, width - 48)),
        width: 48,
        child: Semantics(
          slider: true,
          label: '左边$_before，右边$_after',
          value: _percent(_fraction),
          increasedValue: _percent(_fraction + .1),
          decreasedValue: _percent(_fraction - .1),
          onIncrease: () => _moveSplit(_fraction + .1),
          onDecrease: () => _moveSplit(_fraction - .1),
          child: GestureDetector(
            key: const ValueKey('inspect-divider'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (details) =>
                _moveSplit(_fraction + details.delta.dx / width),
            child: const Align(
              alignment: Alignment(0, .72),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: Colors.white,
                foregroundColor: _berry,
                child: Icon(Icons.swap_horiz_rounded),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

class _Proof extends CustomPainter {
  const _Proof(this.photo, this.design, this.rect);
  final MakeupPhoto photo;
  final MakeupDesign design;
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    final pixels = Size(
      photo.image.width.toDouble(),
      photo.image.height.toDouble(),
    );
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.scale(rect.width / pixels.width);
    paintMakeup(canvas, Offset.zero & pixels, photo, design);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Proof old) =>
      old.photo != photo || old.design != design || old.rect != rect;
}

class _Split extends CustomClipper<Rect> {
  const _Split(this.fraction);
  final double fraction;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  @override
  bool shouldReclip(_Split old) => old.fraction != fraction;
}
