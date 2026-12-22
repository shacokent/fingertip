import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'card_detection_layout.dart';
import 'card_detection_mask.dart';

bool _validImage(Uint8List rgba, int width, int height) =>
    width >= 16 &&
    height >= 16 &&
    width <= 1024 &&
    height <= 1024 &&
    rgba.length == width * height * 4;

/// Returns boxes in the upright source image. A card must have two distinct
/// rows of five. Ambiguous cards return [] for manual alignment.
Future<List<Rect>> locateCardTips(Uint8List rgba, int width, int height) async {
  if (!_validImage(rgba, width, height)) return const [];
  return Isolate.run(() => detectCardLayout(rgba, width, height));
}

/// One encoder pass per card. The embedding stays in native memory, and all
/// prompts use the same embedding. A missing mask is an empty list at the
/// original index. A failed model run returns null, never synthetic masks.
Future<List<Uint8List>?> segmentCardTips(
  Uint8List rgba,
  int width,
  int height,
  List<Rect> boxes, {
  void Function(int)? onProgress,
}) async {
  if (!_validImage(rgba, width, height) || boxes.length != 10) return null;
  final frame = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  final prompts = boxes.map((r) => r.intersect(frame)).toList();
  if (boxes.any((r) => !r.isFinite) ||
      prompts.any((r) => r.width < 3 || r.height < 3)) {
    return null;
  }

  final runtime = OnnxRuntime();
  final options = OrtSessionOptions(intraOpNumThreads: 3, interOpNumThreads: 1);
  OrtSession? decoder;
  final shared = <String, OrtValue>{};
  try {
    final encoder = await runtime.createSessionFromAsset(
      'assets/models/mobile_sam_encoder.onnx',
      options: options,
    );
    OrtValue? image;
    try {
      image = await OrtValue.fromList(
        await _prepareImage(rgba, width, height),
        [1, 3, 1024, 1024],
      );
      shared.addAll(await encoder.run({'image': image}));
    } finally {
      // Release encoder workspaces before opening the decoder.
      await Future.wait([if (image != null) image.dispose(), encoder.close()]);
    }

    decoder = await runtime.createSessionFromAsset(
      'assets/models/mobile_sam_decoder.onnx',
      options: options,
    );
    shared['point_labels'] = await OrtValue.fromList(
      Float32List.fromList([2, 3]),
      [1, 2],
    );
    shared['mask_input'] = await OrtValue.fromList(Float32List(256 * 256), [
      1,
      1,
      256,
      256,
    ]);
    shared['has_mask_input'] = await OrtValue.fromList(Float32List(1), [1]);
    // Only low_res_masks is read. Keep the redundant scaled output small.
    shared['orig_im_size'] = await OrtValue.fromList(
      Float32List.fromList([256, 256]),
      [2],
    );

    final masks = <Uint8List>[];
    for (final box in prompts) {
      final mask = await _decode(decoder, shared, width, height, box);
      masks.add(mask);
      onProgress?.call(masks.length);
    }
    return masks;
  } catch (error) {
    debugPrint('穿戴甲分片失败 ${error.runtimeType}');
    return null;
  } finally {
    await Future.wait([
      for (final tensor in shared.values) tensor.dispose(),
      if (decoder != null) decoder.close(),
    ]);
  }
}

// Keep platform handles and UI callbacks outside isolate captures.
Future<Float32List> _prepareImage(Uint8List rgba, int width, int height) =>
    Isolate.run(() => cardImageTensor(rgba, width, height));

Future<Uint8List> _decode(
  OrtSession decoder,
  Map<String, OrtValue> shared,
  int width,
  int height,
  Rect box,
) async {
  final points = await OrtValue.fromList(cardBoxPrompt(box, width, height), [
    1,
    2,
    2,
  ]);
  Map<String, OrtValue>? results;
  try {
    results = await decoder.run({...shared, 'point_coords': points});
    final quality = await results['iou_predictions']!.asFlattenedList();
    final score = (quality.single as num).toDouble();
    if (!score.isFinite || score < .35) return Uint8List(0);
    final values = await results['low_res_masks']!.asFlattenedList();
    final logits = values is Float32List
        ? values
        : Float32List.fromList(values.cast<double>());
    return await Isolate.run(() => restoreCardMask(logits, width, height, box));
  } finally {
    await Future.wait([
      points.dispose(),
      if (results != null)
        for (final tensor in results.values) tensor.dispose(),
    ]);
  }
}
