import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/screens/editor_page.dart';
import 'package:offline_nail_demo/services/local_works.dart';
import 'package:offline_nail_demo/services/nail_analysis.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'inspect, fit and swap a tip in the main and enlarged photo views',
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
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff803e50),
              ),
            ),
            debugShowCheckedModeBanner: false,
            home: const SizedBox.shrink(),
            initialRoute: '/try',
            routes: {'/try': (_) => EditorPage(analysis: photo)},
          ),
        ),
      );
      final scene = find.byType(NailScene);
      for (int i = 0; i < 120 && scene.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      NailScene current() => tester.widget<NailScene>(scene);
      expect(current().nails.length, greaterThanOrEqualTo(3));
      Future<void> tap(String name) async {
        final target = find.byKey(ValueKey(name));
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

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

      Future<void> checkSave(
        String message,
        int width,
        int height, {
        bool hand = false,
      }) async {
        final prior = (await loadLocalWorks()).map((w) => w.file.path).toSet();
        if (hand) {
          await tester.tap(find.byTooltip('保存或导出'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('保存到本机'));
        } else {
          await tester.tap(find.text('保存高清单片'));
        }
        for (int i = 0; i < 100 && find.text(message).evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(message), findsOneWidget);
        final work = (await loadLocalWorks()).singleWhere(
          (w) => !prior.contains(w.file.path),
        );
        expect(work.kind, WorkKind.nails);
        final bytes = await work.file.readAsBytes();
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(16), width);
        expect(header.getUint32(20), height);
        if (hand && const bool.fromEnvironment('STUDIO_CAPTURE')) {
          final temp = await getTemporaryDirectory();
          await File('${temp.path}/tip-export.png').writeAsBytes(bytes);
        }
        if (!hand) expect(work.name, '金蝶流苏 · 左手 · 第4片');
        await work.remove();
        await tester.pumpAndSettle();
      }

      await tester.pumpAndSettle();
      await tap('nail-tool-shape');
      await tap('polish-shape-almond');
      await capture('shape');
      await tap('polish-shape-natural');
      await tap('nail-tool-pressOn');
      expect(find.text('甲缘'), findsNothing);
      expect(find.text('选款'), findsNothing);
      expect(
        (current().styles.values.first as PressOnStyle).kit,
        PressOnKit.lagoon,
      );
      final kits = find.byKey(const PageStorageKey('press-on-kits'));
      await capture('catalog');
      await tap('tip-filter-oval');
      final ovalKits = find.byKey(const PageStorageKey('press-on-kits-oval'));
      for (final kit in [PressOnKit.ruby, PressOnKit.frost]) {
        final key = 'tip-kit-${kit.name}';
        await tester.dragUntilVisible(
          find.byKey(ValueKey(key)),
          ovalKits,
          const Offset(-176, 0),
        );
        await tap(key);
        for (final hand in TipHand.values) {
          await tap('tip-hand-${hand.name}');
          final applied = current().styles.values.whereType<PressOnStyle>();
          expect(applied, isNotEmpty);
          expect(applied.every((s) => s.kit == kit && s.hand == hand), isTrue);
          expect(find.byKey(const ValueKey('tip-card-photo')), findsNothing);
          await capture('${kit.name}-${hand.name}');
        }
      }
      await tap('tip-hand-left');
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('tip-kit-lagoon')),
        ovalKits,
        const Offset(176, 0),
      );
      await tap('tip-kit-lagoon');
      await tap('tip-filter-all');
      await tap('tip-hand-right');
      expect(
        current().styles.values.whereType<PressOnStyle>().every(
          (s) => s.hand == TipHand.right,
        ),
        isTrue,
      );
      await tap('tip-filter-short');
      await tap('tip-kit-sky');
      await capture('sky');
      expect(find.textContaining('实物卡'), findsNothing);
      await tap('tip-detail');
      await tap('tip-slot-2');
      await capture('illustration');
      await tap('tip-hand-left');
      await tester.tap(find.text('试戴整套'));
      await tester.pumpAndSettle();
      expect(
        current().styles.values.whereType<PressOnStyle>().every(
          (s) => s.kit == PressOnKit.sky && s.hand == TipHand.left,
        ),
        isTrue,
      );
      await tap('tip-filter-all');
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('tip-kit-butter')),
        kits,
        const Offset(-176, 0),
      );
      await tap('tip-kit-butter');
      expect(find.byKey(const ValueKey('tip-card-photo')), findsNothing);
      expect(current().styles.values.every((s) => s is PressOnStyle), isTrue);
      // The curled-in thumb on this fixture is a useful check for correcting
      // an opposite free-edge orientation without turning the whole hand.
      final lastNail = current().nails.reduce(
        (a, b) => a.center.dx > b.center.dx ? a : b,
      );
      final photoRect = tester.getRect(scene);
      final fitted = applyBoxFit(
        BoxFit.contain,
        Size(photo.width.toDouble(), photo.height.toDouble()),
        photoRect.size,
      ).destination;
      await tester.tapAt(
        photoRect.center -
            fitted.center(Offset.zero) +
            lastNail.center * (fitted.width / photo.width),
      );
      await tester.pumpAndSettle();
      if (lastNail.angle > 0 && lastNail.angle < 3.1416) {
        await tap('tip-flip');
        expect(
          (current().styles[lastNail.id] as PressOnStyle).fit.degrees,
          180,
        );
      }
      await tap('tip-finish');
      await capture('butter');
      await tap('tip-detail');
      await tap('tip-slot-3');
      await capture('detail');
      await checkSave('透明底高清甲片已保存到「我的作品」', 800, 1520);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await checkSave('已保存到首页的「我的作品」', photo.width, photo.height, hand: true);
      ScaffoldMessenger.of(tester.element(scene)).clearSnackBars();
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('tip-kit-lagoon')),
        kits,
        const Offset(176, 0),
      );
      await tap('tip-kit-lagoon');
      await capture('lagoon');
      await tap('nail-tool-finish');
      expect(find.byKey(const ValueKey('nail-coat-amount')), findsNothing);
      expect(find.byKey(const ValueKey('nail-gloss')), findsOneWidget);
      expect(find.byKey(const ValueKey('light-direction')), findsOneWidget);
      await capture('lighting');
      await tap('nail-tool-sets');
      final visible = current().nails.where((n) => n.enabled).toList()
        ..sort((a, b) => a.center.dx.compareTo(b.center.dx));
      final n = visible[visible.length ~/ 2];
      PressOnStyle selected() => current().styles[n.id] as PressOnStyle;
      final plate = current().renderer.placedTip(n, selected());
      final bounds = tester.getRect(scene);
      final dest = applyBoxFit(
        BoxFit.contain,
        Size(photo.width.toDouble(), photo.height.toDouble()),
        bounds.size,
      ).destination;
      final center =
          bounds.center -
          dest.center(Offset.zero) +
          plate.center * (dest.width / photo.width);
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(current().selectedId, n.id);
      final move = find.byKey(const ValueKey('tip-move-handle'));
      final rotate = find.byKey(const ValueKey('tip-rotate-handle'));
      final frame = find.byKey(const ValueKey('tip-selection-frame'));
      Future<void> turn() async {
        final start = tester.getCenter(rotate);
        final radius = start - tester.getCenter(frame);
        final tangent = Offset(-radius.dy, radius.dx) / radius.distance;
        await tester.dragFrom(start, tangent * 16);
        await tester.pumpAndSettle();
      }

      Future<void> history(String action) async {
        await tester.tap(find.byTooltip(action));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byTooltip('增大'));
      await tester.pumpAndSettle();
      final sized = selected().fit;
      expect(sized.scale, 1.01);
      final resized = current().renderer.placedTip(n, selected());
      expect(resized.width / plate.width, closeTo(1.01, .0001));
      expect(resized.height / plate.height, closeTo(1.01, .0001));
      expect(resized.center, plate.center);
      await capture('adjust');
      await tap('tip-change');
      await tap('tip-slot-1');
      expect(find.byKey(const ValueKey('tip-slider')), findsNothing);
      await tap('tip-slot-3');
      expect(selected().slot, 3);
      expect(selected().fit, sized);
      await capture('swaps');
      await tester.tap(find.byTooltip('下一套'));
      await tester.pumpAndSettle();
      await tap('tip-slot-1');
      expect(selected().kit, PressOnKit.starlight);
      final switched = current().renderer.placedTip(n, selected());
      expect(switched.width, closeTo(resized.width, .0001));
      expect(switched.center, resized.center);
      expect(find.text('返回微调'), findsOneWidget);
      await capture('across');
      await tester.tap(find.byTooltip('上一套'));
      await tester.pumpAndSettle();
      await tap('tip-slot-2');
      await tap('tip-change');
      expect(find.byKey(const ValueKey('tip-slider')), findsOneWidget);
      final smallHeight = tester.getSize(frame).height;
      await turn();
      final turned = selected().fit;
      expect(turned.degrees, isNot(sized.degrees));
      expect(turned.shift, sized.shift);
      expect(turned.scale, sized.scale);
      await history('撤销');
      expect(selected().fit, sized);
      await history('重做');
      expect(selected().fit, turned);
      await history('撤销');
      await tester.dragFrom(tester.getCenter(move), const Offset(14, 10));
      await tester.pumpAndSettle();
      expect(selected().fit.shift, isNot(sized.shift));
      await history('撤销');
      expect(selected().fit, sized);
      await tester.dragFrom(tester.getCenter(frame), const Offset(14, 10));
      await tester.pumpAndSettle();
      expect(selected().fit.shift, isNot(sized.shift));
      await history('撤销');
      expect(selected().fit, sized);

      await tap('nail-large-view');
      expect(current().selectedId, n.id);
      expect(selected().fit, sized);
      expect(tester.getSize(frame).height, greaterThan(smallHeight));
      await capture('large');
      await tester.tap(find.byKey(const ValueKey('tip-slider')));
      await tester.pumpAndSettle();
      final enlarged = selected().fit;
      expect(enlarged.scale, greaterThan(sized.scale));
      await turn();
      final angled = selected().fit;
      expect(angled.degrees, isNot(enlarged.degrees));
      await tester.dragFrom(tester.getCenter(move), const Offset(14, 10));
      await tester.pumpAndSettle();
      final movement = selected().fit;
      expect(movement.shift, isNot(angled.shift));
      expect(movement.degrees, angled.degrees);
      expect(movement.scale, enlarged.scale);
      await tap('nail-large-done');
      expect(current().selectedId, n.id);
      expect(selected().fit, movement);
      expect(
        tester.widget<Slider>(find.byKey(const ValueKey('tip-slider'))).value,
        (movement.scale * 100).round(),
      );
      await history('撤销');
      expect(selected().fit, angled);
      await history('重做');
      expect(selected().fit, movement);
      final previous = selected().slot;
      await tap('tip-change');
      await tap('tip-slot-${(previous + 1) % 5}');
      expect(selected().slot, isNot(previous));
      expect(selected().fit, movement);
      await history('撤销');
      expect(selected().slot, previous);
      expect(find.text('返回微调'), findsOneWidget);
      await tap('tip-change');
      await tap('tip-reset');
      expect(selected().fit, defaultTipFit);
      await tap('tip-finish');
      await tap('nail-tool-styles');
      expect(find.text('甲缘'), findsOneWidget);
      expect(find.text('选款'), findsOneWidget);
      expect(current().styles.values.whereType<PressOnStyle>(), isEmpty);
      await tap('inline-category-salonPaint');
      await tap('inline-style-painted_rose_blush');
      await capture('rose');
      if (const bool.fromEnvironment('STUDIO_CAPTURE')) {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
      expect(
        current().styles.values.every((s) => s.id == 'painted_rose_blush'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
