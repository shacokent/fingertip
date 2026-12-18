import 'package:flutter/material.dart';

import '../models/app_guide.dart';
import '../services/guide_preferences.dart';
import '../services/lash_map.dart';
import '../services/photo_makeup.dart';
import '../widgets/first_use_tip.dart';
import '../widgets/lash_stage.dart';
import '../widgets/makeup_retake_button.dart';
import '../widgets/practice_spotlight.dart';
import '../widgets/reveal_selection.dart';
import '../widgets/makeup_style_illustration.dart';
import 'lash_guide_page.dart';
import 'lash_record_page.dart';
import 'makeup_inspect_page.dart';

typedef LashResult = ({bool right, MakeupDesign design});

enum _Tab { align, style, shape }

enum _Exit { apply, discard }

typedef _Edit = ({LashResult result, _Tab tab, bool curve, int anchor});

/// Edits stay local to this page until Done. The parent records a single
/// history step, while this page keeps one undo entry per gesture.
class LashStudioPage extends StatefulWidget {
  const LashStudioPage({
    super.key,
    required this.photo,
    required this.design,
    this.initialRight = false,
    this.onRetake,
  });
  final MakeupPhoto photo;
  final MakeupDesign design;
  final bool initialRight;
  final VoidCallback? onRetake;
  @override
  State<LashStudioPage> createState() => _LashStudioPageState();
}

class _LashStudioPageState extends State<LashStudioPage> {
  static const _ink = Color(0xff803e50);
  static const _soft = Color(0xfff6e4e7);
  final _undo = <_Edit>[], _redo = <_Edit>[];
  // Keep the magnification, framing and chosen pin when checking another
  // eye. The shared view gets its own camera, independent from both closeups.
  final _views = List.generate(3, (_) => TransformationController());
  final _stageTarget = GlobalKey(), _curveTarget = GlobalKey();
  bool _aligned = false;
  bool _pair = false;
  TransformationController get _viewport =>
      _views[_pair ? 2 : (_right ? 1 : 0)];
  late MakeupDesign _design = widget.design;
  late bool _right = widget.initialRight;
  late _Tab _tab = _active.amount > 0 ? _Tab.align : _Tab.style;
  MakeupLayer get _active => _design.lash(_right);
  bool _curve = false, _started = false;
  final _anchors = [2, 2];
  int get _anchor => _anchors[_right ? 1 : 0];
  set _anchor(int value) => _anchors[_right ? 1 : 0] = value;
  LashResult get _snapshot => (right: _right, design: _design);
  int get _index => (_right ? 5 : 0) + _anchor;
  String get _pointName =>
      const ['眼头', '前段', '眼中', '后段', '眼尾'][_right ? _anchor : 4 - _anchor];
  bool get _changed => _design != widget.design;
  bool _allowClose = false;

  @override
  void dispose() {
    for (final camera in _views) {
      camera.dispose();
    }
    super.dispose();
  }

  void _edit(MakeupDesign value, {bool continuous = false}) {
    if (value == _design) return;
    setState(() {
      if (!continuous || !_started) {
        if (_undo.length >= 60) _undo.removeAt(0);
        _undo.add((
          result: _snapshot,
          tab: _tab,
          curve: _curve,
          anchor: _anchor,
        ));
        _redo.clear();
      }
      _started = continuous;
      _design = value;
    });
  }

  void _history(bool undo) {
    final from = undo ? _undo : _redo;
    if (from.isEmpty) return;
    final old = from.removeLast();
    setState(() {
      (undo ? _redo : _undo).add((
        result: (right: old.result.right, design: _design),
        tab: old.tab,
        curve: old.curve,
        anchor: old.anchor,
      ));
      _right = old.result.right;
      _design = old.result.design;
      _tab = old.tab;
      _curve = old.curve;
      _anchor = old.anchor;
      _started = false;
      if (_active.amount == 0) _tab = _Tab.style;
    });
  }

  void _selectEye(bool right) {
    if (_right == right) return;
    setState(() {
      _right = right;
      _started = false;
      if (_active.amount == 0) _tab = _Tab.style;
    });
  }

  MakeupDesign _trial(int index) => _design.setLash(
    _right,
    _active.copyWith(
      style: index,
      amount: _active.amount > 0 ? _active.amount : .62,
    ),
  );

  void _choose(int index) => _edit(_trial(index));

  void _move(Offset delta, {bool continuous = false}) {
    if (_active.amount == 0) return;
    final before = _design;
    if (!_curve) {
      _edit(
        _design.moveLash(widget.photo, _right, delta),
        continuous: continuous,
      );
    } else {
      const part = MakeupPart.lashes;
      final points = makeupPoints(widget.photo, _design, part);
      if (_index >= points.length) return;
      _edit(
        _design.setPoint(widget.photo, part, _index, points[_index] + delta),
        continuous: continuous,
      );
    }
    if (!continuous && _design != before) _advancePractice();
  }

  void _nudge(Offset direction) {
    // Sub-pixel precision relative to the eye, including after a two-finger turn.
    final local = _viewport.toScene(direction) - _viewport.toScene(Offset.zero);
    if (local.distance < .00001) return;
    final turn = local / local.distance;
    final step = widget.photo.faceWidth * .0014;
    _move(Offset(turn.dx * step, turn.dy * step * widget.photo.aspect));
  }

  Future<void> _guide() async {
    final index = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => LashGuidePage(
          initialStyle: _active.style,
          initialRight: _right,
          allowApply: true,
          previewBuilder: (style) => _GuidePreview(
            photo: widget.photo,
            design: _trial(style),
            onOpen: () => _inspect(trial: _trial(style)),
          ),
        ),
      ),
    );
    if (!mounted || index == null) return;
    final trial = _trial(index);
    if (trial == _design) return;
    _edit(trial);
    setState(() => _tab = _Tab.style);
  }

  void _inspect({MakeupDesign? trial}) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MakeupInspectPage(
        photo: widget.photo,
        design: trial ?? _design,
        initialFocus: _pair || trial != null ? 2 : (_right ? 4 : 3),
      ),
    ),
  );

  Future<void> _leave() async {
    if (!_changed) {
      Navigator.of(context).pop();
      return;
    }
    final action = await showDialog<_Exit>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('保留这次精修？'),
        scrollable: true,
        content: const Text('可以将两眼的款式和定位带回照片，继续调整其他妆效。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, _Exit.discard),
            child: const Text('放弃修改'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            key: const ValueKey('lash-apply-exit'),
            onPressed: () => Navigator.pop(dialog, _Exit.apply),
            child: const Text('应用到照片'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    setState(() => _allowClose = true);
    Navigator.pop(context, action == _Exit.apply ? _snapshot : null);
  }

  GuideTopic? get _guideTopic =>
      _tab == _Tab.align &&
          _active.amount > 0 &&
          widget.photo.region('eyeA').length >= 2 &&
          widget.photo.region('eyeB').length >= 2
      ? GuideTopic.lashDetail
      : null;

  void _advancePractice() {
    final store = GuideScope.of(context);
    if (store == null || !store.shouldPractice(GuidePractice.lashDetail)) {
      return;
    }
    if (_curve) {
      store.complete(GuidePractice.lashDetail);
    } else if (!_aligned) {
      setState(() => _aligned = true);
    }
  }

  PracticeStep? get _practice {
    if (_guideTopic == null) return null;
    if (_aligned && !_curve) {
      return PracticeStep(
        flow: GuidePractice.lashDetail,
        id: 'practice-lash-curve',
        number: 2,
        total: 3,
        title: '切换到局部调整',
        instruction: '点「五点修弧」，单独调整眼头、眼中或眼尾。',
        target: _curveTarget,
        reveal: true,
      );
    }
    final eye = _right ? '右眼' : '左眼';
    return PracticeStep(
      flow: GuidePractice.lashDetail,
      id: _curve ? 'practice-lash-pin' : 'practice-lash-move',
      number: _curve ? 3 : 1,
      total: 3,
      title: _curve ? '微调$eye弧度' : '对齐$eye睫毛',
      instruction: _curve ? '拖动亮区里的圆点，或点选圆点后用方向键微移。' : '在亮区拖动整排睫毛，让它贴近真实睫毛根部。',
      icon: _curve ? Icons.gesture_rounded : Icons.open_with_rounded,
      actionLabel: _curve ? '弧度合适' : '已经对齐',
      onAction: _advancePractice,
      target: _stageTarget,
      motion: _viewport,
      focusRect: (box) => lashPracticeBounds(
        widget.photo,
        _design,
        _viewport,
        box.size,
        right: _right,
        pair: _pair,
        curve: _curve,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<LashResult>(
    canPop: !_changed || _allowClose,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      appBar: AppBar(
        leadingWidth: 42,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: '返回',
          onPressed: _leave,
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '美睫精修',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
          ),
        ),
        actions: [
          IconButton(
            key: const ValueKey('lash-undo'),
            tooltip: '撤销精修',
            onPressed: _undo.isEmpty ? null : () => _history(true),
            icon: const Icon(Icons.undo_rounded, size: 21),
          ),
          IconButton(
            key: const ValueKey('lash-redo'),
            tooltip: '重做精修',
            onPressed: _redo.isEmpty ? null : () => _history(false),
            icon: const Icon(Icons.redo_rounded, size: 21),
          ),
          TextButton(
            key: const ValueKey('lash-record'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(52, 44),
            ),
            onPressed:
                _design.lash(false).amount == 0 &&
                    _design.lash(true).amount == 0
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => ScaffoldMessenger(
                        child: LashRecordPage(
                          design: const MakeupDesign().replaceLayers(_design),
                        ),
                      ),
                    ),
                  ),
            child: const Text('设计卡', style: TextStyle(fontSize: 13)),
          ),
          TextButton(
            key: const ValueKey('lash-done'),
            onPressed: () => Navigator.pop(context, _snapshot),
            child: const Text(
              '完成',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide =
                box.maxWidth >= 594 && box.maxWidth > box.maxHeight * 1.35;
            final preview = Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Column(
                children: [
                  SizedBox(
                    height: box.maxHeight < 450 ? 44 : 62,
                    child: Row(
                      children: [
                        Expanded(child: _eye(false)),
                        const SizedBox(width: 8),
                        Expanded(child: _eye(true)),
                        if (widget.onRetake != null) ...[
                          const SizedBox(width: 4),
                          MakeupRetakeButton(
                            onPressed: widget.onRetake,
                            confirmLashChanges: _changed,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    key: _stageTarget,
                    child: LashStage(
                      key: ValueKey((_pair, _right)),
                      pair: _pair,
                      onPair: () => setState(() {
                        _pair = !_pair;
                        _started = false;
                      }),
                      onEye: _selectEye,
                      viewport: _viewport,
                      photo: widget.photo,
                      design: _design,
                      right: _right,
                      tool: _tab != _Tab.align || _active.amount == 0
                          ? LashTool.view
                          : _curve
                          ? LashTool.curve
                          : LashTool.move,
                      selected: _anchor,
                      onSelect: (i) => setState(() => _anchor = i),
                      onStart: () => _started = false,
                      onEdit: (d) => _move(d, continuous: true),
                      onEditEnd: () {
                        if (_started) _advancePractice();
                        _started = false;
                      },
                      onInspect: _inspect,
                    ),
                  ),
                ],
              ),
            );
            final panel = Column(
              children: [
                _tabs(),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey((_tab, _right)),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: switch (_tab) {
                      _Tab.align => _alignment(),
                      _Tab.style => _styles(),
                      _Tab.shape => _shape(),
                    },
                  ),
                ),
                _footer(),
              ],
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: preview),
                  SizedBox(
                    width: (box.maxWidth * .45).clamp(296, 410),
                    child: panel,
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: preview),
                SizedBox(
                  height: (box.maxHeight * .48).clamp(0, 291),
                  child: panel,
                ),
              ],
            );
          },
        ),
      ).withFirstUseTip(_guideTopic, top: 76, practice: _practice),
    ),
  );

  Widget _eye(bool right) {
    final selected = _right == right;
    final effect = _design.lash(right);
    return Material(
      color: selected ? _soft : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: selected ? _ink : const Color(0xffede3e3),
          width: selected ? 1.3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          key: ValueKey(right ? 'lash-right' : 'lash-left'),
          onTap: () => _selectEye(right),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LayoutBuilder(
                      builder: (_, box) => CustomPaint(
                        size: box.biggest,
                        painter: LashEyePainter(
                          widget.photo,
                          _design,
                          eyeFrame(
                            widget.photo,
                            box.biggest,
                            right,
                            coverage: .8,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  flex: 6,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          right ? '画面右眼' : '画面左眼',
                          style: TextStyle(
                            fontSize: 14,
                            color: selected ? _ink : null,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          effect.amount == 0
                              ? '未试戴'
                              : LashMapSpec.forStyle(effect.style).title,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xff78686c),
                          ),
                        ),
                      ],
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

  Widget _tabs() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 5),
    child: Row(
      children: [
        for (final (tab, text) in [
          (_Tab.align, '位置'),
          (_Tab.style, '款式'),
          (_Tab.shape, '形态'),
        ])
          Expanded(
            child: _pill(
              'lash-tab-${tab.name}',
              text,
              _tab == tab,
              () => setState(() => _tab = tab),
            ),
          ),
        const SizedBox(width: 6),
        Expanded(
          flex: 2,
          child: TextButton.icon(
            key: const ValueKey('lash-guide'),
            onPressed: _guide,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const _FitLabel('嫁接图解'),
          ),
        ),
      ],
    ),
  );

  Widget _pill(String id, String text, bool selected, VoidCallback onTap) =>
      Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? _soft : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey(id),
            onTap: onTap,
            child: SizedBox(
              height: 41,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(
                  child: _FitLabel(
                    text,
                    color: selected ? _ink : const Color(0xff63545a),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _alignment() {
    if (_active.amount <= 0) return _empty();
    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: _pill(
                  'lash-move',
                  '整排移动',
                  !_curve,
                  () => setState(() => _curve = false),
                ),
              ),
              Expanded(
                key: _curveTarget,
                child: _pill(
                  'lash-curve',
                  '五点修弧',
                  _curve,
                  () => setState(() => _curve = true),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                _curve ? '微移 · $_pointName' : '微移 · 整排',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('lash-reset'),
              onPressed: () => _edit(_design.resetLashPoints(_right)),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('恢复定位'),
            ),
          ],
        ),
        Row(
          children: [
            for (final (name, icon, delta) in [
              ('向左', Icons.arrow_back_rounded, const Offset(-1, 0)),
              ('向上', Icons.arrow_upward_rounded, const Offset(0, -1)),
              ('向下', Icons.arrow_downward_rounded, const Offset(0, 1)),
              ('向右', Icons.arrow_forward_rounded, const Offset(1, 0)),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: IconButton.filledTonal(
                    key: ValueKey('nudge-$name'),
                    tooltip: '$name微移',
                    onPressed: () => _nudge(delta),
                    icon: Icon(icon, size: 22),
                    style: IconButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      minimumSize: const Size(50, 46),
                      backgroundColor: Colors.white,
                      foregroundColor: _ink,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _curve
              ? '先点选圆点，再用箭头微调根部位置。'
              : _pair
              ? '点另一只眼切换，拖动选中眼的睫毛校正。'
              : '只移动所选眼的睫毛，另一眼保持不变。',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _styles() {
    final part = MakeupPart.lashes;
    final effect = _active;
    return Column(
      children: [
        SizedBox(
          height: 84,
          child: SingleChildScrollView(
            key: ValueKey(('style-list', _right)),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(part.styleNames.length, (i) {
                final selected = effect.amount > 0 && i == effect.style;
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: RevealSelection(
                    selected: selected,
                    child: Material(
                      color: selected ? _soft : Colors.white,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: selected ? _ink : const Color(0xffede3e3),
                        ),
                      ),
                      child: Semantics(
                        selected: selected,
                        button: true,
                        child: InkWell(
                          key: ValueKey('lash-style-$i'),
                          onTap: () => _choose(i),
                          child: SizedBox(
                            width: 83,
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: MakeupStyleIllustration(
                                      lashStyle: i,
                                      lashesOnly: true,
                                    ),
                                  ),
                                  _FitLabel(part.styleNames[i], size: 12),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            for (final (i, c) in part.palette.indexed)
              Expanded(
                child: Tooltip(
                  message: part.shadeName(i),
                  child: InkWell(
                    onTap: () => _edit(
                      _design.setLash(
                        _right,
                        effect.copyWith(
                          color: c,
                          amount: effect.amount > 0 ? effect.amount : .6,
                        ),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: c,
                            child: effect.color == c && effect.amount > 0
                                ? const Icon(
                                    Icons.check,
                                    size: 14,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: _FitLabel(part.shadeName(i), size: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        _slider('浓淡', effect.amount, 0, 1, (v) => effect.copyWith(amount: v)),
      ],
    );
  }

  Widget _empty() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      children: [
        const Text('这只眼还没有睫毛款式'),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => setState(() => _tab = _Tab.style),
          child: const Text('选择款式'),
        ),
      ],
    ),
  );

  Widget _shape() {
    final effect = _active;
    if (effect.amount <= 0) return _empty();
    return Column(
      children: [
        _slider(
          '长度',
          effect.length,
          .55,
          1.45,
          (v) => effect.copyWith(length: v),
        ),
        _slider('卷翘', effect.curl, .6, 1.4, (v) => effect.copyWith(curl: v)),
        _slider('外撇', effect.sweep, -.5, .5, (v) => effect.copyWith(sweep: v)),
        TextButton.icon(
          onPressed: () => _edit(
            _design.setLash(
              _right,
              effect.copyWith(length: 1, curl: 1, sweep: 0),
            ),
          ),
          icon: const Icon(Icons.refresh, size: 17),
          label: const Text('还原款式形态'),
        ),
      ],
    );
  }

  Widget _slider(
    String name,
    double value,
    double min,
    double max,
    MakeupLayer Function(double) apply,
  ) {
    String label(double v) =>
        '${min < 0 && v > 0 ? '+' : ''}${(v * 100).round()}%';
    return Row(
      children: [
        Text(
          name,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        Expanded(
          child: Slider(
            key: ValueKey('lash-slider-$name'),
            min: min,
            max: max,
            value: value,
            semanticFormatterCallback: label,
            onChangeStart: (_) => _started = false,
            onChanged: (v) =>
                _edit(_design.setLash(_right, apply(v)), continuous: true),
            onChangeEnd: (_) => _started = false,
          ),
        ),
        SizedBox(
          width: 48,
          child: Align(
            alignment: Alignment.centerRight,
            child: _FitLabel(label(value), size: 13),
          ),
        ),
      ],
    );
  }

  Widget _footer() {
    final empty = _active.amount == 0;
    final other = _design.lash(!_right);
    final canBorrow = empty && other.amount > 0;
    final sameStyle = !empty && _active == other;
    final target = _right ? '左眼' : '右眼';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 12, 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: TextButton.icon(
              key: const ValueKey('lash-copy'),
              onPressed: canBorrow
                  ? () => _edit(_design.setLash(_right, other))
                  : empty || sameStyle
                  ? null
                  : () => _edit(_design.setLash(!_right, _active)),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 5),
              ),
              icon: Icon(
                sameStyle ? Icons.done_all_rounded : Icons.flip_outlined,
                size: 18,
              ),
              label: _FitLabel(
                sameStyle
                    ? '双眼款式相同'
                    : canBorrow
                    ? '沿用画面$target款式'
                    : '复制款式到画面$target',
                size: 13,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            flex: 2,
            child: TextButton.icon(
              key: const ValueKey('lash-remove'),
              onPressed: empty
                  ? null
                  : () {
                      _edit(
                        _design.setLash(_right, _active.copyWith(amount: 0)),
                      );
                      setState(() => _tab = _Tab.style);
                    },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              icon: const Icon(Icons.remove_circle_outline, size: 18),
              label: const _FitLabel('卸除此眼', size: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the prospective result without mutating this session. Opening the
/// same inspect page keeps the comparison and zoom gestures consistent.
class _GuidePreview extends StatelessWidget {
  const _GuidePreview({
    required this.photo,
    required this.design,
    required this.onOpen,
  });
  final MakeupPhoto photo;
  final MakeupDesign design;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '放大查看两眼试戴预览',
    child: GestureDetector(
      key: const ValueKey('lash-guide-preview'),
      onTap: onOpen,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 3.45,
          child: LayoutBuilder(
            builder: (_, box) => Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('lash-guide-preview-image'),
                    painter: LashEyePainter(
                      photo,
                      design,
                      lashPairFrame(photo, box.biggest),
                    ),
                  ),
                ),
                const Positioned(
                  right: 6,
                  bottom: 5,
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: Color(0xdcffffff),
                    child: Icon(
                      Icons.fullscreen_rounded,
                      size: 21,
                      color: Color(0xff803e50),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _FitLabel extends StatelessWidget {
  const _FitLabel(this.label, {this.size = 14, this.color});
  final String label;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      label,
      style: TextStyle(
        fontSize: size,
        color: color,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}
