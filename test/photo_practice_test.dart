import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/screens/photo_makeup_page.dart';
import 'package:offline_nail_demo/services/guide_preferences.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';
import 'package:offline_nail_demo/widgets/practice_spotlight.dart';

List<List<double>> _oval(double x, double y, double w, double h) => [
  for (var i = 0; i < 12; i++)
    [x + w * math.cos(i * math.pi / 6), y + h * math.sin(i * math.pi / 6)],
];

void main() {
  testWidgets(
    'photo spotlight follows a real lip edit through release and Done',
    (tester) async {
      const beauty = MethodChannel('yuying/beauty');
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final root = Directory.systemTemp.createTempSync('makeup_guide_');
      final file = File('${root.path}/input.png')
        ..writeAsBytesSync(img.encodePng(img.Image(width: 240, height: 320)));
      final channels = tester.binding.defaultBinaryMessenger;
      channels.setMockMethodCallHandler(paths, (_) async => root.path);
      channels.setMockMethodCallHandler(beauty, (call) async {
        expect(call.method, 'analyzeImage');
        return {
          'width': 240,
          'height': 320,
          'faceCount': 1,
          'makeupRegions': {
            'outline': _oval(.50, .50, .22, .30),
            'eyeA': _oval(.40, .46, .05, .018),
            'eyeB': _oval(.60, .46, .05, .018),
            'outerLips': _oval(.50, .62, .076, .026),
          },
        };
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 580);
      final store = GuidePreferences(
        directory: () async => throw const FileSystemException(),
      );
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        channels.setMockMethodCallHandler(beauty, null);
        channels.setMockMethodCallHandler(paths, null);
        root.deleteSync(recursive: true);
      });
      await store.load();
      await tester.pumpWidget(
        GuideScope(
          store: store,
          child: MaterialApp(home: PhotoMakeupPage(initialPath: file.path)),
        ),
      );
      final controls = find.byType(MakeupControls);
      for (var i = 0; i < 400 && controls.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(controls, findsOneWidget);
      final spotlight = find.byType(PracticeSpotlight);
      final mask = find.byKey(const ValueKey('practice-spotlight'));
      PracticeStep step() => tester.widget<PracticeSpotlight>(spotlight).step;
      Future<void> settle() async {
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await settle();
      }

      await settle();
      expect(step().id, 'makeup-open');
      expect(mask, findsOneWidget);
      expect(find.text('唇妆').hitTestable(), findsOneWidget);
      await tap('美睫');
      expect(spotlight, findsNothing);
      await tap('唇妆');
      expect(step().id, 'makeup-shade');
      expect(mask, findsOneWidget);
      await tap('蜜桃裸粉');
      expect(step().id, 'makeup-points');
      expect(mask, findsOneWidget);
      await tap('微调');
      expect(step().id, 'makeup-drag');
      expect(mask, findsOneWidget);
      final preview =
          step().target.currentContext!.findRenderObject()! as RenderBox;
      final center = preview.localToGlobal(step().focusRect!(preview)!.center);
      await tester.tapAt(center);
      await settle();
      expect(step().id, 'makeup-drag');
      final drag = await tester.startGesture(center);
      await drag.moveBy(const Offset(0, 10));
      await tester.pump();
      await drag.moveBy(const Offset(0, 5));
      await tester.pump();
      expect(step().id, 'makeup-drag');
      expect(mask, findsNothing);
      await drag.up();
      await settle();
      expect(step().id, 'makeup-done');
      expect(mask, findsOneWidget);
      expect(store.shouldPractice(GuidePractice.makeupDetail), isTrue);
      final edits = tester.widget<MakeupControls>(controls).design.manualEdits;
      expect(edits, contains('lipstick'));
      await tap('完成');
      expect(spotlight, findsNothing);
      expect(store.shouldPractice(GuidePractice.makeupDetail), isFalse);
      expect(tester.widget<MakeupControls>(controls).design.manualEdits, edits);
      await tap('微调');
      expect(spotlight, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
