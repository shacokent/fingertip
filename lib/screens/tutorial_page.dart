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
  _Lesson('甲缘留边', '从白点向甲尖运笔。看右侧放大图，让颜色和白线之间留一条细缝。', [
    ('先稳住手', '把练习甲片固定好，手腕靠在桌面上。提起甲油刷，在瓶口刮去刷子一面的多余甲油。'),
    ('先推再拉', '在甲根前方落笔，轻推刷毛靠近甲根，留一线空隙，再顺着箭头拉向甲尖。'),
    ('转动甲片补两侧', '把要涂的一侧转向自己，顺着侧边轻刷。左右的留边都要细而均匀，颜色不要碰到皮肤。'),
  ], nail: NailPractice.edges),
  _Lesson('薄涂叠色', '看中间甲片如何分三笔上色。左边只涂一层，右边多叠一层，比较甲尖的透色。', [
    ('先刷中间', '用半透明的玫瑰色甲油练习。放平刷面，让刷毛微微张开，从甲根附近拉向甲尖。'),
    ('左右各补一笔', '让刷毛和中间的色带稍微重叠，沿两侧分别拉到甲尖。刷到末端时轻轻提笔，避免积色。'),
    ('干后再叠色', '等第一层普通甲油干后，再薄刷一层。试试只在无名指叠一层同色，做出深浅变化。'),
  ], nail: NailPractice.coat),
  _Lesson('猫眼光带', '左边看磁棒的摆法，右边看移开后的光带。换个角度，比较斜线和横线的效果。', [
    ('一次练一片', '备好猫眼甲油、配套磁棒和两片练习甲片。先在第一片均匀刷上甲油。'),
    ('斜放磁棒', '趁甲油还湿，把磁棒的长方形一端斜放在甲面正上方，悬空停稳。停留时间按产品说明掌握。'),
    ('换个方向比较', '移开磁棒，看看亮带两侧的深浅。第二片刷好后横放磁棒。把两片并排，比较光带方向。'),
  ], nail: NailPractice.catEye),
  _Lesson('穿戴甲', '从左到右是短圆、椭圆和杏仁。试着把甲片的白线和手指上的深色线对齐，看看两侧是否还露出真甲。', [
    (
      '左右手分开配片',
      '在浅色底卡上分两排，上排左手、下排右手。甲尖朝下，每排从拇指排到小指，甲片间留一点空隙。核对花纹和钻饰的位置，左右同一指也要分别试尺寸。',
    ),
    ('看甲尖选甲型', '喜欢短而圆润的甲尖可试短圆，想稍长些可试椭圆，喜欢两侧逐渐收窄可试杏仁。先不粘，逐片比在真甲上。'),
    ('对中线，再看两侧', '把甲片根部的弧线对准甲根，甲尖顺着手指中线。两侧刚好盖住真甲，不压到皮肤。露出一边时先摆正，两边都露出就换宽一号。'),
  ], nail: NailPractice.pressOn),
  _Lesson('平头法式', '在平头练习甲片上画白边。先看三点的位置，再看弧线怎样把它们连起来。', [
    ('对齐平头', '选一片两侧平行、前端平直的练习甲片，薄刷裸粉色甲油。底色干透后，让甲尖朝上。'),
    ('先定三个点', '用细笔蘸少量白色甲油。先在甲尖中央偏下点一下，再在两侧各点一下。两侧等高，比中点更靠近甲根。'),
    ('连线再填白', '从左右两点分别向中点画圆滑的弧线，再把弧线与平直甲尖之间薄薄填白。正对甲片，比较左右两角是否对称。'),
  ], nail: NailPractice.squareFrench),
];

const _makeup = [
  _Lesson('腮红位置', '把颜色从笑肌移到颧骨外侧，看看哪种落点让脸颊显得更圆润。', [
    ('微笑找落点', '微笑找到脸颊鼓起的地方，再放松表情。想要圆润感就从这里开始，想斜着扫就往外移一点。'),
    ('先点再扫', '刷子轻蘸桃粉色腮红，抖掉浮粉。在落点轻按一下，再用余粉顺着颧骨向外上方扫。'),
    ('退一步看两边', '正对镜子看两颊的高度和深浅。如果一边有明显色块，用干净的刷子在色块边缘轻轻打圈。'),
  ], makeup: MakeupPart.blush),
  _Lesson('眼影晕染', '看眼尾深色往上晕开时，睫毛上方和眼窝的颜色有什么不同。', [
    ('先铺浅色', '准备浅杏和红棕两色。用浅杏色从上眼皮中央向两侧轻扫，睁眼看颜色露出多少。'),
    ('少量加深眼尾', '用小刷子蘸一点红棕色，轻按在上眼皮外侧三分之一处。沿睫毛上方向内扫，越往里越轻。'),
    ('只扫深浅交界', '换干净的晕染刷，在两色交界处小幅来回扫。睁眼看，眼尾仍有深色，上方的分界线消失就可以了。'),
  ], makeup: MakeupPart.shadow),
  _Lesson('唇色过渡', '用同一支口红练两种画法。观察唇峰从柔和到清晰的变化。', [
    ('先点唇中央', '用唇刷蘸少量莓果色口红，点在上下唇靠近唇缝的中央，先空出唇缘和嘴角。'),
    ('向外拍出渐变', '用刷面把颜色从中央向外轻拍，越靠近唇缘越轻。唇心深、唇边浅时停下，看看咬唇效果。'),
    ('再试全唇', '用刷尖勾出两个唇峰，再从两侧嘴角往中间补齐轮廓。轻抿一下，看看左右嘴角深浅是否一致。'),
  ], makeup: MakeupPart.lipstick),
];

enum _Course {
  nails(
    '美甲教学',
    '练习涂色、法式、猫眼和穿戴甲配片',
    Color(0xFFF9EDEF),
    Color(0xFF803E50),
    _nails,
  ),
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
                const Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, 16),
                  child: Text(
                    '跟着图解练习涂甲、配片、上妆和美睫手法。想查应用操作，请看首页的「使用说明」。',
                    style: TextStyle(
                      fontSize: 14,
                      color: Color(0xFF604F55),
                      height: 1.55,
                    ),
                  ),
                ),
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
    final showArt =
        !largeType ||
        screen.width >= MediaQuery.textScalerOf(context).scale(22) * 4 + 180;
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
                  if (showArt)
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
                    if (lesson.nail case final practice?)
                      NailLessonDemo(lesson: practice)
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
              const Divider(height: 36),
              const Text(
                '想先看看效果？',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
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
                      child: Text(nails ? '相册试戴' : '相册试妆'),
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
