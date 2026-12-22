import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Every selection stays in source pixels, including while the user zooms.
class CardScanBoard extends StatefulWidget {
  const CardScanBoard({
    super.key,
    required this.image,
    required this.height,
    required this.boxes,
    required this.selected,
    required this.onSelect,
    required this.onChange,
    required this.onReset,
  });

  final ui.Image image;
  final List<Rect> boxes;
  final double height;
  final int selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<Rect> onChange;
  final VoidCallback onReset;

  @override
  State<CardScanBoard> createState() => _CardScanBoardState();
}

class _CardScanBoardState extends State<CardScanBoard> {
  Rect? _focus;
  Offset? _start;
  Rect? _original;
  int _corner = -1;
  Size get _photo =>
      Size(widget.image.width.toDouble(), widget.image.height.toDouble());
  Rect get _box => widget.boxes[widget.selected];

  @override
  void didUpdateWidget(CardScanBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_focus != null && oldWidget.selected != widget.selected) _focus = _box;
  }

  int? _hit(Offset point, double scale) {
    final hit = widget.boxes.indexWhere((r) => r.contains(point));
    if (hit >= 0) return hit;
    double limit = 12 / scale;
    int? nearest;
    for (final (i, r) in widget.boxes.indexed) {
      final d =
          (point -
                  Offset(
                    point.dx.clamp(r.left, r.right),
                    point.dy.clamp(r.top, r.bottom),
                  ))
              .distance;
      if (d < limit) {
        nearest = i;
        limit = d;
      }
    }
    return nearest;
  }

  void _begin(Offset p, double scale) {
    _start = p;
    final radius = math.min(18 / scale, _box.shortestSide * .45);
    _corner = _corners(_box).indexWhere((c) => (p - c).distance <= radius);
    final index = _corner >= 0 ? widget.selected : _hit(p, scale);
    _original = index == null ? null : widget.boxes[index];
    if (index != null && index != widget.selected) widget.onSelect(index);
  }

  void _move(Offset p) {
    final rect = _original;
    if (rect == null) return;
    final d = p - _start!;
    final w = _photo.width, h = _photo.height;
    final minWidth = math.min(8.0, rect.width);
    final minHeight = math.min(12.0, rect.height);
    if (_corner == -1) {
      widget.onChange(
        rect.shift(
          Offset(
            d.dx.clamp(-rect.left, w - rect.right),
            d.dy.clamp(-rect.top, h - rect.bottom),
          ),
        ),
      );
      return;
    }
    final left = _corner.isEven, top = _corner < 2;
    widget.onChange(
      Rect.fromLTRB(
        left ? (rect.left + d.dx).clamp(0, rect.right - minWidth) : rect.left,
        top ? (rect.top + d.dy).clamp(0, rect.bottom - minHeight) : rect.top,
        left ? rect.right : (rect.right + d.dx).clamp(rect.left + minWidth, w),
        top ? rect.bottom : (rect.bottom + d.dy).clamp(rect.top + minHeight, h),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.selected;
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, widget.height);
            final area = _focus ?? (Offset.zero & _photo);
            final zoom = math.min(
              size.width / area.width,
              size.height / area.height,
            );
            final scale = _focus == null ? zoom : zoom * .72;
            final origin = size.center(Offset.zero) - area.center * scale;
            Offset pixel(Offset p) => (p - origin) / scale;
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: GestureDetector(
                key: const ValueKey('card-board'),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: (d) {
                  final hit = _hit(pixel(d.localPosition), scale);
                  if (hit != null) widget.onSelect(hit);
                },
                onPanStart: (d) => _begin(pixel(d.localPosition), scale),
                onPanUpdate: (d) => _move(pixel(d.localPosition)),
                onPanEnd: (_) {
                  if (_focus != null) setState(() => _focus = _box);
                },
                child: CustomPaint(
                  size: size,
                  painter: _BoardPaint(
                    widget.image,
                    widget.boxes,
                    index,
                    scale,
                    origin,
                  ),
                ),
              ),
            );
          },
        ),
        Row(
          children: [
            IconButton(
              tooltip: '上一片',
              onPressed: () => widget.onSelect((index + 9) % 10),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${index < 5 ? "上" : "下"}排 · 第 ${index % 5 + 1} 片'),
              ),
            ),
            IconButton(
              tooltip: '下一片',
              onPressed: () => widget.onSelect((index + 1) % 10),
              icon: const Icon(Icons.chevron_right),
            ),
            IconButton(
              tooltip: '恢复本片选框',
              onPressed: () {
                widget.onReset();
                setState(() => _focus = null);
              },
              icon: const Icon(Icons.restart_alt),
            ),
            IconButton(
              tooltip: _focus == null ? '放大甲片' : '查看整卡',
              icon: Icon(_focus == null ? Icons.zoom_in : Icons.zoom_out),
              onPressed: () =>
                  setState(() => _focus = _focus == null ? _box : null),
            ),
          ],
        ),
      ],
    );
  }
}

List<Offset> _corners(Rect r) => [
  r.topLeft,
  r.topRight,
  r.bottomLeft,
  r.bottomRight,
];

class _BoardPaint extends CustomPainter {
  _BoardPaint(this.image, this.boxes, this.selected, this.scale, this.origin);

  final ui.Image image;
  final List<Rect> boxes;
  final int selected;
  final double scale;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(const Color(0xff2b2428), BlendMode.srcOver);
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    for (final (i, r) in boxes.indexed) {
      if (i == selected) continue;
      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.black45
          ..strokeWidth = 2.5 / scale,
      );
      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.white
          ..strokeWidth = 1.25 / scale,
      );
    }
    final box = boxes[selected];
    canvas.drawRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xff873f57)
        ..strokeWidth = 4 / scale,
    );
    canvas.drawRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xffffd99f)
        ..strokeWidth = 2 / scale,
    );
    for (final corner in _corners(box)) {
      canvas.drawCircle(
        corner,
        6 / scale,
        Paint()..color = const Color(0xff873f57),
      );
      canvas.drawCircle(corner, 4.5 / scale, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_BoardPaint oldDelegate) => true;
}
