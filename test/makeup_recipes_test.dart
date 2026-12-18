import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/live_makeup_page.dart';
import 'package:offline_nail_demo/services/makeup_recipes.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';
import 'package:offline_nail_demo/widgets/makeup_focus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temporary;
  late File file;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('makeup_recipes_test_');
    file = File('${temporary.path}/recipes.json');
  });

  tearDown(() async => temporary.delete(recursive: true));

  test('legacy eye-only looks do not block other saved looks', () async {
    const oldLayers = {
      'eyeCorner': [0xff71483e, .6, 1],
      'doubleLid': [0xff8a5b54, .55, 0],
    };
    final raw = jsonEncode([
      {'id': 1, 'name': '旧单项', 'layers': oldLayers},
      {
        'id': 2,
        'name': '旧搭配',
        'layers': {
          ...oldLayers,
          'lipstick': [0xffbb6699, .87, 3],
          'liner': [0xff311919, .38, 1],
        },
      },
    ]);
    await file.writeAsString(raw);
    final library = MakeupRecipes(file: file);
    await library.load();
    expect(await file.readAsString(), raw);
    final saved = library.entries.single;
    expect(saved.id, 2);
    expect(saved.design.layer(MakeupPart.lipstick).style, 3);
    expect(saved.design.layer(MakeupPart.liner).amount, .38);
    await library.save('新搭配', MakeupLook.fresh.design);
    final updated = await file.readAsString();
    expect(updated, isNot(contains('doubleLid')));
    expect(updated, isNot(contains('eyeCorner')));
    final reopened = MakeupRecipes(file: file);
    await reopened.load();
    expect(reopened.entries.map((item) => item.label), ['新搭配', '旧搭配']);
  });

  for (final still in [false, true]) {
    testWidgets(
      'applied is first, looks are initially active (photo: $still)',
      (tester) async {
        MakeupPhoto? photo;
        if (still) {
          final recorder = ui.PictureRecorder();
          Canvas(recorder);
          final picture = recorder.endRecording();
          photo = MakeupPhoto(picture.toImageSync(80, 80), const {});
          picture.dispose();
          addTearDown(photo.dispose);
        }
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                height: 232,
                child: MakeupControls(
                  enabled: true,
                  photo: photo,
                  design: const MakeupDesign(),
                  recipe: null,
                  onChanged: (_, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        const tabs = ['已用', '妆造', '美睫', '眼妆', '唇妆', '底妆', '面部'];
        final dx = tabs.map((t) => tester.getCenter(find.text(t)).dx).toList();
        expect(dx, orderedEquals(dx.toList()..sort()));
        expect(find.text('眼形'), findsNothing);
        expect(find.text('清透日常'), findsOneWidget);
        await tester.tap(find.text('已用'));
        await tester.pumpAndSettle();
        expect(find.textContaining('还没有上妆'), findsOneWidget);
        await tester.tap(find.text('眼妆'));
        await tester.pumpAndSettle();
        for (final label in ['眼影', '眼线', '眉妆']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('detail focus centres offset lips with letterboxing and rotation', () {
    final face = MakeupFaceGeometry(const {
      'outline': [Offset(.12, .3), Offset(.32, .47), Offset(.52, .3)],
      'eyeA': [
        Offset(.19, .27),
        Offset(.24, .25),
        Offset(.29, .27),
        Offset(.24, .29),
      ],
      'eyeB': [
        Offset(.35, .27),
        Offset(.40, .25),
        Offset(.45, .27),
        Offset(.40, .29),
      ],
      'outerLips': [
        Offset(.27, .38),
        Offset(.32, .36),
        Offset(.37, .38),
        Offset(.32, .40),
      ],
    }, aspect: .75);
    const design = MakeupDesign();
    const bounds = Size(390, 400);
    final previous = Matrix4.rotationZ(.25);
    final view = MakeupFocus.forPart(
      MakeupPart.lipstick,
    ).transform(face, design, bounds, previous);
    expect(math.atan2(view.entry(1, 0), view.entry(0, 0)), closeTo(.25, 1e-6));
    expect(view.getMaxScaleOnAxis(), inInclusiveRange(1.01, 7.0));
    final points = makeupPoints(face, design, MakeupPart.lipstick);
    for (final point in points) {
      expect(
        (Offset.zero & bounds).contains(
          MatrixUtils.transformPoint(
            view,
            Offset(45 + 300 * point.dx, 400 * point.dy),
          ),
        ),
        isTrue,
      );
    }
    final center = MatrixUtils.transformPoint(view, const Offset(141, 152));
    expect((center - bounds.center(Offset.zero)).distance, lessThan(3));
    expect(MakeupFocus.forPart(MakeupPart.shadow), MakeupFocus.eyes);
    expect(MakeupFocus.forPart(MakeupPart.blush), MakeupFocus.face);
  });

  test('saved mixes carry pigments but never carry face adjustments', () async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder);
    final picture = recorder.endRecording();
    final photo = MakeupPhoto(await picture.toImage(100, 100), const {
      'outline': [
        Offset(.1, .5),
        Offset(.5, .1),
        Offset(.9, .5),
        Offset(.5, .9),
      ],
      'outerLips': [
        Offset(.3, .6),
        Offset(.5, .54),
        Offset(.7, .6),
        Offset(.5, .66),
      ],
    });
    picture.dispose();
    addTearDown(photo.dispose);

    const lips = MakeupPart.lipstick;
    const natural = MakeupDesign();
    final original = makeupPoints(photo, natural, lips);
    final edited = natural.setPoint(
      photo,
      lips,
      0,
      original.first + const Offset(.03, .01),
    );
    final adjusted = makeupPoints(photo, edited, lips);
    expect(adjusted, isNot(original));
    const custom = MakeupLayer(color: Color(0xffbb6699), style: 3, amount: .87);
    final mix = edited
        .replaceLayers(MakeupLook.fresh.atStrength(.43))
        .setLayer(lips, custom);
    final library = MakeupRecipes(file: file);
    final saved = await library.save('枫叶', mix);
    expect(makeupPoints(photo, saved.design, lips), original);
    final raw = (jsonDecode(await file.readAsString()) as List).single as Map;
    expect(raw.keys, unorderedEquals(['id', 'name', 'layers']));
    expect(raw['layers']['lipstick'], [0xffbb6699, .87, 3]);
    for (final value in (raw['layers'] as Map).values) {
      expect(value, allOf(hasLength(3), everyElement(isA<num>())));
    }
    final reopened = MakeupRecipes(file: file);
    await reopened.load();
    final recipe = reopened.entries.single;
    expect(recipe.label, '枫叶');
    expect(recipe.design.layer(lips).color, custom.color);
    expect(recipe.design.layer(lips).style, custom.style);
    expect(recipe.design.layer(lips).amount, custom.amount);
    final applied = edited.replaceLayers(recipe.atStrength(.5));
    expect(makeupPoints(photo, applied, lips), adjusted);
    expect(applied.layer(lips).amount, .435);
    expect(recipe.strengthIn(applied), .5);
    expect(recipe.atStrength(0).hasPigment, isFalse);
    expect(recipe.atStrength(1).layer(lips).amount, .87);
    expect(
      recipe.atStrength(1).layer(MakeupPart.foundation).amount,
      mix.layer(MakeupPart.foundation).amount,
    );
  });

  test(
    'local writes survive restarts and never overwrite an unreadable file',
    () async {
      final library = MakeupRecipes(file: file);
      await file.writeAsString('broken file');
      await expectLater(
        library.save('A', MakeupLook.fresh.design),
        throwsFormatException,
      );
      expect(await file.readAsString(), 'broken file');
      await file.delete();
      await Future.wait([
        library.save('A', MakeupLook.fresh.design),
        library.save('B', MakeupLook.rose.design),
      ]);
      await expectLater(
        library.save('  A ', MakeupLook.oat.design),
        throwsFormatException,
      );
      await expectLater(
        library.save('素颜', const MakeupDesign()),
        throwsFormatException,
      );
      expect(library.entries.map((item) => item.label), ['B', 'A']);
      await library.delete(library.entries.first.id!);
      final reopened = MakeupRecipes(file: file);
      await reopened.load();
      expect(reopened.entries.single.label, 'A');
    },
  );

  testWidgets('saves a mixed look, reapplies it, and removes only the copy', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var design = const MakeupDesign();
    MakeupRecipe? selected;
    final library = MakeupRecipes(file: file);
    await tester.runAsync(library.load);

    Widget controls(MakeupRecipes shelf) => MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, update) => SizedBox(
            height: 232,
            child: MakeupControls(
              design: design,
              recipe: selected,
              enabled: true,
              recipes: shelf,
              onChanged: (next, item) => update(() {
                design = next;
                selected = item;
              }),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(controls(library));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('清透日常');
    await tap('唇妆');
    await tap('红调');
    await tap('港红');
    await tap('缎光');
    expect(design.layer(MakeupPart.lipstick).style, 3);
    expect(
      design.layer(MakeupPart.lipstick).color,
      MakeupPart.lipstick.palette[26],
    );
    await tap('存妆容');
    await tester.enterText(find.byType(TextField), '我的港风');
    await tester.pump();
    await tap('保存');
    await _until(tester, () => selected?.id != null);
    expect(selected?.label, '我的港风');
    expect(find.text('我的港风'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final restarted = MakeupRecipes(file: file);
    design = const MakeupDesign();
    selected = null;
    await tester.pumpWidget(controls(restarted));
    expect(design.hasPigment, isFalse);
    await tester.tap(find.text('我的妆容'));
    await _until(tester, () => restarted.loaded);
    await tap('我的港风');
    expect(design.layer(MakeupPart.lipstick).style, 3);
    final strength = find.byKey(const ValueKey('makeup-look-strength'));
    for (final amount in [0.0, .25, 1.0]) {
      tester.widget<Slider>(strength).onChanged!(amount);
      await tester.pump();
      expect(
        design.layer(MakeupPart.lipstick).amount,
        closeTo(
          MakeupLook.fresh.design.layer(MakeupPart.lipstick).amount * amount,
          .00001,
        ),
      );
    }
    await tester.tap(find.byTooltip('删除「我的港风」'));
    await tester.pumpAndSettle();
    await tap('取消');
    expect(restarted.entries, isNotEmpty);
    await tester.tap(find.byTooltip('删除「我的港风」'));
    await tester.pumpAndSettle();
    await tap('删除');
    await _until(tester, () => restarted.entries.isEmpty);
    expect(design.layer(MakeupPart.lipstick).style, 3);
    expect(find.text('我的港风'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact live preview stays fixed while browsing or adjusting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LiveMakeupPage()));
    final controls = find.byType(MakeupControls);
    final area = tester.getRect(controls);
    for (final option in ['清透日常', '美睫', '眼妆', '唇妆', '红调', '港红', '妆造']) {
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      expect(tester.getRect(controls), area);
      expect(tester.takeException(), isNull);
    }
    tester.view.physicalSize = const Size(320, 420);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (done()) {
      await tester.pumpAndSettle();
      return;
    }
  }
  expect(done(), isTrue);
}
