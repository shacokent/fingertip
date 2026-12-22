import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/main.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/services/makeup_drafts.dart';
import 'package:offline_nail_demo/widgets/lash_stage.dart';
import 'package:offline_nail_demo/screens/home_page.dart';
import 'package:offline_nail_demo/screens/photo_makeup_page.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isIOS) {
    // UIKit can enable accessibility as the app becomes active. Give the
    // engine a chance to register its own handle before testWidgets records
    // its baseline, preserving Flutter's leak checks during the actual test.
    setUpAll(() async {
      final startup = Stopwatch()..start();
      while (binding.lifecycleState != AppLifecycleState.resumed &&
          startup.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    });
  }
  testWidgets(
    'offline studio, two source shortcuts and live split comparison',
    (tester) async {
      final temp = await getTemporaryDirectory();
      final boundary = GlobalKey();
      Set<String> transientInputs() => temp
          .listSync()
          .whereType<Directory>()
          .map((d) => d.path)
          .where(
            (p) =>
                p.startsWith('${temp.path}/nail_input_') ||
                p.startsWith('${temp.path}/makeup_source_'),
          )
          .toSet();
      final oldInputs = transientInputs();

      Future<String> pick(bool nails) async {
        final sample = nails ? 'hand.jpg' : 'beauty_face.png';
        final data = await rootBundle.load('assets/samples/$sample');
        final file = File('${temp.path}/studio-test-$sample');
        await file.writeAsBytes(Uint8List.sublistView(data));
        return file.path;
      }

      Future<void> capture(String name) async {
        if (!const bool.fromEnvironment('STUDIO_CAPTURE')) return;
        await tester.pump(const Duration(milliseconds: 200));
        final box =
            boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary;
        final shot = await box.toImage(pixelRatio: 2);
        try {
          final data = await shot.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '${temp.path}/studio-$name.png',
          ).writeAsBytes(Uint8List.sublistView(data!));
        } finally {
          shot.dispose();
        }
      }

      Future<void> until(Finder target) async {
        for (int i = 0; i < 300 && target.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(target, findsOneWidget);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Finder key(String name) => find.byKey(ValueKey(name));
      await tester.pumpWidget(
        RepaintBoundary(key: boundary, child: const NailStudioApp()),
      );
      await tester.pumpAndSettle();
      final navigator = Navigator.of(tester.element(find.byType(HomePage)));
      // Substitute just the system picker. Both paths use production analysis.
      navigator.pushReplacement<void, void>(
        MaterialPageRoute(builder: (_) => HomePage(pickPhoto: pick)),
      );
      await tester.pumpAndSettle();
      await capture('home');
      await tester.tap(key('home-nails-gallery'));
      await until(find.byType(NailScene));
      final scene = tester.widget<NailScene>(find.byType(NailScene));
      expect(scene.nails.length, greaterThanOrEqualTo(3));
      await capture('nails');
      await tap(key('inline-style-wine'));
      await tap(key('nail-plan-add'));
      await tap(key('nail-tool-sets'));
      await tester.scrollUntilVisible(
        key('nail-set-porcelain'),
        220,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('nail-sets')),
          matching: find.byType(Scrollable),
        ),
      );
      await tap(key('nail-set-porcelain'));
      expect(
        tester
            .widget<NailScene>(find.byType(NailScene))
            .styles
            .values
            .toSet()
            .length,
        3,
      );
      await capture('sets');
      await tap(key('compare-toggle'));
      await until(key('compare-handle'));
      await tester.drag(key('compare-handle'), const Offset(-48, 0));
      await tester.pumpAndSettle();
      await capture('compare');
      await tap(key('compare-toggle'));
      await tap(key('nail-tool-styles'));
      await tap(key('tone-mode'));
      expect(key('inline-category-green').hitTestable(), findsOneWidget);
      expect(key('inline-style-sage').hitTestable(), findsOneWidget);
      await capture('tones');
      await tap(key('nail-search'));
      await tester.enterText(key('nail-query'), '猫眼');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await capture('nail-search');
      await tap(key('nail-search-close'));
      await navigator.maybePop();
      await tester.pumpAndSettle();
      await capture('nail-exit');
      await tap(key('nail-discard'));
      await tester.pumpAndSettle();
      // Exercise the post-capture path with a known file. There is no
      // camera sensor involved on the simulator.
      final still = await pick(false);
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => PhotoMakeupPage(
            initialPath: still,
            initialLashAdvice: true,
            fromCamera: true,
          ),
        ),
      );
      await until(key('advice-apply'));
      expect(key('photo-retake'), findsOneWidget);
      await capture('capture-advice');
      expect(key('advice-fork'), findsNothing);
      await tap(key('lash-target-right'));
      await tap(key('advice-apply'));
      await tap(find.text('漫画束感'));
      final applied = tester
          .widget<MakeupControls>(find.byType(MakeupControls))
          .design;
      expect(applied.lash(true).style, 2);
      expect(applied.lash(false).amount, 0);
      await tap(key('makeup-plan-add'));
      await tap(key('open-lash-advice'));
      await until(key('advice-apply'));
      expect(key('advice-fork'), findsNothing);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      await capture('capture-editor');
      await tap(key('photo-retake'));
      expect(find.text('重拍前保存草稿？'), findsOneWidget);
      await capture('capture-retake');
      await tap(key('photo-discard'));
      await until(key('home-beauty-gallery'));
      await tester.tap(key('home-beauty-gallery'));
      await until(find.byType(MakeupControls));
      expect(key('photo-retake'), findsNothing);
      // Buttons can still work when the native detector returns two collapsed
      // eyes and draws a tiny face over the nose. Check the fixture itself.
      final portrait = tester
          .widget<MakeupControls>(find.byType(MakeupControls))
          .photo!;
      Offset center(String name) {
        final points = portrait.region(name);
        return points.reduce((a, b) => a + b) / points.length.toDouble();
      }

      final a = center('eyeA'), b = center('eyeB'), mouth = center('outerLips');
      expect((a.dx - b.dx).abs(), closeTo(.115, .022));
      expect((a.dy + b.dy) * .5, closeTo(.502, .02));
      expect(mouth.dx, closeTo(.501, .02));
      expect(mouth.dy, closeTo(.607, .02));
      await tap(find.text('风格妆'));
      await tap(find.text('港风红唇'));
      await tap(find.byIcon(Icons.zoom_in));
      await capture('makeup');
      MakeupDesign current() =>
          tester.widget<MakeupControls>(find.byType(MakeupControls)).design;
      final initialRight = current().lash(true);
      await tap(find.text('美睫'));
      final original = current();
      await tap(key('open-lash-advice'));
      await until(key('advice-apply'));
      await capture('advice');
      expect(key('lash-personalized'), findsOneWidget);
      await tap(key('lash-goal-extend'));
      await tap(key('lash-option-1'));
      await tap(key('lash-target-right'));
      await capture('single-eye');
      await tap(key('advice-inspect'));
      await capture('advice-compare');
      await tap(key('inspect-close'));
      await tap(key('advice-apply'));
      expect(current().lash(false), original.lash(false));
      expect(current().lash(true), isNot(initialRight));
      expect(
        current().layer(MakeupPart.lipstick),
        original.layer(MakeupPart.lipstick),
      );
      await tap(find.byTooltip('撤销'));
      expect(current(), original);
      await tap(find.text('画面左'));
      await tap(find.text('漫画束感'));
      expect(current().lash(false).style, 2);
      expect(current().lash(true).style, initialRight.style);
      await capture('lash-shelf');
      await tap(key('open-lash-studio'));
      await until(key('lash-canvas'));
      await capture('lash-position');
      List<Offset> points() {
        final page = tester.widget<LashStage>(find.byType(LashStage));
        return makeupPoints(page.photo, page.design, MakeupPart.lashes);
      }

      final before = points();
      await tester.drag(find.byType(LashStage), const Offset(25, -18));
      await tester.pumpAndSettle();
      expect(points()[2].dx, greaterThan(before[2].dx));
      expect(points().skip(5), before.skip(5));
      await tap(key('lash-undo'));
      expect(points(), before);
      await tap(key('lash-curve'));
      await tap(key('nudge-向上'));
      expect(points()[2].dy, lessThan(before[2].dy));
      expect(points()[3], before[3]);
      await capture('lash-curve');
      await tap(key('lash-pair'));
      await capture('lash-pair');
      await tap(key('lash-pair'));
      await tap(key('lash-inspect'));
      await until(key('inspect-compare'));
      await capture('lash-detail');
      await tap(key('inspect-compare'));
      await capture('lash-split');
      await tap(key('inspect-close'));
      await tap(key('lash-tab-shape'));
      await capture('lash-shape');
      await tap(key('lash-record'));
      await capture('lash-record');
      if (const bool.fromEnvironment('STUDIO_CAPTURE')) {
        await tap(key('lash-record-save'));
        await until(find.text('设计卡已保存到「我的作品」'));
      }
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('设计卡已保存到「我的作品」'), findsNothing);
      await tap(key('lash-guide'));
      await capture('lash-map');
      await tap(key('lash-guide-preview'));
      await capture('guide-proof');
      await tap(key('inspect-close'));
      await tap(find.text('单簇拆解').first);
      await capture('lash-unit');
      await tap(find.text('根部接法').first);
      await capture('lash-root');
      await tap(key('lash-guide-enlarge'));
      await capture('lash-large');
      navigator.pop();
      await tester.pumpAndSettle();
      await tap(key('lash-guide-apply'));
      await tap(key('lash-done'));
      await tap(find.text('已用'));
      await capture('used');
      await tap(key('used-toggle-左侧美睫'));
      expect(current().lash(false).amount, 0);
      expect(current().lash(true).amount, initialRight.amount);
      await tap(key('used-toggle-左侧美睫'));
      expect(current().lash(false).amount, greaterThan(0));
      await tap(key('photo-inspect'));
      await tap(key('inspect-focus-2'));
      await capture('lash-eyes');
      await tap(key('inspect-close'));
      final lookA = current();
      expect(lookA.manualEdits, isNotEmpty);
      await tap(find.text('美睫'));
      await tap(key('open-lash-advice'));
      await until(key('advice-fork'));
      await tap(key('lash-goal-volume'));
      await tap(key('lash-target-both'));
      await capture('volume');
      await tap(key('advice-record'));
      await capture('pro-record');
      navigator.pop();
      await tester.pumpAndSettle();
      await tap(key('advice-fork'));
      expect(current().manualEdits, lookA.manualEdits);
      expect(current().lash(false), isNot(lookA.lash(false)));
      await tap(key('makeup-plan-A'));
      expect(current(), lookA);
      await tap(key('makeup-plan-B'));
      await tap(find.byTooltip('撤销'));
      expect(current(), lookA);
      await tap(find.text('妆造'));
      await tap(find.text('日常'));
      await tap(find.text('清透日常'));
      final lookB = current();
      await tap(key('makeup-plan-A'));
      expect(current(), lookA);
      await tap(key('makeup-plan-B'));
      expect(current(), lookB);
      await tap(find.byTooltip('撤销'));
      expect(current(), lookA);
      await tap(find.byTooltip('重做'));
      expect(current(), lookB);
      await tap(key('makeup-compare'));
      await tester.drag(key('makeup-divider'), const Offset(-20, 0));
      await tester.pumpAndSettle();
      await capture('ab');
      final splitX = tester.getCenter(key('makeup-divider')).dx;
      final held = await tester.startGesture(
        tester.getCenter(key('photo-hold')),
      );
      await tester.pumpAndSettle();
      expect(key('makeup-divider'), findsNothing);
      await held.up();
      await tester.pumpAndSettle();
      expect(tester.getCenter(key('makeup-divider')).dx, closeTo(splitX, .01));
      await tap(key('photo-inspect'));
      await until(key('inspect-divider'));
      await capture('ab-large');
      await tap(key('inspect-close'));
      await tap(key('makeup-end-compare'));
      final hold = await tester.startGesture(
        tester.getCenter(key('photo-hold')),
      );
      await tester.pumpAndSettle();
      expect(find.text('松开恢复'), findsOneWidget);
      await hold.cancel();
      await tester.pumpAndSettle();
      expect(find.text('按住原图'), findsOneWidget);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      await capture('draft-exit');
      await tap(find.text('继续编辑'));
      if (const bool.fromEnvironment('STUDIO_CAPTURE')) {
        await tap(key('photo-draft'));
        await tap(key('draft-consent'));
        await until(find.text('草稿已保存，可从首页「继续试妆」打开。'));
        await navigator.maybePop();
        await tester.pumpAndSettle();
        await capture('resume-home');
        await tap(key('home-drafts'));
        await MakeupDrafts.local.load();
        await tester.pumpAndSettle();
        final stored = MakeupDrafts.local.items.first;
        expect(stored.session?.first.$1.manualEdits, lookA.manualEdits);
        expect(stored.session?.useSecond, isTrue);
        expect(stored.session?.frame, isNotNull);
        expect(find.text('草稿已保存，可从首页「继续试妆」打开。'), findsNothing);
        await capture('drafts');
        await tap(key('draft-${stored.id}'));
        await until(find.byType(MakeupControls));
        expect(current().lash(false), lookB.lash(false));
        await tap(key('makeup-plan-A'));
        await capture('restored-a');
        expect(current().manualEdits, lookA.manualEdits);
        expect(current().lash(true), lookA.lash(true));
        await tap(find.text('保存照片'));
        await until(find.text('已保存到首页的「我的作品」。'));
        await tap(key('makeup-plan-B'));
        await tap(find.text('保存照片'));
        await until(find.text('已保存到首页的「我的作品」。').first);
        await tester.pumpAndSettle();
        await navigator.maybePop();
        await tester.pumpAndSettle();
        await navigator.maybePop();
        await tester.pumpAndSettle();
        await tap(key('home-works'));
        await until(find.byType(GridView));
        await capture('works');
        await tap(key('works-compare'));
        final tiles = find.byWidgetPredicate((widget) {
          final k = widget.key;
          return k is ValueKey<String> &&
              k.value.startsWith('/') &&
              k.value.endsWith('.png');
        });
        await tap(tiles.first);
        await tap(tiles.at(1));
        await tap(key('works-compare-open'));
        await capture('work-pair');
        await tap(key('works-mode-split'));
        await capture('work-split');
      }
      expect(transientInputs().difference(oldInputs), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
