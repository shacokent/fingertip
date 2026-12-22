import 'package:flutter/material.dart';

import '../models/diy_models.dart';
import '../models/nail_models.dart';
import '../services/nail_favorites.dart';
import 'nail_style_swatch.dart';

/// Group by the visible base coat. On reverse/edge designs it is the trim
/// colour that distinguishes otherwise near-identical pale bases.
enum NailTone {
  red('红莓', 0xFF9B3347),
  pink('粉紫', 0xFFD09CB8),
  warm('橘棕', 0xFFB4704B),
  nude('裸杏', 0xFFECC2A8),
  green('青绿', 0xFF598272),
  blue('蓝调', 0xFF536DA6),
  neutral('黑白灰', 0xFF675F62);

  const NailTone(this.label, this.rgb);
  final String label;
  final int rgb;

  static NailTone of(NailStyle style) {
    final trim =
        style.category == NailCategory.french ||
        style.category == NailCategory.fineFrench ||
        style.pattern == NailPattern.jeweledTip;
    final color = HSLColor.fromColor(trim ? style.accent : style.color);
    final h = color.hue;
    if (color.lightness < .17 ||
        color.lightness > .936 ||
        color.saturation < .09 ||
        color.saturation * (1 - (color.lightness * 2 - 1).abs()) < .06) {
      return neutral;
    }
    if (h >= 55 && h < 177) return green;
    if (h >= 177 && h < 253) return blue;
    if (h >= 253 && h < 334) return pink;
    if (h < 12 || h >= 334) {
      if (color.lightness > .74 && (h < 9 || h > 354)) return nude;
      return color.lightness > .58 ? pink : red;
    }
    return color.lightness > .66 ? nude : warm;
  }
}

/// Keep full names searchable, and let common colour + motif queries work
/// without spaces, even if those words only occur in the swatch metadata.
List<NailStyle> findNailStyles(Iterable<NailStyle> styles, String query) {
  final words = query.toLowerCase().trim().split(RegExp(r'[\s，、,·]+'));
  final colorWord = RegExp(r'^([红粉蓝绿紫棕橘黑白灰裸杏])色?');
  bool matches(NailStyle style) {
    final tags = [
      style.name,
      if (style.isCustom)
        '我的diy'
      else ...[
        style.pattern.label,
        if (style.category != NailCategory.magnetic &&
            style.category != NailCategory.sparkle)
          style.category.label,
        if (style.pattern == NailPattern.velvet) '猫眼',
        if (style.pattern == NailPattern.shimmer) '闪粉 亮片',
        if (NailCategory.salon.contains(style.category)) '新款 色卡',
        if (style.pattern == NailPattern.catEye ||
            style.pattern == NailPattern.glassCatEye)
          '磁光',
        if (style.pattern == NailPattern.diamondDust) '细闪 闪粉 亮片 莫桑钻',
        if (style.pattern == NailPattern.pearlBow) '缎带 丝带',
        if (style.pattern == NailPattern.jeweledTip) '水钻 法式边缘',
        if (style.pattern == NailPattern.butterflyWing) '蝶翼',
        if (style.pattern == NailPattern.roseGarden ||
            style.pattern == NailPattern.pondFlower)
          '花卉 手绘花',
      ],
      switch (NailTone.of(style)) {
        NailTone.neutral =>
          style.color.computeLuminance() < .07
              ? '黑'
              : style.color.computeLuminance() > .76
              ? '白'
              : '灰',
        final tone => tone.label,
      },
    ].join(' ').toLowerCase();
    return words.every((word) {
      if (tags.contains(word)) return true;
      final match = colorWord.firstMatch(word);
      return match != null &&
          tags.contains(match[1]!) &&
          tags.contains(word.substring(match.end));
    });
  }

  return styles.where(matches).toList(growable: false);
}

/// Two inline strips keep the photograph visible while changing a design.
class InlineStyleBrowser extends StatefulWidget {
  const InlineStyleBrowser({
    super.key,
    required this.selectedStyle,
    required this.customStyles,
    required this.onSelected,
    required this.onCreateDiy,
    required this.onEditDiy,
    required this.onDeleteDiy,
    this.enabled = true,
    this.favorites,
    this.scope,
    this.keyboardOpen = false,
  });

  final NailStyle selectedStyle;
  final List<DiySavedStyle> customStyles;
  final ValueChanged<NailStyle> onSelected;
  final VoidCallback onCreateDiy;
  final ValueChanged<DiySavedStyle> onEditDiy;
  final ValueChanged<DiySavedStyle> onDeleteDiy;
  final bool enabled;
  final NailFavorites? favorites;
  final Widget? scope;
  final bool keyboardOpen;

  @override
  State<InlineStyleBrowser> createState() => _InlineStyleBrowserState();
}

class _InlineStyleBrowserState extends State<InlineStyleBrowser> {
  static const _seasonalCategories = [
    NailCategory.holidayArt,
    NailCategory.orientalArt,
    NailCategory.frostJewels,
    NailCategory.winterMagnetic,
    NailCategory.fineFrench,
    NailCategory.winterPrints,
  ];
  static final _orderedCategories = [
    NailCategory.classic,
    ...NailCategory.salon,
    ..._seasonalCategories,
    for (final category in NailCategory.values)
      if (category != NailCategory.classic &&
          !NailCategory.salon.contains(category) &&
          !_seasonalCategories.contains(category))
        category,
  ];
  static final _stylesByCategory = {
    for (final category in NailCategory.values)
      category: NailStyle.all.where((s) => s.category == category).toList(),
  };

  static final _byTone = {
    for (final tone in NailTone.values)
      tone: NailStyle.all.where((s) => NailTone.of(s) == tone).toList(),
  };
  NailTone? _tone;
  late NailCategory _category = widget.selectedStyle.category;
  late bool _custom = widget.selectedStyle.isCustom;
  bool _showFavorites = false;
  bool _loadingFavorites = true;
  bool _savingFavorite = false;
  Set<String> _favoriteIds = {};
  final _stylesScroll = ScrollController();
  final _categoriesScroll = ScrollController();
  final _activeChip = GlobalKey();
  static const _cardWidth = 72.0;
  static const _cardGap = 7.0;
  static const _inset = 16.0;
  bool _revealPending = true;
  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  bool _searching = false;

  void _locate() {
    _queryFocus.unfocus();
    _query.clear();
    _searching = false;
    _browseTone(null);
  }

  NailFavorites get _favorites => widget.favorites ?? NailFavorites.local;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    try {
      final ids = await _favorites.load();
      if (mounted) setState(() => _favoriteIds = ids);
    } catch (_) {
      // Other styles remain available if local favorites cannot be read.
    } finally {
      if (mounted) setState(() => _loadingFavorites = false);
    }
  }

  Future<void> _toggleFavorite() async {
    if (_loadingFavorites || _savingFavorite) return;
    final id = widget.selectedStyle.id;
    setState(() => _savingFavorite = true);
    try {
      final ids = await _favorites.setFavorite(id, !_favoriteIds.contains(id));
      if (mounted) setState(() => _favoriteIds = ids);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('收藏暂时无法保存，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  @override
  void didUpdateWidget(covariant InlineStyleBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedStyle.id != widget.selectedStyle.id ||
        oldWidget.selectedStyle.texturePath !=
            widget.selectedStyle.texturePath) {
      _revealPending = true;
      _category = widget.selectedStyle.category;
      _custom = widget.selectedStyle.isCustom;
      if (_tone != null) {
        _tone = _custom ? null : NailTone.of(widget.selectedStyle);
      }
      if (_showFavorites && !_favoriteIds.contains(widget.selectedStyle.id)) {
        _showFavorites = false;
      }
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _queryFocus.dispose();
    _categoriesScroll.dispose();
    _stylesScroll.dispose();
    super.dispose();
  }

  void _browseTone(NailTone? value) {
    setState(() {
      _tone = value;
      _showFavorites = false;
      _custom = value == null && widget.selectedStyle.isCustom;
      if (value == null) _category = widget.selectedStyle.category;
    });
    _revealPending = true;
  }

  void _selectCategory(NailCategory? category, {bool favorites = false}) {
    setState(() {
      _showFavorites = favorites;
      _custom = category == null;
      if (category != null) _category = category;
    });
    _revealPending = true;
  }

  // Reveal the selection after layout, without moving the photo or repeatedly
  // snapping back while the user is browsing a different part of either row.
  void _revealChoice(List<NailStyle> styles) {
    _revealPending = false;
    final index = styles.indexWhere((s) => s.id == widget.selectedStyle.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chip = _activeChip.currentContext?.findRenderObject();
      if (_categoriesScroll.hasClients && chip is RenderBox && chip.attached) {
        final scroll = _categoriesScroll.position;
        final viewport =
            Scrollable.of(
                  _activeChip.currentContext!,
                ).context.findRenderObject()
                as RenderBox;
        final left = chip.localToGlobal(Offset.zero, ancestor: viewport).dx;
        if (left < 0 || left + chip.size.width > scroll.viewportDimension) {
          scroll.ensureVisible(chip, alignment: .5);
        }
      }
      if (!_stylesScroll.hasClients) return;
      final scroll = _stylesScroll.position;
      final left = _inset + index * (_cardWidth + _cardGap);
      final right = left + _cardWidth;
      if (index < 0) {
        if (scroll.pixels != 0) scroll.jumpTo(0);
      } else if (left < scroll.pixels ||
          right > scroll.pixels + scroll.viewportDimension) {
        final offset = (left + right - scroll.viewportDimension) / 2;
        scroll.jumpTo(
          offset.clamp(scroll.minScrollExtent, scroll.maxScrollExtent),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final customById = {
      for (final entry in widget.customStyles) entry.id: entry,
    };
    final favoriteStyles = [
      for (final id in _favoriteIds)
        ?(customById[id]?.style ?? NailStyle.byId(id)),
    ];
    final styles = _searching
        ? findNailStyles([
            ...customById.values.map((e) => e.style),
            ...NailStyle.all,
          ], _query.text)
        : _tone != null
        ? _byTone[_tone]!
        : _showFavorites
        ? favoriteStyles
        : _custom
        ? widget.customStyles.map((entry) => entry.style).toList()
        : _stylesByCategory[_category]!;
    if (_revealPending) _revealChoice(styles);
    final isFavorite = _favoriteIds.contains(widget.selectedStyle.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!(_searching && widget.keyboardOpen))
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 2),
            child: Row(
              children: [
                if (widget.scope != null) ...[
                  widget.scope!,
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Tooltip(
                    message: '定位当前款式',
                    child: InkWell(
                      key: const ValueKey('nail-locate'),
                      onTap: widget.enabled ? _locate : null,
                      child: SizedBox(
                        height: 40,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            widget.selectedStyle.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('toggle-nail-favorite'),
                  tooltip: isFavorite ? '取消收藏' : '收藏当前款式',
                  isSelected: isFavorite,
                  selectedIcon: const Icon(Icons.favorite, size: 19),
                  icon: const Icon(Icons.favorite_border, size: 19),
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      widget.enabled && !_loadingFavorites && !_savingFavorite
                      ? _toggleFavorite
                      : null,
                ),
                TextButton.icon(
                  key: const ValueKey('create-diy-style'),
                  onPressed: widget.enabled ? widget.onCreateDiy : null,
                  icon: const Icon(Icons.brush_outlined, size: 16),
                  label: const Text('DIY', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 44,
          child: _searching
              ? _searchField(styles.length)
              : Row(
                  children: [
                    const SizedBox(width: 10),
                    TextButton.icon(
                      key: const ValueKey('tone-mode'),
                      icon: Icon(
                        _tone == null
                            ? Icons.palette_outlined
                            : Icons.grid_view_rounded,
                        size: 17,
                      ),
                      label: Text(
                        _tone == null ? '按色系' : '按款式',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: widget.enabled
                          ? () => _browseTone(
                              _tone != null
                                  ? null
                                  : NailTone.of(widget.selectedStyle),
                            )
                          : null,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                    const VerticalDivider(width: 12, indent: 12, endIndent: 12),
                    Expanded(
                      child: SingleChildScrollView(
                        key: const ValueKey('inline-style-categories'),
                        controller: _categoriesScroll,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.only(right: 16),
                        child: Row(
                          children: [
                            if (_tone != null)
                              for (final tone in NailTone.values)
                                _categoryChip(
                                  tone.name,
                                  tone.label,
                                  _byTone[tone]!.length,
                                  selected: tone == _tone,
                                  select: () => _browseTone(tone),
                                  tone: tone,
                                )
                            else ...[
                              _categoryChip(
                                'favorites',
                                '收藏',
                                favoriteStyles.length,
                                selected: _showFavorites,
                                select: () =>
                                    _selectCategory(null, favorites: true),
                              ),
                              _categoryChip(
                                'custom',
                                '我的DIY',
                                widget.customStyles.length,
                                selected: !_showFavorites && _custom,
                                select: () => _selectCategory(null),
                              ),
                              for (final category in _orderedCategories)
                                _categoryChip(
                                  category.name,
                                  category.label,
                                  _stylesByCategory[category]!.length,
                                  selected:
                                      !_showFavorites &&
                                      !_custom &&
                                      category == _category,
                                  select: () => _selectCategory(category),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('nail-search'),
                      tooltip: '搜索款式',
                      onPressed: widget.enabled
                          ? () => setState(() {
                              _searching = true;
                              _revealPending = true;
                            })
                          : null,
                      icon: const Icon(Icons.search_rounded, size: 21),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          height: 94,
          child: styles.isEmpty
              ? Center(
                  child: _searching
                      ? TextButton.icon(
                          onPressed: _clearQuery,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('没找到这款，清空再试'),
                        )
                      : _showFavorites
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            _loadingFavorites ? '正在读取收藏…' : '试戴喜欢的款式后，点上方爱心收藏。',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        )
                      : TextButton.icon(
                          onPressed: widget.enabled ? widget.onCreateDiy : null,
                          icon: const Icon(Icons.add_circle_outline, size: 19),
                          label: const Text('导入图片、画一笔，创建自己的款式'),
                        ),
                )
              : ListView.separated(
                  key: const ValueKey('inline-style-list'),
                  controller: _stylesScroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: _inset),
                  itemCount: styles.length,
                  separatorBuilder: (_, _) => const SizedBox(width: _cardGap),
                  itemBuilder: (context, index) {
                    final style = styles[index];
                    return _styleCard(style, customById[style.id]);
                  },
                ),
        ),
      ],
    );
  }

  void _clearQuery() {
    _query.clear();
    _queryFocus.requestFocus();
    setState(() => _revealPending = true);
  }

  Widget _searchField(int count) => Padding(
    padding: const EdgeInsets.only(left: 14, right: 6),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('nail-query'),
            focusNode: _queryFocus,
            controller: _query,
            autofocus: true,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13),
            onChanged: (_) => setState(() => _revealPending = true),
            onSubmitted: (_) => _queryFocus.unfocus(),
            decoration: InputDecoration(
              hintText: '款名、色系或图案',
              hintMaxLines: 1,
              filled: true,
              fillColor: const Color(0xfff5efef),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderSide: BorderSide.none,
                borderRadius: BorderRadius.circular(15),
              ),
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空搜索',
                      icon: const Icon(Icons.cancel_rounded, size: 16),
                      onPressed: _clearQuery,
                    ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$count 款',
          style: const TextStyle(fontSize: 12, color: Color(0xff795662)),
        ),
        TextButton(
          key: const ValueKey('nail-search-close'),
          onPressed: _locate,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(48, 44),
          ),
          child: const Text('收起', style: TextStyle(fontSize: 13)),
        ),
      ],
    ),
  );

  Widget _categoryChip(
    String id,
    String label,
    int count, {
    required bool selected,
    required VoidCallback select,
    NailTone? tone,
  }) {
    return Padding(
      key: selected ? _activeChip : null,
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        key: ValueKey('inline-category-$id'),
        selected: selected,
        showCheckmark: false,
        shape: const StadiumBorder(),
        side: BorderSide.none,
        avatar: tone == null
            ? null
            : CircleAvatar(backgroundColor: Color(tone.rgb), radius: 7),
        label: Text(
          id == 'favorites' || id == 'custom' ? '$label $count' : label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        backgroundColor: const Color(0xFFF4F0EF),
        selectedColor: const Color(0xFFF6E4E7),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        onSelected: widget.enabled ? (_) => select() : null,
      ),
    );
  }

  Widget _styleCard(NailStyle style, DiySavedStyle? saved) {
    final selected = style.id == widget.selectedStyle.id;
    return Material(
      color: selected ? const Color(0xFFFBEEF1) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? const Color(0xFF8D5064) : const Color(0xFFECE3E4),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        key: ValueKey('inline-style-${style.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: widget.enabled
            ? () {
                if (_searching) _queryFocus.unfocus();
                widget.onSelected(style);
              }
            : null,
        onLongPress: saved != null && widget.enabled
            ? () => widget.onEditDiy(saved)
            : null,
        child: SizedBox(
          width: _cardWidth,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 5, 4, 3),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: NailStyleSwatch(
                            style: style,
                            width: 38,
                            height: 54,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        style.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (saved != null)
                Positioned(
                  right: 0,
                  top: 0,
                  child: SizedBox.square(
                    dimension: 27,
                    child: PopupMenuButton<String>(
                      key: ValueKey('custom-style-menu-${style.id}'),
                      tooltip: '管理${style.name}',
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      enabled: widget.enabled,
                      onSelected: (action) {
                        if (action == 'edit') widget.onEditDiy(saved);
                        if (action == 'delete') widget.onDeleteDiy(saved);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑款式')),
                        PopupMenuItem(value: 'delete', child: Text('删除款式')),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
