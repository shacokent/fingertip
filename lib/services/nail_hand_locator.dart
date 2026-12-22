import 'package:flutter/services.dart';
import '../models/nail_models.dart';

/// Both native backends work on upright, already mirrored pixels. The live
/// path is in-memory only and shares the worker and detector with stills.
Future<List<HandObservation>> locateNailHands({
  String? path,
  Uint8List? bytes,
}) async {
  const channel = MethodChannel('offline_nail/hand_landmarker');
  assert((path == null) != (bytes == null));
  final result = await channel.invokeMapMethod<String, dynamic>(
    bytes == null ? 'detectImage' : 'detectFrame',
    bytes == null ? {'path': path} : {'bytes': bytes},
  );
  final hands = <HandObservation>[];
  for (final value in (result?['hands'] as List? ?? [])) {
    final h = Map<Object?, Object?>.from(value as Map);
    final landmarks = (h['landmarks'] as List).cast<Map>();
    hands.add(
      HandObservation(
        [
          for (final p in landmarks)
            Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble()),
        ],
        h['handedness'] as String? ?? '',
        pointConfidences: landmarks.every((p) => p['confidence'] is num)
            ? [for (final p in landmarks) (p['confidence'] as num).toDouble()]
            : null,
      ),
    );
  }
  return hands;
}
