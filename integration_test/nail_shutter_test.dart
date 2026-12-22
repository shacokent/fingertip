import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/services/camera_frame.dart';
import 'package:offline_nail_demo/services/live_nail_detection.dart';
import 'package:offline_nail_demo/services/live_nail_tracking.dart';
import 'package:offline_nail_demo/services/nail_analysis.dart';
import 'package:offline_nail_demo/services/nail_segmentation.dart';
import 'package:path_provider/path_provider.dart';

CameraFrameData _replay((Uint8List, int, int, String) input) {
  final (bytes, width, height, mode) = input;
  final image = img.bakeOrientation(img.decodeImage(bytes)!);
  final size = image.width / image.height;
  final dest = width / height;
  final w = dest < size ? (image.height * dest).round() : image.width;
  final h = dest > size ? (image.width / dest).round() : image.height;
  final source = img.copyCrop(
    image,
    x: (image.width - w) ~/ 2,
    y: (image.height - h) ~/ 2,
    width: w,
    height: h,
  );
  var photo = img.copyResize(
    source,
    width: width,
    height: height,
    interpolation: img.Interpolation.average,
  );
  if (mode == "fit") {
    // Same 9:16 sensor, enough distance for all five fingers to fit.
    final scaled = img.copyResize(
      image,
      width: width,
      interpolation: img.Interpolation.average,
    );
    photo = img.compositeImage(
      img.Image(width: width, height: height),
      scaled,
      dstY: (height - scaled.height) ~/ 2,
    );
  }
  if (mode == "android") {
    // CameraX returns sensor-oriented YUV with independent plane strides.
    final stride = height + 8;
    final luma = Uint8List(width * stride);
    final u = Uint8List(width * stride ~/ 2),
        v = Uint8List(width * stride ~/ 2);
    for (final p in photo) {
      final x = p.y, y = width - 1 - p.x;
      luma[y * stride + x] = (16 + .257 * p.r + .504 * p.g + .098 * p.b)
          .round();
      if (x.isEven && y.isEven) {
        u[(y ~/ 2) * stride + x] = (128 - .148 * p.r - .291 * p.g + .439 * p.b)
            .round();
        v[(y ~/ 2) * stride + x] = (128 + .439 * p.r - .368 * p.g - .071 * p.b)
            .round();
      }
    }
    return CameraFrameData(
      width: height,
      height: width,
      clockwiseQuarterTurns: 1,
      format: CameraFrameFormat.yuv420,
      planes: [
        CameraFramePlane(bytes: luma, rowStride: stride),
        for (final plane in [u, v])
          CameraFramePlane(bytes: plane, rowStride: stride, pixelStride: 2),
      ],
    );
  }
  return CameraFrameData(
    width: width,
    height: height,
    format: CameraFrameFormat.bgra8888,
    planes: [
      CameraFramePlane(
        bytes: photo.getBytes(order: img.ChannelOrder.bgra),
        rowStride: width * 4,
        pixelStride: 4,
      ),
    ],
  );
}

List<List<double>> _points(List<NailRegion> nails, int w, int h) => [
  for (final n in nails)
    [
      n.center.dx / w,
      n.center.dy / h,
      n.width / w,
      n.height / h,
      n.angle,
    ].map((v) => (v * 10000).round() / 10000).toList(),
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real model keeps shutter plate locations and rejects a mismatched exposure',
    (tester) async {
      const external = bool.fromEnvironment('LOCAL_NAIL_REPLAY');
      final docs = await getApplicationDocumentsDirectory();
      final fixture = File('${docs.path}/shutter-replay.jpg');
      if (external) {
        for (int i = 0; i < 90 && !await fixture.exists(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        expect(await fixture.exists(), isTrue);
      }
      final raw = external
          ? await fixture.readAsBytes()
          : Uint8List.sublistView(
              await rootBundle.load('assets/samples/hand.jpg'),
            );
      if (external) await fixture.delete();
      final engine = NailSegmentationEngine();
      final analysis = NailAnalysisEngine();
      addTearDown(engine.close);
      addTearDown(analysis.close);
      await engine.warmUp();
      final photo = await analysis.analyze(raw);
      debugPrint(
        'STILL ${jsonEncode(_points(photo.nails, photo.width, photo.height))}',
      );
      final results = <LiveNailFrame>[];
      for (final (w, h, mode)
          in (external
              ? [
                  (960, 1280, "ios"),
                  (720, 1280, "crop"),
                  (480, 640, "ios"),
                  (720, 1280, "fit"),
                  (960, 1280, "android"),
                ]
              : [(640, 640, "ios")])) {
        final frame = await compute(_replay, (raw, w, h, mode));
        final input = await compute(prepareCameraFrame, frame);
        final baseline = await engine.detect(input.tensor, width: w, height: h);
        final timer = Stopwatch()..start();
        final live = await detectLiveNails(frame, engine);
        final ms = timer.elapsedMilliseconds;
        if (external && mode == 'ios' && w == 960) {
          // Simulate a small handheld translation on the stream, followed
          // by a covered lens. Do not store the transformed test pixels.
          final plane = frame.planes.single;
          final shifted = Uint8List(plane.bytes.length);
          for (var y = 0; y < h - 4; y++) {
            final dest = (y + 4) * plane.rowStride + 6 * 4;
            shifted.setRange(
              dest,
              dest + (w - 6) * 4,
              plane.bytes,
              y * plane.rowStride,
            );
          }
          CameraFrameData sample(Uint8List bytes) => CameraFrameData(
            width: w,
            height: h,
            format: CameraFrameFormat.bgra8888,
            planes: [
              CameraFramePlane(
                bytes: bytes,
                rowStride: plane.rowStride,
                pixelStride: 4,
              ),
            ],
          );
          // A modest exposure change used to reject the entire shifted set.
          for (int k = 0; k < shifted.length; k++) {
            if (k % 4 != 3) shifted[k] = (shifted[k] + 16).clamp(0, 255);
          }
          final moved = trackLiveNails(live, sample(shifted));
          expect(moved, isNotNull);
          for (final (i, nail) in moved!.nails.indexed) {
            final shift = nail.center - live.nails[i].center;
            expect(
              (shift - const Offset(6, 4)).distance,
              lessThanOrEqualTo(2.5),
            );
          }
          final fresh = await detectLiveNails(sample(shifted), engine);
          expect(fresh.nails, hasLength(5));
          final covered = Uint8List.fromList(shifted);
          final thumb = moved.nails.first.center;
          for (int y = thumb.dy.round() - 55; y < thumb.dy.round() + 55; y++) {
            final start = y * plane.rowStride + (thumb.dx.round() - 48) * 4;
            covered.fillRange(start, start + 96 * 4, 0);
          }
          final visible = trackLiveNails(
            live,
            sample(covered),
            allowPartial: true,
          );
          expect(visible?.nails, hasLength(4));
          expect(visible!.frame.planes.first.bytes, same(covered));
          expect(
            visible.nails.map((n) => n.id),
            isNot(contains(live.nails.first.id)),
          );
          expect(
            trackLiveNails(live, sample(shifted), allowPartial: true)?.nails,
            hasLength(5),
          );
          debugPrint(
            'MOTION fresh=${fresh.nails.length} tracked=${moved.nails.length} covered=${visible.nails.length}',
          );
          expect(
            trackLiveNails(live, sample(Uint8List(shifted.length))),
            isNull,
          );
        }
        debugPrint(
          'REPLAY ${jsonEncode({'mode': mode, 'w': w, 'h': h, 'before': _points(baseline, w, h), 'preview': _points(live.nails, w, h), 'hands': live.handAvailable, 'ms': ms})}',
        );
        results.add(live);
      }
      final lock = results.first.visibleIn(
        external ? const Size(360, 530) : const Size(320, 320),
      );
      final capture = await analysis.analyze(raw, preview: lock);
      debugPrint(
        'CAPTURE ${jsonEncode({'w': capture.width, 'h': capture.height, 'matched': lock.matchesPhoto(photo), 'after': _points(capture.nails, capture.width, capture.height)})}',
      );
      expect(capture.nails.length, lock.nails.length);
      expect(lock.matchesPhoto(capture), isTrue);
      // A different shot or a decoding failure must never put a preview mask
      // over an unrelated JPEG. The exact frame still has its own pixels.
      final fallback = await analysis.analyze(Uint8List(0), preview: lock);
      expect((fallback.width, fallback.height), (lock.width, lock.height));
      expect(lock.matchesPhoto(fallback), isTrue);
      expect(fallback.pngBytes, isNotEmpty);
      for (final (index, live) in results.indexed) {
        if (external && index == 1) {
          // A centred 9:16 crop cuts through the thumb. Require the four
          // fully visible plates, and verify any partial thumb separately.
          expect(live.nails.length, inInclusiveRange(4, 5));
          final cut = await analysis.analyze(raw, preview: live);
          expect(live.matchesPhoto(cut), isTrue);
          debugPrint(
            "CROPPED ${jsonEncode(_points(cut.nails, cut.width, cut.height))}",
          );
        } else {
          expect(live.nails.length, external ? 5 : greaterThanOrEqualTo(3));
        }
        if (external) {
          final full = await analysis.analyze(raw, preview: live);
          expect(live.matchesPhoto(full), isTrue);
          debugPrint(
            "PAIR ${jsonEncode({'index': index, 'w': full.width, 'h': full.height, 'after': _points(full.nails, full.width, full.height)})}",
          );
          // Manually checked reference centres. Cropping may legitimately
          // exclude the thumb, but a can tab in the gap is not a nail.
          for (final (x, y) in const [
            (.133, .618),
            (.266, .333),
            (.395, .268),
            (.592, .282),
            (.693, .375),
          ]) {
            if (index == 1 && x < .16 && live.nails.length == 4) continue;
            final expected = Offset(
              index == 1 ? (x - .125) / .75 : x,
              index == 3 ? .125 + .75 * y : y,
            );
            expect(
              live.nails.where(
                (n) =>
                    (Offset(
                              n.center.dx / live.width,
                              n.center.dy / live.height,
                            ) -
                            expected)
                        .distance <
                    .043,
              ),
              hasLength(1),
              reason: 'missed plate at $expected in case $index',
            );
          }
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
