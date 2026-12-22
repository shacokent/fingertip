import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/screens/editor_page.dart';
import 'package:offline_nail_demo/screens/card_scan_review.dart';
import 'package:offline_nail_demo/services/nail_analysis.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/services/scanned_kit_library.dart';
import 'package:path_provider/path_provider.dart';

/// Substitute only the system picker. Everything after acquisition, including
/// native inference, confirmation, storage and rendering runs on the device.
class _Picker extends ImagePickerPlatform {
  _Picker(this.sourceFile);
  final File sourceFile;
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    if (source == ImageSource.camera) return null;
    final copy = await sourceFile.copy('${sourceFile.path}.picked.png');
    return XFile(copy.path);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('review a real card, try it on, reload, swap hands, remove', (
    tester,
  ) async {
    final tmp = await getTemporaryDirectory();
    final file = File('${tmp.path}/studio-card.png');
    for (int i = 0; i < 60 && !await file.exists(); i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(await file.exists(), isTrue);
    final prior = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _Picker(file);
    addTearDown(() => ImagePickerPlatform.instance = prior);
    final dir = await tmp.createTemp('scanned_test_');
    addTearDown(() => dir.delete(recursive: true));
    final store = ScannedKitLibrary(directory: dir);
    final data = await rootBundle.load('assets/samples/hand.jpg');
    final engine = NailAnalysisEngine();
    final photo = await engine
        .analyze(Uint8List.sublistView(data))
        .whenComplete(engine.close);
    final boundary = GlobalKey();
    Finder key(String k) => find.byKey(ValueKey(k));
    Future<void> wait(Finder f) async {
      for (var i = 0; i < 240 && f.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(f, findsOneWidget);
      await tester.pumpAndSettle();
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pump();
    }

    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('STUDIO_CAPTURE')) return;
      await tester.pumpAndSettle();
      final block =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await block.toImage(pixelRatio: 2);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${tmp.path}/scan-$name.png',
        ).writeAsBytes(Uint8List.sublistView(data!), flush: true);
      } finally {
        image.dispose();
      }
    }

    Future<void> openEditor() async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xff803e50),
                primary: const Color(0xff803e50),
                surface: const Color(0xfffcfaf9),
              ),
              scaffoldBackgroundColor: const Color(0xfffcfaf9),
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 17,
                  ),
                ),
              ),
            ),
            home: EditorPage(analysis: photo, kitLibrary: store),
          ),
        ),
      );
      await wait(find.byType(NailScene));
      await tap(key('nail-tool-pressOn'));
      await wait(key('tip-add'));
    }

    PressOnStyle worn() =>
        tester.widget<NailScene>(find.byType(NailScene)).styles.values.first
            as PressOnStyle;
    await openEditor();
    await tap(key('tip-add'));
    await wait(key('card-camera'));
    await tap(key('card-camera'));
    await wait(key('card-album'));
    await tap(key('card-album'));
    await wait(key('card-generate'));
    expect(find.textContaining('未定位完整'), findsNothing);
    await capture('boxes');
    await tap(key('card-generate'));
    await wait(key('card-confirm-tip'));
    final review = tester.widget<CardScanReview>(find.byType(CardScanReview));
    expect(review.estimated, isEmpty);
    expect(
      [
        for (final (i, t) in review.tips.indexed)
          if (t.hasChain) i,
      ],
      [1, 3, 6, 8],
    );
    expect(
      review.tips.expand((t) => t.motifs).where((m) => m.heart),
      hasLength(8),
    );
    await capture('review');
    expect(await store.load(), isEmpty);
    for (
      int i = 0;
      i < 10 && key('card-confirm-tip').evaluate().isNotEmpty;
      i++
    ) {
      await tap(key('card-confirm-tip'));
      await tester.pumpAndSettle();
    }
    await wait(key('card-save'));
    await tester.enterText(key('card-name'), '爱心钻链');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tap(key('card-save'));
    await wait(key('tip-add'));
    final kit = (await store.load()).single;
    expect(kit.title, '爱心钻链');
    expect(worn().kit.name, kit.name);
    final card = key('tip-kit-${kit.name}');
    await wait(card);
    await tester.pump(const Duration(seconds: 4));
    await capture('auto');
    // The curled thumb of the stock hand is seen from the opposite side.
    // Correct just that finger with the same tool a customer can use.
    final scene = find.byType(NailScene);
    NailScene current() => tester.widget<NailScene>(scene);
    final thumb = current().nails.reduce(
      (a, b) => a.center.dx > b.center.dx ? a : b,
    );
    if (thumb.angle > 0 && thumb.angle < 3.1416) {
      final view = tester.getRect(scene);
      final fitted = applyBoxFit(
        BoxFit.contain,
        Size(photo.width.toDouble(), photo.height.toDouble()),
        view.size,
      ).destination;
      await tester.tapAt(
        view.center -
            fitted.center(Offset.zero) +
            thumb.center * (fitted.width / photo.width),
      );
      await tester.pumpAndSettle();
      expect(current().selectedId, thumb.id);
      await tap(key('tip-flip'));
      await tester.pumpAndSettle();
      expect((current().styles[thumb.id] as PressOnStyle).fit.flipped, isTrue);
      await tap(key('tip-finish'));
      await tester.pumpAndSettle();
    }
    await capture('tryon');
    await tap(key('tip-hand-right'));
    await tester.pumpAndSettle();
    expect(worn().hand, TipHand.right);
    await openEditor();
    await wait(card);
    await tap(card);
    await tester.pumpAndSettle();
    expect(worn().kit.name, kit.name);
    expect(worn().hand, TipHand.left);
    await tester.longPress(card);
    await wait(find.byTooltip('删除自制套系'));
    await tap(key('tip-slot-3'));
    await capture('detail');
    await tap(find.byTooltip('删除自制套系'));
    await wait(find.text('删除'));
    await tap(find.text('删除'));
    await wait(key('tip-add'));
    expect(await store.load(), isEmpty);
    expect(card, findsNothing);
    expect(worn().kit.name, kit.name);
    expect(tester.takeException(), isNull);
  }, skip: !const bool.fromEnvironment('STUDIO_CARD'));
}
