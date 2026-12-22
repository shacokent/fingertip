import 'package:flutter/material.dart';

import '../models/polish_shape.dart';

class PolishShapePicker extends StatelessWidget {
  const PolishShapePicker({
    super.key,
    required this.active,
    required this.scope,
    required this.single,
    required this.onSelected,
    this.length,
    this.onLengthStart,
    this.onLengthChanged,
    this.onLengthNudge,
    this.onLengthEnd,
  });

  final PolishShape? active;
  final Widget scope;
  final bool single;
  final ValueChanged<PolishShape>? onSelected;

  final double? length;
  final VoidCallback? onLengthStart;
  final ValueChanged<double>? onLengthChanged;
  final ValueChanged<double>? onLengthNudge;
  final VoidCallback? onLengthEnd;

  double get _minimum =>
      active == PolishShape.natural ? 0 : PolishShapes.minLength;
  double get _value => (length ?? active?.length ?? PolishShape.round.length)
      .clamp(_minimum, PolishShapes.maxLength);

  Widget _lengths() {
    final value = _value;
    final enabled = onLengthChanged != null && !(single && active == null);
    final mixed = !single && length == null;
    void nudge(int delta) {
      if (mixed) {
        onLengthNudge!(delta / 100);
        return;
      }
      final amount = ((value * 100).round() + delta) / 100;
      final next = amount.clamp(PolishShapes.minLength, PolishShapes.maxLength);
      if (next == value) return;
      onLengthStart?.call();
      onLengthChanged!(next);
      onLengthEnd?.call();
    }

    Widget button(bool increase) {
      final available =
          enabled &&
          (mixed
              ? onLengthNudge != null
              : increase
              ? value < PolishShapes.maxLength
              : value > PolishShapes.minLength);
      return SizedBox(
        width: 58,
        height: 40,
        child: TextButton(
          key: ValueKey(
            increase ? 'polish-length-plus' : 'polish-length-minus',
          ),
          onPressed: available ? () => nudge(increase ? 5 : -5) : null,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            backgroundColor: const Color(0xfff9edef),
            foregroundColor: const Color(0xff803e50),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(increase ? Icons.add : Icons.remove, size: 15),
                const SizedBox(width: 2),
                Text(increase ? '拉长' : '缩短', maxLines: 1),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        button(false),
        Expanded(
          child: SizedBox(
            height: 44,
            child: Slider(
              key: const ValueKey('polish-length-slider'),
              min: _minimum,
              max: PolishShapes.maxLength,
              value: value,
              divisions: ((PolishShapes.maxLength - _minimum) * 100).round(),
              semanticFormatterCallback: (v) => '延长${(100 * v).round()}%',
              onChangeStart: enabled ? (_) => onLengthStart?.call() : null,
              onChangeEnd: enabled ? (_) => onLengthEnd?.call() : null,
              onChanged: enabled
                  ? (v) => onLengthChanged!((v * 100).round() / 100)
                  : null,
            ),
          ),
        ),
        button(true),
      ],
    );
  }

  String get _lengthHint {
    if (single && active == null) return '先点选照片中的甲面';
    if (active == PolishShape.natural) return '点「拉长」从短圆开始';
    if (length == null && !single) return '已混搭 · 拖动统一长度';
    return '延长 ${(_value * 100).round()}%';
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            scope,
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _lengthHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ],
        ),
        _lengths(),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final shape in PolishShape.values)
              Expanded(
                child: Semantics(
                  selected: active == shape,
                  child: TextButton(
                    key: ValueKey('polish-shape-${shape.name}'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 3,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                      backgroundColor: active == shape
                          ? const Color(0xfff6e4e7)
                          : Colors.transparent,
                      foregroundColor: active == shape
                          ? const Color(0xff803e50)
                          : const Color(0xff68575d),
                      side: active == shape
                          ? const BorderSide(color: Color(0xffa55c70))
                          : BorderSide.none,
                    ),
                    onPressed: onSelected == null
                        ? null
                        : () => onSelected!(shape),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CustomPaint(
                          size: const Size(20, 38),
                          painter: PolishShapePainter(shape),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(shape.label, maxLines: 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class PolishShapePainter extends CustomPainter {
  const PolishShapePainter(this.shape);
  final PolishShape shape;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final joint = h - w * .84;
    final tip = w * (.4 + shape.length);
    final outline = Path()..moveTo(0, joint);
    // Sample more closely at the outer corners of flat tips.
    for (final side in [-1, 1]) {
      for (var i = 0; i <= 48; i++) {
        final t = side < 0 ? 1 - i / 48 : i / 48;
        final d = 1 - t * t;
        outline.lineTo(
          w * .5 * (1 + side * shape.radiusAt(d)),
          joint - tip * d,
        );
      }
    }
    outline
      ..cubicTo(w, h - 4, w, h, w * .5, h)
      ..cubicTo(0, h, 0, h - 4, 0, joint)
      ..close();
    final polish = shape == PolishShape.natural
        ? const [Color(0xffbe8d81), Color(0xffffe0cb), Color(0xffdaa393)]
        : const [Color(0xff894052), Color(0xffe79c9f), Color(0xff803145)];
    canvas.drawPath(
      outline,
      Paint()
        ..shader = LinearGradient(
          colors: polish,
          stops: const [0, .35, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * .25, joint - tip * .46, 2, tip * .6),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0x9affffff),
    );
  }

  @override
  bool shouldRepaint(PolishShapePainter oldDelegate) =>
      shape != oldDelegate.shape;
}
