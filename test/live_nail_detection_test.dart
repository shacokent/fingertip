import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/services/camera_frame.dart';
import 'package:offline_nail_demo/services/live_nail_detection.dart';
import 'package:offline_nail_demo/services/nail_fingertip_proposals.dart';

NailRegion _plate(int id, double x, double y, [double span = 20]) => NailRegion(
  id: id,
  label: '',
  center: Offset(x, y),
  width: span,
  height: span,
  angle: 0,
  maskRgba: Uint8List(4),
  maskWidth: 1,
  maskHeight: 1,
);
AnalysisResult _photo(List<NailRegion> nails, {int width = 600}) =>
    AnalysisResult(
      pngBytes: Uint8List(0),
      width: width,
      height: 800,
      nails: nails,
      elapsed: Duration.zero,
      handAvailable: true,
    );
void main() {
  test(
    'a weak wrist or one unreliable fingertip does not invalidate the other fingers',
    () {
      final hand = HandObservation(
        List.filled(21, const Offset(.45, .5)),
        'Right',
        pointConfidences: List<double>.filled(21, .92)
          ..[0] = .05
          ..[3] = .4
          ..[8] = 0,
      );
      expect(hand.reliableFinger(4, 3), isFalse);
      expect(hand.reliableFinger(8, 7), isFalse);
      expect(hand.reliableFinger(12, 11), isTrue);
      expect(hand.reliableFinger(16, 15), isTrue);
      expect(hand.reliableFinger(20, 19), isTrue);
    },
  );
  const sensor = CameraFrameData(
    width: 400,
    height: 300,
    clockwiseQuarterTurns: 1,
    format: CameraFrameFormat.yuv420,
    planes: [],
  );
  final shot = LiveNailFrame(sensor, [
    _plate(10, 30, 200),
    _plate(20, 170, 90),
  ]);
  test('only visible active plates lock, in upright coordinates', () {
    expect(shot.size, const Size(300, 400));
    expect(shot.visibleIn(const Size(150, 400)).nails.single.id, 20);
    expect(shot.visibleIn(shot.size).nails, hasLength(2));
    expect(
      LiveNailFrame(sensor, [
        _plate(1, 150, 50).copyWith(enabled: false),
      ]).visibleIn(shot.size).nails,
      isEmpty,
    );
  });
  test(
    'matching is one-to-one, order independent, with scale or centred crop',
    () {
      expect(
        shot.matchesPhoto(
          _photo([_plate(1, 340, 180, 40), _plate(2, 60, 400, 40)]),
        ),
        isTrue,
      );
      expect(
        shot.matchesPhoto(
          _photo([_plate(2, 10, 400, 40), _plate(1, 290, 180, 40)], width: 500),
        ),
        isTrue,
      );
      expect(shot.matchesPhoto(_photo([_plate(1, 340, 180, 40)])), isFalse);
      expect(
        shot.matchesPhoto(
          _photo([_plate(1, 340, 180, 40), _plate(2, 200, 200, 40)]),
        ),
        isFalse,
      );
      expect(
        shot.matchesPhoto(
          _photo([_plate(1, 340, 180, 40), _plate(2, 60, 400, 110)]),
        ),
        isFalse,
      );
      final adjacent = LiveNailFrame(sensor, [
        _plate(1, 40, 200),
        _plate(2, 50, 200),
      ]);
      expect(
        adjacent.matchesPhoto(
          _photo([_plate(1, 90, 400, 40), _plate(2, 300, 200, 40)]),
        ),
        isFalse,
      );
      expect(
        adjacent.matchesPhoto(
          _photo([_plate(1, 90, 400, 40), _plate(2, 95, 400, 40)]),
        ),
        isFalse,
      );
    },
  );
  test('locked pixels respect rotation, mirror and BGRA padding', () {
    final raw = CameraFrameData(
      width: 2,
      height: 2,
      clockwiseQuarterTurns: 1,
      mirror: true,
      format: CameraFrameFormat.bgra8888,
      planes: [
        CameraFramePlane(
          bytes: Uint8List.fromList([
            0,
            0,
            255,
            255,
            0,
            255,
            0,
            255,
            9,
            9,
            255,
            0,
            0,
            255,
            0,
            0,
            0,
            255,
            9,
            9,
          ]),
          rowStride: 10,
          pixelStride: 4,
        ),
      ],
    );
    final upright = uprightCameraImage(raw, maxEdge: 4);
    expect(upright.getPixel(0, 0).r, 255);
    expect(upright.getPixel(1, 0).b, 255);
    expect(upright.getPixel(0, 1).g, 255);
  });
  test('flat backgrounds never propose a fingertip', () {
    expect(silhouetteProposals(Float32List(3 * 128 * 128), shot.size), isEmpty);
  });
}
