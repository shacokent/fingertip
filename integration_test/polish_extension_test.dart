import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/polish_shape.dart';
import 'package:offline_nail_demo/screens/editor_page.dart';
import 'package:offline_nail_demo/services/nail_analysis.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/widgets/photo_viewport.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'select a painted extension, refit the real nail and keep the tip',
    (tester) async {
      final data = await rootBundle.load('assets/samples/hand.jpg');
      final engine = NailAnalysisEngine();
      final photo = await engine
          .analyze(Uint8List.sublistView(data))
          .whenComplete(engine.close);
      final root = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: root,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff803e50),
              ),
            ),
            initialRoute: '/editor',
            routes: {
              '/': (_) => const SizedBox.shrink(),
              '/editor': (_) => EditorPage(
                analysis: photo,
                practice: NailPractice.squareFrench,
              ),
            },
          ),
        ),
      );
      Future<void> capture(String name) async {
        if (!const bool.fromEnvironment('STUDIO_CAPTURE')) return;
        final box =
            root.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await box.toImage(pixelRatio: 2);
        try {
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = await getTemporaryDirectory();
          await File(
            '${dir.path}/tip-$name.png',
          ).writeAsBytes(Uint8List.sublistView(bytes!));
        } finally {
          image.dispose();
        }
      }

      Future<void> tap(String name) async {
        final target = find.byKey(ValueKey(name));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final scene = find.byType(NailScene);
      NailScene current() => tester.widget<NailScene>(scene);
      for (int i = 0; i < 150 && scene.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      final nails = current().nails.where((n) => n.enabled).toList()
        ..sort((a, b) => a.center.dx.compareTo(b.center.dx));
      expect(nails.length, greaterThanOrEqualTo(3));
      final n = nails[nails.length ~/ 2];
      expect(find.text('拉长').hitTestable(), findsOneWidget);
      await tap('polish-length-plus');
      expect(current().shapeLengths[n.id], .49);
      final viewport = tester.getRect(find.byType(PhotoViewport));
      final size = Size(photo.width.toDouble(), photo.height.toDouble());
      final scale =
          applyBoxFit(BoxFit.contain, size, viewport.size).destination.width /
          size.width;
      // The curled thumb on this fixture can point away from the free edge.
      // Exercise the existing rotation control before switching fingers.
      final thumb = nails.last;
      if (thumb.angle > 0 && thumb.angle < math.pi) {
        await tester.tapAt(
          viewport.center + (thumb.center - size.center(Offset.zero)) * scale,
        );
        await tester.pumpAndSettle();
        expect(current().selectedId, thumb.id);
        await tap('nail-tool-edges');
        final rotation = tester.widget<Slider>(
          find.byKey(const ValueKey('nail-adjust-旋转')),
        );
        rotation.onChangeStart!(rotation.value);
        rotation.onChanged!(thumb.angle - math.pi);
        rotation.onChangeEnd!(thumb.angle - math.pi);
        await tester.pumpAndSettle();
        await tap('nail-tool-shape');
        await tester.tap(find.text('整手'));
        await tester.pumpAndSettle();
      }
      await capture('square');
      final profile = current().renderer.profileFor(
        n,
        current().shapes[n.id],
        length: .49,
      )!;
      final p = Offset(
        (profile.bed.center.dx - .5) * n.width,
        (profile.bed.top - .5 - profile.growth * .65) * n.height,
      );
      final point =
          n.center +
          Offset(
            p.dx * math.cos(n.angle) - p.dy * math.sin(n.angle),
            p.dx * math.sin(n.angle) + p.dy * math.cos(n.angle),
          );
      expect(n.covers(point), isFalse);
      await tester.tapAt(
        viewport.center + (point - size.center(Offset.zero)) * scale,
      );
      await tester.pumpAndSettle();
      expect(current().selectedId, n.id);
      await tap('polish-length-plus');
      expect(current().shapeLengths[n.id], .54);
      expect(current().shapeLengths[nails.first.id], .49);
      final selection = find.byKey(const ValueKey('polish-selection-frame'));
      expect(selection, findsOneWidget);
      await capture('extended');
      await tap('nail-tool-choose');
      expect(selection, findsOneWidget);
      await tester.tap(find.text('整手'));
      await tester.pumpAndSettle();
      expect(selection, findsNothing);
      await tester.tap(find.text('单指'));
      await tester.pumpAndSettle();
      expect(selection, findsNothing);
      await capture('pick');
      final preview = tester.getRect(find.byType(PhotoViewport));
      final ratio =
          applyBoxFit(BoxFit.contain, size, preview.size).destination.width /
          size.width;
      await tester.tapAt(
        preview.center + (n.center - size.center(Offset.zero)) * ratio,
      );
      await tester.pumpAndSettle();
      expect(current().selectedId, n.id);
      expect(selection, findsOneWidget);
      await capture('selected');
      await tap('nail-tool-edges');
      expect(selection, findsNothing);
      await tap('refit-nail');
      for (
        int i = 0;
        i < 90 &&
            find.byKey(const ValueKey('contour-point-0')).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(current().shapes[n.id], PolishShape.square);
      expect(current().shapeLengths[n.id], .54);
      expect(current().selectedId, n.id);
      expect(find.byKey(const ValueKey('contour-point-0')), findsOneWidget);
      final fitted = current().nails.singleWhere((e) => e.id == n.id);
      expect(fitted.polishBed, isNotNull);
      expect(fitted.angle, n.angle);
      await capture('refitted');
      await tap('nail-tool-shape');
      expect(current().shapeLengths[n.id], .54);
      await tap('polish-length-minus');
      expect(current().shapeLengths[n.id], .49);
      expect(tester.takeException(), isNull);
    },
  );
}
