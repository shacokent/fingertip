import 'dart:async';

import 'package:flutter/material.dart';

import '../services/makeup_recipes.dart';
import '../services/photo_makeup.dart';
import 'makeup_style_illustration.dart';

enum _Section {
  looks('妆造', []),
  lashes('美睫', [MakeupPart.lashes]),
  eyes('眼妆', [MakeupPart.shadow, MakeupPart.liner, MakeupPart.brows]),
  lips('唇妆', [MakeupPart.lipstick]),
  skin('底妆', [MakeupPart.foundation, MakeupPart.concealer, MakeupPart.powder]),
  cheeks('面部', [MakeupPart.blush, MakeupPart.contour, MakeupPart.highlight]),
  shape('眼形', [MakeupPart.eyeCorner, MakeupPart.doubleLid]);

  const _Section(this.label, this.parts);
  final String label;
  final List<MakeupPart> parts;
}

/// Live and still previews share the same shelf, layer defaults and intensity
/// controls. The photo editor alone supplies point editing and eye warping.
class MakeupControls extends StatefulWidget {
  const MakeupControls({
    super.key,
    required this.enabled,
    required this.design,
    required this.recipe,
    required this.onChanged,
    this.onStrengthStart,
    this.onStrengthEnd,
    this.photo,
    this.onPartChanged,
    this.editingPoints = false,
    this.onTogglePoints,
    this.onResetPoints,
    this.recipes,
  });

  final bool enabled;
  final MakeupDesign design;
  final MakeupRecipe? recipe;
  final void Function(MakeupDesign, MakeupRecipe?) onChanged;
  final VoidCallback? onStrengthStart, onStrengthEnd;
  final MakeupPhoto? photo;
  final ValueChanged<MakeupPart?>? onPartChanged;
  final bool editingPoints;
  final VoidCallback? onTogglePoints, onResetPoints;
  final MakeupRecipes? recipes;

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

  @override
  void initState() {
    super.initState();
    _followSelection();
  }

  @override
  void didUpdateWidget(MakeupControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.recipe != widget.recipe) _followSelection();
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
      if (section.parts.isNotEmpty) {
        _part = section == _Section.shape && widget.photo == null
            ? MakeupPart.doubleLid
            : section.parts.first;
      }
    });
    widget.onPartChanged?.call(section == _Section.looks ? null : _part);
  }

  void _select(MakeupRecipe? recipe) {
    final layers = recipe?.design ?? const MakeupDesign();
    widget.onChanged(widget.design.replaceLayers(layers), recipe);
    if (widget.photo == null && layers.layer(MakeupPart.eyeCorner).amount > 0) {
      _message('开眼角会在拍照后显示。');
    }
  }

  void _setLayer(MakeupLayer layer) {
    final next = widget.design.setLayer(_part, layer);
    widget.onChanged(next, next.hasPigment ? MakeupRecipe.mix(next) : null);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final header = _tabs();
      final items = Padding(
        key: ValueKey((_section, _part)),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _section == _Section.looks ? _looks() : _parts(),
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

  Widget _tabs() => Row(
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
              ),
          ],
          key: ValueKey(_shelfRevision),
          gap: 0,
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(right: 6),
        child: TextButton.icon(
          key: const ValueKey('save-makeup-recipe'),
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: _enabled && widget.design.hasPigment ? _save : null,
          icon: const Icon(Icons.bookmark_add_outlined, size: 19),
          label: const Text('存妆容', style: TextStyle(fontSize: 13)),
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
    final lash = design.layer(MakeupPart.lashes);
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
    final card = Semantics(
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

  Widget _parts() {
    final effect = widget.design.layer(_part);
    final styles = _part.styleNames;
    final shape = _section == _Section.shape;
    final showParts =
        _section.parts.length > 1 && (!shape || widget.photo != null);
    void chooseStyle(int index) => _setLayer(
      effect.copyWith(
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
            if (shape && !showParts) const Text('双眼皮妆'),
            if (styles.length > 1)
              for (final (index, label) in styles.indexed)
                _choice(
                  label,
                  effect.amount > 0 && effect.style == index,
                  !_enabled ? null : () => chooseStyle(index),
                ),
          ], gap: 2),
        if (_part == MakeupPart.lashes)
          _catalogStrip([
            for (final (index, label) in styles.indexed)
              _card(
                label,
                effect.amount > 0 && effect.style == index,
                MakeupStyleIllustration(lashStyle: index, lashesOnly: true),
                () => chooseStyle(index),
              ),
          ]),
        if (!shape && _part.palette.length > 1)
          MakeupShadePicker(
            part: _part,
            selectedColor: effect.amount > 0 ? effect.color : null,
            onSelect: _enabled
                ? (color) => _setLayer(
                    effect.copyWith(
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
    final whole = _section == _Section.looks;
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
    final layer = widget.design.layer(_part);
    final value = whole ? recipe!.strengthIn(widget.design) : layer.amount;
    final photo = widget.photo;
    final points =
        !whole &&
        photo != null &&
        makeupPoints(photo, widget.design, _part).isNotEmpty;
    final label = whole
        ? '整妆浓淡'
        : _section == _Section.shape
        ? '幅度'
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
                          _setLayer(layer.copyWith(amount: v));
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
              child: Text('${(value * 100).round()}%'),
            ),
          ),
          if (points)
            Tooltip(
              message: widget.editingPoints ? '完成调点' : '多点微调',
              child: TextButton(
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
              onPressed: _enabled && layer.amount > 0
                  ? () => _setLayer(layer.copyWith(amount: 0))
                  : null,
            ),
        ],
      ),
    );
  }
}

Widget _catalogStrip(List<Widget> children, {Key? key, double gap = 6}) =>
    SingleChildScrollView(
      key: key,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10),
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
}) {
  const accent = Color(0xff803e50);
  return Semantics(
    button: true,
    selected: selected,
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: BoxConstraints(minWidth: 44, minHeight: primary ? 44 : 40),
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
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
    required this.part,
    required this.selectedColor,
    required this.onSelect,
  });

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
        _catalogStrip([
          for (final index in indices)
            MakeupShadeSwatch(
              color: palette[index],
              label: widget.part.shadeName(index),
              selected: palette[index] == widget.selectedColor,
              onTap: onSelect == null ? null : () => onSelect(palette[index]),
            ),
        ], key: ValueKey((widget.part, _family))),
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
