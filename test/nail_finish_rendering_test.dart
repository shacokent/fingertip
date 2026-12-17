import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';

const _width = 144, _height = 160;

Future<NailRenderer> _renderer(void Function(Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    return NailRenderer(
      await picture.toImage(_width, _height),
      await ui.FragmentProgram.fromAsset('shaders/nail.frag'),
    );
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _paint(
  NailRenderer renderer,
  NailRegion nail,
  double gloss,
) async {
  final image = await renderer.export(
    [nail],
    {nail.id: NailStyle.byId('wine')!},
    gloss,
    lightDirection: 0,
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

double _lum(Uint8List pixels, int x, int y) {
  final i = (y * _width + x) * 4;
  return .2126 * pixels[i] + .7152 * pixels[i + 1] + .0722 * pixels[i + 2];
}

void main() {
  testWidgets(
    'gloss picks up the photographed light strip, not a flat white base',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await _renderer((canvas) {
          canvas.drawColor(const Color(0xFFE1BEBA), BlendMode.src);
          final white = Paint()..color = Colors.white;
          canvas.drawRect(const Rect.fromLTWH(52, 65, 5, 32), white);
          canvas.drawRect(const Rect.fromLTWH(28, 103, 86, 33), white);
        });
        try {
          final nail = NailRegion.manual(
            0,
            const Offset(72, 80),
            144,
          ).copyWith(width: 112, height: 158);
          final glossy = await _paint(renderer, nail, 1);
          final matte = await _paint(renderer, nail, 0);
          double gain(int x, int y) => _lum(glossy, x, y) - _lum(matte, x, y);
          expect(
            gain(54, 80),
            greaterThan(65),
            reason:
                'A narrow reflection on the opposite side of the virtual light is preserved.',
          );
          expect(
            gain(54, 117),
            lessThan(25),
            reason:
                'An evenly white plate should not turn into a large glare patch.',
          );
          expect(
            (_lum(matte, 54, 80) - _lum(matte, 44, 80)).abs(),
            lessThan(20),
          );
          expect(_lum(glossy, 54, 80) - _lum(glossy, 44, 80), greaterThan(45));
        } finally {
          renderer.dispose();
        }
      });
    },
  );

  testWidgets(
    'a shifted plate shades its own sidewalls without a painted border',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await _renderer(
          (c) => c.drawColor(const Color(0xffdfbdac), BlendMode.src),
        );
        try {
          // A narrow plate inside a generously padded crop. Its centerline
          // differs from the rectangle center by nearly a quarter of the crop.
          final mask = Uint8List(128 * 128 * 4);
          for (var y = 10; y < 118; y++) {
            mask.fillRange((y * 128 + 8) * 4, (y * 128 + 72) * 4, 255);
          }
          final nail = NailRegion(
            id: 1,
            label: '测试',
            center: const Offset(72, 80),
            width: 128,
            height: 128,
            angle: 0,
            maskRgba: mask,
            maskWidth: 128,
            maskHeight: 128,
          );
          final result = await _paint(renderer, nail, 0);
          final left = _lum(result, 18, 80), right = _lum(result, 77, 80);
          final middle = _lum(result, 48, 80);
          expect(left, closeTo(right, 3));
          expect(middle - left, greaterThan(7));
          expect(middle - right, greaterThan(7));
          for (final x in [15, 80]) {
            final i = (80 * _width + x) * 4;
            expect(result.sublist(i, i + 4), [223, 189, 172, 255]);
          }
        } finally {
          renderer.dispose();
        }
      });
    },
  );

  testWidgets('light samples ignore skin around a narrow partial nail', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final mask = Uint8List(128 * 128 * 4);
      for (var y = 8; y < 120; y++) {
        mask.fillRange((y * 128 + 56) * 4, (y * 128 + 72) * 4, 255);
      }
      final nail = NailRegion(
        id: 0,
        label: '测试',
        center: const Offset(72, 80),
        width: 128,
        height: 128,
        angle: 0,
        maskRgba: mask,
        maskWidth: 128,
        maskHeight: 128,
      );
      Future<Uint8List> withSurround(Color color) async {
        final renderer = await _renderer((canvas) {
          canvas.drawColor(color, BlendMode.src);
          canvas.drawRect(
            const Rect.fromLTWH(64, 24, 16, 112),
            Paint()..color = Colors.white,
          );
        });
        try {
          return await _paint(renderer, nail, 1);
        } finally {
          renderer.dispose();
        }
      }

      final dark = await withSurround(Colors.black);
      final pale = await withSurround(Colors.white);
      for (final x in [65, 70, 72, 77]) {
        expect(_lum(dark, x, 80), closeTo(_lum(pale, x, 80), 1));
      }
    });
  });
}
