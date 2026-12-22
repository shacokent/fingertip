import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../models/press_on.dart';
import 'press_art/artboard.dart';
import 'press_on_gems.dart';
import 'press_on_studio.dart';

/// The rounded base sits at y=150. Each tip is clipped just once, after the
/// paint layers have been composited, so there is no white fringe.
Path tipOutline(TipShape shape) {
  final path = Path()..moveTo(0, 105);
  switch (shape) {
    case TipShape.short:
      path
        ..cubicTo(0, 68, -1, 39, 5, 24)
        ..cubicTo(14, -8, 86, -8, 95, 24)
        ..cubicTo(101, 39, 100, 68, 100, 105);
    case TipShape.oval:
      path
        ..cubicTo(0, 47, 9, 0, 50, 0)
        ..cubicTo(91, 0, 100, 47, 100, 105);
    case TipShape.almond:
      path
        ..cubicTo(0, 62, 23, 0, 50, 0)
        ..cubicTo(77, 0, 100, 62, 100, 105);
    case TipShape.ballerina:
      path
        ..cubicTo(0, 78, 12, 30, 17, 6)
        ..quadraticBezierTo(18, 0, 25, 0)
        ..lineTo(75, 0)
        ..quadraticBezierTo(82, 0, 83, 6)
        ..cubicTo(88, 30, 100, 78, 100, 105);
  }
  return path
    ..cubicTo(100, 138, 83, 150, 50, 150)
    ..cubicTo(17, 150, 0, 138, 0, 105)
    ..close();
}

Path placedTipOutline(
  PressOnKit kit, {
  int slot = 0,
  TipHand hand = TipHand.left,
}) {
  final outline = kit.piece(slot, hand)?.outline ?? kit.design?.profile.outline;
  if (outline == null) return tipOutline(kit.shape);
  // Tray orientation has the root on top. Rotate, never mirror the artwork.
  return outline.transform(
    Float64List.fromList([
      -1,
      0,
      0,
      0,
      0,
      -1,
      0,
      0,
      0,
      0,
      1,
      0,
      100,
      150,
      0,
      1,
    ]),
  );
}

/// Extra space for the free ends of ribbons and raised ornaments.
double tipMargin(PressOnKit kit, int slot, TipHand hand) {
  final d = kit.design;
  return d == null || !d.hasRelief(hand.position(slot))
      ? 0
      : d.margin(hand.position(slot));
}

void _legacyArt(Canvas canvas, PressOnKit kit, int slot, TipHand hand) {
  // The two rows have the same width order. Only the silver ring changes
  // places between slots 2 and 4. Do not reverse the other fingers.
  if (kit == PressOnKit.lagoon &&
      hand == TipHand.right &&
      (slot == 1 || slot == 3)) {
    slot = 4 - slot;
  }
  switch (kit.collection) {
    case TipCollection.jewels:
      throw StateError('Missing front drawing for ${kit.name}');
    case TipCollection.gems:
      paintGemTip(canvas, kit.name, slot);
    case TipCollection.studio:
      paintStudioTip(canvas, kit.name, slot);
  }
}

const _plateWidth = 280;

// Supersample tiny glitter and metal facets before reducing them to a
// thumbnail or a small finger. Otherwise sub-pixel dots can become noisy.
Image renderTipTexture(
  PressOnKit kit,
  int slot, {
  bool thumbnail = false,
  TipHand hand = TipHand.left,
  double gloss = .65,
  double lamp = -math.pi * .75,
}) {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final full = thumbnail || kit.design != null || kit.isScanned;
  final width = thumbnail
      ? 128
      : full
      ? _plateWidth
      : 400;
  final height = full ? (width * kit.aspect(slot, hand: hand)).round() : 600;
  final pad = (width * tipMargin(kit, slot, hand)).ceil();
  if (full) {
    canvas.translate(pad.toDouble(), 0);
    paintPressOn(
      canvas,
      kit,
      slot,
      Size(width.toDouble(), height.toDouble()),
      hand: hand,
      gloss: gloss,
      lamp: lamp,
    );
  } else {
    canvas.scale(4);
    _legacyArt(canvas, kit, slot, hand);
  }
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(width + 2 * pad, height);
  } finally {
    picture.dispose();
  }
}

/// Use the same vector plate on the strip, in the close-up and on the hand.
/// All highlights are in the tip's local coordinates, relative to the lamp.
void paintPressOn(
  Canvas canvas,
  PressOnKit kit,
  int slot,
  Size size, {
  Image? artwork,
  TipHand hand = TipHand.left,
  double gloss = .65,
  double lamp = -math.pi * .75,
  bool shadow = false,
}) {
  canvas.save();
  canvas.scale(size.width / 100, size.height / 150);
  final path = placedTipOutline(kit, slot: slot, hand: hand);
  const bounds = Rect.fromLTWH(0, 0, 100, 150);
  final dx = math.cos(lamp), dy = math.sin(lamp);
  if (shadow) {
    canvas.drawPath(
      path.shift(Offset(-dx * 1.35, -dy * 1.3)),
      Paint()
        ..color = Color.fromRGBO(52, 22, 14, .20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.35),
    );
  }
  final design = kit.design;
  final scanned = kit.piece(slot, hand);
  if (design != null || scanned != null) {
    if (artwork == null && scanned != null) {
      canvas.translate(100, 150);
      canvas.scale(-1, -1);
      scanned.paint(
        canvas,
        gloss: gloss,
        direction: -math.sin(lamp + .75 * math.pi),
      );
    } else if (artwork == null) {
      canvas.translate(100, 150);
      canvas.scale(-1, -150 / (100 * kit.aspect(slot, hand: hand)));
      drawFrontDesign(
        canvas,
        design!,
        hand.position(slot),
        100,
        direction: -math.sin(lamp + .75 * math.pi),
        gloss: gloss,
      );
    } else {
      final pad =
          (_plateWidth * tipMargin(kit, slot, hand)).ceil() * 100 / _plateWidth;
      canvas.drawImageRect(
        artwork,
        Rect.fromLTWH(
          0,
          0,
          artwork.width.toDouble(),
          artwork.height.toDouble(),
        ),
        Rect.fromLTWH(-pad, 0, 100 + 2 * pad, 150),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.restore();
    return;
  }
  canvas.clipPath(path);
  // Composite the artwork and reflections together at the finished tip's
  // own opacity, applying the anti-aliased outline just once.
  canvas.saveLayer(bounds, Paint());
  if (artwork == null) {
    _legacyArt(canvas, kit, slot, hand);
  } else {
    canvas.drawImageRect(
      artwork,
      Rect.fromLTWH(0, 0, artwork.width.toDouble(), artwork.height.toDouble()),
      bounds,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
  canvas.drawRect(
    bounds,
    Paint()
      ..shader = Gradient.linear(
        const Offset(0, 75),
        const Offset(100, 75),
        const [
          Color(0x572D131A),
          Color(0x17260B0E),
          Color(0x00FFFFFF),
          Color(0x18291016),
          Color(0x62251115),
        ],
        [0, .16, .48 + dx * .09, .84, 1],
      ),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = const Color(0x3238201C),
  );
  if (gloss > 0) {
    final center = Offset(50 + dx * 23, 72 + dy * 33);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(.08 * dx);
    canvas.scale(1, 2.95);
    canvas.drawCircle(
      Offset.zero,
      17,
      Paint()
        ..shader = Gradient.radial(
          Offset.zero,
          17,
          [
            Color.fromRGBO(255, 255, 255, .66 * gloss),
            Color.fromRGBO(255, 254, 251, .20 * gloss),
            const Color(0x00FFFDFB),
          ],
          const [0, .32, 1],
        ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2.7, -8, 4.4, 11),
        const Radius.circular(2.2),
      ),
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, .46 * gloss)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8),
    );
    canvas.restore();
  }
  canvas.restore();
  canvas.restore();
}

/// A single high-resolution transparent plate, with no text or photo content.
Future<Uint8List> tipPng(
  PressOnKit kit,
  int slot, {
  TipHand hand = TipHand.left,
}) async {
  const width = 800;
  final height = (width * kit.aspect(slot, hand: hand)).round();
  final pad = (width * tipMargin(kit, slot, hand)).ceil();
  final recorder = PictureRecorder();
  paintPressOn(
    Canvas(recorder)..translate(pad.toDouble(), 0),
    kit,
    slot,
    Size(width.toDouble(), height.toDouble()),
    hand: hand,
  );
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(width + 2 * pad, height);
    try {
      final bytes = (await image.toByteData(format: ImageByteFormat.png))!;
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}
