import 'package:flutter/material.dart';

import '../models/app_guide.dart';
import '../services/guide_preferences.dart';
import '../widgets/guide_illustration.dart';

class UsageGuidePage extends StatefulWidget {
  const UsageGuidePage({super.key});

  @override
  State<UsageGuidePage> createState() => _UsageGuidePageState();
}

class _UsageGuidePageState extends State<UsageGuidePage> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  GuideSection? _section;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter(GuideSection? section) {
    setState(() => _section = section);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _matches(GuideTopic topic) {
    if (_section != null && topic.section != _section) return false;
    final query = _query.text.trim().toLowerCase();
    if (query.isEmpty) return true;
    final index = [
      topic.title,
      topic.section.label,
      topic.hint,
      ...topic.steps,
      topic.keywords,
    ].join(' ').toLowerCase();
    return query.split(RegExp(r'\s+')).every(index.contains);
  }

  void _clear() {
    _query.clear();
    _filter(null);
  }

  @override
  Widget build(BuildContext context) {
    final store = GuideScope.of(context);
    final results = GuideTopic.values.where(_matches).toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('使用说明')),
        actions: [
          if (store != null && store.ready)
            PopupMenuButton<bool>(
              key: const ValueKey('guide-settings'),
              tooltip: '首次引导设置',
              onSelected: (restart) {
                if (restart) {
                  store.restart();
                } else {
                  store.skipAll();
                }
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        restart ? '已重新开启，下次进入各功能时会显示引导' : '已关闭首次引导，仍可随时查阅使用说明',
                      ),
                    ),
                  );
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: true, child: Text('重新开启引导')),
                if (store.enabled)
                  const PopupMenuItem(value: false, child: Text('关闭首次引导')),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '首次引导',
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: CustomScrollView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '这里查应用操作，实操手法请看首页「教学」。',
                          style: TextStyle(
                            color: Color(0xFF705E63),
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _query,
                          key: const ValueKey('guide-search'),
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => _filter(_section),
                          decoration: InputDecoration(
                            hintText: '搜索甲缘、单眼、草稿…',
                            hintStyle: const TextStyle(fontSize: 14),
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _query.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清空搜索',
                                    onPressed: () {
                                      _query.clear();
                                      _filter(_section);
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            filled: true,
                            fillColor: const Color(0xFFF4EDEE),
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final section in [
                              null,
                              ...GuideSection.values,
                            ])
                              ChoiceChip(
                                label: Text(
                                  section?.label ?? '全部',
                                  style: const TextStyle(fontSize: 13),
                                ),
                                showCheckmark: false,
                                selected: _section == section,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onSelected: (selected) =>
                                    _filter(selected ? section : null),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (results.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        children: [
                          const Text('没找到相关操作，试试换个关键词。'),
                          TextButton(
                            onPressed: _clear,
                            child: const Text('查看全部说明'),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final section in GuideSection.values)
                  if (results.any((topic) => topic.section == section))
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                      sliver: SliverList.list(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 10),
                            child: Text(
                              section.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 19,
                              ),
                            ),
                          ),
                          for (final topic in results.where(
                            (t) => t.section == section,
                          ))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  key: ValueKey('guide-${topic.name}'),
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    15,
                                    6,
                                    9,
                                    6,
                                  ),
                                  title: Text(
                                    topic.title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      topic.hint,
                                      style: const TextStyle(
                                        color: Color(0xFF705E63),
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                  trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 21,
                                  ),
                                  onTap: () {
                                    FocusManager.instance.primaryFocus
                                        ?.unfocus();
                                    showGuideTopic(context, topic);
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reuse the exact same diagram and steps in the manual and the editor.
/// Related topics replace the sheet contents so one Back returns to editing.
Future<void> showGuideTopic(BuildContext context, GuideTopic initial) {
  var topic = initial;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (context) => StatefulBuilder(
      builder: (context, change) {
        final next = switch (topic) {
          GuideTopic.nailCamera => GuideTopic.nailStyles,
          GuideTopic.nailStyles => GuideTopic.nailEdges,
          GuideTopic.nailEdges => GuideTopic.nailDetail,
          GuideTopic.pressOn => GuideTopic.pressOnEffects,
          GuideTopic.pressOnEffects => GuideTopic.pressOnScan,
          GuideTopic.liveMakeup => GuideTopic.photoMakeup,
          GuideTopic.photoMakeup => GuideTopic.makeupParts,
          GuideTopic.makeupParts => GuideTopic.makeupDetail,
          GuideTopic.lashChoice ||
          GuideTopic.lashAdvisor => GuideTopic.lashDetail,
          GuideTopic.lashDetail => GuideTopic.lashCard,
          _ => null,
        };
        final primary = Theme.of(context).colorScheme.primary;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: ValueKey(topic),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        topic.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭图解',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(
                    color: const Color(0xFFFBF1ED),
                    child: AspectRatio(
                      aspectRatio: 2.15,
                      child: GuideIllustration(topic: topic),
                    ),
                  ),
                ),
                for (final (index, step) in topic.steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: const Color(0xFFF6E4E7),
                          foregroundColor: primary,
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            step,
                            style: const TextStyle(height: 1.55, fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (next != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: TextButton.icon(
                      key: const ValueKey('guide-next'),
                      onPressed: () => change(() => topic = next),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: Text('接着看 · ${next.title}'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
