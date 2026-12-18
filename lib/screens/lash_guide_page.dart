import 'package:flutter/material.dart';

import '../services/lash_map.dart';
import '../widgets/lash_guide_diagram.dart';
import '../widgets/makeup_style_illustration.dart';

/// A self-contained teaching sheet. Changing the diagram's orientation never
/// changes the eye being edited. Only a deliberate Apply returns a style ID.
class LashGuidePage extends StatefulWidget {
  const LashGuidePage({
    super.key,
    this.initialStyle = 0,
    this.initialFigure = LashFigure.map,
    this.initialRight = false,
    this.allowApply = false,
    this.previewBuilder,
  });
  final int initialStyle;
  final LashFigure initialFigure;
  final bool initialRight, allowApply;

  /// Provided only when entered from the studio. Standalone teaching
  /// remains independent of photos, camera access and the selected target.
  final Widget Function(int style)? previewBuilder;

  @override
  State<LashGuidePage> createState() => _LashGuidePageState();
}

class _LashGuidePageState extends State<LashGuidePage> {
  late int _style = widget.initialStyle.clamp(0, LashMapSpec.styles.length - 1);
  late bool _right = widget.initialRight;
  late LashFigure _figure = widget.initialFigure;
  final _progress = <int, Set<int>>{};
  Set<int> get _checked => _progress.putIfAbsent(_style, () => <int>{});

  LashMapSpec get _spec => LashMapSpec.forStyle(_style);

  Future<void> _choose() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _StyleSheet(selected: _style),
    );
    if (!mounted || selected == null || selected == _style) return;
    setState(() {
      _style = selected;
    });
  }

  Future<void> _enlarge([LashFigure? figure]) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullDiagram(
          style: _style,
          initial: figure ?? _figure,
          right: _right,
        ),
      ),
    );
  }

  String get _explanation => switch (_figure) {
    LashFigure.map => _spec.tip,
    LashFigure.root => '浅棕色是原睫，深色是延长毛。观察根部是否顺着一根原睫贴合，并与眼皮留有间隔。红圈处的两根原睫粘在了一起。',
    LashFigure.unit => switch (_spec.bundle) {
      LashBundle.single => '分离一根合适的原睫，配一根延长毛。依次观察毛尖朝向，顺着原睫的弧度过渡。',
      LashBundle.fan => '将轻量纤维的尖端均匀展开，根部聚成一束。一扇只对应一根原睫。按总重量与原睫承受能力调整扇幅和根数。',
      LashBundle.spike => '用合拢的轻束做出尖峰，每束根部独立。长束间穿插较短的毛，保持缝隙透光。',
      LashBundle.cross => '每根原睫分别承接一根延长毛。观察毛尖的交叠，回到根部确认两根可以独立活动。',
      LashBundle.mixed => '较长的窄束形成尖峰，较短的开花扇填补空隙。分别选择独立的原睫，避免在同一根上叠加。',
    },
  };

  List<(String, String, LashFigure?)> get _steps => [
    (
      '先评估，再选材',
      '询问既往胶敏史，核对产品成分。眼部感染、眼周发炎或已有不适时暂停服务。观察原睫的长度、粗细和生长方向，细弱毛可跳过。',
      null,
    ),
    (
      '清洁并保护眼周',
      _style == 5
          ? '洗手，按规范清洁消毒工具并清洁原睫。下睫的隔离与眼部防护有单独要求，须经专项培训，不能照搬上睫操作。'
          : '洗手，清洁消毒工具，用合适的产品清洁原睫并干燥。规范隔离下睫，确认眼贴远离眼球，顾客全程舒适闭眼。',
      null,
    ),
    (
      '从内眼角画分区',
      '先标内外角和最高点，再逐段过渡。深色数字代表最长区，横线表示留空。先在练习纸上排出「${_spec.title}」的轮廓，左右按内外角镜像。',
      LashFigure.map,
    ),
    ('分离一根原睫', '用分离镊轻分相邻睫毛，逐层确认只留一根合适的原睫。查看下方是否夹入了细小的新生毛。', LashFigure.root),
    (
      '定方向，分区填充',
      '按产品说明取胶，避免根部积胶。将${_spec.technique}单元顺着原睫贴合，避开皮肤与眼球。保持分离至粘接稳定，先隔区定点，再交替填空。',
      LashFigure.unit,
    ),
    (
      '逐层检查粘连',
      '按产品要求完成固化。逐层、逐根检查相邻毛能否独立活动，复查翘根和不对称处。发现粘连勿拉扯，按专业流程处理。',
      LashFigure.root,
    ),
    ('交代护理与复查', '确认顾客眼部舒适，按产品说明交代清洁护理与专业卸除。出现刺激立即停止操作，症状持续请就医。', null),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final steps = _steps;
    return Scaffold(
      appBar: AppBar(
        title: const Text('嫁接图解'),
        actions: [
          IconButton(
            tooltip: '资料与安全',
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              useSafeArea: true,
              builder: (_) => const _Sources(),
            ),
            icon: const Icon(Icons.menu_book_outlined),
          ),
        ],
      ),
      bottomNavigationBar: !widget.allowApply
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: FilledButton(
                key: const ValueKey('lash-guide-apply'),
                onPressed: () => Navigator.pop(context, _style),
                child: Text(widget.initialRight ? '试戴到画面右眼' : '试戴到画面左眼'),
              ),
            ),
      body: SafeArea(
        top: false,
        bottom: !widget.allowApply,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 630),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.previewBuilder case final preview?) ...[
                    preview(_style),
                    const SizedBox(height: 6),
                  ],
                  LayoutBuilder(
                    builder: (context, box) {
                      final select = TextButton.icon(
                        key: const ValueKey('lash-guide-switch'),
                        onPressed: _choose,
                        iconAlignment: IconAlignment.end,
                        label: Text(
                          _spec.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        icon: const Icon(Icons.expand_more_rounded, size: 22),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.onSurface,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                        ),
                      );
                      final eyes = _Options(
                        labels: widget.previewBuilder == null
                            ? const ['画面左', '画面右']
                            : const ['左眼图解', '右眼图解'],
                        active: _right ? 1 : 0,
                        onSelect: (i) => setState(() => _right = i == 1),
                      );
                      if (box.maxWidth <
                          MediaQuery.textScalerOf(context).scale(15) * 19) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [select, eyes],
                        );
                      }
                      return Row(
                        children: [
                          select,
                          const Spacer(),
                          SizedBox(width: box.maxWidth * .49, child: eyes),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _FigureBar(
                    figure: _figure,
                    onSelect: (value) => setState(() => _figure = value),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.circular(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          key: const ValueKey('lash-guide-figure'),
                          onTap: _enlarge,
                          child: LashGuideDiagram(
                            style: _style,
                            right: _right,
                            figure: _figure,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  switch (_figure) {
                                    LashFigure.map => '长度示例 · 毫米　— 留空',
                                    LashFigure.unit => '莓红点标出独立根部',
                                    LashFigure.root => '浅棕原睫 · 深色延长毛',
                                  },
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xff765b60),
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                key: const ValueKey('lash-guide-enlarge'),
                                icon: const Icon(
                                  Icons.open_in_full_rounded,
                                  size: 17,
                                ),
                                label: const Text('看大图'),
                                onPressed: _enlarge,
                              ),
                            ],
                          ),
                        ),
                        const Divider(
                          height: 1,
                          indent: 14,
                          endIndent: 14,
                          color: Color(0xffefe8e8),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 14, 15, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_spec.title}   ·   ${_spec.curl} 卷   ·   ${_spec.technique}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: colors.primary,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(_explanation),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: 2, right: 7),
                        child: Icon(
                          Icons.info_outline,
                          size: 16,
                          color: Color(0xff805858),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          '仅供受训美睫师参考。长度与卷度均为示例，须根据原睫状况调整。请勿自行嫁接。',
                          style: TextStyle(
                            color: Color(0xff745456),
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '嫁接教学',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${_checked.length} / ${steps.length}',
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      IconButton(
                        tooltip: '清空勾选',
                        onPressed: _checked.isEmpty
                            ? null
                            : () => setState(_checked.clear),
                        icon: const Icon(Icons.restart_alt_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  LinearProgressIndicator(
                    value: _checked.length / steps.length,
                    borderRadius: BorderRadius.circular(4),
                    color: colors.primary,
                    backgroundColor: colors.primaryContainer,
                  ),
                  const SizedBox(height: 8),
                  for (final (i, step) in steps.indexed)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CheckboxListTile(
                          key: ValueKey('lash-task-$i'),
                          value: _checked.contains(i),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _checked.add(i);
                            } else {
                              _checked.remove(i);
                            }
                          }),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 6,
                          ),
                          checkboxShape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(5),
                          ),
                          title: Text(
                            '${i + 1}. ${step.$1}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(
                              step.$2,
                              style: const TextStyle(
                                color: Color(0xff67595b),
                                height: 1.55,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                        if (step.$3 case final figure?)
                          Padding(
                            padding: const EdgeInsets.only(left: 44),
                            child: TextButton.icon(
                              onPressed: () => _enlarge(figure),
                              icon: const Icon(Icons.open_in_full, size: 15),
                              label: Text('查看${figure.title}图'),
                            ),
                          ),
                        const Divider(color: Color(0xFFEDE3E1), height: 1),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Text(
                    '勾选按款式分别保留，离开图解后清空。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Options extends StatelessWidget {
  const _Options({
    required this.labels,
    required this.active,
    required this.onSelect,
  });
  final List<String> labels;
  final int active;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: const Color(0xfff2ebeb),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final (index, label) in labels.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: index == active,
                  child: Material(
                    borderRadius: BorderRadius.circular(11),
                    color: index == active ? Colors.white : Colors.transparent,
                    child: InkWell(
                      onTap: () => onSelect(index),
                      borderRadius: BorderRadius.circular(11),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 6,
                        ),
                        constraints: const BoxConstraints(minHeight: 38),
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: index == active
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: index == active
                                ? colors.primary
                                : const Color(0xff6d5c61),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FigureBar extends StatelessWidget {
  const _FigureBar({required this.figure, required this.onSelect});
  final LashFigure figure;
  final ValueChanged<LashFigure> onSelect;
  @override
  Widget build(BuildContext context) => _Options(
    labels: [for (final f in LashFigure.values) f.title],
    active: figure.index,
    onSelect: (i) => onSelect(LashFigure.values[i]),
  );
}

class _StyleSheet extends StatelessWidget {
  const _StyleSheet({required this.selected});
  final int selected;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .74,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('选择图解款式', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, box) {
                  final columns =
                      (box.maxWidth /
                              (MediaQuery.textScalerOf(context).scale(15) * 8))
                          .floor()
                          .clamp(1, 4);
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (i, spec) in LashMapSpec.styles.indexed)
                        SizedBox(
                          width: (box.maxWidth + 10) / columns - 10,
                          child: Semantics(
                            selected: selected == i,
                            button: true,
                            child: Material(
                              color: i == selected
                                  ? colors.primaryContainer
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                key: ValueKey('lash-guide-style-$i'),
                                onTap: () => Navigator.pop(context, i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    children: [
                                      SizedBox(
                                        width: 84,
                                        height: 44,
                                        child: MakeupStyleIllustration(
                                          lashStyle: i,
                                          lashesOnly: true,
                                        ),
                                      ),
                                      Text(
                                        spec.title,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: i == selected
                                              ? colors.primary
                                              : colors.onSurface,
                                        ),
                                      ),
                                      Text(
                                        '${spec.curl} 卷 · ${spec.technique}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullDiagram extends StatefulWidget {
  const _FullDiagram({
    required this.initial,
    required this.style,
    required this.right,
  });
  final LashFigure initial;
  final int style;
  final bool right;
  @override
  State<_FullDiagram> createState() => _FullDiagramState();
}

class _FullDiagramState extends State<_FullDiagram> {
  late LashFigure _figure = widget.initial;
  final _zoom = TransformationController();
  Offset? _doubleTap;
  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _toggleZoom(Offset point, Size size) {
    if (_zoom.value.getMaxScaleOnAxis() > 1.01) {
      _zoom.value = Matrix4.identity();
    } else {
      const scale = 2.5;
      final x = (size.width * .5 - point.dx * scale).clamp(
        size.width * (1 - scale),
        0.0,
      );
      final y = (size.height * .5 - point.dy * scale).clamp(
        size.height * (1 - scale),
        0.0,
      );
      _zoom.value = Matrix4.identity()
        ..translateByDouble(x, y, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = LashMapSpec.forStyle(widget.style).title;
    return Scaffold(
      backgroundColor: const Color(0xfffffaf7),
      appBar: AppBar(
        title: Text(
          '$name · 画面${widget.right ? "右" : "左"}',
          style: const TextStyle(fontSize: 16),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: '还原大图',
            icon: const Icon(Icons.fit_screen_outlined),
            onPressed: () => _zoom.value = Matrix4.identity(),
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
                  final size = box.biggest;
                  return GestureDetector(
                    onDoubleTapDown: (d) => _doubleTap = d.localPosition,
                    onDoubleTap: () => _toggleZoom(
                      _doubleTap ?? size.center(Offset.zero),
                      size,
                    ),
                    child: InteractiveViewer(
                      key: const ValueKey('lash-guide-zoom'),
                      maxScale: 6,
                      transformationController: _zoom,
                      child: Center(
                        child: LashGuideDiagram(
                          style: widget.style,
                          right: widget.right,
                          figure: _figure,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (MediaQuery.sizeOf(context).height > 480)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  '双指或双击缩放，拖动查看细节',
                  style: TextStyle(color: Color(0xff745b5f), fontSize: 13),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: _FigureBar(
                figure: _figure,
                onSelect: (f) {
                  setState(() => _figure = f);
                  _zoom.value = Matrix4.identity();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sources extends StatelessWidget {
  const _Sources();
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('资料与安全', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 14),
          const Text(
            '图解仅供沟通与练习，不能替代专业培训。手法、胶量和固化条件须按培训与产品说明执行。图片无法判断健康状态、过敏风险或原睫承重。',
          ),
          const SizedBox(height: 14),
          const Text(
            '本页以试戴款式为基础绘制示意，长度、纤维数量和卷度供参考。手动改变试戴长度、方向或根部位置后，图解仍展示原款式的参考参数。',
          ),
          const SizedBox(height: 16),
          const Text('离线参考资料', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final item in const [
            ('眼部化妆品与粘合剂安全', '美国 FDA · Eye Cosmetic Safety'),
            (
              '外侧峰值、中央峰值与收尾',
              'London Lash · Cat Eye / Doll Eye / Squirrel Lash Mapping Guides',
            ),
            (
              '分离、排布与检查',
              'London Lash · How to Create a Set of Classic Lashes / Stickies',
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.$1),
                  Text(item.$2, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
