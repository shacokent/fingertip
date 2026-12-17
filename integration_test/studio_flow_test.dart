import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/main.dart';
import 'package:offline_nail_demo/screens/home_page.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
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
      navigator.pop();
      await tester.pumpAndSettle();
      await tester.tap(key('home-beauty-gallery'));
      await until(find.byType(MakeupControls));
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
      if (const bool.fromEnvironment('STUDIO_CAPTURE')) {
        await tap(find.text('保存照片'));
        await until(find.text('已保存到首页的「我的作品」。'));
        navigator.pop();
        await tester.pumpAndSettle();
        await tap(key('home-works'));
        await until(find.byType(GridView));
        await capture('works');
      }
      expect(transientInputs().difference(oldInputs), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
