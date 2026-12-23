import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offline_nail_demo/services/local_works.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/polish_shape.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/screens/editor_page.dart';
import 'package:offline_nail_demo/screens/diy_studio_page.dart';
import 'package:offline_nail_demo/services/diy_library.dart';
import 'package:offline_nail_demo/services/guide_preferences.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/widgets/inline_style_browser.dart';
import 'package:offline_nail_demo/widgets/nail_comparison.dart';
import 'package:offline_nail_demo/widgets/photo_viewport.dart';
import 'package:offline_nail_demo/widgets/practice_spotlight.dart';

void main() {
  late Directory temporary;
  late DiyLibrary library;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('inline_editor_test_');
    library = DiyLibrary(directory: Directory('${temporary.path}/library'));
  });
  tearDown(() async {
    if (await temporary.exists()) await temporary.delete(recursive: true);
  });

  testWidgets('press-on adjustments stay on one nail and one plan', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _open(tester, library, twoNails: true, textScale: 1.3);
    Future<void> tap(String name) =>
        _tapVisible(tester, find.byKey(ValueKey(name)));
    final original = _scene(tester).nails.first;
    PressOnStyle piece(int id) => _scene(tester).styles[id] as PressOnStyle;
    await tap('nail-tool-pressOn');
    await tap('tip-kit-lagoon');
    expect(piece(0).slot, 0);
    expect(piece(1).slot, 4);
    await tap('nail-plan-add');
    await tap('tip-reverse');
    expect(piece(0).slot, 4);
    final center = tester.getCenter(find.byType(NailScene));
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(find.text('尺寸'), findsOneWidget);
    expect(find.text('宽度'), findsNothing);
    expect(find.text('长度'), findsNothing);
    expect(find.text('左右'), findsNothing);
    expect(find.text('上下'), findsNothing);
    await _tapVisible(tester, find.byTooltip('增大'));
    expect(piece(0).fit.scale, 1.01);
    await tap('tip-flip');
    expect(piece(0).fit.degrees, 180);
    expect(piece(1).fit, defaultTipFit);
    await tap('tip-flip');
    expect(piece(0).fit.degrees, 0);
    expect(piece(0).fit.scale, 1.01);
    await tester.dragFrom(center, const Offset(14, 10));
    await tester.pumpAndSettle();
    final corrected = piece(0).fit;
    expect(corrected.shift, isNot(Offset.zero));
    await tap('tip-change');
    await tap('tip-slot-3');
    expect(piece(0).slot, 3);
    expect(piece(0).fit, corrected);
    expect(piece(1).fit, defaultTipFit);
    expect(find.text('尺寸'), findsNothing);
    expect(find.text('返回微调'), findsOneWidget);
    await tap('tip-slot-1');
    expect(piece(0).slot, 1);
    expect(piece(0).fit, corrected);
    await _tapVisible(tester, find.byTooltip('撤销'));
    expect(piece(0).slot, 3);
    expect(find.text('返回微调'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('尺寸'), findsOneWidget);
    expect(piece(0).fit, corrected);
    await tap('tip-finish');
    await tap('tip-hand-right');
    expect(piece(0).slot, 3);
    expect(piece(0).fit, corrected);
    expect(piece(0).hand, TipHand.right);
    expect(piece(1).hand, TipHand.right);
    await _tapVisible(tester, find.byTooltip('撤销'));
    expect(piece(0).hand, TipHand.left);
    expect(piece(0).fit, corrected);
    await tap('tip-hand-right');
    await tap('nail-plan-1');
    await _until(tester, () => piece(0).slot == 0);
    expect(piece(0).hand, TipHand.left);
    expect(piece(0).fit, defaultTipFit);
    await tap('nail-plan-2');
    await _until(tester, () => piece(0).slot == 3);
    expect(piece(0).hand, TipHand.right);
    expect(piece(0).fit, corrected);
    expect(_scene(tester).nails.first, same(original));
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets(
    'polish and finished tips keep separate tools, looks and lighting in each plan',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, library, twoNails: true);
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(String id) => _tapVisible(tester, key(id));
      Future<void> slide(String id, double amount) async {
        await tester.ensureVisible(key(id));
        await tester.pumpAndSettle();
        final rect = tester.getRect(key(id));
        await tester.tapAt(
          Offset(rect.left + rect.width * amount, rect.center.dy),
        );
        await tester.pumpAndSettle();
      }

      PressOnStyle selected() => _scene(tester).styles[0] as PressOnStyle;
      final view = tester.getRect(find.byType(PhotoViewport));
      expect(tester.getCenter(key('nail-tool-pressOn')).dy, lessThan(view.top));
      expect(
        tester.getCenter(key('nail-tool-sets')).dy,
        greaterThan(view.bottom),
      );
      await tap('inline-style-wine');
      await tap('nail-tool-finish');
      await slide('nail-coat-amount', .3);
      await slide('nail-gloss', .4);
      final plain = _scene(tester);
      expect(plain.coatAmounts[0], lessThan(1));
      await tap('nail-tool-pressOn');
      expect(selected().kit, PressOnKit.lagoon);
      expect(tester.getRect(find.byType(PhotoViewport)), view);
      expect(key('nail-tool-choose'), findsNothing);
      expect(key('nail-tool-edges'), findsNothing);
      expect(find.text('甲缘'), findsNothing);
      expect(find.text('套系'), findsOneWidget);
      expect(find.text('效果'), findsOneWidget);
      expect(_scene(tester).coatAmounts, isEmpty);
      expect(_scene(tester).styles.values, everyElement(isA<PressOnStyle>()));
      await tap('nail-tool-finish');
      expect(find.byType(Slider), findsNWidgets(2));
      expect(find.text('薄涂'), findsNothing);
      expect(find.text('单指'), findsNothing);
      expect(key('nail-coat-amount'), findsNothing);
      await slide('nail-gloss', .9);
      await slide('light-direction', .8);
      final lit = _scene(tester);
      await tap('nail-large-view');
      expect(key('nail-coat-amount'), findsNothing);
      expect(key('nail-large-contour'), findsNothing);
      await tap('nail-large-done');
      await tap('nail-tool-sets');
      await tester.tapAt(view.center);
      await tester.pumpAndSettle();
      await slide('tip-slider', .6);
      final fit = selected().fit;
      expect(fit.scale, greaterThan(1));
      final before = lit.renderer.placedTip(lit.nails.first, selected());
      await tap('tip-change');
      await _tapVisible(tester, find.byTooltip('下一套'));
      await tap('tip-slot-1');
      expect(selected().kit, PressOnKit.starlight);
      final after = lit.renderer.placedTip(lit.nails.first, selected());
      expect(after.center, before.center);
      expect(after.width, before.width);
      expect(after.height / after.width, closeTo(TipShape.almond.aspect, .001));
      await tap('tip-detail');
      await tap('tip-slot-2');
      await _tapVisible(tester, find.text('换上这片'));
      expect(selected().slot, 2);
      expect(selected().fit, fit);
      expect(key('tip-slider'), findsNothing);
      await tap('nail-large-view');
      expect(key('nail-large-contour'), findsNothing);
      expect(key('tip-slider'), findsOneWidget);
      await tap('nail-large-done');
      expect(find.text('返回微调'), findsOneWidget);
      await tap('tip-change');
      expect(key('tip-slider'), findsOneWidget);
      await tap('tip-detail');
      await tap('tip-slot-4');
      await _tapVisible(tester, find.text('换上这片'));
      expect(selected().slot, 4);
      expect(selected().fit, fit);
      expect(find.text('返回微调'), findsOneWidget);
      expect(key('tip-slider'), findsNothing);
      await tap('nail-tool-styles');
      expect(_scene(tester).styles, plain.styles);
      expect(_scene(tester).coatAmounts, plain.coatAmounts);
      expect(_scene(tester).gloss, plain.gloss);
      expect(key('nail-tool-choose'), findsOneWidget);
      expect(key('nail-tool-edges'), findsOneWidget);
      await tap('nail-tool-finish');
      expect(key('nail-coat-amount'), findsOneWidget);
      await tap('nail-plan-add');
      await tap('nail-tool-pressOn');
      expect(_scene(tester).gloss, lit.gloss);
      expect(_scene(tester).lightDirection, lit.lightDirection);
      expect(selected().fit, fit);
      expect(selected().kit, PressOnKit.starlight);
      await tap('tip-kit-lagoon');
      expect(selected().fit, fit);
      await tap('nail-plan-1');
      expect(_scene(tester).styles, plain.styles);
      expect(key('nail-tool-edges'), findsOneWidget);
      await tap('nail-tool-pressOn');
      expect(selected().kit, PressOnKit.starlight);
      expect(selected().fit, fit);
      await tap('nail-plan-2');
      expect(selected().kit, PressOnKit.lagoon);
      await tap('nail-tool-finish');
      await tap('reset-nail-finish');
      expect(_scene(tester).gloss, .65);
      await tap('nail-tool-styles');
      expect(_scene(tester).gloss, plain.gloss);
      expect(_scene(tester).coatAmounts, plain.coatAmounts);
      await _tapVisible(tester, find.byTooltip('撤销'));
      expect(key('nail-tool-edges'), findsNothing);
      expect(selected().kit, PressOnKit.lagoon);
      await _tapVisible(tester, find.byTooltip('重做'));
      expect(key('nail-tool-edges'), findsOneWidget);
      expect(_scene(tester).styles, plain.styles);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'tip handles follow a rotated view and one undo restores a whole drag',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, library, twoNails: true);
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(String id) => _tapVisible(tester, key(id));
      PressOnStyle tip() => _scene(tester).styles[0] as PressOnStyle;
      await tap('nail-tool-pressOn');
      await tap('tip-kit-lagoon');
      final viewport = find.byType(PhotoViewport);
      await tester.tapAt(tester.getCenter(viewport));
      await tester.pumpAndSettle();
      final normal = tester.widget<PhotoViewport>(viewport).controller;
      normal.value = _viewAround(
        tester.getSize(viewport).center(Offset.zero),
        .32,
        1.1,
      );
      final before = normal.value.clone();
      await tester.pump();
      await tap('nail-large-view');
      final controller = tester.widget<PhotoViewport>(viewport).controller;
      expect(
        math.atan2(controller.value.entry(1, 0), controller.value.entry(0, 0)),
        closeTo(.32, .001),
      );
      final size = tester.getSize(viewport);
      controller.value = _viewAround(
        size.center(Offset.zero),
        math.pi / 2,
        1.22,
      );
      await tester.pump();
      final move = key('tip-move-handle'), turn = key('tip-rotate-handle');
      final frame = key('tip-selection-frame');
      final at = tester.getCenter(move);
      final finger = await tester.startGesture(at);
      for (int i = 0; i < 5; i++) {
        await finger.moveBy(const Offset(5, 2));
        await tester.pump();
      }
      await finger.up();
      await tester.pumpAndSettle();
      expect(
        (tester.getCenter(move) - at - const Offset(25, 10)).distance,
        lessThan(.1),
      );
      expect(tip().fit.shift.dx, greaterThan(0));
      expect(tip().fit.shift.dy, lessThan(0));
      final moved = tip().fit;
      final center = tester.getCenter(frame);
      final position = tester.getCenter(turn);
      final vector = position - center;
      // This zoom puts the upper right corner beyond the screen boundary.
      // The handle remains inside the screen, on the same ray as the corner.
      final extent = tester.getSize(frame);
      final diagonal = Offset(extent.height, extent.width) / 2;
      expect(vector.distance, lessThan(diagonal.distance));
      expect(vector.direction, closeTo(diagonal.direction, .001));
      await tester.tapAt(position);
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedId, 0);
      final goal =
          center +
          Offset(
            vector.dx * math.cos(.5) - vector.dy * math.sin(.5),
            vector.dx * math.sin(.5) + vector.dy * math.cos(.5),
          );
      final rotate = await tester.startGesture(position);
      await rotate.moveTo(goal);
      await rotate.up();
      await tester.pumpAndSettle();
      expect(tip().fit.degrees, closeTo(.5 * 180 / math.pi, .05));
      expect(tip().fit.shift, moved.shift);
      expect((tester.getCenter(frame) - center).distance, lessThan(.01));
      final ray = tester.getCenter(turn) - center;
      expect(ray.direction, closeTo((goal - center).direction, .001));
      expect(tester.getRect(viewport).contains(tester.getCenter(turn)), isTrue);
      await _tapVisible(tester, find.byTooltip('撤销'));
      expect(tip().fit, moved);
      await _tapVisible(tester, find.byTooltip('撤销'));
      expect(tip().fit, defaultTipFit);
      final oldView = controller.value.clone();
      await tester.dragFrom(
        tester.getTopLeft(viewport) + const Offset(50, 65),
        const Offset(30, 18),
      );
      await tester.pumpAndSettle();
      expect(controller.value.storage, isNot(orderedEquals(oldView.storage)));
      expect(tip().fit, defaultTipFit);
      final a = await tester.startGesture(tester.getCenter(turn), pointer: 9);
      final b = await tester.startGesture(tester.getCenter(move), pointer: 10);
      await a.moveBy(const Offset(20, 10));
      await b.moveBy(const Offset(-25, -15));
      await tester.pump();
      await a.up();
      await b.moveBy(const Offset(20, 10));
      await b.up();
      await tester.pumpAndSettle();
      expect(tip().fit, defaultTipFit);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(key('nail-large-view'), findsOneWidget);
      expect(normal.value.storage, orderedEquals(before.storage));
      expect(key('tip-move-handle'), findsOneWidget);
      final hold = await tester.startGesture(
        tester.getCenter(key('hold-original-preview')),
      );
      await tester.pump();
      expect(frame, findsNothing);
      await hold.up();
      await tester.pumpAndSettle();
      expect(frame, findsOneWidget);
      await tap('compare-toggle');
      expect(frame, findsNothing);
      await tap('compare-toggle');
      expect(frame, findsOneWidget);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'large photo edits ordinary nail contours and single-finger coat on compact screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await _open(tester, library, textScale: 1.3, twoNails: true);
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(String id) => _tapVisible(tester, key(id));
      final normalHeight = tester.getSize(find.byType(PhotoViewport)).height;
      await tap('nail-large-view');
      expect(
        tester.getSize(find.byType(PhotoViewport)).height,
        greaterThan(normalHeight),
      );
      await tap('reset-photo-view');
      await tester.tapAt(tester.getCenter(find.byType(PhotoViewport)));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedId, 0);
      await tester.drag(key('nail-coat-amount'), const Offset(-28, 0));
      await tester.pumpAndSettle();
      expect(_scene(tester).coatAmounts.keys, [0]);
      await tap('nail-large-contour');
      final old = _scene(tester).nails.first.maskRgba;
      await tester.drag(key('contour-point-2'), const Offset(30, 0));
      await _until(
        tester,
        () => !_same(old, _scene(tester).nails.first.maskRgba),
      );
      await tap('nail-large-done');
      expect(key('contour-point-2'), findsNothing);
      expect(_same(old, _scene(tester).nails.first.maskRgba), isFalse);
      expect(_scene(tester).coatAmounts.keys, [0]);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  for (final topic in NailPractice.values) {
    testWidgets('lesson opens the corresponding nail tool: ${topic.name}', (
      tester,
    ) async {
      await _open(tester, library, practice: topic);
      if (topic == NailPractice.edges) {
        expect(find.text('补选'), findsOneWidget);
      } else if (topic == NailPractice.pressOn) {
        expect(find.byKey(const ValueKey('tip-kit-lagoon')), findsOneWidget);
        expect(_scene(tester).styles.values.single, isA<PressOnStyle>());
      } else if (topic == NailPractice.squareFrench) {
        expect(
          find.byKey(const ValueKey('polish-shape-square')),
          findsOneWidget,
        );
        expect(_scene(tester).styles.values.single.id, 'french');
        expect(_scene(tester).shapes.values.single, PolishShape.square);
      } else {
        expect(find.byKey(const ValueKey('nail-coat-amount')), findsOneWidget);
        expect(find.byKey(const ValueKey('light-direction')), findsOneWidget);
        expect(
          _scene(tester).styles.values.single.pattern,
          topic == NailPractice.catEye
              ? NailPattern.catEye
              : NailStyle.all.first.pattern,
        );
      }
      await _close(tester);
    });
  }

  test('Chinese colour and material fragments can be searched together', () {
    expect(findNailStyles(NailStyle.all, '新款'), hasLength(60));
    final blue = findNailStyles(NailStyle.all, '蓝色猫眼');
    expect(blue.map((s) => s.name), contains('蓝宝石猫眼'));
    expect(blue, equals(findNailStyles(NailStyle.all, '蓝 猫眼')));
    expect(blue.any((s) => s.pattern == NailPattern.chrome), isFalse);
    expect(
      findNailStyles(NailStyle.all, '白色').map((s) => s.name),
      isNot(contains('乌木黑')),
    );
    expect(findNailStyles(NailStyle.all, '不存在'), isEmpty);
  });

  testWidgets(
    'search stays inline with keyboard and locates the chosen shade',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      await _open(tester, library, textScale: 1.3);
      Finder key(String id) => find.byKey(ValueKey(id));
      await _tapVisible(tester, key('nail-search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 285);
      await tester.pumpAndSettle();
      await tester.enterText(key('nail-query'), '蓝色 猫眼');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(NailScene)).height, greaterThan(90));
      final found = NailStyle.all.firstWhere((s) => s.name == '蓝宝石猫眼');
      final card = key('inline-style-${found.id}');
      await _tapVisible(tester, card);
      await _until(tester, () => _scene(tester).styles[0]?.id == found.id);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('nail-query')).controller!.text,
        '蓝色 猫眼',
      );
      await _tapVisible(tester, key('nail-search-close'));
      expect(card.hitTestable(), findsOneWidget);
      await _tapVisible(tester, key('inline-category-classic'));
      expect(card, findsNothing);
      await _tapVisible(tester, key('nail-locate'));
      expect(card.hitTestable(), findsOneWidget);
      await _close(tester);
    },
  );

  testWidgets('exit protects only unsaved looks, including side plans', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => temporary.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Finder key(String id) => find.byKey(ValueKey(id));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('home'))),
    );
    final nav = Navigator.of(tester.element(find.text('home')));
    Future<void> open() async {
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) => EditorPage(analysis: _analysis(), library: library),
        ),
      );
      await _until(tester, () => find.byType(NailScene).evaluate().isNotEmpty);
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await nav.maybePop();
      await tester.pumpAndSettle();
    }

    await open();
    await _tapVisible(tester, key('inline-style-wine'));
    await _until(tester, () => _scene(tester).styles[0]?.id == 'wine');
    await _tapVisible(tester, find.byTooltip('撤销'));
    await _until(tester, () => _scene(tester).styles[0]?.id == 'rose');
    await back();
    expect(find.text('home'), findsOneWidget);
    await open();
    await _tapVisible(tester, key('nail-plan-add'));
    await _tapVisible(tester, key('inline-style-wine'));
    await _until(tester, () => _scene(tester).styles[0]?.id == 'wine');
    await back();
    expect(find.text('有 2 个方案未保存'), findsOneWidget);
    await _tapVisible(tester, key('nail-continue'));
    expect(_scene(tester).styles[0]?.id, 'wine');
    await _tapVisible(tester, find.byTooltip('保存或导出'));
    await tester.tap(find.text('保存到本机'));
    await _until(
      tester,
      () => find.text('已保存到首页的「我的作品」').evaluate().isNotEmpty,
    );
    await back();
    expect(find.text('还有一个方案未保存'), findsOneWidget);
    await tester.tap(key('nail-save-exit'));
    await _until(tester, () => find.text('home').evaluate().isNotEmpty);
    final works = await tester.runAsync(() => loadLocalWorks(root: temporary));
    expect(works, hasLength(2));
    expect(
      works!.first.file.readAsBytesSync(),
      isNot(orderedEquals(works.last.file.readAsBytesSync())),
    );
    await _close(tester);
  });

  testWidgets(
    'a recipe can be shifted, compared, redone and customized on one nail',
    (tester) async {
      await _open(tester, library, twoNails: true);
      Future<void> tap(String key) =>
          _tapVisible(tester, find.byKey(ValueKey(key)));
      final bounds = tester.getRect(find.byType(NailScene));
      await tap('nail-plan-add');
      await tap('nail-tool-sets');
      await tap('nail-set-merlot');
      expect(_scene(tester).styles[0]!.id, 'wine');
      expect(_scene(tester).styles[1]!.id, 'micro_burgundy');
      await tap('nail-set-shift');
      expect(_scene(tester).styles[1]!.id, 'wine');
      await _tapVisible(tester, find.byTooltip('撤销'));
      await _until(tester, () => _scene(tester).styles[0]!.id == 'wine');
      await _tapVisible(tester, find.byTooltip('重做'));
      await _until(tester, () => _scene(tester).styles[1]!.id == 'wine');
      final toggle = find.byKey(const ValueKey('compare-toggle'));
      final handle = find.byKey(const ValueKey('compare-handle'));
      await tester.tap(toggle);
      await _until(tester, () => handle.evaluate().isNotEmpty);
      await tester.pumpAndSettle();
      final comparison = tester.widget<NailComparison>(
        find.byType(NailComparison),
      );
      expect(comparison.reference, 1);
      expect(comparison.active, 2);
      final start = tester.getCenter(handle);
      await tester.drag(handle, const Offset(75, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, greaterThan(start.dx + 30));
      expect(_scene(tester).styles[1]!.id, 'wine');
      expect(tester.getRect(find.byType(NailScene)), bounds);
      await tap('nail-plan-1');
      await _until(tester, () => handle.evaluate().isNotEmpty);
      final swapped = tester.widget<NailComparison>(
        find.byType(NailComparison),
      );
      expect(swapped.active, 1);
      expect(swapped.reference, 2);
      expect(tester.getCenter(handle).dx, greaterThan(start.dx + 30));
      await tap('nail-plan-2');
      await _until(tester, () => handle.evaluate().isNotEmpty);
      expect(
        tester.widget<NailComparison>(find.byType(NailComparison)).reference,
        1,
      );
      await tap('compare-source');
      await _tapVisible(
        tester,
        find.widgetWithText(CheckedPopupMenuItem<int>, '原图'),
      );
      final original = tester.widget<NailComparison>(
        find.byType(NailComparison),
      );
      expect(original.reference, 0);
      final viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
      expect(original.transform, same(viewport.controller));
      await tap('compare-toggle');
      expect(handle, findsNothing);
      await tester.tap(find.byType(NailScene));
      await tester.pumpAndSettle();
      await tap('inline-category-classic');
      await tap('inline-style-rose');
      await _until(tester, () => _scene(tester).styles[0]!.id == 'rose');
      expect(_scene(tester).styles[1]!.id, 'wine');
      await tap('nail-plan-1');
      expect(_scene(tester).styles.values.every((e) => e.id == 'rose'), isTrue);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'colour browse keeps the photo fixed and a new edit clears redo',
    (tester) async {
      await _open(tester, library, twoNails: true);
      Future<void> tap(String key) =>
          _tapVisible(tester, find.byKey(ValueKey(key)));
      final bounds = tester.getRect(find.byType(NailScene));
      await tap('tone-mode');
      expect(find.text('按款式'), findsOneWidget);
      await tap('inline-category-red');
      await tap('inline-style-wine');
      await _until(tester, () => _scene(tester).styles[0]!.id == 'wine');
      expect(_scene(tester).styles[1]!.id, 'wine');
      await _tapVisible(tester, find.byTooltip('撤销'));
      await _until(tester, () => _scene(tester).styles[0]!.id == 'rose');
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.redo_rounded),
            )
            .onPressed,
        isNotNull,
      );
      await tap('tone-mode');
      await tap('inline-style-sage');
      await _until(tester, () => _scene(tester).styles[0]!.id == 'sage');
      await tap('tone-mode');
      expect(
        find.byKey(const ValueKey('inline-category-green')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('inline-style-sage')).hitTestable(),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.redo_rounded),
            )
            .onPressed,
        isNull,
      );
      expect(tester.getRect(find.byType(NailScene)), bounds);
      await _close(tester);
    },
  );

  testWidgets('original preview ends when the held pointer lifts or cancels', (
    tester,
  ) async {
    await _open(tester, library);
    final control = find.text('按住看原图');
    final originalLabel = find.text('原始照片');

    final held = await tester.startGesture(tester.getCenter(control));
    await tester.pump(const Duration(milliseconds: 250));
    expect(_scene(tester).original, isTrue);
    expect(originalLabel, findsOneWidget);
    await held.up();
    await tester.pump();
    expect(_scene(tester).original, isFalse);
    expect(originalLabel, findsNothing);

    final dragged = await tester.startGesture(tester.getCenter(control));
    await tester.pump(const Duration(milliseconds: 250));
    await dragged.moveTo(tester.getTopLeft(find.byType(PhotoViewport)));
    await tester.pump();
    expect(_scene(tester).original, isTrue);
    await dragged.up();
    await tester.pump();
    expect(_scene(tester).original, isFalse);

    final cancelled = await tester.startGesture(tester.getCenter(control));
    await tester.pump(const Duration(milliseconds: 250));
    expect(_scene(tester).original, isTrue);
    await cancelled.cancel();
    await tester.pump();
    expect(_scene(tester).original, isFalse);
    await _close(tester);
  });

  testWidgets(
    'three same-photo plans retain independent edits and share geometry',
    (tester) async {
      await _open(tester, library, twoNails: true);
      final plan1 = _scene(tester);

      Future<void> tap(String key) =>
          _tapVisible(tester, find.byKey(ValueKey(key)));

      Future<void> changeSlider(String key, double position) async {
        final target = find.byKey(ValueKey(key));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final track = tester.getRect(target);
        await tester.tapAt(
          Offset(track.left + track.width * position, track.center.dy),
        );
        await tester.pumpAndSettle();
      }

      void expectPlan(int id, NailScene expected) {
        final chip = tester.widget<ChoiceChip>(
          find.byKey(ValueKey('nail-plan-$id')),
        );
        final actual = _scene(tester);
        expect(chip.selected, isTrue);
        expect(actual.styles, expected.styles);
        expect(actual.coatAmounts, expected.coatAmounts);
        expect(actual.gloss, expected.gloss);
        expect(actual.lightDirection, expected.lightDirection);
        expect(actual.nails, orderedEquals(plan1.nails));
      }

      await tap('nail-plan-add');
      expectPlan(2, plan1);
      await tap('inline-style-wine');
      await _until(
        tester,
        () => _scene(tester).styles.values.every((s) => s.id == 'wine'),
      );
      await tap('nail-tool-finish');
      await changeSlider('nail-coat-amount', .25);
      await changeSlider('nail-gloss', .82);
      await changeSlider('light-direction', .7);
      final plan2 = _scene(tester);
      expect(plan2.coatAmounts.values, everyElement(lessThan(1)));
      expect(plan2.gloss, isNot(plan1.gloss));
      expect(plan2.lightDirection, isNot(plan1.lightDirection));

      await tap('nail-plan-add');
      expectPlan(3, plan2);
      await tap('nail-tool-styles');
      await tester.tap(find.byType(NailScene));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedId, 0);
      await tap('inline-style-rose');
      await _until(tester, () => _scene(tester).styles[0]?.id == 'rose');
      await tap('nail-tool-finish');
      await changeSlider('nail-coat-amount', .75);
      await changeSlider('nail-gloss', .36);
      await changeSlider('light-direction', .18);
      final plan3 = _scene(tester);
      expect(plan3.styles[1]?.id, 'wine');
      expect(plan3.coatAmounts[0], greaterThan(1));
      expect(plan3.coatAmounts[1], plan2.coatAmounts[1]);
      expect(plan3.gloss, isNot(plan2.gloss));
      expect(plan3.lightDirection, isNot(plan2.lightDirection));

      final viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
      viewport.controller.value = Matrix4.identity()
        ..translateByDouble(12, -6, 0, 1)
        ..scaleByDouble(1.2, 1.2, 1, 1);
      final photoTransform = Matrix4.copy(viewport.controller.value);
      await tester.pump();
      final photoRect = tester.getRect(find.byType(NailScene));
      for (final (id, expected) in [(1, plan1), (2, plan2), (3, plan3)]) {
        await tap('nail-plan-$id');
        expectPlan(id, expected);
        expect(_scene(tester).nails, same(plan1.nails));
        expect(tester.getRect(find.byType(NailScene)), photoRect);
        expect(
          viewport.controller.value.storage,
          orderedEquals(photoTransform.storage),
        );
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(Dialog), findsNothing);
      }

      await tap('nail-plan-menu');
      await tap('nail-plan-rename');
      await tester.enterText(
        find.byKey(const ValueKey('nail-plan-name')),
        '单指玫瑰',
      );
      await _tapVisible(tester, find.widgetWithText(TextButton, '确定'));
      expect(find.text('单指玫瑰'), findsOneWidget);

      await tap('nail-plan-menu');
      await tap('nail-plan-delete');
      expect(find.byKey(const ValueKey('nail-plan-3')), findsNothing);
      expectPlan(2, plan2);
      await _tapVisible(tester, find.byTooltip('撤销'));
      await _until(
        tester,
        () => find.byKey(const ValueKey('nail-plan-3')).evaluate().isNotEmpty,
      );
      expect(find.text('单指玫瑰'), findsOneWidget);
      expectPlan(3, plan3);
      expect(
        viewport.controller.value.storage,
        orderedEquals(photoTransform.storage),
      );
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'single-finger polish follows just the tapped nail and its style',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 820);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _open(tester, library, twoNails: true);
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(String id) => _tapVisible(tester, key(id));
      final frame = key('polish-selection-frame');
      final hint = find.text('轻点照片中的一片指甲');
      final viewport = find.byType(PhotoViewport);
      final box = tester.getRect(viewport);
      final scale =
          applyBoxFit(
            BoxFit.contain,
            const Size(64, 96),
            box.size,
          ).destination.width /
          64;
      final first = box.center;
      final second = first + const Offset(21, 16) * scale;
      Future<void> pick(Offset p) async {
        await tester.tapAt(p);
        await tester.pumpAndSettle();
      }

      String activeStyle() => tester
          .widget<InlineStyleBrowser>(find.byType(InlineStyleBrowser))
          .selectedStyle
          .id;

      expect(frame, findsNothing);
      await _tapVisible(tester, find.text('单指'));
      expect(hint, findsOneWidget);
      expect(frame, findsNothing);
      await pick(first);
      expect(hint, findsNothing);
      expect(frame, findsOneWidget);
      expect(_scene(tester).outlines, isFalse);
      expect((tester.getCenter(frame) - first).distance, lessThan(.1));
      expect(
        frame,
        paints
          ..path(style: PaintingStyle.stroke, strokeWidth: 4)
          ..path(style: PaintingStyle.stroke, strokeWidth: 2),
      );
      await tap('inline-style-wine');
      await tap('inline-style-sage');
      expect(_scene(tester).styles[0]!.id, 'sage');
      expect(_scene(tester).styles[1]!.id, 'rose');
      await pick(second);
      expect(frame, findsOneWidget);
      expect((tester.getCenter(frame) - second).distance, lessThan(.1));
      expect(activeStyle(), 'rose');
      await _tapVisible(tester, find.byTooltip('撤销'));
      await _until(tester, () => _scene(tester).styles[0]!.id == 'wine');
      expect(_scene(tester).selectedId, 1);
      expect(activeStyle(), 'rose');
      await _tapVisible(tester, find.byTooltip('重做'));
      await _until(tester, () => _scene(tester).styles[0]!.id == 'sage');
      expect(activeStyle(), 'rose');

      final view = tester.widget<PhotoViewport>(viewport).controller;
      final normal = tester.getSize(frame);
      view.value = _viewAround(box.size.center(Offset.zero), .3, 1.2);
      await tester.pump();
      final transformed =
          box.topLeft +
          MatrixUtils.transformPoint(view.value, second - box.topLeft);
      expect((tester.getCenter(frame) - transformed).distance, lessThan(.1));
      expect(
        tester.getSize(frame).width - 8,
        closeTo((normal.width - 8) * 1.2, .1),
      );
      view.value = Matrix4.identity();
      await tester.pump();
      final hold = await tester.startGesture(
        tester.getCenter(key('hold-original-preview')),
      );
      await tester.pump();
      expect(frame, findsNothing);
      await hold.up();
      await tester.pumpAndSettle();
      expect(frame, findsOneWidget);
      await tap('compare-toggle');
      expect(frame, findsNothing);
      await tap('compare-toggle');
      expect(frame, findsOneWidget);
      await tap('nail-tool-finish');
      expect(frame, findsOneWidget);
      await tap('nail-large-view');
      expect(frame, findsOneWidget);
      await tap('nail-large-contour');
      expect(frame, findsNothing);
      await tap('nail-large-done');
      expect(frame, findsOneWidget);
      await _tapVisible(tester, find.text('整手'));
      expect(frame, findsNothing);
      await pick(first);
      expect(frame, findsOneWidget);
      await pick(first - Offset(0, 30 * scale));
      expect(frame, findsNothing);
      expect(_scene(tester).selectedId, isNull);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets('preview hides recognition marks and keeps manual edge review', (
    tester,
  ) async {
    await _open(
      tester,
      library,
      twoNails: true,
      edgeReview: const {0: NailEdgeReviewReason.photoEdge},
    );
    final nail = _scene(tester).nails.first;
    final contourPoint = find.byKey(const ValueKey('contour-point-0'));
    final confirm = find.byKey(const ValueKey('nail-edge-confirm'));
    expect(find.textContaining('识别到'), findsNothing);
    expect(find.textContaining('甲缘待确认'), findsNothing);
    expect(find.textContaining(nail.label), findsNothing);
    expect(find.text('0.1s'), findsNothing);
    expect(_scene(tester).outlines, isFalse);

    await tester.tap(find.byType(NailScene));
    await tester.pumpAndSettle();
    expect(_scene(tester).selectedId, nail.id);
    expect(_scene(tester).outlines, isFalse);
    expect(contourPoint, findsNothing);
    expect(confirm, findsNothing);

    Future<void> openRefine() async {
      final adjust = find.byTooltip('微调甲面');
      await tester.ensureVisible(adjust);
      await tester.pumpAndSettle();
      await tester.tap(adjust);
      await tester.pumpAndSettle();
      final refine = find.byKey(const ValueKey('refine-nail-contour'));
      await tester.ensureVisible(refine);
      await tester.pumpAndSettle();
      await tester.tap(refine);
      await tester.pumpAndSettle();
    }

    await openRefine();
    expect(find.textContaining(nail.label), findsNothing);
    expect(contourPoint, findsOneWidget);
    expect(confirm, findsOneWidget);
    await tester.tap(find.byTooltip('放大修边'));
    await tester.pumpAndSettle();
    final viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
    expect(viewport.controller.value.getMaxScaleOnAxis(), greaterThan(1.4));

    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(contourPoint, findsNothing);
    expect(_scene(tester).outlines, isFalse);
    expect(_scene(tester).nails.first, same(nail));
    expect(viewport.controller.value.getMaxScaleOnAxis(), 1);

    await tester.tap(find.byTooltip('撤销'));
    await _until(
      tester,
      () => !tester
          .widget<AbsorbPointer>(
            find.byKey(const ValueKey('editor-operation-lock')),
          )
          .absorbing,
    );
    await openRefine();
    expect(confirm, findsOneWidget);
    await _close(tester);
  });

  testWidgets('polish shapes follow each plan and leave the real edge intact', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _open(tester, library, twoNails: true, textScale: 1.3);
    Future<void> tap(String name) =>
        _tapVisible(tester, find.byKey(ValueKey(name)));
    final originals = _scene(tester).nails;
    final bounds = tester.getRect(find.byType(NailScene));
    await tap('nail-tool-shape');
    for (final shape in PolishShape.values) {
      expect(find.text(shape.label), findsOneWidget);
    }
    await tap('polish-shape-square');
    expect(_scene(tester).shapes, {
      0: PolishShape.square,
      1: PolishShape.square,
    });
    expect(find.text('拉长').hitTestable(), findsOneWidget);
    expect(find.text('缩短').hitTestable(), findsOneWidget);
    await tap('polish-length-plus');
    expect(_scene(tester).shapeLengths, {0: .49, 1: .49});
    await tester.tapAt(bounds.center);
    await tester.pumpAndSettle();
    await tap('polish-length-minus');
    expect(_scene(tester).shapeLengths, {0: .44, 1: .49});
    expect(_scene(tester).shapes.values.toSet(), {PolishShape.square});
    await _tapVisible(tester, find.byTooltip('撤销'));
    await _until(tester, () => _scene(tester).shapeLengths[0] == .49);
    await _tapVisible(tester, find.byTooltip('重做'));
    await _until(tester, () => _scene(tester).shapeLengths[0] == .44);
    await _tapVisible(tester, find.text('整手'));
    await tester.pumpAndSettle();
    await tap('polish-length-plus');
    expect(_scene(tester).shapeLengths, {0: .49, 1: .54});
    await tap('polish-length-minus');
    expect(_scene(tester).shapeLengths, {0: .44, 1: .49});
    await tap('polish-shape-almond');
    expect(_scene(tester).shapes, {
      0: PolishShape.almond,
      1: PolishShape.almond,
    });
    expect(tester.getRect(find.byType(NailScene)), bounds);
    await tap('nail-plan-add');
    await tester.tapAt(bounds.center);
    await tester.pumpAndSettle();
    await tap('polish-shape-ballerina');
    expect(_scene(tester).shapes, {
      0: PolishShape.ballerina,
      1: PolishShape.almond,
    });
    await _tapVisible(tester, find.byTooltip('撤销'));
    await _until(tester, () => _scene(tester).shapes[0] == PolishShape.almond);
    await _tapVisible(tester, find.byTooltip('重做'));
    await _until(
      tester,
      () => _scene(tester).shapes[0] == PolishShape.ballerina,
    );
    await tap('nail-tool-edges');
    expect(_scene(tester).shapes[0], PolishShape.ballerina);
    expect(_scene(tester).shapeLengths, {0: .44, 1: .49});
    await tap('nail-tool-shape');
    expect(_scene(tester).shapes[0], PolishShape.ballerina);
    await tap('nail-plan-1');
    expect(_scene(tester).shapes[0], PolishShape.almond);
    await tap('nail-plan-2');
    expect(_scene(tester).shapes[0], PolishShape.ballerina);
    await tap('nail-tool-pressOn');
    expect(find.byKey(const ValueKey('nail-tool-shape')), findsNothing);
    expect(_scene(tester).shapes, isEmpty);
    await tap('nail-tool-styles');
    await tap('nail-tool-shape');
    expect(_scene(tester).shapes[0], PolishShape.ballerina);
    await tap('polish-shape-natural');
    expect(_scene(tester).shapes, isEmpty);
    expect(_scene(tester).nails, originals);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('tip selection and profile survive refit, edge mode and undo', (
    tester,
  ) async {
    final seed = _analysis().nails.first;
    await _open(
      tester,
      library,
      twoNails: true,
      refit: (n) async => seed.copyWith(
        center: n.center + const Offset(1, 1),
        width: 24,
        height: 39,
        angle: .23,
      ),
    );
    Future<void> tap(String name) =>
        _tapVisible(tester, find.byKey(ValueKey(name)));
    Future<void> pick(double x, double y) async {
      final viewport = tester.getRect(find.byType(PhotoViewport));
      final size = applyBoxFit(
        BoxFit.contain,
        const Size(64, 96),
        viewport.size,
      ).destination;
      await tester.tapAt(
        viewport.center +
            Offset((x - 32) * size.width / 64, (y - 48) * size.height / 96),
      );
      await tester.pumpAndSettle();
    }

    await tap('nail-tool-shape');
    await tap('polish-shape-square');
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('polish-length-slider')),
    );
    slider.onChangeStart!(slider.value);
    for (final value in [.55, .69, .95]) {
      slider.onChanged!(value);
      await tester.pump();
    }
    slider.onChangeEnd!(.95);
    expect(_scene(tester).shapeLengths, {0: .95, 1: .95});
    await _tapVisible(tester, find.byTooltip('撤销'));
    await _until(tester, () => _scene(tester).shapeLengths[0] == .44);
    await _tapVisible(tester, find.byTooltip('重做'));
    await _until(tester, () => _scene(tester).shapeLengths[0] == .95);
    await pick(32, 16); // well outside the first measured mask
    expect(_scene(tester).selectedId, 0);
    final frame = find.byKey(const ValueKey('polish-selection-frame'));
    expect(frame, findsOneWidget);
    final beforeLength = tester.getSize(frame).height;
    await tap('polish-length-plus');
    expect(tester.getSize(frame).height, greaterThan(beforeLength));
    await tap('polish-length-minus');
    expect(tester.getSize(frame).height, closeTo(beforeLength, .01));
    await tap('nail-tool-edges');
    expect(frame, findsNothing);
    await pick(53, 43); // second virtual tip
    expect(_scene(tester).selectedId, 1);
    await pick(32, 16);
    expect(_scene(tester).selectedId, 0);
    expect(find.byKey(const ValueKey('nail-adjust-甲面长度')), findsOneWidget);
    expect(find.byKey(const ValueKey('polish-length-slider')), findsNothing);
    double tipY() {
      final scene = _scene(tester);
      final n = scene.nails.first;
      final profile = scene.renderer.profileFor(
        n,
        scene.shapes[0],
        length: scene.shapeLengths[0],
      )!;
      return n.center.dy + (profile.bed.top - .5 - profile.growth) * n.height;
    }

    final before = tipY();
    await tap('refit-nail');
    await _until(tester, () => _scene(tester).nails.first.polishBed != null);
    expect(_scene(tester).nails.first.maskWidth, greaterThan(seed.maskWidth));
    expect(tipY(), closeTo(before, 1e-6));
    expect(_scene(tester).shapes[0], PolishShape.square);
    expect(_scene(tester).shapeLengths[0], .95);
    await pick(53, 64);
    expect(_scene(tester).selectedId, 1);
    await tap('nail-tool-shape');
    await tap('polish-length-minus');
    expect(_scene(tester).shapeLengths, {0: .95, 1: .90});
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets(
    'an empty corner of a front mask does not intercept the nail under it',
    (tester) async {
      final photo = _analysis(twoNails: true);
      final front = photo.nails.last.copyWith(center: const Offset(39.8, 61));
      final center = photo.nails.first.center;
      expect(front.contains(center), isTrue);
      expect(front.covers(center), isFalse);
      photo.nails[1] = front;
      await _open(tester, library, analysis: photo);
      await tester.tapAt(tester.getCenter(find.byType(PhotoViewport)));
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedId, 0);
      await _close(tester);
    },
  );

  testWidgets('coat slider updates whole hand and one nail, with undo', (
    tester,
  ) async {
    await _open(tester, library, twoNails: true);
    await _tapVisible(tester, find.byKey(const ValueKey('nail-tool-finish')));
    final coat = find.byKey(const ValueKey('nail-coat-amount'));
    await tester.ensureVisible(coat);
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(coat).value, defaultNailCoatAmount);
    final track = tester.getRect(coat);
    await tester.tapAt(Offset(track.left + track.width * .24, track.center.dy));
    await tester.pump();
    final thin = tester.widget<Slider>(coat).value;
    expect(thin, lessThan(defaultNailCoatAmount));
    expect(_scene(tester).coatAmounts, {0: thin, 1: thin});

    await tester.tapAt(tester.getCenter(find.byType(NailScene)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '单指')).selected,
      isTrue,
    );
    await tester.tapAt(Offset(track.left + track.width * .76, track.center.dy));
    await tester.pump();
    final thick = tester.widget<Slider>(coat).value;
    expect(thick, greaterThan(defaultNailCoatAmount));
    expect(_scene(tester).coatAmounts, {0: thick, 1: thin});

    await tester.tap(find.byTooltip('撤销'));
    await _until(tester, () => _scene(tester).coatAmounts[0] == thin);
    expect(_scene(tester).coatAmounts, {0: thin, 1: thin});
    expect(tester.widget<Slider>(coat).value, thin);
    await _close(tester);
  });

  testWidgets(
    'inline style choice keeps photo visible on narrow and short screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _open(tester, library, textScale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.byType(InlineStyleBrowser), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('inline-style-wine')),
      );
      await tester.tap(find.byKey(const ValueKey('inline-style-wine')));
      await _until(
        tester,
        () => _scene(tester).styles.values.every((s) => s.id == 'wine'),
      );
      expect(tester.getSize(find.byType(NailScene)).height, greaterThan(100));
      expect(find.byType(BottomSheet), findsNothing);

      final scene = find.byType(NailScene);
      final photoBeforePlans = tester.getRect(scene);
      final addPlan = find.byKey(const ValueKey('nail-plan-add'));
      for (var i = 0; i < 5; i++) {
        await _tapVisible(tester, addPlan);
      }
      expect(
        find.byKey(const ValueKey('nail-plan-6')).hitTestable(),
        findsOneWidget,
      );
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-1')));
      expect(tester.getRect(scene), photoBeforePlans);
      await _tapVisible(tester, find.byKey(const ValueKey('nail-tool-finish')));
      expect(tester.getRect(scene), photoBeforePlans);
      final coat = find.byKey(const ValueKey('nail-coat-amount'));
      await tester.ensureVisible(coat);
      await tester.pumpAndSettle();
      final photoBeforeAdjustment = tester.getRect(find.byType(NailScene));
      await tester.tapAt(tester.getCenter(coat) + const Offset(-45, 0));
      await tester.pump();
      expect(
        tester.widget<Slider>(coat).value,
        lessThan(defaultNailCoatAmount),
      );
      expect(tester.getRect(find.byType(NailScene)), photoBeforeAdjustment);
      expect(
        photoBeforeAdjustment.overlaps(Offset.zero & tester.view.physicalSize),
        isTrue,
      );

      tester.view.physicalSize = const Size(640, 320);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('editor-compact-scroll')),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(NailScene)).height, greaterThan(100));
      final landscapePhoto = tester.getRect(scene);
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-6')));
      await _tapVisible(tester, find.byKey(const ValueKey('nail-tool-styles')));
      expect(tester.getRect(scene), landscapePhoto);
      await tester.ensureVisible(
        find.byKey(const ValueKey('inline-style-rose')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('inline-style-rose')));
      await _until(
        tester,
        () => _scene(tester).styles.values.every((s) => s.id == 'rose'),
      );
      final photoRect = tester.getRect(find.byType(NailScene));
      expect(
        photoRect.overlaps(Offset.zero & tester.view.physicalSize),
        isTrue,
      );
      expect(find.byType(BottomSheet), findsNothing);
      await _close(tester);
    },
  );

  testWidgets(
    'dragged contour updates mask and undo restores the previous edge',
    (tester) async {
      await _open(tester, library);
      await tester.tapAt(tester.getCenter(find.byType(NailScene)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('微调甲面'));
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('refine-nail-contour')),
      );
      await tester.tap(find.byTooltip('放大修边'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('contour-point-2')), findsOneWidget);
      final before = List<int>.from(_scene(tester).nails.single.maskRgba);
      await tester.drag(
        find.byKey(const ValueKey('contour-point-2')),
        const Offset(45, 0),
      );
      await _until(
        tester,
        () => !_same(before, _scene(tester).nails.single.maskRgba),
      );
      await tester.tap(find.byTooltip('撤销'));
      await _until(
        tester,
        () => _same(before, _scene(tester).nails.single.maskRgba),
      );
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'rotated preview keeps photo coordinates and contour handles follow the finger',
    (tester) async {
      await _open(tester, library);
      final original = _scene(tester).nails.single;
      var viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
      var rect = tester.getRect(find.byType(PhotoViewport));
      viewport.controller.value = _viewAround(
        rect.size.center(Offset.zero),
        .6,
        1.4,
      );
      await tester.pump();
      final displayed = MatrixUtils.transformPoint(
        viewport.controller.value,
        rect.size.center(Offset.zero),
      );
      await tester.tapAt(rect.topLeft + displayed);
      await tester.pumpAndSettle();
      expect(_scene(tester).selectedId, original.id);
      expect(_scene(tester).nails.single.center, original.center);
      expect(_scene(tester).nails.single.angle, original.angle);
      expect(
        _scene(tester).nails.single.maskRgba,
        orderedEquals(original.maskRgba),
      );

      await tester.tap(find.byTooltip('微调甲面'));
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('refine-nail-contour')),
      );
      viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
      rect = tester.getRect(find.byType(PhotoViewport));
      viewport.controller.value = _viewAround(
        rect.size.center(Offset.zero),
        math.pi / 2,
        1.2,
      );
      await tester.pump();
      final point = find.byKey(const ValueKey('contour-point-2'));
      final beforePosition = tester.getCenter(point);
      final beforeMask = List<int>.of(_scene(tester).nails.single.maskRgba);
      final view = viewport.controller.value.clone();
      await tester.drag(point, const Offset(-60, 0));
      await _until(
        tester,
        () => !_same(beforeMask, _scene(tester).nails.single.maskRgba),
      );
      final movement = tester.getCenter(point) - beforePosition;
      expect(movement.dx, lessThan(-10));
      expect(movement.dy.abs(), lessThan(2));
      expect(viewport.controller.value.storage, orderedEquals(view.storage));
      await tester.tap(find.byTooltip('撤销'));
      await _until(
        tester,
        () => _same(beforeMask, _scene(tester).nails.single.maskRgba),
      );
      expect(viewport.controller.value.storage, orderedEquals(view.storage));
      await tester.tap(find.byKey(const ValueKey('reset-photo-view')));
      await tester.pump();
      expect(
        viewport.controller.value.storage,
        orderedEquals(Matrix4.identity().storage),
      );
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'supplementing and deleting a nail shares photo geometry across plans',
    (tester) async {
      await _open(tester, library);
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-add')));
      await _tapVisible(tester, find.byKey(const ValueKey('nail-tool-edges')));
      await _tapVisible(tester, find.widgetWithText(TextButton, '补选'));
      final viewport = tester.widget<PhotoViewport>(find.byType(PhotoViewport));
      final rect = tester.getRect(find.byType(PhotoViewport));
      viewport.controller.value = _viewAround(
        rect.size.center(Offset.zero),
        .8,
        1.3,
      );
      await tester.pump();
      final fitted = applyBoxFit(
        BoxFit.contain,
        const Size(64, 96),
        rect.size,
      ).destination;
      final origin = Offset(
        (rect.width - fitted.width) / 2,
        (rect.height - fitted.height) / 2,
      );
      const photoPoint = Offset(22, 38);
      final displayed = MatrixUtils.transformPoint(
        viewport.controller.value,
        origin + photoPoint * (fitted.width / 64),
      );
      await tester.tapAt(rect.topLeft + displayed);
      await _until(tester, () => _scene(tester).nails.length == 2);
      final added = _scene(tester).nails.last;
      expect(added.center.dx, closeTo(photoPoint.dx, .001));
      expect(added.center.dy, closeTo(photoPoint.dy, .001));
      expect(added.isManual, isTrue);
      expect(_scene(tester).nails.first.center, const Offset(32, 48));
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-1')));
      expect(_scene(tester).nails.last, same(added));
      expect(_scene(tester).styles[added.id], isNotNull);
      await _tapVisible(tester, find.widgetWithText(TextButton, '删除'));
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-2')));
      expect(_scene(tester).nails, hasLength(1));
      expect(_scene(tester).styles, isNot(contains(added.id)));
      await _tapVisible(tester, find.byTooltip('撤销'));
      await _until(tester, () => _scene(tester).nails.length == 2);
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-2')));
      expect(_scene(tester).nails.last, same(added));
      expect(_scene(tester).styles[added.id], isNotNull);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'deleting an imported DIY style replaces it in all same-photo plans',
    (tester) async {
      final source = File('${temporary.path}/user-photo.png');
      final motif = img.Image(width: 16, height: 24);
      img.fill(motif, color: img.ColorRgb8(96, 72, 176));
      img.fillRect(
        motif,
        x1: 3,
        y1: 5,
        x2: 13,
        y2: 15,
        color: img.ColorRgb8(245, 201, 94),
      );
      await tester.runAsync(() => source.writeAsBytes(img.encodePng(motif)));
      await _open(tester, library, pickImage: () async => source.path);
      await tester.tap(find.byKey(const ValueKey('create-diy-style')));
      await tester.pumpAndSettle();
      expect(find.byType(DiyStudioPage), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('diy-style-name')),
        '我的图片款',
      );
      await tester.tap(find.byKey(const ValueKey('diy-import-image')));
      await _until(
        tester,
        () =>
            find
                .byKey(const ValueKey('diy-layer-scale'))
                .evaluate()
                .isNotEmpty &&
            tester
                    .widget<TextButton>(find.byKey(const ValueKey('diy-save')))
                    .onPressed !=
                null,
      );
      await tester.tap(find.byKey(const ValueKey('diy-save')));
      await _until(
        tester,
        () =>
            find.byType(DiyStudioPage).evaluate().isEmpty &&
            find.byType(NailScene).evaluate().isNotEmpty &&
            _scene(tester).styles.values.every((s) => s.isCustom),
      );
      final style = _scene(tester).styles.values.single;
      expect(style.texturePath, isNotNull);
      expect(
        await tester.runAsync(() => File(style.texturePath!).exists()),
        isTrue,
      );
      expect(find.byType(BottomSheet), findsNothing);
      for (var i = 0; i < 2; i++) {
        await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-add')));
      }
      await _tapVisible(tester, find.byKey(const ValueKey('nail-plan-1')));
      await _tapVisible(
        tester,
        find.byKey(ValueKey('custom-style-menu-${style.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除款式'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '删除'));
      await _until(
        tester,
        () => _scene(tester).styles.values.every((s) => !s.isCustom),
      );
      for (final id in [2, 3]) {
        await _tapVisible(tester, find.byKey(ValueKey('nail-plan-$id')));
        expect(_scene(tester).styles.values, everyElement(isNot(same(style))));
        expect(_scene(tester).styles.values.every((s) => !s.isCustom), isTrue);
      }
      expect((await tester.runAsync(library.load))!, isEmpty);
      expect(await tester.runAsync(source.exists), isTrue);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets(
    'first fit guides real rotation, refit and contour gestures only once',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final guides = GuidePreferences(directory: () async => temporary);
      await tester.runAsync(guides.load);
      final spotlight = find.byKey(const ValueKey('practice-spotlight'));
      final steps = <String>{};
      Future<void> nextStep() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 850));
        await tester.pumpAndSettle();
        expect(spotlight, findsOneWidget);
        expect(find.byKey(const ValueKey('first-use-tip')), findsNothing);
        final overlay = tester.widget<PracticeSpotlight>(
          find.byType(PracticeSpotlight),
        );
        expect(overlay.step.flow, GuidePractice.nailFit);
        expect(steps.add(overlay.step.id), isTrue, reason: overlay.step.id);
        expect(guides.shouldPractice(GuidePractice.nailFit), isTrue);
      }

      var refits = 0;
      await _open(
        tester,
        library,
        guides: guides,
        refit: (current) async {
          refits++;
          return current.copyWith(width: 18, height: 27, angle: -.36);
        },
      );
      await nextStep();
      await tester.tap(find.byKey(const ValueKey('nail-tool-edges')));
      await nextStep();
      await tester.tapAt(tester.getCenter(find.byType(NailScene)));
      await nextStep();
      expect(_scene(tester).selectedId, 0);
      // The guide itself must scroll the slider and the refit button into
      // view. Calling ensureVisible or the slider callback would mask bugs.
      final rotation = find.byKey(const ValueKey('nail-adjust-旋转'));
      expect(rotation.hitTestable(), findsOneWidget);
      await tester.drag(rotation, const Offset(32, 0));
      await nextStep();
      final angle = _scene(tester).nails.single.angle;
      expect(angle, greaterThan(0));
      final refit = find.byKey(const ValueKey('refit-nail'));
      expect(refit.hitTestable(), findsOneWidget);
      await tester.tap(refit);
      final point = find.byKey(const ValueKey('contour-point-2'));
      await _until(tester, () => point.evaluate().isNotEmpty);
      await nextStep();
      expect(refits, 1);
      final fitted = _scene(tester).nails.single;
      expect(fitted.angle, angle);
      expect(point.hitTestable(), findsOneWidget);
      await tester.drag(point, const Offset(-26, 0));
      await nextStep();
      expect(
        _same(fitted.maskRgba, _scene(tester).nails.single.maskRgba),
        isFalse,
      );
      await tester.tap(find.widgetWithText(TextButton, '完成'));
      await tester.pumpAndSettle();
      expect(spotlight, findsNothing);
      expect(_scene(tester).outlines, isFalse);
      expect(guides.shouldPractice(GuidePractice.nailFit), isFalse);
      await _close(tester);

      await _flushGuides(tester, guides);
      final reopened = GuidePreferences(directory: () async => temporary);
      await tester.runAsync(reopened.load);
      await _open(tester, library, guides: reopened);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(spotlight, findsNothing);
      expect(find.byKey(const ValueKey('first-use-tip')), findsNothing);
      expect(tester.takeException(), isNull);
      await _close(tester);
    },
  );

  testWidgets('skipping nail practice preserves the nail and makeup guides', (
    tester,
  ) async {
    final guides = GuidePreferences(directory: () async => temporary);
    await tester.runAsync(guides.load);
    await _open(tester, library, guides: guides);
    final initial = _scene(tester).nails.single;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-skip')));
    await tester.pumpAndSettle();
    expect(guides.shouldPractice(GuidePractice.nailFit), isFalse);
    expect(guides.shouldPractice(GuidePractice.makeupDetail), isTrue);
    await tester.tap(find.byKey(const ValueKey('nail-tool-edges')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('practice-spotlight')), findsNothing);
    expect(find.byKey(const ValueKey('first-use-tip')), findsNothing);
    expect(_scene(tester).nails.single, same(initial));
    await _close(tester);
    await _flushGuides(tester, guides);
  });

  testWidgets(
    'refitting keeps the user rotation and undo restores the prior mask',
    (tester) async {
      var calls = 0;
      await _open(
        tester,
        library,
        refit: (current) async {
          calls++;
          expect(current.angle, 1.17);
          final candidate = NailRegion.manual(
            90,
            current.center,
            64,
          ).copyWith(width: 18, height: 27, angle: -.36);
          return NailRegion(
            id: candidate.id,
            label: '局部贴合',
            center: candidate.center,
            width: candidate.width,
            height: candidate.height,
            angle: candidate.angle,
            maskRgba: candidate.maskRgba,
            isManual: true,
          );
        },
      );
      await tester.tapAt(tester.getCenter(find.byType(NailScene)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('微调甲面'));
      await tester.pumpAndSettle();
      final rotation = tester.widget<Slider>(
        find.byKey(const ValueKey('nail-adjust-旋转')),
      );
      rotation.onChangeStart?.call(rotation.value);
      rotation.onChanged!(1.17);
      await tester.pump();
      final previous = _scene(tester).nails.single;
      final previousMask = List<int>.of(previous.maskRgba);
      await _tapVisible(tester, find.byKey(const ValueKey('refit-nail')));
      await _until(
        tester,
        () =>
            calls == 1 &&
            _scene(tester).nails.single.angle == 1.17 &&
            !_same(previousMask, _scene(tester).nails.single.maskRgba) &&
            tester
                    .widget<IconButton>(
                      find.byWidgetPredicate(
                        (widget) =>
                            widget is IconButton && widget.tooltip == '撤销',
                      ),
                    )
                    .onPressed !=
                null,
      );
      final fitted = _scene(tester).nails.single;
      expect(fitted.angle, 1.17);
      expect(fitted.center, previous.center);
      expect(fitted.id, previous.id);
      await tester.tap(find.byTooltip('撤销'));
      await _until(
        tester,
        () => _same(previousMask, _scene(tester).nails.single.maskRgba),
      );
      expect(_scene(tester).nails.single.angle, 1.17);
      await _close(tester);
    },
  );

  testWidgets(
    'failed refitting leaves the existing rotation and contour intact',
    (tester) async {
      var calls = 0;
      await _open(
        tester,
        library,
        refit: (current) async {
          calls++;
          return NailRegion.manual(current.id, current.center, 64);
        },
      );
      await tester.tapAt(tester.getCenter(find.byType(NailScene)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('微调甲面'));
      await tester.pumpAndSettle();
      tester
          .widget<Slider>(find.byKey(const ValueKey('nail-adjust-旋转')))
          .onChanged!(-2.3);
      await tester.pump();
      final previous = _scene(tester).nails.single;
      final mask = List<int>.of(previous.maskRgba);
      await _tapVisible(tester, find.byKey(const ValueKey('refit-nail')));
      await _until(tester, () => calls == 1);
      await _ticks(tester, 4);
      expect(_scene(tester).nails.single.angle, -2.3);
      expect(_scene(tester).nails.single.maskRgba, orderedEquals(mask));
      expect(find.textContaining('已保留当前角度和轮廓'), findsOneWidget);
      await _close(tester);
    },
  );
}

AnalysisResult _analysis({
  bool twoNails = false,
  Map<int, NailEdgeReviewReason> edgeReview = const {},
}) {
  final photo = img.Image(width: 64, height: 96);
  img.fill(photo, color: img.ColorRgb8(219, 175, 150));
  return AnalysisResult(
    pngBytes: img.encodePng(photo),
    width: 64,
    height: 96,
    nails: [
      NailRegion(
        id: 0,
        label: '左手拇指',
        center: const Offset(32, 48),
        width: 22,
        height: 34,
        angle: 0,
        maskRgba: NailRegion.manual(0, const Offset(32, 48), 64).maskRgba,
      ),
      if (twoNails)
        NailRegion.manual(
          1,
          const Offset(53, 64),
          64,
        ).copyWith(width: 16, height: 27),
    ],
    elapsed: const Duration(milliseconds: 50),
    handAvailable: false,
    edgeReviewById: edgeReview,
  );
}

Future<void> _open(
  WidgetTester tester,
  DiyLibrary library, {
  NailPractice? practice,
  double textScale = 1,
  bool twoNails = false,
  AnalysisResult? analysis,
  Map<int, NailEdgeReviewReason> edgeReview = const {},
  Future<String?> Function()? pickImage,
  Future<NailRegion> Function(NailRegion current)? refit,
  GuidePreferences? guides,
}) async {
  final app = MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: EditorPage(
      analysis:
          analysis ?? _analysis(twoNails: twoNails, edgeReview: edgeReview),
      practice: practice,
      library: library,
      diyImagePicker: pickImage,
      refitNail: refit,
    ),
  );
  await tester.pumpWidget(
    guides == null ? app : GuideScope(store: guides, child: app),
  );
  await _until(tester, () => find.byType(NailScene).evaluate().isNotEmpty);
  await _ticks(tester, 3);
}

Future<void> _flushGuides(WidgetTester tester, GuidePreferences guides) async {
  // The editor starts these writes on the binding's clock. Pump its
  // microtasks between the real file operations as we do for mask uploads.
  var done = false;
  guides.flushed.then((_) => done = true);
  await _until(tester, () => done);
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

NailScene _scene(WidgetTester tester) =>
    tester.widget<NailScene>(find.byType(NailScene));
Matrix4 _viewAround(Offset center, double rotation, double scale) =>
    Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..rotateZ(rotation)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
bool _same(List<int> a, List<int> b) =>
    a.length == b.length &&
    Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);

Future<void> _ticks(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump(const Duration(milliseconds: 15));
  }
}

Future<void> _until(WidgetTester tester, bool Function() predicate) async {
  for (var i = 0; i < 160; i++) {
    if (predicate()) return;
    await _ticks(tester, 1);
  }
  debugPrint(
    tester.allWidgets
        .whereType<Text>()
        .map((w) => w.data)
        .whereType<String>()
        .join(' | '),
  );
  expect(
    predicate(),
    isTrue,
    reason: 'Editor did not reach the expected state',
  );
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await _ticks(tester, 2);
}
