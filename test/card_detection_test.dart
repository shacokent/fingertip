import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/card_detection.dart';
import 'package:offline_nail_demo/services/card_detection_mask.dart';

// Reference photos and derived masks stay outside the app repository.
const w = 360, h = 320;

Uint8List _card({int rows = 2, int columns = 5, bool neutral = false}) {
  final data = Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255);
  for (var row = 0; row < rows; row++) {
    for (var col = 0; col < columns; col++) {
      final left = 26 + col * 60 + 7 * row, top = 32 + row * 139;
      final color = neutral
          ? [52, 52, 52]
          : switch ((col + row) % 3) {
              0 => [120, 41, 60],
              1 => [18, 91, 154],
              _ => [65, 162, 93],
            };
      for (var y = 0; y < 100; y++) {
        final inset = y > 70 ? (y - 70) ~/ 2 : 0;
        for (var x = inset; x < 48 - inset; x++) {
          final p = ((top + y) * w + left + x) * 4;
          data.setRange(p, p + 3, color);
        }
      }
    }
  }
  return data;
}

void main() {
  test('两排彩色和灰色实物卡均按上排从左到右、下排从左到右排列', () async {
    for (final neutral in [false, true]) {
      final boxes = await locateCardTips(_card(neutral: neutral), w, h);
      expect(boxes, hasLength(10));
      for (final (i, b) in boxes.indexed) {
        final x = 26 + (i % 5) * 60 + 7 * (i ~/ 5), y = 32 + 139 * (i ~/ 5);
        expect(b.center.dx, closeTo(x + 24, 2));
        expect(b.center.dy, closeTo(y + 50, 4));
        expect(b.width, closeTo(48, 3));
        expect(b.height, closeTo(100, 5));
      }
    }
  });
  test('缺行、缺列、空白及数据不完整不补造十个候选', () async {
    for (final frame in [
      _card(rows: 1),
      _card(columns: 4),
      Uint8List(w * h * 4),
      Uint8List(3),
    ]) {
      expect(await locateCardTips(frame, w, h), isEmpty);
    }
  });
  test('输入不合规或位置无效时不启动本机推理', () async {
    final pixels = _card();
    final boxes = await locateCardTips(pixels, w, h);
    expect(await segmentCardTips(Uint8List(1), w, h, boxes), isNull);
    expect(await segmentCardTips(pixels, w, h, boxes.take(9).toList()), isNull);
    final outside = boxes.toList()..[3] = const Rect.fromLTWH(-50, 0, 10, 10);
    expect(await segmentCardTips(pixels, w, h, outside), isNull);
  });
  test('按长边缩放，RGB 分通道归一化，右侧补零，边界框不越界', () {
    final data = Uint8List.fromList([250, 120, 5, 255, 250, 120, 5, 255]);
    final values = cardImageTensor(data, 1, 2);
    const plane = 1024 * 1024;
    expect(values, hasLength(3 * plane));
    expect(values[0], closeTo((250 - 123.675) / 58.395, .00001));
    expect(values[plane + 511], closeTo((120 - 116.28) / 57.12, .00001));
    expect(values[2 * plane], closeTo((5 - 103.53) / 57.375, .00001));
    expect(values[512], 0);
    expect(values.last, 0);
    expect(cardBoxPrompt(const Rect.fromLTRB(0, 0, 1, 2), 1, 2), [
      0,
      0,
      512,
      1024,
    ]);
  });
  test('按原图坐标还原有效甲片，移除旁边孤立亮点和越界的相邻片段', () {
    const box = Rect.fromLTRB(31, 24, 93, 148);
    final logits = Float32List(256 * 256)..fillRange(0, 256 * 256, -1);
    for (var y = 27; y < 140; y++) {
      logits.fillRange(y * 256 + 35, y * 256 + 90, 1);
      logits.fillRange(y * 256 + 98, y * 256 + 115, 1);
    }
    logits[24 * 256 + 31] = 1;
    final mask = restoreCardMask(logits, 158, 256, box);
    expect(mask, hasLength(158 * 256));
    expect(mask[24 * 158 + 31], 0);
    expect(mask[66 * 158 + 37], isNonZero);
    expect(mask[100 * 158 + 100], 0);
    expect(mask.where((v) => v != 0).length, (140 - 27) * (90 - 35));
  });
  test('空掩码、满版包装和仅含点状花纹的掩码均标记为失败', () {
    const box = Rect.fromLTRB(31, 24, 93, 148);
    final data = Float32List(256 * 256);
    expect(restoreCardMask(data, 158, 256, box), isEmpty);
    data[88 * 256 + 45] = 5;
    expect(restoreCardMask(data, 158, 256, box), isEmpty);
    data.fillRange(0, data.length, 1);
    expect(restoreCardMask(data, 158, 256, box), isEmpty);
    expect(restoreCardMask(Float32List(0), 158, 256, box), isEmpty);
  });
}
