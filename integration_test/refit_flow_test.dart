import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/services/nail_analysis.dart';
import 'package:offline_nail_demo/services/nail_mask_edit.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/services/nail_segmentation.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'offline refit preserves the user frame through preview and export',
    (tester) async {
      final raw = Uint8List.sublistView(
        await rootBundle.load('assets/samples/hand.jpg'),
      );
      final engine = NailAnalysisEngine();
      final local = NailSegmentationEngine();
      addTearDown(engine.close);
      addTearDown(local.close);
      final photo = await engine.analyze(raw);
      expect(photo.nails, hasLength(5));
      final codec = await ui.instantiateImageCodec(photo.pngBytes);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final renderer = NailRenderer(
        image,
        await ui.FragmentProgram.fromAsset('shaders/nail.frag'),
      );
      addTearDown(renderer.dispose);
      final base = photo.nails;
      final refitted = <NailRegion>[];
      int successes = 0;
      for (final original in base) {
        final current = original.copyWith(angle: original.angle + .44);
        final fitted = await fitManualNail(
          pngBytes: photo.pngBytes,
          id: current.id,
          center: current.center,
          imageWidth: photo.width,
          imageHeight: photo.height,
          engine: local,
        );
        final result = preserveRefitOrientation(fitted, current);
        expect(result.center, current.center);
        expect(result.angle, current.angle);
        if (fitted.label == '手动甲面') {
          expect(result, same(current));
        } else {
          successes++;
          expect(
            result.maskRgba.length,
            result.maskWidth * result.maskHeight * 4,
          );
          expect(result.maskRgba, contains(255));
          expect(result.maskWidth, greaterThanOrEqualTo(128));
          expect(result.maskHeight, greaterThanOrEqualTo(192));
          var partial = 0, solid = 0;
          for (var i = 3; i < result.maskRgba.length; i += 4) {
            final alpha = result.maskRgba[i];
            if (alpha == 255) {
              solid++;
            } else if (alpha > 0) {
              partial++;
            }
          }
          expect(
            partial,
            greaterThan(40),
            reason: 'The curved edge must be anti-aliased',
          );
          expect(
            partial / solid,
            lessThan(.09),
            reason: 'No wide feathered halo',
          );
        }
        refitted.add(result);
      }
      debugPrint('local refits $successes/${base.length}');
      expect(successes, base.length);
      final folder = await getTemporaryDirectory();
      const capture = bool.fromEnvironment('REFIT_CAPTURE');
      Future<void> save(String key, ui.Image im) async {
        final data = await im.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${folder.path}/refit-$key.png',
        ).writeAsBytes(Uint8List.sublistView(data!));
      }

      final style = NailStyle.byId('wine')!;
      final looks = {for (final n in base) n.id: style};
      for (final (label, nails) in [('first', base), ('repeat', refitted)]) {
        final rendered = await renderer.export(nails, looks, .45);
        expect(rendered.width, photo.width);
        expect(rendered.height, photo.height);
        if (capture) {
          await save(label, rendered);
          await File('${folder.path}/refit-$label.json').writeAsString(
            jsonEncode([
              for (final n in nails)
                {
                  'id': n.id,
                  'x': n.center.dx,
                  'y': n.center.dy,
                  'w': n.width,
                  'h': n.height,
                  'angle': n.angle,
                  'mw': n.maskWidth,
                  'mh': n.maskHeight,
                  'mask': base64Encode(n.maskRgba),
                },
            ]),
          );
          for (final (i, source) in base.indexed) {
            const side = 440;
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            final zoom = side / (1.28 * math.max(source.width, source.height));
            canvas.translate(side / 2, side / 2);
            canvas.scale(zoom);
            canvas.translate(-source.center.dx, -source.center.dy);
            renderer.paint(
              canvas,
              Size(photo.width.toDouble(), photo.height.toDouble()),
              nails,
              looks,
              .45,
            );
            final picture = recorder.endRecording();
            final detail = await picture.toImage(side, side);
            await save('$label-$i', detail);
            detail.dispose();
            picture.dispose();
          }
        }
        rendered.dispose();
      }
    },
  );
}
