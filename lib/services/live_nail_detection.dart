import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../models/nail_models.dart';
import 'camera_frame.dart';
import 'camera_preview_geometry.dart';
import 'nail_candidate_recovery.dart';
import 'nail_fingertip_proposals.dart';
import 'nail_hand_locator.dart';
import 'nail_segmentation.dart';

/// Raw pixels and detections belong to the very same exposure. Never attach
/// these coordinates to an independently exposed or differently cropped JPEG.
class LiveNailFrame {
  LiveNailFrame(
    this.frame,
    List<NailRegion> nails, {
    this.handAvailable = false,
  }) : nails = List.unmodifiable(nails);
  final CameraFrameData frame;
  final List<NailRegion> nails;
  final bool handAvailable;
  int get width =>
      frame.clockwiseQuarterTurns.isOdd ? frame.height : frame.width;
  int get height =>
      frame.clockwiseQuarterTurns.isOdd ? frame.width : frame.height;
  Size get size => Size(width.toDouble(), height.toDouble());

  LiveNailFrame visibleIn(Size viewport) {
    final geometry = PreviewGeometry.cover(
      imageSize: size,
      viewportSize: viewport,
    );
    return LiveNailFrame(
      frame,
      nails.where(geometry.isVisible).toList(),
      handAvailable: handAvailable,
    );
  }

  /// Require a unique, nearby counterpart for each visible plate. When the
  /// aspect ratio changes, allow a centred sensor crop in either direction.
  /// Equal counts by themselves are not evidence of equal identities.
  bool matchesPhoto(AnalysisResult photo) {
    if (nails.isEmpty ||
        photo.nails.length != nails.length ||
        photo.width <= 0 ||
        photo.height <= 0) {
      return false;
    }
    final sx = photo.width / width, sy = photo.height / height;
    final center = Offset(photo.width / 2, photo.height / 2);
    for (final scale in {math.min(sx, sy), math.max(sx, sy)}) {
      final matched = <int>{};
      for (final nail in nails) {
        final expected =
            center + (nail.center - size.center(Offset.zero)) * scale;
        final span = math.max(nail.width, nail.height) * scale;
        final radius = (span * .60).clamp(
          3.0,
          math.max(3.0, math.min(photo.width, photo.height) * .065),
        );
        final nearby = photo.nails.where(
          (n) =>
              n.enabled &&
              (n.center - expected).distance <= radius &&
              math.max(n.width, n.height) >= span * .45 &&
              math.max(n.width, n.height) <= span * 2.2,
        );
        if (nearby.length != 1 || !matched.add(nearby.single.id)) break;
      }
      if (matched.length == nails.length) return true;
    }
    return false;
  }
}

typedef _Input = ({
  PreparedCameraFrame coarse,
  Uint8List bytes,
  int width,
  int height,
});

_Input _prepare(CameraFrameData frame) {
  final small = uprightCameraImage(frame, maxEdge: 512);
  return (
    coarse: prepareCameraFrame(frame),
    bytes: img.encodePng(small, level: 1),
    width: small.width,
    height: small.height,
  );
}

Future<List<HandObservation>> _observe(Uint8List bytes) async {
  try {
    return await locateNailHands(bytes: bytes);
  } catch (_) {
    // Segmentation also works on partial hands and without the native plugin.
    return const [];
  }
}

Future<LiveNailFrame> detectLiveNails(
  CameraFrameData frame,
  NailSegmentationEngine engine,
) async {
  final input = await compute(_prepare, frame);
  final hands = await _observe(input.bytes);
  final coarse = input.coarse;
  var nails = await checkFingertips(
    bytes: input.bytes,
    tensor: coarse.tensor,
    width: input.width,
    height: input.height,
    hands: hands,
    coarse: const [],
    engine: engine,
    fastPreview: true,
  );
  if (nails.length < 4 || hands.length > 1) {
    // Whole-frame detection also works on partial hands or a missing plugin.
    final full = await engine.detect(
      coarse.tensor,
      width: input.width,
      height: input.height,
      hands: hands,
    );
    nails = _merge(full, nails);
  }
  final sx = coarse.width / input.width, sy = coarse.height / input.height;
  return LiveNailFrame(
    frame,
    [
      for (final n in nails)
        n.copyWith(
          center: Offset(n.center.dx * sx, n.center.dy * sy),
          width: n.width * sx,
          height: n.height * sy,
        ),
    ]..sort((a, b) => a.center.dx.compareTo(b.center.dx)),
    handAvailable: hands.isNotEmpty,
  );
}

/// Re-evaluate small coarse detections too. A weak whole-frame blob may
/// overlap a real plate but have the wrong centre, size or orientation.
Future<List<NailRegion>> checkFingertips({
  required Uint8List bytes,
  required Float32List tensor,
  required int width,
  required int height,
  required List<HandObservation> hands,
  required List<NailRegion> coarse,
  required NailSegmentationEngine engine,
  bool fastPreview = false,
}) async {
  final size = Size(width.toDouble(), height.toDouble());
  final proposals = hands.isEmpty
      ? silhouetteProposals(tensor, size)
      : const <TipProposal>[];
  if (hands.isEmpty && proposals.isEmpty) return coarse;
  try {
    var local = await recoverPhotoNails(
      pngBytes: bytes,
      imageWidth: width,
      imageHeight: height,
      nails: const [],
      hands: hands,
      predictCrop: engine.predictPhotoCrop,
      previewView: engine.predictPhotoView,
      fastPreview: fastPreview,
      proposals: proposals,
    );
    // A partial native hand can have one weak landmark even when all plates
    // are visible. Only probe unmatched tips from the same foreground group.
    // Each addition still has to pass the two-view mask check.
    if (hands.length == 1 && local.length < 5) {
      final tips = silhouetteProposals(tensor, size);
      bool overlaps(TipProposal p) {
        final expected = p.tip + p.down * (p.length * .22);
        return local.any(
          (n) =>
              (n.center - expected).distance <
              math.max(p.length * .75, n.width * .85),
        );
      }

      final missing = tips.where((p) => !overlaps(p)).toList();
      if (missing.isNotEmpty &&
          tips.length - missing.length >= math.min(local.length, 2)) {
        try {
          final extended = await recoverPhotoNails(
            pngBytes: bytes,
            imageWidth: width,
            imageHeight: height,
            nails: local,
            hands: const [],
            predictCrop: engine.predictPhotoCrop,
            previewView: engine.predictPhotoView,
            proposals: missing,
          );
          if (extended.length >= 3 && extended.length <= 5) local = extended;
        } catch (_) {
          // Keep independently verified detections when a second crop fails.
        }
      }
    }
    // A silhouette alone is ambiguous. Only trust it if multiple separate
    // fingertips passed the independent local checks.
    if (local.isEmpty || (hands.isEmpty && local.length < 3)) return coarse;
    return _merge(coarse, local);
  } catch (_) {
    return coarse;
  }
}

List<NailRegion> _merge(List<NailRegion> coarse, List<NailRegion> local) {
  if (local.isEmpty) return coarse;
  bool covered(NailRegion n) => local.any(
    (v) =>
        (v.center - n.center).distance <
        math.max(math.max(n.width, n.height), math.max(v.width, v.height)) *
            .72,
  );
  final merged = <NailRegion>[...coarse.where((n) => !covered(n))];
  var id = coarse.fold(0, (max, n) => math.max(n.id + 1, max));
  for (final n in local) {
    if (merged.length >= 12) break;
    merged.add(
      NailRegion(
        id: id++,
        label: n.label,
        center: n.center,
        width: n.width,
        height: n.height,
        angle: n.angle,
        maskRgba: n.maskRgba,
        maskWidth: n.maskWidth,
        maskHeight: n.maskHeight,
      ),
    );
  }
  return merged;
}
