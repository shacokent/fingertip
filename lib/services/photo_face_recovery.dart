import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

/// A retry for stills with one detected face but an unusable Vision fit.
/// A live frame is never queued here. Crop and project use the same square
/// in photograph pixels so non-square images do not stretch the result.
class FaceCrop {
  const FaceCrop._(this.imageSize, this.center, this.side, this.angle);

  static const edge = 256;
  final Size imageSize;
  final Offset center;
  final double side, angle;

  static FaceCrop? fromDetection(Size size, Map face) {
    if (size.isEmpty || !size.isFinite) return null;
    if (face['rawBounds'] case {
      'cx': num x,
      'cy': num y,
      'width': num w,
      'height': num h,
    }) {
      if (![x, y, w, h].every((n) => n.isFinite) ||
          x < 0 ||
          x > 1 ||
          y < 0 ||
          y > 1 ||
          w <= 0 ||
          h <= 0 ||
          w > 1.1 ||
          h > 1.1) {
        return null;
      }
      final width = w * size.width, height = h * size.height;
      if (math.min(width, height) < 32) return null;
      final roll = face['roll'];
      return FaceCrop._(
        size,
        Offset(x * size.width, y * size.height),
        math.max(width, height) * 1.5,
        roll is num && roll.isFinite ? roll.toDouble() : 0,
      );
    }
    return null;
  }

  Future<Float32List> tensor(Image image) async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.translate(edge / 2, edge / 2);
    canvas.scale(edge / side);
    canvas.rotate(-angle);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawImage(
      image,
      Offset.zero,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    Image? crop;
    try {
      crop = await picture.toImage(edge, edge);
      final bytes = await crop.toByteData(format: ImageByteFormat.rawRgba);
      if (bytes == null) throw StateError('无法读取人像区域');
      const pixels = edge * edge;
      final values = Float32List(3 * pixels);
      for (var i = 0; i < pixels; i++) {
        values[i] = bytes.getUint8(4 * i) / 255;
        values[pixels + i] = bytes.getUint8(4 * i + 1) / 255;
        values[2 * pixels + i] = bytes.getUint8(4 * i + 2) / 255;
      }
      return values;
    } finally {
      crop?.dispose();
      picture.dispose();
    }
  }

  List<List<double>>? project(List<dynamic> values, double confidence) {
    if (values.length != 478 * 3 || !confidence.isFinite || confidence < .80) {
      return null;
    }
    final c = math.cos(angle), s = math.sin(angle);
    final mesh = <List<double>>[];
    for (int i = 0; i < values.length; i += 3) {
      final x = ((values[i] as num) / edge - .5) * side;
      final y = ((values[i + 1] as num) / edge - .5) * side;
      if (!x.isFinite || !y.isFinite) return null;
      mesh.add([
        (center.dx + c * x - s * y) / imageSize.width,
        (center.dy + s * x + c * y) / imageSize.height,
      ]);
    }
    return mesh;
  }
}

Future<List<List<double>>?> recoverPhotoMesh(Image photo, Map face) async {
  final crop = FaceCrop.fromDetection(
    Size(photo.width.toDouble(), photo.height.toDouble()),
    face,
  );
  if (crop == null) return null;
  OrtSession? session;
  OrtValue? input;
  Map<String, OrtValue>? outputs;
  try {
    session = await OnnxRuntime().createSessionFromAsset(
      'assets/models/face_landmarks.onnx',
      options: OrtSessionOptions(intraOpNumThreads: 2, interOpNumThreads: 1),
    );
    input = await OrtValue.fromList(await crop.tensor(photo), [
      1,
      3,
      FaceCrop.edge,
      FaceCrop.edge,
    ]);
    outputs = await session.run({'image': input});
    final score = await outputs['presence']!.asFlattenedList();
    final points = await outputs['landmarks']!.asFlattenedList();
    return crop.project(points, (score.single as num).toDouble());
  } catch (_) {
    // If a retry fails, the editor must not render the rejected first fit.
    return null;
  } finally {
    try {
      await Future.wait<void>([
        if (input != null) input.dispose(),
        if (outputs != null)
          for (final value in outputs.values) value.dispose(),
      ]);
    } finally {
      await session?.close();
    }
  }
}
