import 'dart:typed_data';
import 'dart:ui';

import 'photo_makeup.dart';

const _width = 64;
const _height = 32;
const _incomplete = '请让双眼完整入镜，再拍一张清晰的正面照。';
const _unavailable = '暂时读不到眼部细节，请重新选图。';

/// Checks visible detail in the original photo, before any makeup is drawn.
/// A low-contrast patch may have many causes, so the hint never claims that
/// the user is wearing glasses, has closed their eyes, etc.
Future<String?> lashPhotoIssue(MakeupPhoto photo) async {
  final Image source;
  try {
    // Retain the native handle over readback if the editor closes mid-check.
    source = photo.image.clone();
  } on StateError {
    return _unavailable;
  }

  Picture? picture;
  Image? atlas;
  try {
    final regions = <Rect>[];
    for (final name in ['eyeA', 'eyeB']) {
      final eye = photo.region(name);
      if (eye.length < 3 || eye.length > 64) return _incomplete;
      for (final p in eye) {
        if (!p.isFinite || p.dx < 0 || p.dx > 1 || p.dy < 0 || p.dy > 1) {
          return _incomplete;
        }
      }
      final bounds =
          (Path()..addPolygon([
                for (final p in eye)
                  Offset(p.dx * source.width, p.dy * source.height),
              ], true))
              .getBounds();
      if (bounds.width < 24) return '眼部像素太少，请靠近一些，拍清双眼。';
      regions.add(
        Rect.fromCenter(
          center: bounds.center,
          width: bounds.width * 1.02,
          height: bounds.width * .51,
        ),
      );
    }
    // Native contours do not have a guaranteed left/right order.
    regions.sort((a, b) => a.center.dx.compareTo(b.center.dx));
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..filterQuality = FilterQuality.low;
    for (final (i, region) in regions.indexed) {
      canvas.drawImageRect(
        source,
        region,
        Rect.fromLTWH(
          (i * _width).toDouble(),
          0,
          _width.toDouble(),
          _height.toDouble(),
        ),
        paint,
      );
    }
    picture = recorder.endRecording();
    atlas = await picture.toImage(2 * _width, _height);
    final bytes = await atlas.toByteData(format: ImageByteFormat.rawRgba);
    if (bytes == null) return _unavailable;
    final rgba = Uint8List.sublistView(bytes);
    final left = _hint(rgba, 0);
    final right = _hint(rgba, _width);
    if (left != null && left == right) return '双眼$left';
    if (left != null) return '画面左眼$left';
    if (right != null) return '画面右眼$right';
    return null;
  } on Exception {
    return _unavailable;
  } finally {
    atlas?.dispose();
    picture?.dispose();
    source.dispose();
  }
}

String? _hint(Uint8List rgba, int offset) {
  final light = Uint8List(_width * _height);
  final counts = Uint16List(256);
  for (var y = 0; y < _height; y++) {
    for (var x = 0; x < _width; x++) {
      final i = (y * 2 * _width + x + offset) * 4;
      if (rgba[i + 3] != 255) return '靠近画面边缘，请让双眼完整入镜。';
      final luma = (77 * rgba[i] + 150 * rgba[i + 1] + 29 * rgba[i + 2]) >> 8;
      light[y * _width + x] = luma;
      counts[luma]++;
    }
  }
  // Ignore isolated highlights, dark specks and sensor noise at either end.
  int percentile(int percent) {
    var rank = light.length * percent ~/ 100;
    for (var i = 0; i < counts.length; i++) {
      rank -= counts[i];
      if (rank < 0) return i;
    }
    return 255;
  }

  final dark = percentile(7);
  final bright = percentile(93);
  if (bright < 46) return '光线太暗，请在光线均匀处重拍。';
  if (dark > 225) return '过亮，请避开强光或反光后重拍。';
  final range = bright - dark;
  if (range < 24) return '轮廓不清，请露出眼周并均匀补光。';

  // Count edges relative to each eye's own contrast. A blurred eye can have
  // a wide tonal range but very few sharp transitions near the lid and iris.
  var edges = 0;
  const samples = (_height - 6) * (_width - 8);
  for (var y = 3; y < _height - 3; y++) {
    for (var x = 4; x < _width - 4; x++) {
      final i = y * _width + x;
      final gradient =
          (light[i + 1] - light[i - 1]).abs() +
          (light[i + _width] - light[i - _width]).abs();
      if (gradient * 4 >= range) edges++;
    }
  }
  if (edges < samples * .05) return '细节模糊，点按眼部对焦后再拍。';
  return null;
}
