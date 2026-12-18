import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/app_guide.dart';
import '../widgets/first_use_tip.dart';
import '../services/lash_advisor.dart';
import '../services/lash_map.dart';
import '../services/lash_photo_quality.dart';
import '../services/photo_makeup.dart';
import '../widgets/lash_stage.dart';
import '../widgets/makeup_retake_button.dart';
import '../widgets/lash_suggestions.dart';
import 'lash_guide_page.dart';
import 'lash_record_page.dart';
import 'makeup_inspect_page.dart';

typedef LashProposal = ({MakeupDesign design, bool? onlyRight, bool newPlan});
const _rose = Color(0xff803e50);
const _muted = Color(0xff715f64);

/// A proposal is always constructed from the design at entry. Trying another
/// target (or another style) cannot leave a previous trial on the other eye.
class LashAdvisorPage extends StatefulWidget {
  const LashAdvisorPage({
    super.key,
    required this.photo,
    required this.base,
    this.initialRight,
    this.canFork = false,
    this.onRetake,
    this.checkPhoto = lashPhotoIssue,
  });

  final MakeupPhoto photo;
  final MakeupDesign base;
  final bool? initialRight;
  final bool canFork;
  final VoidCallback? onRetake;
  final Future<String?> Function(MakeupPhoto) checkPhoto;

  @override
  State<LashAdvisorPage> createState() => _LashAdvisorPageState();
}

class _LashAdvisorPageState extends State<LashAdvisorPage> {
  LashGoal _goal = LashGoal.natural;
  late bool? _right = widget.initialRight;
  LashAdvice? _advice;
  String? _issue;
  int _selected = 0;
  final _adjustments = <(LashGoal, int, bool), double>{};
  final _selections = <LashGoal, int>{};

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      _issue = await widget.checkPhoto(widget.photo);
    } catch (_) {
      _issue = '暂时看不清眼部细节。请换一张清晰的正面照。';
    }
    if (mounted) _selectGoal(_goal);
  }

  void _selectGoal(LashGoal goal) => setState(() {
    _goal = goal;
    _advice = adviseLashes(widget.photo, goal, qualityIssue: _issue);
    _selected = _selections[goal] ?? 0;
  });

  void _select(int i) => setState(() {
    _selected = i;
    _selections[_goal] = i;
  });

  // Keep the automatic difference between eyes until the user explicitly
  // chooses a shared strength. Each option remembers its own slider.
  MakeupDesign _trial(LashChoice choice) {
    var design = choice.apply(widget.base, onlyRight: _right);
    for (final right in [false, true]) {
      final amount = _adjustments[(_goal, choice.style, right)];
      if (amount != null && (_right == null || _right == right)) {
        design = design.setLash(
          right,
          design.lash(right).copyWith(amount: amount),
        );
      }
    }
    if (design.lash(true) == widget.base.lash(true) &&
        design.lash(false) == widget.base.lash(false)) {
      return widget.base;
    }
    return design;
  }

  void _inspect(MakeupDesign design) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MakeupInspectPage(
        photo: widget.photo,
        design: design,
        reference: widget.base,
        comparisonLabels: const ('选款前', '试戴后'),
        initialFocus: _right == null
            ? 2
            : _right!
            ? 4
            : 3,
      ),
    ),
  );

  void _card(MakeupDesign design) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ScaffoldMessenger(
        child: LashRecordPage(
          design: const MakeupDesign().replaceLayers(design),
        ),
      ),
    ),
  );

  void _finish(MakeupDesign trial, {bool fork = false}) {
    final LashProposal result = (
      design: trial,
      onlyRight: _right,
      newPlan: fork,
    );
    Navigator.pop(context, result);
  }

  String get _target => _right == null
      ? '双眼'
      : _right!
      ? '画面右眼'
      : '画面左眼';

  @override
  Widget build(BuildContext context) {
    final advice = _advice;
    final designs = advice?.choices.map(_trial).toList();
    final trial = designs?[_selected];
    return Scaffold(
      backgroundColor: const Color(0xfffaf7f6),
      appBar: AppBar(
        titleSpacing: 4,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '美睫智能设计',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
        backgroundColor: const Color(0xfffaf7f6),
        actions: [
          if (widget.onRetake != null)
            MakeupRetakeButton(
              onPressed: widget.onRetake,
              confirmLashChanges:
                  _adjustments.isNotEmpty ||
                  _goal != LashGoal.natural ||
                  _selected != 0,
            ),
          if (trial != null)
            TextButton(
              key: const ValueKey('advice-record'),
              onPressed: () => _card(trial),
              child: const Text('设计卡'),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: advice == null || designs == null || trial == null
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, box) {
                  final wide =
                      box.maxWidth >= 620 && box.maxWidth > box.maxHeight;
                  final stage = _TryOn(
                    photo: widget.photo,
                    base: widget.base,
                    trial: trial,
                    onInspect: () => _inspect(trial),
                  );
                  final actions = _actions(trial);
                  final details = _details(advice, designs);
                  if (wide) {
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                child: Center(
                                  child: AspectRatio(
                                    aspectRatio: 2.15,
                                    child: stage,
                                  ),
                                ),
                              ),
                              actions,
                            ],
                          ),
                        ),
                        Expanded(child: details),
                      ],
                    );
                  }
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(
                        children: [
                          SizedBox(
                            height: math.min(
                              box.maxHeight * .255,
                              box.maxWidth * .47,
                            ),
                            child: stage,
                          ),
                          Expanded(child: details),
                          actions,
                        ],
                      ),
                    ),
                  );
                },
              ),
      ).withFirstUseTip(trial == null ? null : GuideTopic.lashAdvisor),
    );
  }

  Widget _actions(MakeupDesign trial) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
    child: Row(
      children: [
        if (widget.canFork) ...[
          OutlinedButton(
            key: const ValueKey('advice-fork'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            onPressed: () => _finish(trial, fork: true),
            child: const Text('作为方案 B'),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton(
            key: const ValueKey('advice-apply'),
            style: FilledButton.styleFrom(
              backgroundColor: _rose,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => _finish(trial),
            child: Text('应用到$_target'),
          ),
        ),
      ],
    ),
  );

  Widget _details(LashAdvice advice, List<MakeupDesign> designs) {
    final choice = advice.choices[_selected];
    final selected = designs[_selected];
    final spec = LashMapSpec.forStyle(choice.style);
    final keys = [
      for (final right in [false, true])
        if (_right == null || _right == right) (_goal, choice.style, right),
    ];
    final mixed =
        _right == null &&
        selected.lash(false).amount != selected.lash(true).amount;
    final strength = _right == null
        ? (selected.lash(false).amount + selected.lash(true).amount) / 2
        : selected.lash(_right!).amount;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _segments<bool?>(
            [
              (null, '双眼', 'both'),
              (false, '画面左', 'left'),
              (true, '画面右', 'right'),
            ],
            'lash-target',
            _right,
            (v) => setState(() => _right = v),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  advice.personalized
                      ? Icons.auto_awesome_rounded
                      : Icons.info_outline_rounded,
                  color: _rose,
                  size: 16,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  advice.personalized
                      ? advice.summary
                      : '仅按偏好选款。${advice.summary}',
                  key: ValueKey(
                    advice.personalized
                        ? 'lash-personalized'
                        : 'lash-preference-only',
                  ),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _segments<LashGoal>(
            [
              for (final goal in LashGoal.values)
                (
                  goal,
                  switch (goal) {
                    LashGoal.natural => '自然',
                    LashGoal.open => '放大',
                    LashGoal.extend => '拉长',
                    LashGoal.volume => '浓密',
                    LashGoal.texture => '束感',
                  },
                  goal.name,
                ),
            ],
            'lash-goal',
            _goal,
            _selectGoal,
            primary: true,
          ),
          const SizedBox(height: 10),
          LashSuggestions(
            photo: widget.photo,
            designs: designs,
            styles: [for (final c in advice.choices) c.style],
            onlyRight: _right,
            selected: _selected,
            onSelected: _select,
          ),
          Row(
            children: [
              SizedBox(
                width: 72,
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    mixed
                        ? '左 ${(selected.lash(false).amount * 100).round()}%\n右 ${(selected.lash(true).amount * 100).round()}%'
                        : '浓淡 ${(strength * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Slider(
                  key: const ValueKey('advice-amount'),
                  value: strength,
                  min: .05,
                  activeColor: _rose,
                  onChanged: (v) => setState(() {
                    for (final key in keys) {
                      _adjustments[key] = v;
                    }
                  }),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(42, 44),
                  padding: EdgeInsets.zero,
                ),
                onPressed: keys.any(_adjustments.containsKey)
                    ? () => setState(() {
                        for (final key in keys) {
                          _adjustments.remove(key);
                        }
                      })
                    : null,
                child: const Text('还原'),
              ),
            ],
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${spec.title} · ${spec.curl} 卷',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const ValueKey('advice-guide'),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => Navigator.of(context).push<int>(
                          MaterialPageRoute(
                            builder: (_) => LashGuidePage(
                              initialStyle: choice.style,
                              initialRight: _right ?? false,
                            ),
                          ),
                        ),
                        child: const Text('嫁接图解 ›'),
                      ),
                    ],
                  ),
                  Text(
                    choice.reason,
                    style: const TextStyle(
                      color: _muted,
                      height: 1.5,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ZoneMap(spec),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _segments<T>(
    List<(T, String, String)> items,
    String prefix,
    T selected,
    ValueChanged<T> change, {
    bool primary = false,
  }) {
    return Material(
      color: primary ? Colors.transparent : const Color(0xfff1e9e9),
      borderRadius: BorderRadius.circular(24),
      child: Row(
        children: [
          for (final (value, title, id) in items)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Semantics(
                  selected: selected == value,
                  button: true,
                  child: Material(
                    color: selected != value
                        ? Colors.transparent
                        : primary
                        ? _rose
                        : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      key: ValueKey('$prefix-$id'),
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => change(value),
                      child: Container(
                        alignment: Alignment.center,
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: selected == value
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: selected != value
                                ? _muted
                                : primary
                                ? Colors.white
                                : _rose,
                          ),
                        ),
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
}

class _ZoneMap extends StatelessWidget {
  const _ZoneMap(this.spec);
  final LashMapSpec spec;

  @override
  Widget build(BuildContext context) {
    final peak = spec.lengths.reduce(math.max);
    return Column(
      children: [
        DefaultTextStyle(
          style: const TextStyle(color: _muted, fontSize: 12),
          child: Row(
            children: [
              const Text('眼头'),
              Expanded(
                child: Text(
                  '${spec.technique} · 分区示例 (mm)',
                  textAlign: TextAlign.center,
                ),
              ),
              const Text('眼尾'),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final length in spec.lengths)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: length == peak ? _rose : const Color(0xfff6eeee),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  constraints: BoxConstraints(
                    minHeight: 24 + math.max(0, length - 7) * 3.0,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    length == 0 ? '–' : '$length',
                    style: TextStyle(
                      fontSize: 13,
                      color: length == peak ? Colors.white : _rose,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          '长度和卷度仅作款式参考。实际用毛请由美睫师现场确认。',
          style: TextStyle(fontSize: 12, color: _muted),
        ),
      ],
    );
  }
}

class _TryOn extends StatefulWidget {
  const _TryOn({
    required this.photo,
    required this.base,
    required this.trial,
    required this.onInspect,
  });
  final MakeupPhoto photo;
  final MakeupDesign base, trial;
  final VoidCallback onInspect;

  @override
  State<_TryOn> createState() => _TryOnState();
}

class _TryOnState extends State<_TryOn> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _release();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: LayoutBuilder(
        builder: (_, box) => Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('advice-preview'),
                painter: LashEyePainter(
                  widget.photo,
                  _held ? widget.base : widget.trial,
                  lashPairFrame(widget.photo, box.biggest),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: '放大对比选款前后',
              child: GestureDetector(
                key: const ValueKey('advice-inspect'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onInspect,
                onLongPressStart: (_) => setState(() => _held = true),
                onLongPressEnd: (_) => _release(),
                onLongPressCancel: _release,
              ),
            ),
            Positioned(
              bottom: 6,
              left: 8,
              right: 8,
              child: IgnorePointer(
                child: Row(
                  children: [
                    _tag(_held ? '选款前' : '长按看选款前'),
                    const Spacer(),
                    _tag('放大对比', icon: Icons.fullscreen_rounded),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  bool _held = false;
  void _release() {
    if (mounted && _held) setState(() => _held = false);
  }

  Widget _tag(String label, {IconData? icon}) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x990f0909),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Row(
        children: [
          if (icon != null) Icon(icon, size: 16, color: Colors.white),
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
