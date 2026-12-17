import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/makeup_inspect_page.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Finder item(String id) => find.byKey(ValueKey('inspect-$id'));
  final image = item('photo');
  TransformationController camera(WidgetTester t) => t
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!;

  Future<MakeupPhoto> open(
    WidgetTester tester, {
    int focus = 0,
    double text = 1,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFFF9CDB6), BlendMode.src);
    final bounds = recorder.endRecording();
    const eye = [
      Offset(.44, .5),
      Offset(.46, .49),
      Offset(.49, .49),
      Offset(.51, .5),
      Offset(.49, .51),
      Offset(.46, .51),
    ];
    final photo = MakeupPhoto(bounds.toImageSync(480, 640), {
      // Deliberately supply the opposite order and an off-centre face.
      'eyeA': eye.map((p) => p + const Offset(.15, 0)).toList(),
      'eyeB': eye,
      'outline': const [
        Offset(.37, .42),
        Offset(.55, .33),
        Offset(.73, .42),
        Offset(.73, .64),
        Offset(.55, .72),
        Offset(.37, .64),
      ],
      'outerLips': const [
        Offset(.5, .61),
        Offset(.54, .6),
        Offset(.56, .6),
        Offset(.6, .61),
        Offset(.57, .62),
        Offset(.53, .62),
      ],
    });
    bounds.dispose();
    addTearDown(photo.dispose);
    final design = const MakeupDesign().setLayer(
      MakeupPart.lashes,
      const MakeupLayer(color: Colors.black, amount: .9, style: 2),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
          child: MakeupInspectPage(
            photo: photo,
            design: design,
            initialFocus: focus,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return photo;
  }

  Future<void> tap(WidgetTester t, String id) async {
    await t.ensureVisible(item(id));
    await t.tap(item(id));
    await t.pumpAndSettle();
  }

  testWidgets(
    'screen left is independent of native landmark order, and exit does not dispose photo',
    (tester) async {
      final photo = await open(tester, focus: 3);
      final center = tester.getCenter(image);
      final transform = camera(tester);
      expect(transform.value.entry(0, 0), greaterThan(7));
      expect(transform.toScene(center).dx / 390, closeTo(.475, .01));
      await tap(tester, 'focus-4');
      expect(transform.toScene(center).dx / 390, closeTo(.625, .01));
      await tap(tester, 'focus-2');
      expect(transform.toScene(center).dx / 390, closeTo(.55, .01));
      await tap(tester, 'focus-5');
      expect(transform.toScene(center).dy, greaterThan(center.dy + 35));
      await tap(tester, 'focus-0');
      expect(transform.value.entry(0, 0), 1);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(photo.image.debugDisposed, isFalse);
    },
  );

  testWidgets(
    'split follows pan, hold releases on pointer cancel and release',
    (tester) async {
      await open(tester, focus: 1);
      final original = item('original');
      final handle = item('divider');
      final hold = item('hold');
      final before = camera(tester).value.clone();
      await tap(tester, 'compare');
      final start = tester.getCenter(handle);
      await tester.drag(handle, const Offset(70, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, greaterThan(start.dx + 35));
      expect(camera(tester).value, before);
      await tester.dragFrom(start - const Offset(75, 0), const Offset(-30, 70));
      await tester.pumpAndSettle();
      expect(camera(tester).value, isNot(before));
      final overlay = find.descendant(
        of: original,
        matching: find.byType(Transform),
      );
      expect(
        tester.widget<Transform>(overlay.first).transform,
        camera(tester).value,
      );
      final down = await tester.startGesture(tester.getCenter(hold));
      await tester.pump();
      expect(handle, findsNothing);
      await down.cancel();
      await tester.pump();
      expect(handle, findsOneWidget);
      await tap(tester, 'compare');
      expect(original, findsNothing);
      final press = await tester.startGesture(tester.getCenter(hold));
      await tester.pump();
      expect(original, findsOneWidget);
      await press.moveTo(start);
      await press.up();
      await tester.pump();
      expect(original, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('single tap hides controls, double tap toggles, pinch zooms', (
    tester,
  ) async {
    await open(tester);
    final controller = camera(tester);
    final center = tester.getCenter(image);
    Future<void> doubleTap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
    }

    await doubleTap();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1));
    await doubleTap();
    expect(controller.value.getMaxScaleOnAxis(), 1);
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    expect(item('hold'), findsNothing);
    final a = await tester.startGesture(
      center - const Offset(30, 0),
      pointer: 10,
    );
    final b = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 11,
    );
    await a.moveBy(const Offset(-22, 0));
    await b.moveBy(const Offset(22, 0));
    await tester.pump();
    await a.moveBy(const Offset(-22, 0));
    await b.moveBy(const Offset(22, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.1));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    expect(item('hold'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'short portrait, landscape and larger labels retain the selected eye',
    (tester) async {
      await open(tester, focus: 4, text: 1.9, size: const Size(320, 568));
      expect(item('focus-4').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      expect(item('focus-4').hitTestable(), findsOneWidget);
      await tap(tester, 'compare');
      await tester.drag(item('divider'), const Offset(700, 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
