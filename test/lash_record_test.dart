import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/lash_record_page.dart';
import 'package:offline_nail_demo/services/local_works.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_guide_diagram.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final design = const MakeupDesign().setLash(
    false,
    const MakeupLayer(
      style: 11,
      color: Color(0xff5a3a2d),
      amount: .67,
      length: 1.26,
      curl: .94,
      sweep: .18,
    ),
  );
  final both = design.setLash(
    true,
    const MakeupLayer(
      style: 5,
      color: Color(0xff594b4b),
      amount: .48,
      length: .82,
      curl: 1.11,
      sweep: -.12,
    ),
  );
  Finder key(String id) => find.byKey(ValueKey('lash-record-$id'));

  testWidgets('a bare eye never inherits the style on the other side', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: LashRecordPage(design: design)));
    expect(find.text('原睫'), findsOneWidget);
    expect(find.text('轻羽开花'), findsOneWidget);
    expect(find.text('可可棕'), findsOneWidget);
    expect(find.text('+18%'), findsOneWidget);
    expect(
      tester.widget<LashGuideDiagram>(find.byType(LashGuideDiagram)).right,
      isFalse,
    );
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'shows independent values on both sides in fullscreen on narrow screens',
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
              ).copyWith(textScaler: const TextScaler.linear(1.6)),
              child: child!,
            ),
            home: LashRecordPage(design: both),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(key('paper')), const Size(432, 620));
        await tester.tap(key('full'));
        await tester.pumpAndSettle();
        expect(key('save'), findsNothing);
        final charts = tester.widgetList<LashGuideDiagram>(
          find.byType(LashGuideDiagram),
        );
        expect(charts.map((c) => (c.right, c.style)), [(false, 11), (true, 5)]);
        for (final value in [
          '126%',
          '94%',
          '67%',
          '+18%',
          '82%',
          '111%',
          '48%',
          '-12%',
          '灰棕',
          '下睫毛',
        ]) {
          expect(find.text(value), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(key('close'));
        await tester.pumpAndSettle();
        expect(key('save'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'only an explicit save exports the full sheet, even while zoomed',
    (tester) async {
      final root = Directory.systemTemp.createTempSync('lash_record_');
      addTearDown(() => root.deleteSync(recursive: true));
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => root.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(home: LashRecordPage(design: both)));
      await tester.pumpAndSettle();
      await tester.tap(key('zoom'));
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(key('zoom'));
      await tester.pumpAndSettle();
      final zoom = tester.widget<InteractiveViewer>(key('zoom'));
      expect(
        zoom.transformationController!.value.getMaxScaleOnAxis(),
        greaterThan(1),
      );
      expect(root.listSync(), isEmpty);
      final save =
          tester.widget<FilledButton>(key('save')).onPressed!
              as Future<void> Function();
      await tester.runAsync(() async {
        await save();
        final works = await loadLocalWorks(root: root);
        expect(works.single.kind, WorkKind.makeup);
        final png = ByteData.sublistView(await works.single.file.readAsBytes());
        expect(png.getUint32(16), 1728);
        expect(png.getUint32(20), 2480);
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
