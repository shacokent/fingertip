import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The reference is a single, memory-only render. Pan and zoom use the same
/// matrix as the live right side. Moving the seam never re-renders the nails.
class NailComparison extends StatefulWidget {
  const NailComparison({
    super.key,
    required this.original,
    required this.transform,
    required this.labels,
    required this.reference,
    required this.active,
    required this.onReference,
    required this.renderReference,
    required this.onError,
  });

  final ui.Image original;
  final TransformationController transform;
  final Map<int, String> labels;
  final int reference, active;
  final ValueChanged<int> onReference;
  final Future<ui.Image> Function(int) renderReference;
  final VoidCallback onError;

  @override
  State<NailComparison> createState() => _NailComparisonState();
}

class _NailComparisonState extends State<NailComparison> {
  double _split = .5;
  ui.Image? _rendered;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NailComparison oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reference != oldWidget.reference) _load();
  }

  Future<void> _load() async {
    final version = ++_generation;
    _rendered?.dispose();
    _rendered = null;
    if (widget.reference == 0) return;
    try {
      final image = await widget.renderReference(widget.reference);
      if (!mounted || version != _generation) {
        image.dispose();
        return;
      }
      setState(() => _rendered = image);
    } catch (_) {
      if (mounted && version == _generation) widget.onError();
    }
  }

  @override
  void dispose() {
    _rendered?.dispose();
    super.dispose();
  }

  String _percent(double value) => '${(value.clamp(.04, .96) * 100).round()}%';

  void _move(double value) => setState(() => _split = value.clamp(.04, .96));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      if (width < 48 || box.maxHeight < 48) return const SizedBox.shrink();
      final x = width * _split;
      final image = widget.reference == 0 ? widget.original : _rendered;
      final label = widget.labels[widget.reference] ?? '原图';
      return Stack(
        fit: StackFit.expand,
        children: [
          if (image == null)
            const Center(child: CircularProgressIndicator())
          else ...[
            IgnorePointer(
              child: ClipRect(
                clipper: _LeftClip(x),
                child: AnimatedBuilder(
                  animation: widget.transform,
                  builder: (_, child) => Transform(
                    transform: widget.transform.value,
                    alignment: Alignment.topLeft,
                    child: child,
                  ),
                  child: RawImage(
                    image: image,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.low,
                  ),
                ),
              ),
            ),
            Positioned(
              left: x - .8,
              top: 0,
              bottom: 0,
              width: 1.6,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(color: Colors.black38, blurRadius: 3),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: (x - 24).clamp(0, width - 48),
              top: 0,
              bottom: 0,
              width: 48,
              child: Semantics(
                label: '左右滑动对比',
                value: _percent(_split),
                increasedValue: _percent(_split + .1),
                decreasedValue: _percent(_split - .1),
                slider: true,
                onIncrease: () => _move(_split + .1),
                onDecrease: () => _move(_split - .1),
                child: GestureDetector(
                  key: const ValueKey('compare-handle'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) =>
                      _move(_split + details.delta.dx / width),
                  child: const Align(
                    alignment: Alignment(0, .52),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(color: Colors.black26, blurRadius: 6),
                        ],
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(
                          Icons.swap_horiz_rounded,
                          textDirection: TextDirection.ltr,
                          size: 22,
                          color: Color(0xFF803E50),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          Positioned(
            top: 10,
            left: 10,
            child: PopupMenuButton<int>(
              key: const ValueKey('compare-source'),
              tooltip: '选择左侧对比图',
              enabled: widget.labels.length > 2,
              onSelected: widget.onReference,
              itemBuilder: (_) => [
                for (final plan in widget.labels.entries)
                  if (plan.key != widget.active)
                    CheckedPopupMenuItem(
                      value: plan.key,
                      checked: plan.key == widget.reference,
                      child: Text(
                        plan.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
              ],
              child: _label(label, width, menu: widget.labels.length > 2),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: IgnorePointer(
              child: _label(widget.labels[widget.active]!, width),
            ),
          ),
        ],
      );
    },
  );

  Widget _label(String name, double width, {bool menu = false}) => Container(
    constraints: BoxConstraints(maxWidth: width * .43),
    decoration: BoxDecoration(
      color: const Color(0xD9312329),
      borderRadius: BorderRadius.circular(22),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (menu)
          const Icon(Icons.expand_more_rounded, color: Colors.white, size: 18),
      ],
    ),
  );
}

class _LeftClip extends CustomClipper<Rect> {
  const _LeftClip(this.x);
  final double x;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, x, size.height);
  @override
  bool shouldReclip(_LeftClip oldClipper) => oldClipper.x != x;
}
