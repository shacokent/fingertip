import 'dart:async';

import 'package:flutter/material.dart';

import '../services/makeup_recipes.dart';
import '../screens/lash_guide_page.dart';
import '../services/photo_makeup.dart';
import 'makeup_style_illustration.dart';
import 'reveal_selection.dart';

enum _Section {
  applied('已用', []),
  looks('妆造', []),
  lashes('美睫', [MakeupPart.lashes]),
  eyes('眼妆', [MakeupPart.shadow, MakeupPart.liner, MakeupPart.brows]),
  lips('唇妆', [MakeupPart.lipstick]),
  skin('底妆', [MakeupPart.foundation, MakeupPart.concealer, MakeupPart.powder]),
  cheeks('面部', [MakeupPart.blush, MakeupPart.contour, MakeupPart.highlight]);

  const _Section(this.label, this.parts);
  final String label;
  final List<MakeupPart> parts;
}

/// Live and still previews share the same shelf, layer defaults and intensity
/// controls. The photo editor alone supplies point editing.
class MakeupControls extends StatefulWidget {
  const MakeupControls({
    super.key,
    required this.enabled,
    required this.design,
    required this.recipe,
    required this.onChanged,
    this.onRestore,
    this.onStrengthStart,
    this.onStrengthEnd,
    this.photo,
    this.onPartChanged,
    this.editingPoints = false,
    this.onTogglePoints,
    this.onResetPoints,
    this.shadeStripKey,
    this.pointButtonKey,
    this.lipTabKey,
    this.recipes,
    this.onLashStudio,
    this.onLashAdvice,
    this.adviceLabel = '智能设计',
    this.initialLashes = false,
    this.initialPart,
    this.initialLashRight,
    this.plan,
  });

  final bool enabled;
  final MakeupDesign design;
  final MakeupRecipe? recipe;
  final void Function(MakeupDesign, MakeupRecipe?) onChanged;
  final VoidCallback? onRestore;
  final VoidCallback? onStrengthStart, onStrengthEnd;
  final MakeupPhoto? photo;
  final ValueChanged<MakeupPart?>? onPartChanged;
  final bool editingPoints;
  final VoidCallback? onTogglePoints, onResetPoints;
  final GlobalKey? shadeStripKey, pointButtonKey, lipTabKey;
  final MakeupRecipes? recipes;
  final Future<bool?> Function(bool right)? onLashStudio;
  final Future<({bool? right})?> Function(bool? right)? onLashAdvice;
  final String adviceLabel;
  final bool initialLashes;
  final MakeupPart? initialPart;
  final bool? initialLashRight;
  final Object? plan;

  @override
  State<MakeupControls> createState() => _MakeupControlsState();
}

class _MakeupControlsState extends State<MakeupControls> {
  static const _groups = [
    MakeupLookGroup.daily,
    MakeupLookGroup.signature,
    MakeupLookGroup.holiday,
    MakeupLookGroup.seasonal,
    MakeupLookGroup.soft,
    MakeupLookGroup.glow,
    MakeupLookGroup.bold,
  ];

  MakeupRecipes get _library => widget.recipes ?? MakeupRecipes.local;
  bool _writing = false, _readError = false;
  bool get _enabled => widget.enabled && !_writing;
  _Section _section = _Section.looks;
  MakeupPart _part = MakeupPart.lashes;
  // The personal shelf has no built-in category.
  MakeupLookGroup? _group = MakeupLookGroup.daily;
  int _shelfRevision = 0;
  bool? _eye;
  // Keep hidden products with the immutable edit that muted them. Restoring
  // the original clears the shelf, and Undo can recover the exact products
  // without keeping discarded history or another plan's changes alive.
  final _mutedByDesign = Expando<Map<(MakeupPart, bool?), MakeupLayer>>();
  Map<(MakeupPart, bool?), MakeupLayer> get _muted =>
      _mutedByDesign[widget.design] ?? const {};
  MakeupLayer get _effect => _part == MakeupPart.lashes
      ? widget.design.lash(_eye == true)
      : widget.design.layer(_part);
  bool get _mixed =>
      _part == MakeupPart.lashes &&
      _eye == null &&
      widget.design.hasSplitLashes;

  @override
  void initState() {
    super.initState();
    if (widget.initialLashes || widget.initialLashRight != null) {
      _section = _Section.lashes;
      _eye = widget.initialLashRight;
    } else if (widget.initialPart case final part?) {
      _part = part;
      _section = _Section.values.firstWhere(
        (section) => section.parts.contains(part),
      );
    }
    _followSelection();
  }

  @override
  void didUpdateWidget(MakeupControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recipe != widget.recipe) _followSelection();
    final previous = _mutedByDesign[oldWidget.design];
    if (previous == null ||
        oldWidget.plan != widget.plan ||
        _mutedByDesign[widget.design] != null) {
      return;
    }
    // Carry a mute across changes to unrelated layers or point geometry.
    final kept = Map.of(previous)
      ..removeWhere((key, _) {
        MakeupLayer layer(MakeupDesign design) =>
            key.$2 == null ? design.layer(key.$1) : design.lash(key.$2!);
        return !identical(layer(oldWidget.design), layer(widget.design));
      });
    if (kept.isNotEmpty) _mutedByDesign[widget.design] = kept;
  }

  void _followSelection() {
    final recipe = widget.recipe;
    if (recipe?.id != null) {
      _group = null;
      if (!_library.loaded) unawaited(_load());
    } else if (recipe?.preset case final look?) {
      _group = look.group;
    }
  }

  Future<void> _load() async {
    try {
      await _library.load();
    } on Exception {
      if (mounted) setState(() => _readError = true);
    }
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    final design = widget.design;
    if (!_enabled || !design.hasPigment) return;
    setState(() => _writing = true);
    try {
      await _library.load();
      if (!mounted || !widget.enabled) return;
      final existing = _library.entries.map((e) => e.label).toSet();
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _NameRecipeDialog(existing: existing),
      );
      if (!mounted || name == null) return;
      final item = await _library.save(name, design);
      if (!mounted || !widget.enabled || design != widget.design) return;
      setState(() {
        _section = _Section.looks;
        _group = null;
        _shelfRevision++;
        _readError = false;
      });
      widget.onPartChanged?.call(null);
      widget.onChanged(design, item);
    } on Exception {
      if (mounted) _message('暂时无法保存妆容，请重试。');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _delete(MakeupRecipe recipe) async {
    if (!_enabled) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除妆容？'),
        content: Text('从「我的妆容」删除「${recipe.label}」，当前试妆效果会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _writing = true);
    try {
      await _library.delete(recipe.id!);
    } on Exception {
      if (mounted) _message('暂时无法删除，请重试。');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _showSection(_Section section) {
    if (section == _section) return;
    setState(() {
      _section = section;
      if (section == _Section.lashes &&
          widget.design.hasSplitLashes &&
          _eye == null) {
        _eye = widget.design.lash(false).amount <= 0;
      }
      if (section.parts.isNotEmpty) _part = section.parts.first;
    });
    widget.onPartChanged?.call(section.parts.isEmpty ? null : _part);
  }

  void _select(MakeupRecipe? recipe) {
    _eye = null;
    final layers = recipe?.design ?? const MakeupDesign();
    widget.onChanged(widget.design.replaceLayers(layers), recipe);
  }

  // Editing one shared attribute must never copy a different tilt, length
  // or style from the screen-left eye over the screen-right eye.
  void _changeLayer(MakeupLayer Function(MakeupLayer) update) {
    var next = widget.design;
    if (_part == MakeupPart.lashes) {
      for (final side in [false, true]) {
        if (_eye == null || _eye == side) {
          next = next.setLash(side, update(next.lash(side)));
        }
      }
      if (identical(next, widget.design)) return;
    } else {
      next = next.setLayer(_part, update(next.layer(_part)));
    }
    widget.onChanged(next, next.hasPigment ? MakeupRecipe.mix(next) : null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Keep the first five categories through lipstick within reach on
      // narrow phones. Retain 44px tap targets and scroll for larger fonts.
      final header = _tabs(compact: constraints.maxWidth < 365);
      final items = Padding(
        key: ValueKey((_section, _part)),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: switch (_section) {
          _Section.looks => _looks(),
          _Section.applied => _applied(),
          _ => _parts(),
        },
      );
      final footer = _intensity();
      // The preview keeps the same frame through browsing, selection and
      // adjustments. Even small phones keep the slider under the thumb.
      if (constraints.maxHeight < 175 ||
          MediaQuery.textScalerOf(context).scale(14) > 22) {
        return SingleChildScrollView(
          child: Column(children: [header, items, footer]),
        );
      }
      return Column(
        children: [
          header,
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey((_section, _part)),
              child: items,
            ),
          ),
          footer,
        ],
      );
    },
  );

  Widget _tabs({required bool compact}) => Row(
    children: [
      Expanded(
        child: _catalogStrip(
          [
            for (final section in _Section.values)
              _choice(
                section.label,
                _section == section,
                _enabled ? () => _showSection(section) : null,
                primary: true,
                key: section == _Section.lips ? widget.lipTabKey : null,
                compact: compact,
              ),
          ],
          key: ValueKey(_shelfRevision),
          gap: 0,
          inset: compact ? 2 : 10,
        ),
      ),
      if (widget.onRestore != null) ...[
        SizedBox(height: 18, child: VerticalDivider(width: compact ? 4 : 6)),
        Tooltip(
          message: '还原当前妆效，可撤销',
          child: TextButton(
            key: const ValueKey('makeup-restore'),
            style: TextButton.styleFrom(
              minimumSize: Size(compact ? 44 : 48, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed:
                _enabled &&
                    (widget.design.hasPigment ||
                        widget.recipe != null ||
                        _muted.isNotEmpty ||
                        widget.design.manualEdits.isNotEmpty)
                ? widget.onRestore
                : null,
            child: const Text('还原', style: TextStyle(fontSize: 14)),
          ),
        ),
      ],
      Padding(
        padding: EdgeInsets.only(right: compact ? 2 : 6),
        child: TextButton(
          key: const ValueKey('save-makeup-recipe'),
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6),
          ),
          onPressed: _enabled && widget.design.hasPigment ? _save : null,
          child: const Text('存妆容', style: TextStyle(fontSize: 13)),
        ),
      ),
    ],
  );

  Widget _looks() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _catalogStrip([
        _choice(
          '我的妆容',
          _group == null,
          !_enabled
              ? null
              : () {
                  setState(() {
                    _group = null;
                    _readError = false;
                  });
                  unawaited(_load());
                },
        ),
        for (final group in _groups)
          _choice(
            group.label,
            _group == group,
            _enabled ? () => setState(() => _group = group) : null,
          ),
      ], key: ValueKey(_shelfRevision)),
      const SizedBox(height: 4),
      if (_group == null)
        ListenableBuilder(
          listenable: _library,
          builder: (context, _) {
            if (!_library.loaded) {
              return Center(
                child: _readError
                    ? TextButton(
                        onPressed: _load,
                        child: const Text('读取失败，点此重试'),
                      )
                    : const LinearProgressIndicator(),
              );
            }
            if (_library.entries.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                child: Text('搭好喜欢的妆，点「存妆容」留在这里。', textAlign: TextAlign.center),
              );
            }
            return _lookStrip(_library.entries);
          },
        )
      else
        _lookStrip(
          MakeupLook.values
              .where((e) => e.group == _group)
              .map(MakeupRecipe.builtIn),
        ),
    ],
  );

  Widget _lookStrip(Iterable<MakeupRecipe> entries) => _catalogStrip([
    _card(
      '原肤',
      widget.recipe == null && !widget.design.hasPigment,
      const Icon(Icons.face_outlined),
      () => _select(null),
    ),
    for (final recipe in entries) _lookCard(recipe),
  ], key: ValueKey((_group, _shelfRevision)));

  Widget _lookCard(MakeupRecipe recipe) {
    final design = recipe.design;
    final lash = design.lash(false), other = design.lash(true);
    Color pigment(MakeupPart part) {
      final layer = design.layer(part);
      return layer.color.withValues(alpha: layer.amount);
    }

    return _card(
      recipe.label,
      recipe.id != null
          ? widget.recipe?.id == recipe.id
          : recipe.preset == widget.recipe?.preset,
      MakeupStyleIllustration(
        lashStyle: lash.amount > 0 ? lash.style : -1,
        rightLashStyle: other.amount > 0 ? other.style : -1,
        shadow: pigment(MakeupPart.shadow),
        cheek: pigment(MakeupPart.blush),
        lip: pigment(MakeupPart.lipstick),
        lipFinish: design.layer(MakeupPart.lipstick).style,
      ),
      () => _select(recipe),
      delete: recipe.id == null ? null : () => _delete(recipe),
    );
  }

  Widget _card(
    String label,
    bool selected,
    Widget illustration,
    VoidCallback onTap, {
    VoidCallback? delete,
  }) {
    final colors = Theme.of(context).colorScheme;
    final card = RevealSelection(
      selected: selected,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: _enabled ? onTap : null,
          child: SizedBox(
            width: delete == null ? 76 : 108,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    width: double.infinity,
                    child: illustration,
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: selected ? colors.primary : colors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Material(
      color: selected ? colors.primaryContainer : colors.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: selected
            ? BorderSide(color: colors.primary, width: 1.3)
            : BorderSide.none,
      ),
      child: delete == null
          ? card
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                card,
                IconButton(
                  tooltip: '删除「$label」',
                  iconSize: 18,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _enabled ? delete : null,
                ),
              ],
            ),
    );
  }

  Future<void> _openStudio() async {
    final side = await widget.onLashStudio?.call(
      _eye ??
          (widget.design.lash(false).amount == 0 &&
              widget.design.lash(true).amount > 0),
    );
    if (mounted && side != null) setState(() => _eye = side);
  }

  Future<void> _openGuide() async {
    final item = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => LashGuidePage(
          initialStyle: _effect.style,
          initialRight: _eye ?? false,
          allowApply: true,
        ),
      ),
    );
    if (!mounted || item == null || !_enabled) return;
    _changeLayer(
      (effect) => effect.copyWith(
        style: item,
        amount: effect.amount > 0 ? effect.amount : .60,
      ),
    );
  }

  Widget _lashScope() {
    final effect = _effect;
    final strip = _catalogStrip([
      for (final (side, title) in <(bool?, String)>[
        (null, '双眼'),
        (false, '画面左'),
        (true, '画面右'),
      ])
        _choice(
          title,
          _eye == side,
          _enabled ? () => setState(() => _eye = side) : null,
        ),
      const SizedBox(width: 6),
      for (final (i, c) in MakeupPart.lashes.palette.indexed)
        Tooltip(
          message: MakeupPart.lashes.shadeName(i),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: !_enabled
                ? null
                : () => _changeLayer(
                    (effect) => effect.copyWith(
                      color: c,
                      amount: effect.amount > 0 ? effect.amount : .58,
                    ),
                  ),
            child: SizedBox(
              width: 35,
              height: 42,
              child: Center(
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: c,
                  child:
                      (!_mixed ||
                              (widget.design.lash(true).color == c &&
                                  widget.design.lash(true).amount > 0)) &&
                          effect.color == c &&
                          effect.amount > 0
                      ? const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 17,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      if (widget.photo != null)
        IconButton(
          tooltip: '查看这款的嫁接图解',
          icon: const Icon(Icons.menu_book_outlined, size: 20),
          visualDensity: VisualDensity.compact,
          onPressed: _enabled ? _openGuide : null,
        ),
    ], gap: 0);
    final advise = widget.onLashAdvice;
    if (advise == null) return strip;
    return Row(
      children: [
        const SizedBox(width: 10),
        FilledButton.icon(
          key: const ValueKey('open-lash-advice'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 36),
            backgroundColor: const Color(0xff803e50),
            foregroundColor: Colors.white,
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: !_enabled
              ? null
              : () async {
                  final result = await advise(_eye);
                  if (mounted && result != null) {
                    setState(() => _eye = result.right);
                  }
                },
          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
          label: Text(widget.adviceLabel),
        ),
        Expanded(child: strip),
      ],
    );
  }

  // Muting keeps the original pigment only in this panel. Save, share and
  // preview always receive exactly the layers currently visible to the user.
  Widget _applied() {
    final design = widget.design;
    final items = <(MakeupPart, bool?)>[
      for (final p in MakeupPart.values)
        if (p == MakeupPart.lashes) ...[(p, false), (p, true)] else (p, null),
    ];
    final cards = <Widget>[];
    for (final key in items) {
      final (part, right) = key;
      final current = right == null ? design.layer(part) : design.lash(right);
      final hidden = current.amount <= 0;
      final layer = hidden ? _muted[key] : current;
      if (layer == null) continue;
      final name = right == null
          ? part.label
          : right
          ? '右侧美睫'
          : '左侧美睫';
      final palette = part.palette.indexOf(layer.color);
      final label = right != null
          ? part.styleNames[layer.style]
          : palette >= 0
          ? part.shadeName(palette)
          : part.label;
      void toggle() {
        final value = hidden ? layer : layer.copyWith(amount: 0);
        final muted = Map.of(_muted);
        if (hidden) {
          muted.remove(key);
        } else {
          muted[key] = layer;
        }
        final next = right == null
            ? design.setLayer(part, value)
            : design.setLash(right, value);
        _mutedByDesign[next] = muted;
        widget.onChanged(next, next.hasPigment ? MakeupRecipe.mix(next) : null);
      }

      void edit() {
        setState(() {
          _section = _Section.values.firstWhere((e) => e.parts.contains(part));
          _part = part;
          if (right != null) _eye = right;
        });
        widget.onPartChanged?.call(part);
      }

      cards.add(
        Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xffeee4e3)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 113,
            child: Column(
              children: [
                InkWell(
                  key: ValueKey('used-edit-$name'),
                  onTap: _enabled ? edit : null,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            CircleAvatar(
                              backgroundColor: layer.color,
                              radius: 8,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.chevron_right, size: 15),
                          ],
                        ),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                TextButton.icon(
                  key: ValueKey('used-toggle-$name'),
                  onPressed: _enabled ? toggle : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(98, 40),
                    padding: EdgeInsets.zero,
                  ),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 17,
                  ),
                  label: Text(
                    hidden ? '恢复' : '${(layer.amount * 100).round()}%',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (cards.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(22),
        child: Text('还没有上妆，先选一套妆容或单品。', textAlign: TextAlign.center),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 8),
          child: Text(
            '点名称编辑，点眼睛单独开关该部位。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        _catalogStrip(cards),
      ],
    );
  }

  Widget _parts() {
    final effect = _effect;
    final styles = _part.styleNames;
    final showParts = _section.parts.length > 1;
    void chooseStyle(int index) => _changeLayer(
      (effect) => effect.copyWith(
        style: index,
        amount: effect.amount > 0
            ? effect.amount
            : _part == MakeupPart.lashes
            ? .5
            : .38,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showParts || (styles.length > 1 && _part != MakeupPart.lashes))
          _catalogStrip([
            if (showParts)
              for (final part in _section.parts)
                _choice(
                  part.label,
                  _part == part,
                  !_enabled
                      ? null
                      : () {
                          setState(() => _part = part);
                          widget.onPartChanged?.call(part);
                        },
                ),
            if (showParts && styles.length > 1)
              const SizedBox(height: 16, child: VerticalDivider(width: 12)),
            if (styles.length > 1)
              for (final (index, label) in styles.indexed)
                _choice(
                  label,
                  effect.amount > 0 && effect.style == index,
                  !_enabled ? null : () => chooseStyle(index),
                ),
          ], gap: 2),
        if (_part == MakeupPart.lashes) ...[
          _lashScope(),
          _catalogStrip([
            for (final (index, label) in styles.indexed)
              _card(
                label,
                (!_mixed ||
                        (widget.design.lash(true).style == index &&
                            widget.design.lash(true).amount > 0)) &&
                    effect.amount > 0 &&
                    effect.style == index,
                MakeupStyleIllustration(lashStyle: index, lashesOnly: true),
                () => chooseStyle(index),
              ),
          ]),
        ],
        if (_part != MakeupPart.lashes && _part.palette.length > 1)
          MakeupShadePicker(
            part: _part,
            stripKey: widget.shadeStripKey,
            selectedColor: effect.amount > 0 ? effect.color : null,
            onSelect: _enabled
                ? (color) => _changeLayer(
                    (effect) => effect.copyWith(
                      color: color,
                      amount: effect.amount > 0 ? effect.amount : .38,
                    ),
                  )
                : null,
          ),
      ],
    );
  }

  Widget _intensity() {
    if (_section == _Section.applied) return const SizedBox.shrink();
    final whole = _section == _Section.looks;
    final lashes = _section == _Section.lashes;
    final recipe = widget.recipe;
    if (whole && recipe == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Text(
          '选择妆容后，可调节整妆浓淡。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final layer = _effect;
    final mixedAmount =
        lashes && _mixed && layer.amount != widget.design.lash(true).amount;
    final value = whole
        ? recipe!.strengthIn(widget.design)
        : mixedAmount
        ? (layer.amount + widget.design.lash(true).amount) / 2
        : layer.amount;
    final photo = widget.photo;
    final points =
        !whole &&
        !lashes &&
        photo != null &&
        makeupPoints(photo, widget.design, _part).isNotEmpty;
    final label = whole
        ? '整妆浓淡'
        : lashes
        ? '浓淡'
        : '薄厚';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          Expanded(
            child: Semantics(
              label: label,
              child: Slider(
                key: whole
                    ? const ValueKey('makeup-look-strength')
                    : ValueKey(('makeup-strength', _part)),
                value: value,
                semanticFormatterCallback: (v) => '${(v * 100).round()}%',
                onChangeStart: !_enabled
                    ? null
                    : (_) => widget.onStrengthStart?.call(),
                onChanged: !_enabled
                    ? null
                    : (v) {
                        if (whole) {
                          widget.onChanged(
                            widget.design.replaceLayers(recipe!.atStrength(v)),
                            recipe,
                          );
                        } else {
                          _changeLayer((layer) => layer.copyWith(amount: v));
                        }
                      },
                onChangeEnd: !_enabled
                    ? null
                    : (_) => widget.onStrengthEnd?.call(),
              ),
            ),
          ),
          SizedBox(
            width: 42,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(mixedAmount ? '各异' : '${(value * 100).round()}%'),
            ),
          ),
          if (lashes)
            TextButton(
              key: const ValueKey('open-lash-studio'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(59, 40),
                backgroundColor: const Color(0xfff6e4e7),
              ),
              onPressed: _enabled && widget.onLashStudio != null
                  ? _openStudio
                  : null,
              child: Text(
                widget.photo == null ? '拍照精修' : '单眼精修',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (points)
            Tooltip(
              message: widget.editingPoints ? '完成调点' : '多点微调',
              child: TextButton(
                key: widget.pointButtonKey,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  padding: EdgeInsets.zero,
                ),
                onPressed: _enabled ? widget.onTogglePoints : null,
                child: Text(widget.editingPoints ? '完成' : '微调'),
              ),
            ),
          if (points && widget.editingPoints)
            IconButton(
              tooltip: '恢复定位',
              icon: const Icon(Icons.restart_alt, size: 20),
              onPressed: _enabled ? widget.onResetPoints : null,
            )
          else if (!whole)
            IconButton(
              tooltip: '卸除${_part.label}',
              icon: const Icon(Icons.remove_circle_outline, size: 19),
              onPressed: _enabled && (layer.amount > 0 || mixedAmount)
                  ? () => _changeLayer((layer) => layer.copyWith(amount: 0))
                  : null,
            ),
        ],
      ),
    );
  }
}

Widget _catalogStrip(
  List<Widget> children, {
  Key? key,
  double gap = 6,
  double inset = 10,
}) => SingleChildScrollView(
  key: key,
  scrollDirection: Axis.horizontal,
  padding: EdgeInsets.symmetric(horizontal: inset),
  child: Row(
    children: [
      for (final child in children)
        Padding(
          padding: EdgeInsets.only(right: gap),
          child: child,
        ),
    ],
  ),
);

Widget _choice(
  String label,
  bool selected,
  VoidCallback? onTap, {
  bool primary = false,
  bool compact = false,
  Key? key,
}) {
  const accent = Color(0xff803e50);
  return RevealSelection(
    key: key,
    selected: selected,
    child: Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: BoxConstraints(
            minWidth: 44,
            minHeight: primary ? 44 : 40,
          ),
          alignment: Alignment.center,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 6 : 9,
              vertical: 5,
            ),
            decoration: primary
                ? BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selected ? accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  )
                : BoxDecoration(
                    color: selected ? const Color(0xfff6e4e7) : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: primary ? 15 : 13,
                color: selected ? accent : const Color(0xff625459),
                fontWeight: selected || primary
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _NameRecipeDialog extends StatefulWidget {
  const _NameRecipeDialog({required this.existing});
  final Set<String> existing;

  @override
  State<_NameRecipeDialog> createState() => _NameRecipeDialogState();
}

class _NameRecipeDialogState extends State<_NameRecipeDialog> {
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    var n = widget.existing.length + 1;
    while (widget.existing.contains('妆容 $n')) {
      n++;
    }
    _name = TextEditingController(text: '妆容 $n');
    _name.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _name.text.length,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _name.text.trim();
    final duplicate = widget.existing.contains(label);
    final enabled = label.isNotEmpty && !duplicate;
    return AlertDialog(
      scrollable: true,
      title: const Text('存入我的妆容'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextFormField(
            autofocus: true,
            maxLength: 12,
            controller: _name,
            decoration: InputDecoration(
              labelText: '妆容名称',
              errorText: duplicate ? '请换个名称' : null,
            ),
            onChanged: (_) => setState(() {}),
            onFieldSubmitted: (_) {
              if (enabled) Navigator.pop(context, label);
            },
          ),
          Text(
            '只保存配色、款式和浓淡。照片和五官位置不会存入妆容。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: enabled ? () => Navigator.pop(context, label) : null,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class MakeupShadePicker extends StatefulWidget {
  const MakeupShadePicker({
    super.key,
    this.stripKey,
    required this.part,
    required this.selectedColor,
    required this.onSelect,
  });

  final GlobalKey? stripKey;
  final MakeupPart part;
  final Color? selectedColor;
  final ValueChanged<Color>? onSelect;

  @override
  State<MakeupShadePicker> createState() => _MakeupShadePickerState();
}

class _MakeupShadePickerState extends State<MakeupShadePicker> {
  late int _family = _familyForSelection();

  int _familyForSelection() {
    final color = widget.selectedColor;
    if (color == null) return 0;
    final shade = widget.part.palette.indexOf(color);
    final family = widget.part.shadeFamilies.indexWhere(
      (entry) => entry.$2.contains(shade),
    );
    return family < 0 ? 0 : family;
  }

  @override
  void didUpdateWidget(MakeupShadePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.part != oldWidget.part ||
        (widget.selectedColor != null &&
            widget.selectedColor != oldWidget.selectedColor)) {
      _family = _familyForSelection();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.part.palette;
    final families = widget.part.shadeFamilies;
    final indices = families.isEmpty
        ? Iterable<int>.generate(palette.length)
        : families[_family].$2;
    final onSelect = widget.onSelect;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (families.isNotEmpty)
          _catalogStrip([
            for (final (index, family) in families.indexed)
              _choice(
                family.$1,
                _family == index,
                onSelect == null ? null : () => setState(() => _family = index),
              ),
          ], key: ValueKey(widget.part)),
        KeyedSubtree(
          key: widget.stripKey,
          child: _catalogStrip([
            for (final index in indices)
              RevealSelection(
                selected: palette[index] == widget.selectedColor,
                child: MakeupShadeSwatch(
                  color: palette[index],
                  label: widget.part.shadeName(index),
                  selected: palette[index] == widget.selectedColor,
                  onTap: onSelect == null
                      ? null
                      : () => onSelect(palette[index]),
                ),
              ),
          ], key: ValueKey((widget.part, _family))),
        ),
      ],
    );
  }
}

class MakeupShadeSwatch extends StatelessWidget {
  const MakeupShadeSwatch({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        selected: selected,
        button: true,
        enabled: onTap != null,
        onTap: onTap,
        child: ExcludeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: SizedBox(
              width: 50,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? colors.primary
                              : colors.outlineVariant,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: selected
                          ? Icon(Icons.check_rounded, size: 17, color: ink)
                          : null,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
