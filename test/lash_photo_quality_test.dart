import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/lash_photo_quality.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';

// Normalized contours from the built-in sample, deliberately right eye first.
const _regions = {
  'eyeA': [
    ui.Offset(.5836, .5021),
    ui.Offset(.5689, .4950),
    ui.Offset(.5462, .4972),
    ui.Offset(.5335, .5066),
    ui.Offset(.5488, .5074),
    ui.Offset(.5696, .5071),
  ],
  'eyeB': [
    ui.Offset(.4185, .5012),
    ui.Offset(.4336, .4946),
    ui.Offset(.4562, .4970),
    ui.Offset(.4687, .5065),
    ui.Offset(.4529, .5072),
    ui.Offset(.4322, .5066),
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ui.Image image;
  setUpAll(() async {
    final data = await rootBundle.load('assets/samples/beauty_face.png');
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  });
  tearDownAll(() => image.dispose());

  Future<String?> checkVariant(void Function(ui.Canvas) draw) async {
    final recorder = ui.PictureRecorder();
    draw(ui.Canvas(recorder));
    final picture = recorder.endRecording();
    try {
      final frame = await picture.toImage(image.width, image.height);
      final photo = MakeupPhoto(frame, _regions);
      try {
        return await lashPhotoIssue(photo);
      } finally {
        photo.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  test('样片清晰，检查后原图仍可用', () async {
    final photo = MakeupPhoto(image.clone(), _regions);
    addTearDown(photo.dispose);
    expect(await lashPhotoIssue(photo), isNull);
    expect(photo.image.debugDisposed, isFalse);
  });

  test('退出编辑器释放原图时，已启动的检查仍能完成', () async {
    final photo = MakeupPhoto(image.clone(), _regions);
    final result = lashPhotoIssue(photo);
    photo.dispose();
    expect(await result, isNull);
    expect(await lashPhotoIssue(photo), contains('重新选图'));
  });

  test('明显失焦的同一张样片提示重新对焦', () async {
    final issue = await checkVariant((canvas) {
      canvas.drawImage(
        image,
        ui.Offset.zero,
        ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
      );
    });
    expect(issue, contains('对焦'));
  });

  test('左眼区域变为无对比色块时按画面位置提示，不依赖原生点位顺序', () async {
    final issue = await checkVariant((canvas) {
      canvas.drawImage(image, ui.Offset.zero, ui.Paint());
      canvas.drawRect(
        ui.Rect.fromLTWH(
          image.width * .4,
          image.height * .48,
          image.width * .08,
          image.height * .04,
        ),
        ui.Paint()..color = const ui.Color(0xffb88777),
      );
    });
    expect(issue, startsWith('画面左眼轮廓不清'));
  });

  test('严重欠曝和过曝给出不同补拍建议', () async {
    for (final (value, expected) in [
      (0xff181818, '双眼光线太暗'),
      (0xfffafafa, '双眼过亮'),
    ]) {
      final issue = await checkVariant((canvas) {
        canvas.drawColor(ui.Color(value), ui.BlendMode.src);
      });
      expect(issue, startsWith(expected));
    }
  });

  test('局部像素不足时提示靠近', () async {
    final photo = MakeupPhoto(image.clone(), {
      ..._regions,
      'eyeA': [
        for (final p in _regions['eyeA']!) ui.Offset(.5 + p.dx / 4, p.dy),
      ],
    });
    addTearDown(photo.dispose);
    expect(await lashPhotoIssue(photo), contains('靠近'));
  });
}
