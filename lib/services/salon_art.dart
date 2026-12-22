import 'dart:ui';

import '../models/nail_models.dart';
import 'salon_painted_art.dart';
import 'salon_ribbon_art.dart';

/// Record the full design in the same tip-to-root coordinates as DIY art.
/// The renderer maps it to the actual nail before applying lighting and coat.
Image renderSalonArt(NailStyle style, {int scale = 4}) {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale.toDouble());
  canvas.drawColor(style.color, BlendMode.src);
  switch (style.pattern.artwork!) {
    case NailArtwork.ribbon:
      paintRibbonArt(canvas, style);
    case NailArtwork.painted:
      paintSalonArt(canvas, style);
  }
  final picture = recorder.endRecording();
  try {
    // Queue the raster work on the engine. A whole-hand change can use the
    // image on the very first frame without flashing a plain base colour.
    return picture.toImageSync(100 * scale, 150 * scale);
  } finally {
    picture.dispose();
  }
}
