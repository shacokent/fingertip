import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/scanned_tip.dart';

/// Source indices never change, so the matching photograph, edits and pending
/// checks stay attached to the same nail when a hand or row is reversed.
class CardScanReview extends StatefulWidget {
  const CardScanReview({
    super.key,
    required this.image,
    required this.boxes,
    required this.tips,
    required this.estimated,
    required this.onSave,
  }) : assert(boxes.length == 10 && tips.length == 10);

  final ui.Image image;
  final List<Rect> boxes;
  final List<ScannedTip> tips;
  final Set<int> estimated;
  final Future<void> Function(String title, List<ScannedTip> tips) onSave;

  @override
  State<CardScanReview> createState() => _CardScanReviewState();
}

class _CardScanReviewState extends State<CardScanReview> {
  final _order = List<int>.generate(10, (i) => i);
  final _name = TextEditingController();
  final _scroll = ScrollController();
  late final _tips = widget.tips.toList();
  late final Set<int> _pending = {
    ...widget.estimated,
    for (final (i, t) in _tips.indexed)
      if (t.needsReview) i,
  };
  late int _active = _pending.firstOrNull ?? 0;
  bool _swapped = false;
  bool _saving = false;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reverse(int row) => setState(() {
    final start = row * 5;
    final indices = _order.sublist(start, start + 5);
    _order.setAll(start, indices.reversed);
  });

  void _edit(ScannedTip tip) => setState(() {
    _tips[_active] = tip;
    _pending.add(_active);
  });

  void _confirm() {
    FocusScope.of(context).unfocus();
    setState(() {
      _pending.remove(_active);
      if (_pending.isNotEmpty) _active = _order.firstWhere(_pending.contains);
    });
    if (_scroll.hasClients && _scroll.offset > 80) _scroll.jumpTo(0);
  }

  Future<void> _save() async {
    if (_saving || _pending.isNotEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final side = _swapped ? [..._order.skip(5), ..._order.take(5)] : _order;
      final name = _name.text.trim();
      final date = DateTime.now();
      final stamp = '${date.month} 月 ${date.day} 日';
      await widget.onSave(name.isNotEmpty ? name : '我的甲片 · $stamp', [
        for (final i in side) _tips[i],
      ]);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  Widget _row(int row) {
    final left = (row == 0) != _swapped;
    final hand = left ? '左手' : '右手';
    final color = Theme.of(context).colorScheme;
    return SizedBox(
      height: 68,
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    hand,
                    style: TextStyle(
                      color: color.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    row == 0 ? '上排' : '下排',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          for (final i in _order.skip(row * 5).take(5))
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                child: Semantics(
                  selected: i == _active,
                  label:
                      '$hand第 ${_order.indexOf(i) % 5 + 1} 片${_pending.contains(i) ? "待核对" : ""}',
                  button: true,
                  child: Material(
                    color: i == _active
                        ? color.primaryContainer
                        : color.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: i == _active
                          ? BorderSide(color: color.primary, width: 1.6)
                          : BorderSide.none,
                    ),
                    child: InkWell(
                      key: ValueKey('card-tip-$i'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(() => _active = i),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: CustomPaint(painter: _TipPaint(_tips[i])),
                          ),
                          if (_pending.contains(i))
                            const Positioned(
                              right: 3,
                              top: 3,
                              child: Icon(
                                Icons.circle,
                                size: 8,
                                color: Color(0xffc06010),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          SizedBox(
            width: 44,
            child: TextButton(
              key: ValueKey('card-reverse-$row'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _reverse(row),
              child: const FittedBox(fit: BoxFit.scaleDown, child: Text('反序')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _comparison(double height) {
    final photo = _PhotoPaint(widget.image, widget.boxes[_active]);
    final picture = _TipPaint(_tips[_active]);
    return Row(
      children: [
        for (final item in [('实拍', photo), ('正视重绘', picture)])
          Expanded(
            child: Container(
              height: height,
              margin: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xfff3ece9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: CustomPaint(painter: item.$2),
                  ),
                  Positioned(
                    left: 7,
                    top: 7,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .88),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          item.$1,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _detail() {
    final tip = _tips[_active];
    final estimated = widget.estimated.contains(_active);
    final note = [
      if (estimated) '这片未能精细分割。',
      if (estimated && tip.warning.isEmpty) '已按选框估算。',
      if (tip.reviewNote.isNotEmpty) tip.reviewNote,
    ].join();
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '实物卡${_active < 5 ? "上排" : "下排"} · 第 ${_active % 5 + 1} 片',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog.fullscreen(
                  child: Scaffold(
                    appBar: AppBar(title: const Text('实物与重绘')),
                    body: SafeArea(
                      child: LayoutBuilder(
                        builder: (context, box) => InteractiveViewer(
                          maxScale: 5,
                          child: Center(child: _comparison(box.maxHeight * .8)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.zoom_in, size: 18),
              label: const Text('放大对照'),
            ),
          ],
        ),
        _comparison((MediaQuery.sizeOf(context).height * .2).clamp(122, 220)),
        if (note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              note,
              style: style?.copyWith(color: const Color(0xff914811)),
            ),
          ),
        Row(
          children: [
            const Text('亮度'),
            Expanded(
              child: Slider(
                key: const ValueKey('card-brightness'),
                min: .7,
                max: 1.4,
                value: tip.brightness,
                onChanged: (value) => _edit(tip.adjusted(brightness: value)),
              ),
            ),
            Text('${(tip.brightness * 100).round()}%', style: style),
            const SizedBox(width: 12),
            const Text('钻链'),
            Switch.adaptive(
              key: const ValueKey('card-chain'),
              value: tip.hasChain,
              onChanged: (checked) => _edit(tip.adjusted(chain: checked)),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending.isNotEmpty;
    final active = _pending.contains(_active);
    final colors = Theme.of(context).colorScheme;
    final subtitle = pending ? '橙点待核对 · ${_pending.length} 片' : '核对左右手和图案后再保存';
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('核对套系'),
          actions: [
            TextButton(
              key: const ValueKey('card-swap-hands'),
              onPressed: _saving
                  ? null
                  : () => setState(() => _swapped = !_swapped),
              child: const Text('交换左右手'),
            ),
          ],
        ),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: _saving,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          controller: _scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '2 / 2    $subtitle',
                                style: TextStyle(
                                  color: pending
                                      ? const Color(0xff914811)
                                      : colors.primary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _row(0),
                              _row(1),
                              _detail(),
                              const SizedBox(height: 10),
                              TextField(
                                key: const ValueKey('card-name'),
                                controller: _name,
                                maxLength: 24,
                                decoration: const InputDecoration(
                                  labelText: '套系名称',
                                  hintText: '选填，默认按日期命名',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(14),
                                    ),
                                  ),
                                  counterText: '',
                                  isDense: true,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                          ),
                        ),
                      ),
                      if (_failed &&
                          MediaQuery.viewInsetsOf(context).bottom == 0)
                        Text(
                          '未能保存，请检查本机空间后重试。',
                          style: TextStyle(color: colors.error),
                        ),
                      if (MediaQuery.viewInsetsOf(context).bottom == 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 12),
                          child: FilledButton(
                            key: ValueKey(
                              pending ? 'card-confirm-tip' : 'card-save',
                            ),
                            onPressed: _saving
                                ? null
                                : pending
                                ? _confirm
                                : _save,
                            child: Text(
                              _saving
                                  ? '正在保存'
                                  : pending
                                  ? active
                                        ? '确认这片 · 剩 ${_pending.length} 片'
                                        : '查看下一片待核对甲片'
                                  : '保存并试戴',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoPaint extends CustomPainter {
  _PhotoPaint(this.image, this.source);

  final ui.Image image;
  final Rect source;

  @override
  void paint(Canvas canvas, Size size) {
    final fitted = applyBoxFit(BoxFit.contain, source.size, size);
    canvas.drawImageRect(
      image,
      source,
      Alignment.center.inscribe(fitted.destination, Offset.zero & size),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_PhotoPaint oldDelegate) =>
      oldDelegate.image != image || oldDelegate.source != source;
}

class _TipPaint extends CustomPainter {
  _TipPaint(this.tip);
  final ScannedTip tip;

  @override
  void paint(Canvas canvas, Size size) {
    final w = math.min(size.width * .9, size.height / tip.aspect);
    final h = w * tip.aspect;
    canvas.save();
    canvas.translate((size.width - w) / 2, (size.height - h) / 2);
    canvas.scale(w / 100, h / 150);
    tip.paint(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TipPaint oldDelegate) => oldDelegate.tip != tip;
}
