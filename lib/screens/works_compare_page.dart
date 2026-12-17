import 'package:flutter/material.dart';

import '../services/local_works.dart';

/// Different framing calls for independent zoom. For matching exports, the
/// wipe instead shares a single transform and a screen-fixed divider.
class WorksComparePage extends StatefulWidget {
  const WorksComparePage({
    super.key,
    required this.first,
    required this.second,
  });
  final SavedWork first, second;
  @override
  State<WorksComparePage> createState() => _WorksComparePageState();
}

class _WorksComparePageState extends State<WorksComparePage> {
  bool _split = false;
  int _reset = 0;
  static const _dark = Color(0xff21191d);
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _dark,
    appBar: AppBar(
      title: const Text('作品对比', style: TextStyle(fontSize: 19)),
      foregroundColor: Colors.white,
      backgroundColor: _dark,
      actions: [
        IconButton(
          tooltip: '还原大小',
          onPressed: () => setState(() => _reset++),
          icon: const Icon(Icons.fit_screen_outlined),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final landscape = box.maxWidth > box.maxHeight;
                return KeyedSubtree(
                  key: ValueKey((_reset, landscape, _split)),
                  child: _split
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            WorkZoom(
                              work: widget.second,
                              reference: widget.first,
                            ),
                            Align(
                              alignment: Alignment.topCenter,
                              child: IgnorePointer(
                                child: Row(
                                  children: [
                                    Expanded(child: _label(widget.first, '1')),
                                    Expanded(
                                      child: _label(
                                        widget.second,
                                        '2',
                                        right: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : Flex(
                          direction: landscape
                              ? Axis.horizontal
                              : Axis.vertical,
                          children: [
                            Expanded(child: _panel(widget.first, '1')),
                            const SizedBox.square(dimension: 6),
                            Expanded(child: _panel(widget.second, '2')),
                          ],
                        ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                _mode(false, '并排看', Icons.view_agenda_outlined),
                const SizedBox(width: 10),
                _mode(true, '滑动看', Icons.compare_rounded),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _split ? '拖动分隔线对比，双指同步缩放' : '分别双击或双指放大，可拖动调整位置',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  Widget _panel(SavedWork work, String tag) => Stack(
    fit: StackFit.expand,
    children: [
      WorkZoom(work: work),
      IgnorePointer(child: _label(work, tag)),
    ],
  );
  Widget _label(SavedWork work, String tag, {bool right = false}) => Align(
    alignment: right ? Alignment.topRight : Alignment.topLeft,
    child: Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        work.name.isEmpty ? '$tag  ·  ${work.kind.label}' : work.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 13,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
  Widget _mode(bool split, String title, IconData icon) => Expanded(
    child: TextButton.icon(
      key: ValueKey(split ? 'works-mode-split' : 'works-mode-pair'),
      onPressed: () => setState(() => _split = split),
      style: TextButton.styleFrom(
        foregroundColor: split == _split
            ? const Color(0xff642437)
            : Colors.white,
        backgroundColor: split == _split
            ? const Color(0xfff6e4e7)
            : Colors.white10,
      ),
      icon: Icon(icon, size: 18),
      label: Text(title, maxLines: 1),
    ),
  );
}

class WorkZoom extends StatefulWidget {
  const WorkZoom({super.key, required this.work, this.reference});
  final SavedWork work;
  final SavedWork? reference;
  @override
  State<WorkZoom> createState() => _WorkZoomState();
}

class _WorkZoomState extends State<WorkZoom> {
  final _view = TransformationController();
  double _seam = .5;
  Offset _tap = Offset.zero;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _zoom(Size size) {
    if (_view.value.getMaxScaleOnAxis() > 1.01) {
      _view.value = Matrix4.identity();
      return;
    }
    const s = 3.0;
    double offset(double span, double x) =>
        (span * .5 - x * s).clamp(span * (1 - s), 0.0);
    _view.value = Matrix4.identity()
      ..translateByDouble(
        offset(size.width, _tap.dx),
        offset(size.height, _tap.dy),
        0,
        1,
      )
      ..scaleByDouble(s, s, 1, 1);
  }

  Widget _photo(SavedWork work) => Image.file(
    work.file,
    fit: BoxFit.contain,
    errorBuilder: (_, _, _) => const Center(
      child: ColoredBox(
        color: Colors.black54,
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Text('这张作品已损坏，无法打开。', style: TextStyle(color: Colors.white)),
        ),
      ),
    ),
  );

  String _percent(double v) => '${(v.clamp(.03, .97) * 100).round()}%';

  void _move(double amount) =>
      setState(() => _seam = (_seam + amount).clamp(.03, .97));

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final x = box.maxWidth * _seam;
      final reference = widget.reference;
      final viewer = GestureDetector(
        onDoubleTapDown: (event) => _tap = event.localPosition,
        onDoubleTap: () => _zoom(box.biggest),
        child: InteractiveViewer(
          transformationController: _view,
          maxScale: 16,
          child: SizedBox.expand(child: _photo(widget.work)),
        ),
      );
      if (reference == null || box.maxWidth < 48) return viewer;
      return Stack(
        fit: StackFit.expand,
        children: [
          viewer,
          IgnorePointer(
            child: ClipRect(
              clipper: _Wipe(x),
              child: ColoredBox(
                color: const Color(0xff21191d),
                child: AnimatedBuilder(
                  animation: _view,
                  builder: (_, child) =>
                      Transform(transform: _view.value, child: child),
                  child: _photo(reference),
                ),
              ),
            ),
          ),
          Positioned(
            left: x - 1,
            width: 2,
            top: 0,
            bottom: 0,
            child: const ColoredBox(color: Colors.white),
          ),
          Positioned(
            left: (x - 24).clamp(0, box.maxWidth - 48),
            width: 48,
            top: 0,
            bottom: 0,
            child: Semantics(
              slider: true,
              label: '左右滑动对比',
              value: _percent(_seam),
              increasedValue: _percent(_seam + .1),
              decreasedValue: _percent(_seam - .1),
              onIncrease: () => _move(.1),
              onDecrease: () => _move(-.1),
              child: GestureDetector(
                key: const ValueKey('works-seam'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (event) =>
                    _move(event.delta.dx / box.maxWidth),
                child: const Align(
                  alignment: Alignment(0, .5),
                  child: CircleAvatar(
                    backgroundColor: Colors.white,
                    radius: 17,
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      size: 22,
                      color: Color(0xff803e50),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _Wipe extends CustomClipper<Rect> {
  const _Wipe(this.x);
  final double x;
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, x, size.height);
  @override
  bool shouldReclip(_Wipe oldClipper) => x != oldClipper.x;
}
