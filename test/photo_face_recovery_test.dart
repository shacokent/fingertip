import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/photo_face_recovery.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';

void main() {
  List<List<double>> loop(double cx, double cy, double w, double h) => [
    for (var i = 0; i < 8; i++)
      [cx + w * math.cos(i * math.pi / 4), cy + h * math.sin(i * math.pi / 4)],
  ];

  const bounds = {'cx': .5, 'cy': .55, 'width': .33, 'height': .25};
  Map<String, dynamic> frame({
    double eyeSpan = .115,
    double mouthY = .61,
    bool poseOnly = false,
  }) => {
    'faceCount': 1,
    'width': 1086,
    'height': 1448,
    'face': {
      'rawBounds': bounds,
      'geometrySource': poseOnly ? 'visionFacePose' : 'visionLandmarks',
    },
    'makeupRegions': {
      'outline': loop(.5, .55, .14, .13),
      'eyeA': loop(.5 - eyeSpan / 2, .502, .022, .007),
      'eyeB': loop(.5 + eyeSpan / 2, .502, .022, .007),
      'outerLips': loop(.5, mouthY, .04, .013),
    },
  };

  test('live frames reject a pose-only, collapsed or inverted fit', () {
    expect(makeupFaceGeometryFromNative(frame()), isNotNull);
    expect(makeupFaceGeometryFromNative(frame(eyeSpan: .026)), isNull);
    expect(makeupFaceGeometryFromNative(frame(mouthY: .42)), isNull);
    expect(makeupFaceGeometryFromNative(frame(poseOnly: true)), isNull);
  });

  test('a photo crop inverts the detector roll and rejects low confidence', () {
    const size = Size(800, 1200);
    final crop = FaceCrop.fromDetection(size, {
      'rawBounds': bounds,
      'roll': math.pi / 2,
    })!;
    final values = List<double>.filled(478 * 3, 128);
    values[0] = 192;
    final mesh = crop.project(values, .93)!;
    expect(mesh.first[0], closeTo(.5, 1e-6));
    expect(mesh.first[1], closeTo(.55 + crop.side / 4 / 1200, 1e-6));
    expect(mesh[1], [.5, .55]);
    expect(crop.project(values, .01), isNull);
    expect(crop.project(values, double.nan), isNull);
    expect(crop.project(values..[0] = double.infinity, 1), isNull);
    expect(
      FaceCrop.fromDetection(size, {
        'rawBounds': {...bounds, 'width': 0},
      }),
      isNull,
    );
  });
}
