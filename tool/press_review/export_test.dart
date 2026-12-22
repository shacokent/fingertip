import 'dart:io';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/press_art/artboard.dart';

/// This is an offline developer tool. Neither it nor its outputs are in the
/// app's asset bundle. Exports are transparent and in front view, root first.
Future<void> _export(
  FrontDesign kit,
  int i,
  int size,
  int step,
  String path,
) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final margin = kit.margin(i);
  final width = (size * (1 + margin * 2)).ceil();
  final height = (size * (kit.height(i) + .05)).ceil();
  canvas.translate(size * margin, size * .025);
  drawFrontDesign(canvas, kit, i, size.toDouble(), direction: step / 2);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  try {
    if (step == 0 && size < 300) {
      final data = (await image.toByteData())!;
      int alpha(int x, int y) => data.getUint8((y * width + x) * 4 + 3);
      final name = '${kit.id} / $i';
      expect(alpha(1, 1), 0, reason: name);
      expect(alpha(width ~/ 2, height ~/ 2), greaterThan(95), reason: name);
      if (kit.name == 'blush' && (i % 5 == 0 || i % 5 == 2 || i % 5 == 4)) {
        expect(
          alpha(width ~/ 2, (height * .935).floor()),
          lessThan(224),
          reason: 'Clear end $name',
        );
      }
      int edge = 0;
      for (int y = 0; y < height; y++) {
        if (alpha(0, y) > 60 || alpha(width - 1, y) > 60) edge++;
      }
      expect(edge, 0, reason: "Ornament clipped on $name");
    }
    final bytes = (await image.toByteData(format: ImageByteFormat.png))!;
    await File(path).writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  } finally {
    image.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('front-view designs, two rows / five positions each', () async {
    const destination = String.fromEnvironment(
      'DRAFT_DIR',
      defaultValue: 'build/press_review',
    );
    const high = bool.fromEnvironment('DRAFT_HD');
    const selection = String.fromEnvironment('DRAFT_IDS');
    final order = <Map<String, Object>>[];
    final dir = Directory(destination)..createSync(recursive: true);
    for (final kit in FrontDesign.values) {
      if (selection.isNotEmpty && !selection.split(',').contains(kit.id)) {
        continue;
      }
      stdout.writeln('Drawing ${kit.id} ${kit.label}');
      final list = <Map<String, Object>>[];
      final detail = Directory('${dir.path}/hd/${kit.id} ${kit.label}');
      if (high) detail.createSync(recursive: true);
      for (int i = 0; i < 10; i++) {
        final key = '${kit.id}-${i + 1}';
        for (final step in kit.respondsToLight(i) ? [-2, -1, 0, 1, 2] : [0]) {
          await _export(kit, i, 192, step, '${dir.path}/$key-$step.png');
        }
        if (high) {
          final pos = '${i < 5 ? "上排" : "下排"}-${i % 5 + 1}';
          await _export(kit, i, 800, 0, '${detail.path}/${kit.id}-$pos.png');
        }
        list.add({
          'aspect': kit.height(i),
          'margin': kit.margin(i),
          'light': kit.respondsToLight(i),
          'name': key,
        });
      }
      order.add({'id': kit.id, 'name': kit.label, 'tips': list});
    }
    await File('${dir.path}/designs.json').writeAsString(jsonEncode(order));
    expect(
      order.map((item) => item['id']),
      unorderedEquals(
        selection.isEmpty
            ? FrontDesign.values.map((d) => d.id)
            : selection.split(','),
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 8)));
}
