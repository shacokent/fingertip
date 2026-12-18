import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/app_guide.dart';
import 'package:offline_nail_demo/screens/lash_studio_page.dart';
import 'package:offline_nail_demo/services/guide_preferences.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_stage.dart';
import 'package:offline_nail_demo/widgets/practice_spotlight.dart';

Finder _key(String name) => find.byKey(ValueKey(name));
const _flow = GuidePractice.lashDetail;

Future<GuidePreferences> _open(WidgetTester t, {bool empty = false}) async {
  t.view.physicalSize = const Size(375, 760);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final store = GuidePreferences(
    directory: () async => throw const FileSystemException(),
  );
  await store.load();
  store.claim(GuideTopic.lashDetail);
  final recorder = ui.PictureRecorder();
  Canvas(recorder);
  final picture = recorder.endRecording();
  const eye = [
    Offset(.25, .4),
    Offset(.31, .38),
    Offset(.38, .4),
    Offset(.31, .42),
  ];
  final photo = MakeupPhoto(picture.toImageSync(480, 640), {
    'eyeA': eye,
    'eyeB': [for (final point in eye) point + const Offset(.36, 0)],
    'outline': const [Offset(.1, .4), Offset(.5, .8), Offset(.9, .4)],
  });
  picture.dispose();
  addTearDown(photo.dispose);
  await t.pumpWidget(
    GuideScope(
      store: store,
      child: MaterialApp(
        home: LashStudioPage(
          photo: photo,
          design: empty
              ? const MakeupDesign()
              : const MakeupDesign().setLayer(
                  MakeupPart.lashes,
                  const MakeupLayer(color: Colors.black, amount: .75),
                ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return store;
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'guide follows the active eye and advances only on actual movement',
    (t) async {
      final store = await _open(t);
      final view = find.byType(LashStage);
      LashStage stage() => t.widget<LashStage>(view);
      final initial = stage().design;
      expect(_key('practice-lash-move'), findsOneWidget);
      await _tap(t, 'lash-right');
      expect(find.text('对齐右眼睫毛'), findsOneWidget);
      await t.tap(view);
      await t.pumpAndSettle();
      expect(_key('practice-lash-move'), findsOneWidget);
      expect(stage().design, same(initial));
      await t.timedDrag(
        view,
        const Offset(14, -7),
        const Duration(milliseconds: 280),
      );
      await t.pumpAndSettle();
      expect(_key('practice-lash-curve'), findsOneWidget);
      await _tap(t, 'lash-curve');
      expect(_key('practice-lash-pin'), findsOneWidget);
      final step = t
          .widget<PracticeSpotlight>(find.byType(PracticeSpotlight))
          .step;
      final box = t.renderObject<RenderBox>(view);
      final size = box.size;
      final frame = eyeFrame(stage().photo, size, true);
      final roots = makeupPoints(
        stage().photo,
        stage().design,
        MakeupPart.lashes,
      );
      final pin =
          frame.topLeft +
          Offset(
            frame.width * roots[7].dx,
            frame.height * roots[7].dy + (size.height * .16).clamp(26.0, 52.0),
          );
      expect(step.focusRect!(box)!.contains(pin), isTrue);
      final finger = await t.startGesture(box.localToGlobal(pin));
      await finger.moveBy(const Offset(0, 10));
      await t.pump();
      await finger.moveBy(const Offset(0, 5));
      await t.pump();
      expect(store.shouldPractice(_flow), isTrue);
      expect(_key('practice-spotlight'), findsNothing);
      await finger.up();
      await t.pumpAndSettle();
      final edited = makeupPoints(
        stage().photo,
        stage().design,
        MakeupPart.lashes,
      );
      expect(edited[7].dy, greaterThan(roots[7].dy));
      expect(
        edited.take(5),
        makeupPoints(stage().photo, initial, MakeupPart.lashes).take(5),
      );
      expect(store.shouldPractice(_flow), isFalse);
      expect(find.byType(PracticeSpotlight), findsNothing);
    },
  );

  testWidgets('the cutout follows the chosen eye in a rotated pair', (t) async {
    await _open(t);
    await _tap(t, 'lash-pair');
    final view = find.byType(LashStage);
    LashStage stage() => t.widget<LashStage>(view);
    final size = t.getSize(view);
    final frame = lashPairFrame(stage().photo, size);
    final center = size.center(Offset.zero);
    stage().viewport.value = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..rotateZ(.42)
      ..scaleByDouble(1.14, 1.14, 1, 1)
      ..translateByDouble(-center.dx, -center.dy, 0, 1);
    await t.pumpAndSettle();
    final roots = makeupPoints(
      stage().photo,
      stage().design,
      MakeupPart.lashes,
    );
    Offset root(int i) => MatrixUtils.transformPoint(
      stage().viewport.value,
      frame.topLeft +
          Offset(frame.width * roots[i].dx, frame.height * roots[i].dy),
    );
    Rect focus() => t
        .widget<PracticeSpotlight>(find.byType(PracticeSpotlight))
        .step
        .focusRect!(t.renderObject<RenderBox>(view))!;
    expect(focus().contains(root(2)), isTrue);
    expect(focus().contains(root(7)), isFalse);
    await _tap(t, 'lash-right');
    expect(focus().contains(root(2)), isFalse);
    expect(focus().contains(root(7)), isTrue);
    expect(_key('practice-lash-move'), findsOneWidget);
    await _tap(t, 'practice-skip');
    expect(find.byType(PracticeSpotlight), findsNothing);
  });

  testWidgets(
    'unselected style waits, already aligned preserves the design, arrows finish',
    (t) async {
      final store = await _open(t, empty: true);
      expect(find.byType(PracticeSpotlight), findsNothing);
      await _tap(t, 'lash-style-1');
      await _tap(t, 'lash-tab-align');
      final stage = find.byType(LashStage);
      final before = t.widget<LashStage>(stage).design;
      await _tap(t, 'practice-action');
      expect(t.widget<LashStage>(stage).design, same(before));
      await _tap(t, 'lash-curve');
      await _tap(t, 'nudge-向上');
      expect(t.widget<LashStage>(stage).design, isNot(same(before)));
      expect(store.shouldPractice(_flow), isFalse);
      expect(t.takeException(), isNull);
    },
  );
}
