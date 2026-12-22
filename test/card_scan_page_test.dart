import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/models/scanned_tip.dart';
import 'package:offline_nail_demo/screens/card_scan_board.dart';
import 'package:offline_nail_demo/screens/card_scan_page.dart';
import 'package:offline_nail_demo/screens/card_scan_review.dart';

Finder key(String id) => find.byKey(ValueKey(id));

ui.Image _image() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 300, 300),
    Paint()..color = Colors.white,
  );
  final picture = recorder.endRecording();
  final image = picture.toImageSync(300, 300);
  picture.dispose();
  addTearDown(image.dispose);
  return image;
}

List<Rect> _boxes() => [
  for (int i = 0; i < 10; i++)
    Rect.fromLTWH(10 + (i % 5) * 56.0, i < 5 ? 10 : 160, 50, 105),
];

void main() {
  testWidgets('实物卡照片不放大小图、限制长边并按 EXIF 方向解码', (tester) async {
    await tester.runAsync(() async {
      final small = img.Image(width: 230, height: 167);
      small.exif.imageIfd.orientation = 6;
      final loaded = await decodeCardPhoto(img.encodeJpg(small));
      addTearDown(loaded.dispose);
      expect((loaded.width, loaded.height), (167, 230));
      final large = await decodeCardPhoto(
        img.encodePng(img.Image(width: 1200, height: 600)),
      );
      addTearDown(large.dispose);
      expect((large.width, large.height), (1024, 512));
    });
  });

  testWidgets('录入之前先展示两排五片的拍摄提示和来源选择', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 548));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: CardScanPage(onSave: (_, _) async => fail('unexpected save')),
      ),
    );
    expect(find.textContaining('甲尖朝下'), findsOneWidget);
    expect(key('card-camera'), findsOneWidget);
    expect(key('card-album'), findsOneWidget);
    expect(key('card-generate'), findsNothing);
  });

  testWidgets('校准框支持点选、移动、拉角、放大与复位，边界不出图', (tester) async {
    final image = _image();
    int index = 0;
    final base = _boxes();
    var boxes = [...base];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: StatefulBuilder(
                builder: (_, setState) => CardScanBoard(
                  image: image,
                  height: 300,
                  boxes: boxes,
                  selected: index,
                  onSelect: (i) => setState(() => index = i),
                  onChange: (r) =>
                      setState(() => boxes = [...boxes]..[index] = r),
                  onReset: () =>
                      setState(() => boxes = [...boxes]..[index] = base[index]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final start = tester.getTopLeft(key('card-board'));
    await tester.tapAt(start + boxes[3].center);
    await tester.pump();
    expect(index, 3);
    await tester.dragFrom(start + boxes[3].center, const Offset(10, -60));
    await tester.pump();
    expect(boxes[3].top, 0);
    expect(boxes[3].left, base[3].left + 10);
    await tester.dragFrom(start + boxes[3].bottomRight, const Offset(80, 50));
    await tester.pump();
    expect(boxes[3].right, 300);
    expect(boxes[3].height, 155);
    await tester.tap(find.byTooltip('放大甲片'));
    await tester.pump();
    expect(find.byTooltip('查看整卡'), findsOneWidget);
    await tester.tap(find.byTooltip('恢复本片选框'));
    await tester.pump();
    expect(boxes, base);
  });

  testWidgets('复核跟随甲片，调钻链需再次确认，保存顺序始终左手五片在前', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final image = _image();
    final tips = [
      for (int i = 0; i < 10; i++)
        ScannedTip.solid(Color(0xffd47720 + i)).adjusted(chain: i == 1),
    ];
    int saves = 0;
    String? name;
    List<ScannedTip>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: CardScanReview(
          image: image,
          boxes: _boxes(),
          tips: tips,
          estimated: {6},
          onSave: (s, ts) async {
            saves++;
            if (saves == 1) throw StateError('存储失败');
            name = s;
            result = ts;
          },
        ),
      ),
    );
    expect(key('card-save'), findsNothing);
    expect(find.textContaining('选框估算'), findsOneWidget);
    await tester.tap(key('card-confirm-tip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('钻链为估算'), findsOneWidget);
    await tester.tap(key('card-confirm-tip'));
    await tester.pumpAndSettle();
    expect(key('card-save'), findsOneWidget);
    await tester.tap(key('card-tip-6'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('card-chain'));
    await tester.tap(key('card-chain'));
    await tester.pumpAndSettle();
    expect(key('card-save'), findsNothing);
    await tester.tap(key('card-confirm-tip'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('card-reverse-1'));
    await tester.tap(key('card-reverse-1'));
    await tester.tap(key('card-swap-hands'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('card-name'));
    await tester.enterText(key('card-name'), ' 试用套系 ');
    await tester.pump();
    await tester.tap(key('card-save'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.textContaining('未能保存'), findsOneWidget);
    await tester.tap(key('card-save'));
    await tester.pumpAndSettle();
    expect(saves, 2);
    expect(name, '试用套系');
    expect(result!.map((t) => t.color.toARGB32() - 0xffd47720), [
      9,
      8,
      7,
      6,
      5,
      0,
      1,
      2,
      3,
      4,
    ]);
    expect(result![3].hasChain, isTrue);
    expect(result![6].hasChain, isTrue);
  });
}
