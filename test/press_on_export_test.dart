import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/models/press_on_card.dart';
import 'package:offline_nail_demo/services/press_on_art.dart';

/// Set PRESS_ON_EXPORT_DIR to render both hands of every set plus a
/// Chinese contact sheet. With no destination this test only uses memory.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final output = Platform.environment['PRESS_ON_EXPORT_DIR'];

  test(
    'all press-on designs have filled centres and transparent corners',
    () async {
      final titles = <String>{};
      for (final kit in PressOnCard.kits) {
        expect(titles.add(kit.title), isTrue, reason: kit.title);
        for (var slot = 0; slot < 5; slot++) {
          const width = 96;
          final height = (width * kit.aspect(slot)).round();
          final recorder = PictureRecorder();
          paintPressOn(
            Canvas(recorder),
            kit,
            slot,
            Size(width.toDouble(), height.toDouble()),
          );
          final image = await _raster(recorder, width, height);
          await _checkPixels(image, kit, slot);
        }
      }
    },
  );

  test('transparent 800 px PNGs preserve each tip shape', () async {
    final checked = <TipShape>{};
    for (final kit in PressOnCard.kits) {
      if (checked.add(kit.shape)) await _checkedPng(kit, 0);
    }
    expect(checked, containsAll(PressOnCard.kits.map((k) => k.shape).toSet()));
    await _checkedPng(PressOnKit.tulle, 3, hand: TipHand.right);
    await _checkedPng(PressOnKit.kiss, 2, hand: TipHand.right);
    for (final hand in TipHand.values) {
      await _checkedPng(PressOnKit.ruby, 1, hand: hand);
      await _checkedPng(PressOnKit.frost, 4, hand: hand);
    }
  });

  if (output != null && output.isNotEmpty) {
    test('export the full-size press-on catalogue', () async {
      final root = await Directory(output).create(recursive: true);
      await _overview(root);
      for (final (kit, hand) in _rows) {
        final name = '${kit.cardLabel} ${kit.title} ${hand.label}';
        final folder = await Directory('${root.path}/$name').create();
        for (var slot = 0; slot < 5; slot++) {
          final bytes = await _checkedPng(kit, slot, hand: hand);
          await File(
            '${folder.path}/$name-${_number(slot)}.png',
          ).writeAsBytes(bytes);
        }
      }
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}

final _rows = [
  for (final card in PressOnCard.values)
    for (final hand in TipHand.values) (card.forHand(hand), hand),
];

String _number(int index) => (index + 1).toString().padLeft(2, '0');

Future<Image> _raster(PictureRecorder recorder, int width, int height) async {
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _checkedPng(
  PressOnKit kit,
  int slot, {
  TipHand hand = TipHand.left,
}) async {
  final bytes = await tipPng(kit, slot, hand: hand);
  expect(bytes.take(8), orderedEquals([137, 80, 78, 71, 13, 10, 26, 10]));
  final codec = await instantiateImageCodec(bytes);
  try {
    final image = (await codec.getNextFrame()).image;
    await _checkPixels(
      image,
      kit,
      slot,
      body: 800,
      pad: (800 * tipMargin(kit, slot, hand)).ceil(),
    );
  } finally {
    codec.dispose();
  }
  return bytes;
}

Future<void> _checkPixels(
  Image image,
  PressOnKit kit,
  int slot, {
  int body = 96,
  int pad = 0,
}) async {
  final width = body + 2 * pad;
  final height = (body * kit.aspect(slot)).round();
  final reason = '${kit.name} slot $slot';
  try {
    expect(image.width, width, reason: reason);
    expect(image.height, height, reason: reason);
    final pixels = (await image.toByteData(format: ImageByteFormat.rawRgba))!;
    int alpha(int x, int y) => pixels.getUint8((y * width + x) * 4 + 3);
    for (final x in [0, width - 1]) {
      for (final y in [0, height - 1]) {
        expect(alpha(x, y), 0, reason: reason);
      }
    }
    for (final y in [height ~/ 4, height ~/ 2, 3 * height ~/ 4]) {
      expect(alpha(width ~/ 2, y), switch (kit) {
        PressOnKit.blush => greaterThan(72),
        // The butterfly stencil reveals the translucent jelly underneath.
        PressOnKit.frost => greaterThan(170),
        _ => equals(255),
      }, reason: reason);
    }
  } finally {
    image.dispose();
  }
}

Future<void> _overview(Directory root) async {
  const fonts = '/System/Library/Fonts';
  for (final (family, file) in const [
    ('Heading', 'Supplemental/Songti.ttc'),
    ('Body', 'STHeiti Light.ttc'),
    ('Numerals', 'Supplemental/Baskerville.ttc'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(File('$fonts/$file').readAsBytes().then(ByteData.sublistView));
    await loader.load();
  }
  // Each physical card occupies a row, with left and right side by side.
  const width = 2484, margin = 126.0, row = 560, top = 277;
  final columns = TipHand.values.length;
  final count = _rows.length;
  final height = top + PressOnCard.values.length * row + 54;
  final column = (width - margin * 2) / columns;
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xfffcf9f5), BlendMode.src);
  const ink = Color(0xff40262c),
      muted = Color(0xff826862),
      rose = Color(0xff94465b);
  void text(
    String label,
    double x,
    double y,
    double size,
    Color color, {
    String font = 'Body',
    double align = 0,
    double tracking = 1,
  }) {
    final paragraph =
        (ParagraphBuilder(
                ParagraphStyle(
                  textDirection: TextDirection.ltr,
                  fontFamily: font,
                  fontSize: size,
                ),
              )
              ..pushStyle(TextStyle(color: color, letterSpacing: tracking))
              ..addText(label))
            .build()
          ..layout(const ParagraphConstraints(width: 1800));
    canvas.drawParagraph(
      paragraph,
      Offset(x - align * paragraph.longestLine, y - paragraph.height / 2),
    );
    paragraph.dispose();
  }

  void rule(double y, Color color) {
    canvas.drawLine(
      Offset(margin, y),
      Offset(width - margin, y),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
  }

  text('煜莹穿戴甲图册', margin, 143, 100, ink, font: 'Heading', tracking: 7);
  text(
    '${PressOnCard.values.length} 套     /     左右手各 5 片     /     共 ${count * 5} 枚甲片',
    width - margin,
    162,
    40,
    muted,
    align: 1,
    tracking: 3,
  );
  rule(top - 10, const Color(0xffb49389));
  for (final (i, (kit, hand)) in _rows.indexed) {
    final x = margin + (i % columns + .5) * column;
    final y = top + (i ~/ columns) * row.toDouble();
    if (i > 0 && i % columns == 0) rule(y, const Color(0xffe8ddd7));
    for (var slot = 0; slot < 5; slot++) {
      final w = [
        169.0,
        390 / kit.aspect(slot),
        183 / (1 + 2 * tipMargin(kit, slot, hand)),
      ].reduce((a, b) => a < b ? a : b);
      final h = w * kit.aspect(slot);
      canvas.save();
      canvas.translate(x + (slot - 2) * 187 - w / 2, y + 241 - h / 2);
      paintPressOn(canvas, kit, slot, Size(w, h), hand: hand, shadow: true);
      canvas.restore();
    }
    final nameWidth = kit.title.length * 53.0;
    final start = x - (nameWidth + 340) / 2;
    text(kit.cardLabel, start, y + 477, 51, rose, font: 'Numerals');
    text(kit.title, start + 90, y + 475, 49, ink, tracking: 4);
    text(
      '${hand.label} · ${kit.shape.label}',
      start + nameWidth + 132,
      y + 476,
      36,
      muted,
      tracking: 3,
    );
  }
  final sheet = await _raster(recorder, width, height);
  try {
    final data = (await sheet.toByteData(format: ImageByteFormat.png))!;
    await File(
      '${root.path}/煜莹穿戴甲图册.png',
    ).writeAsBytes(Uint8List.sublistView(data));
  } finally {
    sheet.dispose();
  }
}
