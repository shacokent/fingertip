import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/scanned_tip.dart';
import 'package:offline_nail_demo/services/card_reconstruction.dart';

const width = 240, height = 200;

/// A small fully synthetic two-row card. Neither the camera photo nor the
/// segmentation model is required by these tests.
class _Card {
  final pixels = Uint8List(4 * width * height)
    ..fillRange(0, 4 * width * height, 255);
  final boxes = <Rect>[];
  final masks = <Uint8List>[];

  _Card() {
    for (var slot = 0; slot < 10; slot++) {
      final x = 8 + slot % 5 * 48;
      final y = 10 + slot ~/ 5 * 100;
      boxes.add(Rect.fromLTWH(x.toDouble(), y.toDouble(), 32, 80));
      final mask = Uint8List(width * height);
      masks.add(mask);
      for (var row = 0; row < 80; row++) {
        final pad = row < 5
            ? 5 - row
            : row > 60
            ? (row - 60) ~/ 2
            : 0;
        for (var col = pad; col < 32 - pad; col++) {
          mask[(y + row) * width + x + col] = 255;
          set(slot, col, row, [143 + slot * 4, 64 + row, 84 + row]);
        }
      }
    }
  }

  void set(int slot, int x, int y, List<int> rgb) {
    final box = boxes[slot];
    final i = 4 * ((box.top.toInt() + y) * width + box.left.toInt() + x);
    pixels.setRange(i, i + 3, rgb);
  }

  void spot(int slot, int x, int y, List<int> rgb) {
    for (var i = -1; i <= 1; i++) {
      for (var j = -1; j <= 1; j++) {
        set(slot, x + i, y + j, rgb);
      }
    }
  }

  Future<List<ScannedTip>> draw() =>
      reconstructCardTips(pixels, width, height, boxes, masks);
}

Future<Uint8List> _paint(ScannedTip tip, {double direction = 0}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final saved = canvas.getSaveCount();
  tip.paint(canvas, direction: direction);
  expect(canvas.getSaveCount(), saved);
  final picture = recorder.endRecording();
  final image = await picture.toImage(100, 150);
  final pixels = await image.toByteData();
  image.dispose();
  picture.dispose();
  return pixels!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('甲片按原位重绘，底色、渐变、长宽比与各片的花纹彼此独立', () async {
    final card = _Card();
    card.spot(0, 8, 12, [12, 8, 4]);
    const heart = [
      '.##..##.',
      '########',
      '########',
      '.######.',
      '..####..',
      '...##...',
    ];
    for (final (dy, row) in heart.indexed) {
      for (var dx = 0; dx < row.length; dx++) {
        if (row[dx] == '#') card.set(7, 16 + dx, 46 + dy, [68, 3, 6]);
      }
    }
    for (var y = -3; y <= 3; y++) {
      for (var x = -3; x <= 3; x++) {
        if (x * x + y * y <= 9) card.set(5, 18 + x, 39 + y, [68, 3, 6]);
      }
    }
    final tips = await card.draw();
    expect(tips, hasLength(10));
    for (final (i, t) in tips.indexed) {
      expect(t.aspect, 2.5);
      expect(t.colors.last.g, greaterThan(t.colors.first.g));
      if (i > 0) expect(t.color.r, greaterThan(tips[i - 1].color.r));
      if (i != 0 && i != 5 && i != 7) expect(t.motifs, isEmpty);
      expect(t.hasChain, isFalse);
      expect(t.needsReview, isFalse);
      expect(t.outline.contains(const Offset(50, 60)), isTrue);
      expect(t.outline.contains(Offset.zero), isFalse);
    }
    expect(tips.first.motifs.single.heart, isFalse);
    expect(tips.first.motifs.single.x, closeTo(.25, .025));
    expect(tips.first.motifs.single.y, closeTo(.15, .025));
    expect(tips[5].motifs.single.heart, isFalse);
    expect(tips[7].motifs.single.heart, isTrue);
    expect(tips[7].motifs.single.x, closeTo(.625, .025));
    expect(tips[7].motifs.single.y, closeTo(.6, .025));
    final encoded = jsonEncode(tips.map((t) => t.toJson()).toList());
    expect(encoded.length, lessThan(12000));
  });

  test('弧形亮点才拟合钻链，保留用户关闭并恢复时的形状，保存后可继续调整', () async {
    final card = _Card();
    for (final (dx, dy) in [
      (3, 29),
      (2, 39),
      (6, 44),
      (16, 48),
      (26, 44),
      (29, 39),
      (28, 29),
    ]) {
      card.spot(2, dx, dy, [242, 228, 213]);
    }
    card.spot(3, 2, 39, [255, 251, 249]);
    final tips = await card.draw();
    final p = tips[2];
    expect(p.hasChain, isTrue);
    expect(p.needsReview, isTrue);
    expect(p.reviewNote, contains('钻链'));
    expect(p.heights[3], greaterThan(p.heights[0]));
    expect(tips[3].hasChain, isFalse);
    final plain = p.adjusted(chain: false, brightness: 1.1);
    final saved = ScannedTip.fromJson(jsonDecode(jsonEncode(plain.toJson())));
    expect(saved.hasChain, isFalse);
    expect(saved.brightness, 1.1);
    expect(saved.color.r, greaterThan(p.color.r));
    final restored = saved.adjusted(chain: true, brightness: 1);
    expect(restored.toJson(), equals(p.toJson()));
    final lit = await _paint(p);
    expect(lit, equals(await _paint(restored)));
    expect(lit, isNot(equals(await _paint(plain))));
    expect(lit, isNot(equals(await _paint(p, direction: 1))));
    expect(lit[3], 0);
    expect(lit[4 * (100 * 50 + 50) + 3], 255);
  });

  test('单片丢失、断裂或只剩反光时按选框估算，其余甲片保持原位', () async {
    final card = _Card();
    card.masks[1] = Uint8List(0);
    card.masks[2].fillRange(42 * width, 43 * width, 0);
    card.masks[3] = Uint8List(width * height)..[32 * width + 160] = 1;
    card.masks.removeLast();
    final tips = await card.draw();
    for (final (i, t) in tips.indexed) {
      final missing = [1, 2, 3, 9].contains(i);
      expect(t.needsReview, missing);
      if (missing) expect(t.reviewNote, contains('选框'));
      expect(t.aspect, 2.5);
    }
  });

  test('复杂或过大的色块需要标记，避免画成小波点', () async {
    final card = _Card();
    for (var y = 23; y < 33; y++) {
      for (var x = 4; x < 27; x++) {
        card.set(4, x, y, [14, 12, 18]);
      }
    }
    final t = (await card.draw())[4];
    expect(t.needsReview, isTrue);
    expect(t.motifs, isEmpty);
  });

  test('畸形照片或绘图参数不会进入画笔', () async {
    final p = ScannedTip.solid(const Color(0xff772255));
    expect(
      () => ScannedTip.fromJson(p.toJson()..['aspect'] = double.nan),
      throwsFormatException,
    );
    expect(
      () => ScannedTip.fromJson(p.toJson()..['colors'] = []),
      throwsFormatException,
    );
    expect(
      () => ScannedTip.fromJson(
        p.toJson()
          ..['motifs'] = [
            [null],
          ],
      ),
      throwsFormatException,
    );
    expect(p.adjusted(brightness: 99).brightness, 1.4);
    await expectLater(
      reconstructCardTips(Uint8List(3), 1, 1, [], []),
      throwsFormatException,
    );
    final card = _Card()..boxes[3] = const Rect.fromLTWH(-100, 50, 10, 60);
    await expectLater(card.draw(), throwsFormatException);
  });
}
