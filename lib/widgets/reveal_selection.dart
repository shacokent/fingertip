import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Bring a restored selection back into its horizontal shelf. Do not scroll
/// a containing editor, and do not interfere with subsequent manual browsing.
class RevealSelection extends StatefulWidget {
  const RevealSelection({
    super.key,
    required this.selected,
    required this.child,
  });
  final bool selected;
  final Widget child;

  @override
  State<RevealSelection> createState() => _RevealSelectionState();
}

class _RevealSelectionState extends State<RevealSelection> {
  @override
  void initState() {
    super.initState();
    if (widget.selected) _reveal();
  }

  @override
  void didUpdateWidget(RevealSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.selected) return;
      final scroll = Scrollable.maybeOf(
        context,
        axis: Axis.horizontal,
      )?.position;
      final render = context.findRenderObject();
      if (scroll == null ||
          !scroll.hasContentDimensions ||
          render == null ||
          !render.attached) {
        return;
      }
      final port = RenderAbstractViewport.maybeOf(render);
      if (port == null) return;
      final start = port.getOffsetToReveal(render, 0).offset;
      final end = port.getOffsetToReveal(render, 1).offset;
      if (scroll.pixels > start + .1 || scroll.pixels < end - .1) {
        scroll.ensureVisible(render, alignment: .5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
