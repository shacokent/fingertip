import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/services/camera_frame.dart';
import 'package:offline_nail_demo/services/live_nail_detection.dart';
import 'package:offline_nail_demo/services/live_nail_tracking.dart';

final _plates = [
  for (var i = 0; i < 2; i++)
    NailRegion(
      id: i,
      label: 'test $i',
      center: Offset(45 + 86.0 * i, 50 + 20.0 * i),
      width: 30,
      height: 40,
      angle: .08 * i,
      maskWidth: 1,
      maskHeight: 1,
      maskRgba: Uint8List.fromList([255, 255, 255, 255]),
    ),
];

// Generate a small upright fixture into a padded, sensor-oriented buffer.
CameraFrameData _scene({
  int dx = 0,
  int dy = 0,
  int turn = 0,
  bool mirror = false,
  bool bgra = false,
  bool cover = false,
  bool flat = false,
  bool absent = false,
  int exposure = 0,
  int pad = 8,
}) {
  const w = 180, h = 120;
  final width = turn.isOdd ? h : w, height = turn.isOdd ? w : h;
  final step = bgra ? 4 : 1, stride = width * step + pad;
  final bytes = Uint8List(stride * height - pad);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var luma = 57;
      for (final nail in _plates) {
        if (absent) break;
        final u = x - nail.center.dx.toInt() - dx;
        final v = y - nail.center.dy.toInt() - dy;
        if (u.abs() <= 16 && v.abs() <= 21) {
          luma = flat ? 155 : 155 + u + v + ((u + 2 * v) % 13);
          if (cover && nail.id == 1 && u.abs() <= 13 && v.abs() <= 17) {
            luma = 92;
          }
        }
      }
      final uprightX = mirror ? w - x - 1 : x;
      final (rx, ry) = switch (turn) {
        0 => (uprightX, y),
        1 => (y, w - uprightX - 1),
        2 => (w - uprightX - 1, h - y - 1),
        _ => (h - y - 1, uprightX),
      };
      bytes[ry * stride + rx * step + (bgra ? 1 : 0)] = (luma + exposure).clamp(
        0,
        255,
      );
    }
  }
  return CameraFrameData(
    width: width,
    height: height,
    clockwiseQuarterTurns: turn,
    mirror: mirror,
    format: bgra ? CameraFrameFormat.bgra8888 : CameraFrameFormat.yuv420,
    planes: [
      CameraFramePlane(bytes: bytes, rowStride: stride, pixelStride: step),
      if (!bgra)
        for (int i = 0; i < 2; i++)
          CameraFramePlane(
            bytes: Uint8List(width * height ~/ 2),
            rowStride: width,
            pixelStride: 2,
          ),
    ],
  );
}

void main() {
  test('translation keeps plate identities and binds the new pixels', () {
    final shot = LiveNailFrame(_scene(), _plates, handAvailable: true);
    for (final delta in [
      Offset.zero,
      const Offset(7, -5),
      const Offset(-4, 8),
      Offset.zero,
    ]) {
      final current = _scene(
        dx: delta.dx.toInt(),
        dy: delta.dy.toInt(),
        pad: 4,
      );
      final update = trackLiveNails(shot, current)!;
      expect(update.frame, same(current));
      expect(update.handAvailable, isTrue);
      for (final (i, n) in update.nails.indexed) {
        expect(n.id, _plates[i].id);
        expect(n.center, _plates[i].center + delta);
        expect(n.maskRgba, same(_plates[i].maskRgba));
      }
    }
    expect(shot.nails.first.center, const Offset(45, 50));
  });
  test('upright shifts respect rotations, mirror and row padding', () {
    for (final bgra in [true, false]) {
      for (int turn = 0; turn < 4; turn++) {
        for (final mirror in [false, true]) {
          final base = _scene(turn: turn, mirror: mirror, bgra: bgra);
          final next = _scene(
            turn: turn,
            mirror: mirror,
            bgra: bgra,
            dx: -6,
            dy: 4,
            pad: 19,
          );
          final result = trackLiveNails(LiveNailFrame(base, _plates), next)!;
          expect(result.nails.first.center, const Offset(39, 54));
        }
      }
    }
  });
  test(
    'the preview follows exposure changes without borrowing a covered nail',
    () {
      for (final bgra in [false, true]) {
        final anchor = LiveNailFrame(_scene(bgra: bgra), _plates);
        for (final exposure in [-17, 16]) {
          final latest = _scene(bgra: bgra, dx: 7, dy: 5, exposure: exposure);
          final moved = trackLiveNails(anchor, latest, allowPartial: true)!;
          expect(moved.nails, hasLength(2));
          expect(moved.frame, same(latest));
          for (final nail in moved.nails) {
            expect(nail.center, _plates[nail.id].center + const Offset(7, 5));
          }
          final covered = _scene(
            bgra: bgra,
            dx: 7,
            dy: 5,
            exposure: exposure,
            cover: true,
          );
          final one = trackLiveNails(anchor, covered, allowPartial: true)!;
          expect(one.nails.single.id, 0);
          expect(one.frame, same(covered));
          expect(
            trackLiveNails(anchor, latest, allowPartial: true)!.nails,
            hasLength(2),
          );
          expect(
            trackLiveNails(
              anchor,
              _scene(bgra: bgra, absent: true),
              allowPartial: true,
            ),
            isNull,
          );
        }
      }
    },
  );
  test('strict matching rejects a partly covered or missing set', () {
    final shot = LiveNailFrame(_scene(), _plates);
    expect(trackLiveNails(shot, _scene(cover: true)), isNull);
    expect(trackLiveNails(shot, _scene(dx: 30)), isNull);
    expect(trackLiveNails(shot, _scene(absent: true)), isNull);
  });
  test('flat plates need stable surrounding evidence', () {
    final shot = LiveNailFrame(_scene(flat: true), _plates);
    expect(trackLiveNails(shot, _scene(flat: true)), isNotNull);
    expect(trackLiveNails(shot, _scene(flat: true, dx: 8)), isNull);
    final blank = _scene(absent: true);
    expect(trackLiveNails(LiveNailFrame(blank, _plates), blank), isNull);
  });
  test('incompatible frames and duplicate plates fail closed', () {
    final base = _scene();
    final shot = LiveNailFrame(base, _plates);
    expect(trackLiveNails(shot, _scene(mirror: true)), isNull);
    expect(trackLiveNails(shot, _scene(turn: 2)), isNull);
    expect(
      trackLiveNails(
        shot,
        CameraFrameData(
          width: base.width,
          height: base.height,
          format: base.format,
          planes: const [],
        ),
      ),
      isNull,
    );
    expect(
      trackLiveNails(
        LiveNailFrame(base, [
          _plates.first,
          _plates.last.copyWith(center: _plates.first.center),
        ]),
        base,
      ),
      isNull,
    );
    expect(trackLiveNails(LiveNailFrame(base, []), base), isNull);
  });
}
