import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';

const _width = 200, _height = 164;

Future<Image> _draw(void Function(Canvas) draw) async {
  final recorder = PictureRecorder();
  draw(Canvas(recorder));
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(_width, _height);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _pixels(Image image) async {
  try {
    return Uint8List.sublistView((await image.toByteData())!);
  } finally {
    image.dispose();
  }
}

// Compare each half independently to catch accidental changes to regular polish.
Uint8List _half(Uint8List pixels, {bool right = false}) {
  const row = _width * 4, half = row ~/ 2;
  final result = BytesBuilder(copy: false);
  for (var i = right ? half : 0; i < pixels.length; i += row) {
    result.add(Uint8List.sublistView(pixels, i, i + half));
  }
  return result.takeBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'coat only affects polish, while the finished tip responds to lighting',
    () async {
      final renderer = NailRenderer(
        await _draw(
          (canvas) => canvas.drawColor(const Color(0xffd9b39b), BlendMode.src),
        ),
        await FragmentProgram.fromAsset('shaders/nail.frag'),
      );
      addTearDown(renderer.dispose);
      final nails = [
        for (var i = 0; i < 2; i++)
          NailRegion.manual(
            i,
            Offset(50.0 + 100 * i, 88),
            _width.toDouble(),
          ).copyWith(width: 66, height: 100, angle: .08),
      ];
      final styles = {
        0: PressOnStyle(PressOnKit.lagoon, 1),
        1: NailStyle.byId('wine')!,
      };
      Future<Uint8List> render({
        double? coat,
        double gloss = 1,
        double lamp = 0,
      }) async => _pixels(
        await renderer.export(
          nails,
          styles,
          gloss,
          coatAmounts: coat == null ? const {} : {0: coat, 1: coat},
          lightDirection: lamp,
        ),
      );

      final base = await render();
      final thin = await render(coat: 0);
      final thick = await render(coat: 2);
      final tip = _half(base);
      expect(listEquals(tip, _half(thin)), isTrue);
      expect(listEquals(tip, _half(thick)), isTrue);
      expect(
        listEquals(_half(thin, right: true), _half(thick, right: true)),
        isFalse,
      );
      expect(listEquals(tip, _half(await render(gloss: 0))), isFalse);
      expect(listEquals(tip, _half(await render(lamp: 2.2))), isFalse);

      final preview = await _pixels(
        await _draw(
          (canvas) => renderer.paint(
            canvas,
            const Size(200, 164),
            nails,
            styles,
            1,
            coatAmounts: const {0: 2, 1: 0},
            lightDirection: 0,
          ),
        ),
      );
      expect(listEquals(preview, thin), isTrue);

      // Reusing the same renderer must invalidate cached plates when the
      // active row, top coat or lamp changes, including on nonmetallic tips.
      final left = PressOnStyle(PressOnKit.kiss, 3);
      styles[0] = left;
      final front = _half(await render());
      styles[0] = left.change(hand: TipHand.right);
      expect(listEquals(_half(await render()), front), isFalse);
      styles[0] = left;
      expect(listEquals(_half(await render()), front), isTrue);
      expect(listEquals(_half(await render(gloss: 0)), front), isFalse);
      expect(listEquals(_half(await render(lamp: 1.5)), front), isFalse);
      expect(listEquals(_half(await render(coat: 0)), front), isTrue);
    },
  );
}
