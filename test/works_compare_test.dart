import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/screens/works_page.dart';
import 'package:offline_nail_demo/services/local_works.dart';

void main() {
  late Directory root;
  final png = img.encodePng(
    img.Image(width: 10, height: 14)..clear(img.ColorRgb8(90, 60, 80)),
  );
  setUp(() => root = Directory.systemTemp.createTempSync('works_compare_'));
  tearDown(() => root.deleteSync(recursive: true));

  test(
    'only private metadata changes and a renamed share never stores a label',
    () async {
      await exportWork(
        WorkKind.makeup,
        png,
        root: root,
        name: '顾客试妆',
        share: (file) async {
          expect(file.parent.listSync(), hasLength(1));
          expect(file.path, isNot(contains('顾客试妆')));
        },
      );
      expect(root.listSync(), isEmpty);
      await exportWork(WorkKind.makeup, png, root: root, name: '  晚宴 / 奶茶  ');
      final work = (await loadLocalWorks(root: root)).single;
      expect(work.name, '晚宴 / 奶茶');
      final label = File('${work.file.path}.json');
      expect(label.readAsStringSync(), isNot(contains(root.path)));
      final starred = await work.saveDetails(favorite: true);
      final changed = (await loadLocalWorks(root: root)).single;
      expect(changed.favorite, isTrue);
      expect(changed.name, work.name);
      expect(changed.file.readAsBytesSync(), png);
      expect(changed.file.path, work.file.path);
      expect(work.file.parent.listSync(), hasLength(2));
      final clear = await starred.saveDetails(name: ' ', favorite: false);
      expect(label.existsSync(), isFalse);
      expect(clear.name, isEmpty);
      await clear.saveDetails(name: 'A');
      await clear.remove();
      expect(work.file.existsSync(), isFalse);
      expect(label.existsSync(), isFalse);
    },
  );

  test(
    'invalid labels or symlinks never hide a work or modify linked content',
    () async {
      await exportWork(WorkKind.nails, png, root: root);
      final work = (await loadLocalWorks(root: root)).single;
      final label = File('${work.file.path}.json')..writeAsStringSync('{');
      expect((await loadLocalWorks(root: root)).single.name, isEmpty);
      label.deleteSync();
      final source = File('${root.path}/source.json')
        ..writeAsStringSync('{"name":"private","favorite":true}');
      Link(label.path).createSync(source.path);
      expect((await loadLocalWorks(root: root)).single.favorite, isFalse);
      await work.saveDetails(name: '可可棕');
      expect((await loadLocalWorks(root: root)).single.name, '可可棕');
      expect(source.readAsStringSync(), contains('private'));
      work.file.deleteSync();
      Link(work.file.path).createSync(source.path);
      await expectLater(work.remove(), throwsA(isA<FileSystemException>()));
      expect(source.existsSync(), isTrue);
    },
  );

  Finder key(String id) => find.byKey(ValueKey(id));
  Future<void> wait(WidgetTester t, Finder item) async {
    for (var n = 0; n < 100 && item.evaluate().isEmpty; n++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump(const Duration(milliseconds: 45));
    }
    expect(item, findsOneWidget);
    await t.pumpAndSettle();
  }

  Future<List<SavedWork>> show(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final works = (await t.runAsync(() async {
      for (final kind in WorkKind.values) {
        await exportWork(kind, png, root: root);
      }
      return loadLocalWorks(root: root);
    }))!;
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: WorksPage(root: root),
      ),
    );
    await wait(t, key(works.first.file.path));
    return works;
  }

  Future<void> tap(WidgetTester t, Finder item) async {
    await t.ensureVisible(item);
    await t.tap(item);
    await t.pumpAndSettle();
  }

  testWidgets(
    'favorite and custom name remain visible after returning from detail',
    (t) async {
      final works = await show(t);
      final tile = key(works.first.file.path);
      await tap(t, tile);
      await tap(t, key('work-rename'));
      await t.enterText(key('work-name-input'), '秋日柔光');
      await tap(t, key('work-name-save'));
      await wait(
        t,
        find.descendant(of: find.byType(AppBar), matching: find.text('秋日柔光')),
      );
      await tap(t, key('work-favorite'));
      await wait(t, find.text('已收藏'));
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.widgetWithText(ChoiceChip, '收藏'));
      expect(find.text('秋日柔光'), findsOneWidget);
      expect(key(works.last.file.path), findsNothing);
      await tap(t, key('star-${works.first.file.path}'));
      await wait(t, find.text('还没有收藏'));
      await tap(t, find.text('查看全部作品'));
      expect(tile, findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'pick across filters, inspect separate details and drag the synchronized wipe',
    (t) async {
      final works = await show(t);
      final a = key(works.first.file.path), b = key(works.last.file.path);
      await tap(t, key('works-compare'));
      await tap(t, a);
      await tap(t, find.text('美甲'));
      expect(a, findsNothing);
      await tap(t, b);
      await tap(t, key('works-compare-open'));
      final viewers = find.byType(InteractiveViewer);
      expect(viewers, findsNWidgets(2));
      double scale(int n) => t
          .widget<InteractiveViewer>(viewers.at(n))
          .transformationController!
          .value
          .getMaxScaleOnAxis();
      await t.tap(viewers.first);
      await t.pump(const Duration(milliseconds: 80));
      await t.tap(viewers.first);
      await t.pumpAndSettle();
      expect(scale(0), greaterThan(1));
      expect(scale(1), 1);
      await tap(t, key('works-mode-split'));
      expect(viewers, findsOneWidget);
      final seam = key('works-seam');
      final center = t.getCenter(seam);
      await t.drag(seam, const Offset(-80, 0));
      await t.pumpAndSettle();
      expect(t.getCenter(seam).dx, lessThan(center.dx));
      await tap(t, find.byTooltip('还原大小'));
      expect(t.getCenter(seam).dx, closeTo(center.dx, .01));
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await tap(t, key('works-mode-pair'));
      expect(viewers, findsNWidgets(2));
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('移除第1张'));
      expect(find.text('再选一张'), findsOneWidget);
      await tap(t, find.text('取消'));
      expect(key('works-compare-open'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
