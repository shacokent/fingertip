import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:offline_nail_demo/services/card_detection.dart';
import 'package:offline_nail_demo/services/card_reconstruction.dart';

Future<Image> _synthetic() async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xffede7e3), BlendMode.src);
  for (var i = 0; i < 10; i++) {
    final x = 54.0 + 58 * (i % 5), y = 56.0 + 156 * (i ~/ 5);
    final rect = Rect.fromLTWH(x, y, 48, 120);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(23)),
      Paint()..color = const Color(0xffad5561),
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(390, 390);
  } finally {
    picture.dispose();
  }
}

/// A studio regression can also use a temporary two-row fixture copied to
/// the test device. No original or expected artwork ships with the app.
Future<Image> _fixture() async {
  final tmp = await getTemporaryDirectory();
  final file = File('${tmp.path}/studio-card.png');
  for (int i = 0; i < 60 && !await file.exists(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  final codec = await instantiateImageCodec(await file.readAsBytes());
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('on-device model separates two rows and redraws ten tips', (
    tester,
  ) async {
    const fixture = bool.fromEnvironment('STUDIO_CARD');
    final image = await (fixture ? _fixture() : _synthetic());
    final w = image.width, h = image.height;
    final data = await image.toByteData(format: ImageByteFormat.rawRgba);
    image.dispose();
    final rgba = Uint8List.sublistView(data!);
    final boxes = await locateCardTips(rgba, w, h);
    expect(boxes, hasLength(10));
    final progress = <int>[];
    final masks = await segmentCardTips(
      rgba,
      w,
      h,
      boxes,
      onProgress: progress.add,
    );
    expect(progress, List.generate(10, (i) => i + 1));
    expect(masks, isNotNull);
    for (final (i, m) in masks!.indexed) {
      expect(m, hasLength(w * h), reason: 'piece $i');
      final rect = boxes[i];
      expect(
        m.where((v) => v != 0).length,
        greaterThan(.4 * rect.width * rect.height),
      );
    }
    final tips = await reconstructCardTips(rgba, w, h, boxes, masks);
    expect(tips, hasLength(10));
    if (fixture) {
      expect(
        [
          for (final (i, t) in tips.indexed)
            if (t.hasChain) i,
        ],
        [1, 3, 6, 8],
      );
      expect(
        [for (final t in tips) t.motifs.where((m) => m.heart).length],
        [2, 0, 0, 2, 0, 2, 0, 0, 2, 0],
      );
    }
  });
}
