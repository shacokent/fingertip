import 'package:flutter/material.dart';

/// One untransformed reference layer, exactly the same size as the live one.
/// The divider moves in screen space, even when the user rotates the image.
class MakeupComparison extends StatefulWidget {
  const MakeupComparison({
    super.key,
    required this.view,
    required this.reference,
    required this.editingB,
    required this.close,
  });
  final TransformationController view;
  final Widget reference;
  final bool editingB;
  final VoidCallback close;
  @override
  State<MakeupComparison> createState() => _MakeupComparisonState();
}

class _MakeupComparisonState extends State<MakeupComparison> {
  double _split = .5;
  void _move(double n) => setState(() => _split = n.clamp(.04, .96));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      final x = w * _split;
      if (w < 50 || box.maxHeight < 80) return const SizedBox.shrink();
      final left = widget.editingB ? 'A' : 'B',
          right = widget.editingB ? 'B' : 'A';
      return Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ClipRect(
              clipper: _Reveal(x),
              child: AnimatedBuilder(
                animation: widget.view,
                builder: (_, child) =>
                    Transform(transform: widget.view.value, child: child),
                child: RepaintBoundary(child: widget.reference),
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            left: x - 1,
            width: 2,
            child: const IgnorePointer(child: ColoredBox(color: Colors.white)),
          ),
          Positioned(
            top: 0,
            bottom: 54,
            left: (x - 24).clamp(0, w - 48),
            width: 48,
            child: Semantics(
              slider: true,
              label: '滑动对比，左边方案 $left，右边编辑 $right',
              value: '${(_split * 100).round()}%',
              increasedValue:
                  '${((_split + .1).clamp(.04, .96) * 100).round()}%',
              decreasedValue:
                  '${((_split - .1).clamp(.04, .96) * 100).round()}%',
              onIncrease: () => _move(_split + .1),
              onDecrease: () => _move(_split - .1),
              child: GestureDetector(
                key: const ValueKey('makeup-divider'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _move(_split + d.delta.dx / w),
                child: const Align(
                  alignment: Alignment(0, .96),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.white,
                    foregroundColor: Color(0xff803e50),
                    child: Icon(Icons.swap_horiz_rounded, size: 21),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: IgnorePointer(child: _tag('方案 $left')),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: TextButton.icon(
              key: const ValueKey('makeup-end-compare'),
              onPressed: widget.close,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xe8763448),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.close_rounded, size: 17),
              label: Text(
                '编辑 $right  ·  结束对比',
                style: const TextStyle(fontSize: 12),
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.24),
              ),
            ),
          ),
        ],
      );
    },
  );
  Widget _tag(String text) => Container(
    decoration: BoxDecoration(
      color: const Color(0xbb302129),
      borderRadius: BorderRadius.circular(24),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Colors.white),
    ),
  );
}

class _Reveal extends CustomClipper<Rect> {
  const _Reveal(this.x);
  final double x;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, x, size.height);
  @override
  bool shouldReclip(_Reveal old) => old.x != x;
}

class MakeupPlansBar extends StatelessWidget {
  const MakeupPlansBar({
    super.key,
    required this.hasB,
    required this.editingB,
    required this.onSwitch,
    required this.onCompare,
  });
  final bool hasB, editingB;
  final ValueChanged<bool> onSwitch;
  final VoidCallback onCompare;
  @override
  Widget build(BuildContext context) {
    const berry = Color(0xff803e50);
    Widget plan(bool b) {
      final letter = b ? 'B' : 'A';
      return Semantics(
        selected: editingB == b,
        button: true,
        label: '编辑方案 $letter',
        child: InkWell(
          key: ValueKey('makeup-plan-$letter'),
          onTap: () => onSwitch(b),
          borderRadius: BorderRadius.circular(30),
          child: Ink(
            decoration: ShapeDecoration(
              color: editingB == b ? berry : Colors.transparent,
              shape: const StadiumBorder(),
            ),
            width: 47,
            height: 41,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  color: editingB == b ? Colors.white : berry,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget action(String text, IconData icon, String id, VoidCallback tap) =>
        TextButton.icon(
          key: ValueKey(id),
          onPressed: tap,
          style: TextButton.styleFrom(
            backgroundColor: const Color(0xfafffafa),
            foregroundColor: berry,
            minimumSize: const Size(44, 43),
            padding: const EdgeInsets.symmetric(horizontal: 13),
          ),
          icon: Icon(icon, size: 18),
          label: Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (!hasB)
            Tooltip(
              message: '复制当前妆效为方案 B，分别编辑两版',
              child: action(
                '再试一版',
                Icons.add_rounded,
                'makeup-plan-add',
                () => onSwitch(true),
              ),
            )
          else ...[
            Material(
              color: const Color(0xfafffafa),
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Row(children: [plan(false), plan(true)]),
              ),
            ),
            action('滑动对比', Icons.compare_rounded, 'makeup-compare', onCompare),
          ],
        ],
      ),
    );
  }
}
