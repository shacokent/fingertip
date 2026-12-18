import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../services/lash_map.dart';
import '../services/photo_makeup.dart';
import '../widgets/lash_guide_diagram.dart';
import '../widgets/makeup_lesson_demo.dart';
import '../widgets/makeup_style_illustration.dart';
import '../widgets/nail_lesson_demo.dart';
import '../widgets/studio_illustration.dart';
import 'lash_guide_page.dart';

typedef OpenPractice =
    Future<void> Function(
      BuildContext origin, {
      required bool camera,
      NailPractice? nail,
      MakeupPart? makeup,
    });

class _Lesson {
  const _Lesson(this.name, this.prompt, this.steps, {this.nail, this.makeup})
    : assert((nail == null) != (makeup == null));

  final String name, prompt;
  final List<(String, String)> steps;
  final NailPractice? nail;
  final MakeupPart? makeup;
}

const _nails = [
  _Lesson('修准甲缘', '拖动滑杆，看放大镜里的色边。试着让它刚好贴住白线。', [
    ('先看缝隙', '放大照片，看甲根和两侧。露出一圈原甲说明涂窄了，颜色爬到皮肤上则要往回收。'),
    ('整圈一起调', '在「甲缘」里点选这片指甲，打开「修边贴合」。整圈都偏窄时才增加「扩边」。'),
    ('单独补缺角', '只有一处没贴好，就在「放大修边」里轻拖附近的点。缩小看整手，满意后点「确认甲缘」。'),
  ], nail: NailPractice.edges),
  _Lesson('薄涂叠色', '调节中间甲片的厚薄，看看甲尖的透色有什么变化。', [
    ('先铺薄色', '选一种颜色，先薄薄铺一层。看甲尖和甲床交界处，保留一点透色会显得轻盈。'),
    ('再加一层', '想要更饱满，就用同色叠加。在「效果」里从 100% 往右调，观察颜色变深时甲面纹理还剩多少。'),
    ('对齐整手', '如果只有一片显得太浅，切到「单指」，单独调这片的厚薄。最后把手放远一点看整体。'),
  ], nail: NailPractice.coat),
  _Lesson('猫眼光带', '转动灯光，让亮带移到一侧，观察另一侧的底色。', [
    ('先看底色', '选「猫眼金属」里的款式。先让甲面保留一块暗部，亮带才容易看清。'),
    ('找光带的位置', '保持光泽不变，在「效果」里调整「灯光」。试试左上光和右下光，留意亮带经过甲面的位置。'),
    ('最后调光泽', '如果白色高光盖住了细闪，稍微降低「光泽」。用自己的照片练习时会自动选中猫眼款。'),
  ], nail: NailPractice.catEye),
];

const _makeup = [
  _Lesson('腮红位置', '把腮红从笑肌移到颧骨外侧，观察脸颊的颜色重心。', [
    ('找落点', '轻轻微笑找到脸颊隆起处，再放松表情。想要圆润感就靠近这里，想拉长线条就把落点往外移。'),
    ('拍开边缘', '在落点轻拍，余粉顺着颧骨向外扫。最深的颜色留在落点，边缘慢慢淡开。'),
    ('对比两颊', '试妆时在「面部」里选「腮红」，先把「薄厚」调低。用同一色号比较左右脸，再决定要不要加深。'),
  ], makeup: MakeupPart.blush),
  _Lesson('眼影晕染', '把眼尾的深色慢慢向上晕开，试着保留清晰的睫毛根部。', [
    ('铺一层浅色', '用浅色从上眼皮中央向两侧轻扫。睁眼确认颜色露出的范围。'),
    ('加深眼尾', '把深色放在眼尾靠近睫毛根部的位置，向内带到眼皮中央，越往里用量越少。'),
    ('晕开交界', '用干净的刷子轻扫深浅色交界。试妆时在「眼影」里切换「柔雾」和「加深眼尾」，用同色看层次。'),
  ], makeup: MakeupPart.shadow),
  _Lesson('唇色过渡', '从咬唇拖到全唇，看看颜色怎么从唇中心铺到唇峰。', [
    ('先点内唇', '在上下唇靠近唇缝的位置点少量颜色，先留出外沿。'),
    ('拍出渐变', '从中心向外轻拍，越靠近唇缘用色越少。想要咬唇感，就停在轮廓还柔和的时候。'),
    ('补全唇峰', '想要全唇效果，沿唇峰向嘴角补齐颜色。试妆时用同一色号切换「咬唇」和「柔雾」，对比唇缘。'),
  ], makeup: MakeupPart.lipstick),
];

enum _Course {
  nails('美甲教学', '练习修边与甲面配色', Color(0xFFF9EDEF), Color(0xFF803E50), _nails),
  makeup('彩妆教学', '掌握落点和晕染层次', Color(0xFFFBF0E6), Color(0xFF80503B), _makeup),
  lashes('美睫教学', '嫁接图解', Color(0xFFF0ECF5), Color(0xFF68517D), []);

  const _Course(this.title, this.subtitle, this.paper, this.ink, this.lessons);
  final String title, subtitle;
  final Color paper, ink;
  final List<_Lesson> lessons;

  List<String> get topics => this == lashes
      ? [for (final figure in LashFigure.values) figure.title]
      : [for (final lesson in lessons) lesson.name];
}

/// Courses open on local diagrams. Only the explicit practice actions start
/// the regular gallery or camera flow, with this lesson underneath it.
class TutorialPage extends StatelessWidget {
  const TutorialPage({super.key, required this.onPractice});
  final OpenPractice onPractice;

  void _open(BuildContext context, _Course course, int index) {
    if (course == _Course.lashes) {
      Navigator.of(context).push<int>(
        MaterialPageRoute(
          builder: (_) =>
              LashGuidePage(initialFigure: LashFigure.values[index]),
        ),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _CoursePage(course, index, onPractice)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('教学')),
    body: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final course in _Course.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _CourseCard(
                      course,
                      (i) => _open(context, course, i),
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

class _CourseCard extends StatelessWidget {
  const _CourseCard(this.course, this.open);
  final _Course course;
  final ValueChanged<int> open;

  @override
  Widget build(BuildContext context) {
    final names = course.topics;
    final lashes = course == _Course.lashes;
    final screen = MediaQuery.sizeOf(context);
    final largeType = MediaQuery.textScalerOf(context).scale(14) > 18;
    final roomy = screen.height >= 800 && screen.width >= 375 && !largeType;
    final artWidth = largeType
        ? 78.0
        : roomy
        ? 140.0
        : 108.0;
    return Material(
      color: course.paper,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            key: ValueKey('course-${course.name}'),
            onTap: () => open(0),
            child: Padding(
              padding: roomy
                  ? const EdgeInsets.fromLTRB(24, 20, 18, 12)
                  : const EdgeInsets.fromLTRB(20, 12, 14, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.title,
                          style: const TextStyle(
                            color: Color(0xFF35262B),
                            fontWeight: FontWeight.w700,
                            fontSize: 22,
                            letterSpacing: .8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          lashes
                              ? '${LashMapSpec.styles.length} 款${course.subtitle}'
                              : course.subtitle,
                          style: TextStyle(fontSize: 13, color: course.ink),
                        ),
                      ],
                    ),
                  ),
                  ExcludeSemantics(
                    child: lashes
                        ? SizedBox(
                            width: artWidth,
                            height: artWidth * .78,
                            child: const MakeupStyleIllustration(
                              lashStyle: 2,
                              lashesOnly: true,
                              shadow: Color(0xFFB58BA9),
                            ),
                          )
                        : StudioIllustration(
                            nails: course == _Course.nails,
                            width: artWidth,
                          ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: course.ink,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: roomy
                ? const EdgeInsets.fromLTRB(16, 0, 16, 16)
                : const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Material(
              borderRadius: BorderRadius.circular(15),
              color: const Color(0xCFFFFFFF),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, box) {
                  final stack =
                      box.maxWidth / names.length <
                      MediaQuery.textScalerOf(context).scale(14) * 4 + 16;
                  final links = [
                    for (var i = 0; i < names.length; i++)
                      InkWell(
                        key: ValueKey('topic-${course.name}-$i'),
                        onTap: () => open(i),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            child: Text(
                              names[i],
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: course.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ];
                  if (stack) return Column(children: links);
                  return Row(
                    children: [
                      for (var i = 0; i < links.length; i++) ...[
                        if (i > 0)
                          const SizedBox(
                            height: 15,
                            child: VerticalDivider(width: 1),
                          ),
                        Expanded(child: links[i]),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoursePage extends StatelessWidget {
  const _CoursePage(this.course, this.index, this.onPractice);
  final _Course course;
  final int index;
  final OpenPractice onPractice;

  @override
  Widget build(BuildContext context) {
    final topics = course.topics;
    final scrollTabs =
        MediaQuery.sizeOf(context).width / topics.length <
        MediaQuery.textScalerOf(context).scale(15) * 4 + 34;
    return DefaultTabController(
      length: topics.length,
      initialIndex: index,
      child: Scaffold(
        appBar: AppBar(
          title: Text(course.title),
          bottom: TabBar(
            isScrollable: scrollTabs,
            tabAlignment: scrollTabs ? TabAlignment.start : TabAlignment.fill,
            labelColor: course.ink,
            indicatorColor: course.ink,
            tabs: [for (final name in topics) Tab(text: name)],
          ),
        ),
        body: SafeArea(
          top: false,
          // Keep each exercise's slider and scroll position while switching.
          // Only the slider should react to horizontal drags.
          child: Builder(
            builder: (context) {
              final tabs = DefaultTabController.of(context);
              final pages = [
                for (var i = 0; i < topics.length; i++) _lesson(context, i),
              ];
              return ListenableBuilder(
                listenable: tabs,
                builder: (_, _) => IndexedStack(
                  index: tabs.index,
                  sizing: StackFit.expand,
                  children: pages,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _lesson(BuildContext context, int i) {
    final lesson = course.lessons[i];
    final nails = lesson.nail != null;
    void practice(bool camera) => onPractice(
      context,
      camera: camera,
      nail: lesson.nail,
      makeup: lesson.makeup,
    );
    return SingleChildScrollView(
      key: PageStorageKey(lesson.name),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 4),
                decoration: BoxDecoration(
                  color: course.paper,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  children: [
                    Text(
                      lesson.prompt,
                      style: TextStyle(
                        color: course.ink,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (nails)
                      NailLessonDemo(lesson: i)
                    else
                      MakeupLessonDemo(lesson: i),
                  ],
                ),
              ),
              for (var j = 0; j < lesson.steps.length; j++)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 18, 6, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: course.paper,
                        foregroundColor: course.ink,
                        child: Text(
                          '${j + 1}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lesson.steps[j].$1,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              lesson.steps[j].$2,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF604F55),
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('practice-gallery'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 14,
                        ),
                      ),
                      onPressed: () => practice(false),
                      child: const Text('相册练习'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('practice-camera'),
                      style: FilledButton.styleFrom(
                        backgroundColor: course.ink,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 14,
                        ),
                      ),
                      onPressed: () => practice(true),
                      child: Text(nails ? '拍照试戴' : '实时试妆'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
