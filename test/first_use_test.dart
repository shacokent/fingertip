import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/main.dart';
import 'package:offline_nail_demo/models/app_guide.dart';
import 'package:offline_nail_demo/screens/usage_guide_page.dart';
import 'package:offline_nail_demo/services/guide_preferences.dart';
import 'package:offline_nail_demo/widgets/first_use_tip.dart';
import 'package:offline_nail_demo/widgets/guide_illustration.dart';
import 'package:offline_nail_demo/widgets/practice_spotlight.dart';

void main() {
  test(
    'seen topics, opt-out and replay persist across separate sessions',
    () async {
      final root = await Directory.systemTemp.createTemp('first_use');
      addTearDown(() => root.delete(recursive: true));
      Future<GuidePreferences> start() async {
        final store = GuidePreferences(directory: () async => root);
        await store.load();
        return store;
      }

      var store = await start();
      expect(store.claim(GuideTopic.nailEdges), isTrue);
      expect(store.claim(GuideTopic.nailEdges), isFalse);
      expect(store.claim(GuideTopic.nailDetail), isTrue);
      await store.flushed;
      store = await start();
      expect(store.shouldShow(GuideTopic.nailEdges), isFalse);
      expect(store.shouldShow(GuideTopic.nailDetail), isFalse);
      expect(store.shouldPractice(GuidePractice.nailFit), isTrue);
      store.complete(GuidePractice.nailFit);
      await store.flushed;
      store = await start();
      expect(store.shouldPractice(GuidePractice.nailFit), isFalse);
      expect(store.shouldPractice(GuidePractice.makeupDetail), isTrue);
      expect(store.shouldShow(GuideTopic.lashChoice), isTrue);
      store.skipAll();
      await store.flushed;
      store = await start();
      expect(store.claim(GuideTopic.lashChoice), isFalse);
      expect(GuidePractice.values.any(store.shouldPractice), isFalse);
      store.restart();
      await store.flushed;
      store = await start();
      expect(GuideTopic.values.every(store.shouldShow), isTrue);
      expect(GuidePractice.values.every(store.shouldPractice), isTrue);
      await (root.listSync().single as File).writeAsString('truncated');
      store = await start();
      expect(store.shouldShow(GuideTopic.nailDetail), isTrue);
    },
  );

  Future<GuidePreferences> memoryStore() async {
    final store = GuidePreferences(
      directory: () async => throw const FileSystemException(),
    );
    await store.load();
    return store;
  }

  void screen(WidgetTester tester, {double scale = 1}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 540);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  const delay = Duration(milliseconds: 650);
  testWidgets(
    'a spotlight waits for action and remains skippable after rotation',
    (tester) async {
      screen(tester, scale: 2);
      final store = await memoryStore();
      final key = GlobalKey();
      await tester.pumpWidget(
        GuideScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: GuidedView(
                topic: GuideTopic.nailEdges,
                practice: PracticeStep(
                  flow: GuidePractice.nailFit,
                  id: 'example-fit',
                  number: 3,
                  total: 6,
                  title: '对齐甲面方向',
                  instruction: '左右拖动滑杆，调整到合适的角度。',
                  target: key,
                  actionLabel: '角度已合适',
                  onAction: () {},
                ),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: TextButton(
                    key: key,
                    onPressed: () {},
                    child: const Text('旋转'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final skip = find.byKey(const ValueKey('practice-skip'));
      expect(skip.hitTestable(), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(skip.hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(540, 320);
      await tester.pumpAndSettle();
      expect(find.byKey(key).hitTestable(), findsOneWidget);
      expect(skip.hitTestable(), findsOneWidget);
      await tester.tap(skip);
      await tester.pumpAndSettle();
      expect(store.shouldPractice(GuidePractice.nailFit), isFalse);
      expect(store.enabled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  final tip = find.byKey(const ValueKey('first-use-tip'));
  testWidgets(
    'only the settled tool prompts, and tapping an editor control still works',
    (tester) async {
      screen(tester);
      final store = await memoryStore();
      var taps = 0;
      final part = ValueNotifier(GuideTopic.nailStyles);
      addTearDown(part.dispose);
      await tester.pumpWidget(
        GuideScope(
          store: store,
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: part,
                builder: (context, topic, child) => GuidedView(
                  topic: topic,
                  child: Center(
                    child: TextButton(
                      onPressed: () => taps++,
                      child: const Text('操作'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(tip, findsNothing);
      part.value = GuideTopic.nailEdges;
      await tester.pump();
      await tester.pump(delay);
      expect(find.text(part.value.hint), findsOneWidget);
      expect(store.shouldShow(GuideTopic.nailStyles), isTrue);
      await tester.tap(find.text('操作'));
      await tester.pump();
      expect(tip, findsNothing);
      expect(taps, 1);
      part.value = GuideTopic.nailDetail;
      await tester.pump();
      await tester.pump(delay);
      await tester.tap(find.text('图解'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<GuideIllustration>(find.byType(GuideIllustration)).topic,
        part.value,
      );
      await tester.tap(find.byTooltip('关闭图解'));
      await tester.pumpAndSettle();
      part.value = GuideTopic.nailEdges;
      await tester.pump();
      await tester.pump(delay);
      expect(tip, findsNothing);
      part.value = GuideTopic.lashChoice;
      await tester.pump();
      await tester.pump(delay);
      await tester.tap(find.byKey(const ValueKey('first-use-skip')));
      await tester.pump();
      expect(store.enabled, isFalse);
      part.value = GuideTopic.lashDetail;
      await tester.pump();
      await tester.pump(delay);
      expect(tip, findsNothing);
      store.restart();
      await tester.pump();
      await tester.pump(delay);
      expect(find.text(GuideTopic.lashDetail.hint), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      expect(tip, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home manual searches by keywords and replays without entering a lesson',
    (tester) async {
      screen(tester);
      final store = await memoryStore();
      store.skipAll();
      await tester.pumpWidget(
        GuideScope(store: store, child: const NailStudioApp()),
      );
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('home-usage-guide'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      expect(find.byType(UsageGuidePage), findsOneWidget);
      expect(find.text('美睫教学'), findsNothing);
      await tester.tap(find.text('美睫'));
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('guide-search'));
      await tester.enterText(search, '单眼 5点');
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.lashDetail.title), findsOneWidget);
      expect(find.text(GuideTopic.lashCard.title), findsNothing);
      await tester.tap(find.text(GuideTopic.lashDetail.title));
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.lashDetail.steps.first), findsOneWidget);
      final next = find.byKey(const ValueKey('guide-next'));
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(
        tester.widget<GuideIllustration>(find.byType(GuideIllustration)).topic,
        GuideTopic.lashCard,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(UsageGuidePage), findsOneWidget);
      await tester.enterText(search, '无此操作');
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看全部说明'));
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.nailCamera.title), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guide-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重新开启引导'));
      await tester.pumpAndSettle();
      expect(store.enabled, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search distinguishes changing a nail shape from filtering ready-made tips',
    (tester) async {
      screen(tester, scale: 1.5);
      await tester.pumpWidget(const MaterialApp(home: UsageGuidePage()));
      final search = find.byKey(const ValueKey('guide-search'));
      await tester.enterText(search, '甲片型 芭蕾');
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.nailStyles.title), findsOneWidget);
      expect(find.text(GuideTopic.pressOn.title), findsNothing);
      await tester.enterText(search, '甲型 左手 右手');
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.nailStyles.title), findsNothing);
      final article = find.text(GuideTopic.pressOn.title);
      await tester.ensureVisible(article);
      await tester.tap(article);
      await tester.pumpAndSettle();
      expect(find.textContaining('保存高清单片'), findsOneWidget);
      final next = find.byKey(const ValueKey('guide-next'));
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(GuideTopic.pressOnEffects.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('covered routes do not consume a tip, large text still fits', (
    tester,
  ) async {
    screen(tester, scale: 2);
    final store = await memoryStore();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      GuideScope(
        store: store,
        child: MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(
            body: GuidedView(
              topic: GuideTopic.makeupDetail,
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    nav.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const UsageGuidePage()),
    );
    await tester.pumpAndSettle();
    await tester.pump(delay);
    expect(store.shouldShow(GuideTopic.makeupDetail), isTrue);
    expect(tester.takeException(), isNull);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(delay);
    expect(tip, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('图解'));
    await tester.pumpAndSettle();
    expect(find.byType(GuideIllustration), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
