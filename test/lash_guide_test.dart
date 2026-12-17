import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/lash_guide_page.dart';
import 'package:offline_nail_demo/services/lash_map.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_guide_diagram.dart';

void main() {
  Finder key(String id) => find.byKey(ValueKey(id));

  test(
    'maps agree with the complete style catalog in inner-to-outer order',
    () {
      final styles = MakeupPart.lashes.styleNames;
      expect(LashMapSpec.styles.map((s) => s.title), orderedEquals(styles));
      for (final (i, name) in styles.indexed) {
        final m = LashMapSpec.forStyle(i);
        expect(m.title, name);
        expect(m.lengths, hasLength(6));
        expect(m.lengths, everyElement(isNonNegative));
        expect(m.lengths.any((n) => n > 0), isTrue);
      }
      expect(LashMapSpec.forStyle(7).lengths.take(3), [0, 0, 0]);
      expect(LashMapSpec.forStyle(5).lengths.first, 0);
      expect(LashMapSpec.forStyle(5).lengths.last, 0);
    },
  );

  testWidgets(
    'preview side and teaching state stay local until explicit apply',
    (tester) async {
      int? applied;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  applied = await Navigator.push<int>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const LashGuidePage(
                        initialStyle: 3,
                        allowApply: true,
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('open'));
      LashGuideDiagram diagram() =>
          tester.widget<LashGuideDiagram>(find.byType(LashGuideDiagram));
      expect(diagram().style, 3);
      expect(diagram().right, isFalse);
      await tap(find.text('画面右'));
      expect(diagram().right, isTrue);
      await tap(find.text('单簇拆解'));
      expect(diagram().figure, LashFigure.unit);
      await tap(key('lash-guide-enlarge'));
      expect(key('lash-guide-zoom'), findsOneWidget);
      await tap(find.text('根部接法'));
      expect(diagram().figure, LashFigure.root);
      final viewer = tester.widget<InteractiveViewer>(key('lash-guide-zoom'));
      await tester.tap(key('lash-guide-zoom'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(key('lash-guide-zoom'));
      await tester.pumpAndSettle();
      expect(
        viewer.transformationController!.value.getMaxScaleOnAxis(),
        greaterThan(1),
      );
      await tap(find.byTooltip('还原大图'));
      expect(viewer.transformationController!.value.isIdentity(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(key('lash-task-1'));
      expect(find.text('1 / 7'), findsOneWidget);
      await tap(key('lash-guide-switch'));
      await tap(key('lash-guide-style-13'));
      expect(diagram().style, 13);
      expect(find.text('0 / 7'), findsOneWidget);
      await tap(key('lash-guide-switch'));
      await tap(key('lash-guide-style-3'));
      expect(find.text('1 / 7'), findsOneWidget);
      await tap(key('lash-guide-switch'));
      await tap(key('lash-guide-style-13'));
      expect(find.text('0 / 7'), findsOneWidget);
      expect(applied, isNull);
      await tap(key('lash-guide-apply'));
      expect(applied, 13);
    },
  );

  testWidgets(
    'guide remains readable on a small portrait or landscape device',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final size in [const Size(320, 568), const Size(568, 320)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const LashGuidePage(initialStyle: 5, initialRight: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(key('lash-guide-apply'), findsNothing);
        await tester.ensureVisible(key('lash-guide-figure'));
        await tester.pumpAndSettle();
        await tester.tap(key('lash-guide-figure'));
        await tester.pumpAndSettle();
        expect(key('lash-guide-zoom'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('资料与安全'));
        await tester.pumpAndSettle();
        expect(find.text('离线参考资料'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
