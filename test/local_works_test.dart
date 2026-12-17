import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/screens/works_page.dart';
import 'package:offline_nail_demo/services/local_works.dart';

void main() {
  late Directory root;
  final png = img.encodePng(
    img.Image(width: 8, height: 10)..clear(img.ColorRgb8(144, 80, 100)),
  );
  // Use the actual pre-gallery directory names and filename units, independent
  // of WorkKind. File modification times may change during device migration.
  final nailDate = DateTime(2026, 11, 8, 12, 15);
  final makeupDate = nailDate.add(const Duration(microseconds: 87));
  final nailPath = 'NailStudio/nail_${nailDate.millisecondsSinceEpoch}.png';
  final makeupPath =
      'beauty_works/makeup_${makeupDate.microsecondsSinceEpoch}.png';

  setUp(() {
    root = Directory.systemTemp.createTempSync('fingertip_works_');
  });
  tearDown(() => root.deleteSync(recursive: true));

  File write(String relative) {
    final file = File('${root.path}/$relative');
    file.parent.createSync(recursive: true);
    return file..writeAsBytesSync(png);
  }

  test(
    'sharing, cancelling and failed shares never add a saved work',
    () async {
      for (final kind in WorkKind.values) {
        await exportWork(
          kind,
          png,
          root: root,
          share: (file) async {
            expect(await file.readAsBytes(), png);
            expect(await loadLocalWorks(root: root), isEmpty);
          },
        );
        await expectLater(
          exportWork(
            kind,
            png,
            root: root,
            share: (file) async {
              throw StateError('unavailable');
            },
          ),
          throwsStateError,
        );
        expect(root.listSync(), isEmpty);
      }
      for (final kind in WorkKind.values) {
        await exportWork(kind, png, root: root);
      }
      final saved = await loadLocalWorks(root: root);
      expect(saved.map((e) => e.kind), unorderedEquals(WorkKind.values));
      for (final work in saved) {
        expect(await work.file.readAsBytes(), png);
      }
    },
  );

  test(
    'existing nail and makeup exports are merged by their capture times',
    () async {
      expect(await loadLocalWorks(root: root), isEmpty);
      expect(root.listSync(), isEmpty);
      final makeup = write(makeupPath);
      final nails = write(nailPath);
      nails.setLastModifiedSync(DateTime(2026, 12));
      final works = await loadLocalWorks(root: root);
      expect(works.map((w) => w.kind), [WorkKind.makeup, WorkKind.nails]);
      expect(works.map((w) => w.file.path), [makeup.path, nails.path]);
      expect(works.map((w) => w.savedAt), [makeupDate, nailDate]);
      expect(works.first.date, '2026.11.08');
    },
  );

  test(
    'only direct app exports are indexed, never inputs, designs or links',
    () async {
      final nails = write(nailPath);
      final original = write('originals/makeup_1800000000000001.png');
      for (final path in [
        'NailStudio/photo.png',
        'NailStudio/nail_123.png',
        'NailStudio/nail_18000000000000.png',
        'NailStudio/nail_180000000000000.png',
        'NailStudio/nail_1800000000000.jpg',
        'NailStudio/nail_1800000000000.png.tmp',
        'NailStudio/makeup_1800000000000001.png',
        'NailStudio/custom/nail_1800000000000.png',
        'diy_styles/nail_1800000000000.png',
        'nail_1800000000000.png',
      ]) {
        write(path);
      }
      Link(
        '${root.path}/NailStudio/nail_1800000000001.png',
      ).createSync(original.path);
      Link('${root.path}/beauty_works').createSync(original.parent.path);
      final works = await loadLocalWorks(root: root);
      expect(works.single.file.path, nails.path);
      expect(original.readAsBytesSync(), png);
    },
  );

  testWidgets('filter and inspect an export without touching the originals', (
    tester,
  ) async {
    final nail = write(nailPath), makeup = write(makeupPath);
    final source = write('camera/source.png');
    final copy = write('shared/$makeupPath');
    final nailTile = find.byKey(ValueKey(nail.path));
    final makeupTile = find.byKey(ValueKey(makeup.path));
    await tester.pumpWidget(MaterialApp(home: WorksPage(root: root)));
    await _waitFor(tester, makeupTile);
    expect(nailTile, findsOneWidget);
    await tester.tap(find.text('美甲'));
    await tester.pumpAndSettle();
    expect(nailTile, findsOneWidget);
    expect(makeupTile, findsNothing);
    await tester.tap(find.text('美妆'));
    await tester.pumpAndSettle();
    expect(nailTile, findsNothing);
    await tester.tap(makeupTile);
    await tester.pumpAndSettle();
    expect(find.text('美妆 · 2026.11.08'), findsOneWidget);
    expect(find.byTooltip('分享作品'), findsOneWidget);
    expect(
      tester.widget<InteractiveViewer>(find.byType(InteractiveViewer)).maxScale,
      greaterThan(1),
    );
    expect(
      (tester.widget<Image>(find.byType(Image)).image as FileImage).file.path,
      makeup.path,
    );

    await tester.tap(find.byTooltip('删除作品'));
    await tester.pumpAndSettle();
    expect(find.text('删除这张作品？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(makeup.readAsBytesSync(), png);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('删除作品'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await _waitFor(tester, find.text('还没有美妆作品'));
    expect(makeup.existsSync(), isFalse);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(nailTile, findsOneWidget);
    expect(makeupTile, findsNothing);
    for (final file in [source, copy, nail]) {
      expect(file.readAsBytesSync(), png);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a damaged last export can be removed to return to the empty state',
    (tester) async {
      final nail = write(nailPath)..writeAsBytesSync([0, 1]);
      await tester.pumpWidget(MaterialApp(home: WorksPage(root: root)));
      await _waitFor(tester, find.byIcon(Icons.broken_image_outlined));
      await tester.tap(find.byKey(ValueKey(nail.path)));
      await _waitFor(tester, find.text('这张作品已损坏，无法打开。'));
      await tester.tap(find.byTooltip('删除作品'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await _waitFor(tester, find.text('还没有作品'));
      expect(find.text('去试一试'), findsOneWidget);
      expect(nail.existsSync(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}

// The page enumerates actual temporary files asynchronously. Wait for a
// visible outcome instead of advancing a fake clock past pending disk I/O.
Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 40));
  }
  expect(finder, findsOneWidget);
  await tester.pumpAndSettle();
}
