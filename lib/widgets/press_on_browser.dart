import 'dart:ui' as ui;
import 'package:flutter/material.dart';

import '../models/press_on.dart';
import '../models/press_on_card.dart';
import '../services/local_works.dart';
import '../services/press_on_art.dart';

class PressOnBrowser extends StatefulWidget {
  const PressOnBrowser({
    super.key,
    required this.kit,
    required this.single,
    required this.selected,
    required this.enabled,
    required this.onKit,
    required this.hand,
    required this.onHand,
    required this.onReverse,
    required this.onPiece,
    required this.onFinish,
    required this.browsing,
    required this.onBrowse,
    required this.onReset,
    required this.onStart,
    required this.onFit,
    this.scanned = const [],
    this.onAdd,
    this.onDelete,
  });

  final List<PressOnKit> scanned;
  final Future<bool> Function(TipHand)? onAdd;
  final Future<void> Function(PressOnKit)? onDelete;

  final PressOnKit? kit;
  final PressOnKit? browsing;
  final ValueChanged<PressOnKit?> onBrowse;
  final VoidCallback onReset;
  final bool single, enabled;
  final PressOnStyle? selected;
  final void Function(PressOnKit, TipHand) onKit;
  final TipHand hand;
  final ValueChanged<TipHand> onHand;
  final VoidCallback onReverse, onFinish, onStart;
  final ValueChanged<PressOnStyle> onPiece;
  final ValueChanged<TipFit> onFit;

  @override
  State<PressOnBrowser> createState() => _PressOnBrowserState();
}

/// Shared by the inline editor and the enlarged photo. Only the physical
/// size changes here. The photo has its own independent pinch gesture.
class TipSizeSlider extends StatelessWidget {
  const TipSizeSlider({
    super.key,
    required this.fit,
    required this.enabled,
    required this.onStart,
    required this.onFit,
  });

  final TipFit fit;
  final bool enabled;
  final VoidCallback onStart;
  final ValueChanged<TipFit> onFit;

  @override
  Widget build(BuildContext context) {
    const min = TipFitAdjustments.minPercent;
    const max = TipFitAdjustments.maxPercent;
    final percent = (fit.scale * 100).round().clamp(min, max);
    void change(int next) => onFit(fit.resized(next / 100));
    void nudge(int step) {
      onStart();
      change(percent + step);
    }

    return Row(
      children: [
        const SizedBox(
          width: 44,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text('尺寸')),
        ),
        IconButton(
          tooltip: '减小',
          onPressed: enabled && percent > min ? () => nudge(-1) : null,
          icon: const Icon(Icons.remove),
        ),
        Expanded(
          child: Semantics(
            label: '甲片尺寸',
            child: Slider(
              key: const ValueKey('tip-slider'),
              min: min.toDouble(),
              max: max.toDouble(),
              value: percent.toDouble(),
              semanticFormatterCallback: (value) => '${value.round()}%',
              onChangeStart: enabled ? (_) => onStart() : null,
              onChanged: enabled ? (value) => change(value.round()) : null,
            ),
          ),
        ),
        IconButton(
          tooltip: '增大',
          onPressed: enabled && percent < max ? () => nudge(1) : null,
          icon: const Icon(Icons.add),
        ),
        SizedBox(
          width: 50,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text('$percent%')),
        ),
      ],
    );
  }
}

class _PressOnBrowserState extends State<PressOnBrowser> {
  TipShape? _filter;
  final _strip = ScrollController();

  List<PressOnKit> get _kits => [
    ...widget.scanned,
    for (final card in PressOnCard.values) card.forHand(_side),
  ];

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (await widget.onAdd!(_side) && mounted) {
      setState(() => _filter = null);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _strip.hasClients) _strip.jumpTo(0);
      });
    }
  }

  TipHand? _browseHand;
  TipHand get _side => widget.single && widget.browsing != null
      ? _browseHand ?? widget.hand
      : widget.hand;

  @override
  void didUpdateWidget(PressOnBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.browsing == null || !widget.single) _browseHand = null;
  }

  Future<void> _openDetail(PressOnKit kit) async {
    final result = await Navigator.of(context).push<(int, TipHand)>(
      MaterialPageRoute(
        builder: (_) => _PlateDetail(
          kit: kit,
          onDelete: widget.scanned.contains(kit) ? widget.onDelete : null,
          initial: widget.selected?.slot ?? 0,
          hand: _side,
          single: widget.single,
          enabled: widget.enabled,
        ),
      ),
    );
    if (!mounted || result == null || !widget.enabled) return;
    final (slot, side) = result;
    final row = kit.forHand(side);
    if (widget.single) {
      setState(() => _browseHand = side);
      if (widget.browsing != row) widget.onBrowse(row);
      widget.onPiece(PressOnStyle(row, slot, hand: side));
    } else {
      widget.onKit(row, side);
    }
  }

  Widget _controls() => SizedBox(
    height: 44,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          _Hands(hand: _side, onChanged: widget.enabled ? widget.onHand : null),
          const SizedBox(width: 10),
          const VerticalDivider(indent: 12, endIndent: 12, width: 1),
          const SizedBox(width: 6),
          Expanded(
            child: Row(
              children: [
                for (final shape in <TipShape?>[
                  null,
                  ...TipShape.values.where(
                    (s) => PressOnCard.kits.any((k) => k.shape == s),
                  ),
                ])
                  Expanded(
                    child: _Choice(
                      key: ValueKey('tip-filter-${shape?.name ?? "all"}'),
                      label: shape?.label ?? '全部',
                      selected: _filter == shape,
                      onTap: () => setState(() => _filter = shape),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected?.kit.published == true
        ? widget.selected
        : null;
    final browsing = widget.browsing?.published == true
        ? widget.browsing
        : null;
    final active = widget.kit?.published == true ? widget.kit : null;
    final kit = (browsing ?? selected?.kit ?? active ?? PressOnCard.kits.first)
        .forHand(_side);
    final cards = _kits
        .where((item) => _filter == null || item.shape == _filter)
        .toList();
    final adjust = widget.single && selected != null && browsing == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              if (widget.single)
                TextButton(
                  key: const ValueKey('tip-finish'),
                  onPressed: widget.onFinish,
                  child: const Text('整套'),
                ),
              Expanded(
                child: Text(
                  widget.single
                      ? selected?.name ?? '选一片'
                      : active == null
                      ? '穿戴甲 · ${_kits.length} 套'
                      : '${kit.cardLabel}  ${kit.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (widget.single && selected != null) ...[
                TextButton(
                  key: const ValueKey('tip-change'),
                  onPressed: () => widget.onBrowse(adjust ? kit : null),
                  child: Text(adjust ? '换片' : '返回微调'),
                ),
                if (adjust)
                  IconButton(
                    key: const ValueKey('tip-reset'),
                    tooltip: '还原这片的尺寸、位置和角度',
                    onPressed: !widget.enabled || !selected.hasManualFit
                        ? null
                        : widget.onReset,
                    icon: const Icon(Icons.restart_alt, size: 21),
                  ),
              ] else if (!widget.single)
                TextButton.icon(
                  key: const ValueKey('tip-reverse'),
                  onPressed: widget.enabled && active != null
                      ? widget.onReverse
                      : null,
                  icon: const Icon(Icons.swap_horiz, size: 17),
                  label: const Text('反序'),
                ),
              TextButton.icon(
                key: const ValueKey('tip-detail'),
                onPressed: () => _openDetail(kit),
                icon: const Icon(Icons.zoom_in, size: 18),
                label: const Text('高清'),
              ),
            ],
          ),
        ),
        if (adjust)
          _fit(selected.fit)
        else if (widget.single) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _Hands(
                  hand: _side,
                  onChanged: (side) => setState(() => _browseHand = side),
                ),
                IconButton(
                  tooltip: '上一套',
                  onPressed: () => _step(kit, -1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => _openDetail(kit),
                    child: SizedBox(
                      height: 44,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${kit.cardLabel}  ${kit.title}'),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下一套',
                  onPressed: () => _step(kit, 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          _PlateRow(
            kit: kit,
            hand: _side,
            selected: kit == selected?.kit && _side == selected?.hand
                ? selected?.slot
                : null,
            onTap: (slot) {
              if (!widget.enabled) return;
              widget.onPiece(PressOnStyle(kit, slot, hand: _side));
            },
          ),
        ] else ...[
          _controls(),
          SizedBox(
            height: 94,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.onAdd != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Material(
                      color: const Color(0xfff8ecef),
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey('tip-add'),
                        onTap: widget.enabled ? _add : null,
                        child: const SizedBox(
                          width: 64,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_outlined,
                                color: Color(0xff8c374f),
                                size: 26,
                              ),
                              SizedBox(height: 8),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '添加',
                                  style: TextStyle(
                                    color: Color(0xff8c374f),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
                    controller: _strip,
                    key: _filter == null
                        ? const PageStorageKey('press-on-kits')
                        : PageStorageKey('press-on-kits-${_filter!.name}'),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: cards.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final item = cards[i];
                      final code = item.isScanned ? item.name : item.card.code;
                      return Material(
                        key: ValueKey('tip-card-$code'),
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: Color(0xffeadede)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _option(item),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _option(PressOnKit item) {
    final active = widget.kit == item;
    return Semantics(
      selected: active,
      button: true,
      label: '${item.cardLabel} ${item.title}，${_side.label}。长按看高清甲片',
      child: InkWell(
        key: ValueKey('tip-kit-${item.name}'),
        onTap: widget.enabled ? () => widget.onKit(item, _side) : null,
        onLongPress: () => _openDetail(item),
        child: Ink(
          width: 158,
          decoration: active
              ? BoxDecoration(
                  color: const Color(0xfff9efef),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xff98465b),
                    width: 1.5,
                  ),
                )
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RepaintBoundary(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var j = 0; j < 5; j++)
                        _Plate(
                          kit: item,
                          hand: _side,
                          slot: j,
                          width: 30 - j * 1.6,
                          height: 54,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: 22,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${item.cardLabel}  ${item.title}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _step(PressOnKit kit, int delta) {
    final kits = _kits;
    final index = kits.indexOf(kit);
    widget.onBrowse(
      kits[index < 0
          ? (delta > 0 ? 0 : kits.length - 1)
          : (index + delta) % kits.length],
    );
  }

  Widget _fit(TipFit fit) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      children: [
        TipSizeSlider(
          fit: fit,
          enabled: widget.enabled,
          onStart: widget.onStart,
          onFit: widget.onFit,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                '拖动框角移动或旋转，双指缩放照片',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('tip-flip'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: !widget.enabled
                  ? null
                  : () {
                      widget.onStart();
                      widget.onFit(fit.flip());
                    },
              icon: const Icon(Icons.flip_camera_android_outlined, size: 16),
              label: const Text('掉头'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xff8c374f);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 44,
          child: Center(
            child: Container(
              height: 30,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: selected ? accent : null,
                borderRadius: BorderRadius.circular(15),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected ? Colors.white : const Color(0xff604d52),
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class _Hands extends StatelessWidget {
  const _Hands({required this.hand, required this.onChanged});
  final TipHand hand;
  final ValueChanged<TipHand>? onChanged;
  @override
  Widget build(BuildContext context) => Container(
    width: 108,
    height: 44,
    decoration: const ShapeDecoration(
      shape: StadiumBorder(),
      color: Color(0xfff6eef0),
    ),
    margin: const EdgeInsets.symmetric(vertical: 5),
    padding: const EdgeInsets.symmetric(horizontal: 2),
    child: Row(
      children: [
        for (final side in TipHand.values)
          Expanded(
            child: _Choice(
              key: ValueKey('tip-hand-${side.name}'),
              label: side.label,
              selected: side == hand,
              onTap: onChanged == null ? null : () => onChanged!(side),
            ),
          ),
      ],
    ),
  );
}

class _PlateRow extends StatelessWidget {
  const _PlateRow({
    required this.kit,
    required this.hand,
    required this.selected,
    required this.onTap,
  });
  final PressOnKit kit;
  final TipHand hand;
  final int? selected;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (int i = 0; i < 5; i++)
          Flexible(
            child: Semantics(
              label: '第${i + 1}片',
              selected: selected == i,
              button: true,
              child: InkWell(
                key: ValueKey('tip-slot-$i'),
                onTap: () => onTap(i),
                child: Container(
                  width: 67,
                  height: 78,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: i == selected ? const Color(0xfff6e4e7) : null,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: _Plate(
                      kit: kit,
                      hand: hand,
                      slot: i,
                      width: 46,
                      height: 66,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Plate extends StatefulWidget {
  const _Plate({
    required this.kit,
    required this.hand,
    required this.slot,
    required this.width,
    required this.height,
  });
  final PressOnKit kit;
  final TipHand hand;
  final int slot;
  final double width, height;
  @override
  State<_Plate> createState() => _PlateState();
}

class _PlateState extends State<_Plate> {
  late ui.Image _image;
  @override
  void initState() {
    super.initState();
    _image = renderTipTexture(
      widget.kit,
      widget.slot,
      hand: widget.hand,
      thumbnail: true,
    );
  }

  @override
  void didUpdateWidget(_Plate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kit != widget.kit ||
        oldWidget.slot != widget.slot ||
        oldWidget.hand != widget.hand) {
      _image.dispose();
      _image = renderTipTexture(
        widget.kit,
        widget.slot,
        hand: widget.hand,
        thumbnail: true,
      );
    }
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawImage(
    width: widget.width,
    height: widget.height,
    fit: BoxFit.contain,
    image: _image,
    filterQuality: FilterQuality.medium,
  );
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter(this.kit, this.slot, this.hand);
  final PressOnKit kit;
  final int slot;
  final TipHand hand;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / (1 + 2 * tipMargin(kit, slot, hand));
    canvas.save();
    canvas.translate((size.width - width) / 2, 0);
    paintPressOn(canvas, kit, slot, Size(width, size.height), hand: hand);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlatePainter old) =>
      kit != old.kit || slot != old.slot || hand != old.hand;
}

class _PlateDetail extends StatefulWidget {
  const _PlateDetail({
    required this.kit,
    required this.hand,
    required this.initial,
    required this.onDelete,
    required this.single,
    required this.enabled,
  });
  final PressOnKit kit;
  final TipHand hand;
  final int initial;
  final Future<void> Function(PressOnKit)? onDelete;
  final bool single, enabled;
  @override
  State<_PlateDetail> createState() => _PlateDetailState();
}

class _PlateDetailState extends State<_PlateDetail> {
  late int slot = widget.initial;
  late TipHand hand = widget.hand;
  PressOnKit get row => widget.kit.forHand(hand);
  bool saving = false;
  Future<void> _delete() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('删除自制套系？'),
        content: Text('「${row.title}」会从选款条中删除。当前试戴方案和已保存的作品仍会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    setState(() => saving = true);
    try {
      await widget.onDelete!(row);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('删除失败，请重试')));
    }
  }

  Future<void> _save() async {
    final index = slot;
    setState(() => saving = true);
    try {
      final label = "${row.title} · ${hand.label} · 第${index + 1}片";
      final data = await tipPng(row, index, hand: hand);
      await exportWork(WorkKind.nails, data, name: label);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('透明底高清甲片已保存到「我的作品」')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('甲片保存失败，请重试')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        if (widget.onDelete != null)
          IconButton(
            tooltip: '删除自制套系',
            onPressed: saving ? null : _delete,
            icon: const Icon(Icons.delete_outline),
          ),
      ],
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('${row.cardLabel}  ${row.title}'),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          _Hands(
            hand: hand,
            onChanged: saving ? null : (next) => setState(() => hand = next),
          ),
          Expanded(
            child: InteractiveViewer(
              key: ValueKey((slot, hand)),
              maxScale: 5,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: AspectRatio(
                    aspectRatio:
                        (1 + 2 * tipMargin(row, slot, hand)) /
                        row.aspect(slot, hand: hand),
                    child: CustomPaint(painter: _PlatePainter(row, slot, hand)),
                  ),
                ),
              ),
            ),
          ),
          Text(
            '${row.shape.label} · 第 ${slot + 1} 片　双指放大看细节',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _PlateRow(
            kit: row,
            hand: hand,
            selected: slot,
            onTap: (i) => setState(() => slot = i),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: saving ? null : _save,
                    child: Text(saving ? '正在保存' : '保存高清单片'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: widget.enabled && !saving
                        ? () => Navigator.pop(context, (slot, hand))
                        : null,
                    child: Text(widget.single ? '换上这片' : '试戴整套'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
