import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/polish_shape.dart';
import 'package:offline_nail_demo/services/nail_renderer.dart';
import 'package:offline_nail_demo/widgets/polish_shape_picker.dart';

Future<NailRenderer> _renderer() async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xffedf0ee), BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return NailRenderer(
      await picture.toImage(256, 256),
      await FragmentProgram.fromAsset('shaders/nail.frag'),
    );
  } finally {
    picture.dispose();
  }
}

final _nail = NailRegion.manual(
  1,
  const Offset(128, 150),
  256,
).copyWith(width: 80, height: 120);

Future<Uint8List> _pixels(
  NailRenderer renderer,
  NailRegion nail, {
  PolishShape? shape,
  double? length,
  NailStyle? style,
  bool preview = false,
}) async {
  final styles = {nail.id: style ?? NailStyle.byId('wine')!};
  final shapes = {nail.id: ?shape};
  final shapeLengths = {nail.id: ?length};
  final Image image;
  if (preview) {
    final recorder = PictureRecorder();
    renderer.paint(
      Canvas(recorder),
      const Size.square(256),
      [nail],
      styles,
      .65,
      shapes: shapes,
      shapeLengths: shapeLengths,
    );
    final picture = recorder.endRecording();
    image = await picture.toImage(256, 256);
    picture.dispose();
  } else {
    image = await renderer.export(
      [nail],
      styles,
      .65,
      shapes: shapes,
      shapeLengths: shapeLengths,
    );
  }
  try {
    final data = await image.toByteData(format: ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

bool _painted(Uint8List pixels, int x, int y) =>
    pixels[(y * 256 + x) * 4 + 1] < 205;

void main() {
  test(
    'extension values belong to the plan, preserve mixed shapes and reset independently',
    () {
      const original = PolishShapes();
      final longer = original.setLength(.65);
      expect(original.lengthOf(1), 0);
      expect(longer[1], PolishShape.round);
      expect(longer.lengthOf(2), .65);
      final mixed = longer
          .setFinger(1, PolishShape.square)
          .setLength(.94, id: 1)
          .setFinger(2, PolishShape.almond);
      expect(mixed.lengthOf(1), .94);
      expect(mixed.lengthOf(2), .65);
      expect(mixed.setFinger(1, PolishShape.square), same(mixed));
      expect(mixed.setLength(.94, id: 1), same(mixed));
      expect(mixed.setFinger(1, PolishShape.oval).lengthOf(1), .94);
      expect(mixed.setHand(PolishShape.squoval).lengthOf(1), .94);
      final shorter = mixed.setLength(0);
      expect(shorter[1], PolishShape.square);
      expect(shorter[2], PolishShape.almond);
      expect(shorter.lengthOf(1), PolishShapes.minLength);
      expect(shorter.lengthOf(2), PolishShapes.minLength);
      final full = shorter.setLength(5);
      expect(full[1], PolishShape.square);
      expect(full.lengthOf(3), PolishShapes.maxLength);
      expect(full.setLength(double.nan), same(full));
      final cleared = mixed.setFinger(1, PolishShape.natural);
      expect(cleared.lengthOf(1), 0);
      expect(
        cleared.setFinger(1, PolishShape.oval).lengthOf(1),
        PolishShape.oval.length,
      );
      expect(cleared.lengthOf(2), .65);
      final other = NailRegion.manual(2, const Offset(220, 150), 256);
      expect(mixed.lengthsForNails([_nail, other]), {1: .94, 2: .65});
      expect(cleared.lengthsForNails([_nail, other]), {2: .65});
      expect(mixed.lengthsForNails([_nail, other.copyWith(enabled: false)]), {
        1: .94,
      });
      expect(
        mixed.setHand(PolishShape.natural).lengthsForNails([_nail, other]),
        isEmpty,
      );
    },
  );

  testWidgets(
    'small screen length controls are always present and bracket every edit once',
    (tester) async {
      var shapes = const PolishShapes();
      var starts = 0, ends = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: Center(
                child: SizedBox(
                  width: 320,
                  child: StatefulBuilder(
                    builder: (_, setState) => PolishShapePicker(
                      active: shapes[1],
                      single: false,
                      scope: const SizedBox(
                        width: 124,
                        height: 40,
                        child: Text('整手　单指'),
                      ),
                      length: shapes.lengthOf(1),
                      onSelected: (shape) =>
                          setState(() => shapes = shapes.setHand(shape)),
                      onLengthStart: () => starts++,
                      onLengthChanged: (v) =>
                          setState(() => shapes = shapes.setLength(v)),
                      onLengthEnd: () => ends++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final slider = find.byKey(const ValueKey('polish-length-slider'));
      expect(
        tester.getSize(find.byType(PolishShapePicker)).height,
        lessThanOrEqualTo(170),
      );
      expect(find.text('缩短'), findsOneWidget);
      expect(find.text('拉长'), findsOneWidget);
      await tester.tap(find.text('拉长'));
      await tester.pumpAndSettle();
      expect(shapes[1], PolishShape.round);
      expect(shapes.lengthOf(1), .05);
      expect((starts, ends), (1, 1));
      await tester.tap(find.text('平头'));
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect((starts, ends), (2, 2));
      expect(shapes.lengthOf(1), PolishShapes.maxLength);
      await tester.tap(find.text('缩短'));
      await tester.pumpAndSettle();
      expect(shapes.lengthOf(1), 1.15);
      expect((starts, ends), (3, 3));
      await tester.drag(slider, const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(shapes[1], PolishShape.square);
      expect(shapes.lengthOf(1), PolishShapes.minLength);
      expect((starts, ends), (4, 4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'mixed hand buttons ask for relative steps and the slider requests one length',
    (tester) async {
      final adjustments = <double>[];
      final absolute = <double>[];
      var starts = 0, ends = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PolishShapePicker(
              active: PolishShape.almond,
              single: false,
              scope: const Text('整手'),
              onSelected: (_) {},
              onLengthChanged: absolute.add,
              onLengthNudge: adjustments.add,
              onLengthStart: () => starts++,
              onLengthEnd: () => ends++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('缩短'));
      await tester.tap(find.text('拉长'));
      expect(adjustments, [-.05, .05]);
      expect((starts, ends), (0, 0));
      expect(absolute, isEmpty);
      await tester.drag(find.byType(Slider), const Offset(200, 0));
      await tester.pumpAndSettle();
      expect((starts, ends), (1, 1));
      expect(absolute.last, greaterThan(PolishShape.almond.length));
    },
  );

  testWidgets(
    'custom lengths extend each style consistently in hit tests, preview and export',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await _renderer();
        try {
          for (final shape in PolishShape.values.where(
            (s) => s != PolishShape.natural,
          )) {
            final short = await _pixels(
              renderer,
              _nail,
              shape: shape,
              length: .08,
            );
            final long = await _pixels(
              renderer,
              _nail,
              shape: shape,
              length: .85,
            );
            final preview = await _pixels(
              renderer,
              _nail,
              shape: shape,
              length: .85,
              preview: true,
            );
            expect(long, orderedEquals(preview), reason: shape.name);
            expect(_painted(short, 128, 65), isFalse);
            expect(_painted(long, 128, 65), isTrue);
            const point = Offset(128, 65);
            expect(
              renderer.hitsShape(_nail, shape, point, length: .08),
              isFalse,
            );
            expect(
              renderer.hitsShape(_nail, shape, point, length: .85),
              isTrue,
            );
            expect(_painted(long, 128, 201), isTrue);
            expect(_painted(long, 128, 212), isFalse);
          }
        } finally {
          renderer.dispose();
        }
      });
    },
  );

  test('new nails inherit only the whole-hand choice in each plan', () {
    const hand = PolishShapes(PolishShape.oval);
    final one = hand.setFinger(_nail.id, PolishShape.ballerina);
    final restored = one.setFinger(_nail.id, PolishShape.natural);
    final added = NailRegion.manual(2, const Offset(210, 150), 256);
    expect(hand[_nail.id], PolishShape.oval);
    expect(one[_nail.id], PolishShape.ballerina);
    expect(restored.forNails([_nail, added]), {added.id: PolishShape.oval});
  });

  testWidgets('free edges extend the tip while preserving the cuticle', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final renderer = await _renderer();
      try {
        final original = await _pixels(renderer, _nail);
        final depths = <int>[];
        final shapes = [...PolishShape.values]
          ..sort((a, b) => a.length.compareTo(b.length));
        for (final shape in shapes) {
          final result = await _pixels(renderer, _nail, shape: shape);
          if (shape == PolishShape.natural) {
            expect(result, orderedEquals(original));
          }
          final top = List.generate(
            150,
            (i) => i,
          ).firstWhere((y) => _painted(result, 128, y));
          depths.add(top);
          expect(_painted(result, 128, 201), isTrue);
          expect(_painted(result, 128, 212), isFalse);
          expect(_painted(result, 75, 120), isFalse);
          if (shape != PolishShape.natural) {
            expect(
              renderer.hitsShape(_nail, shape, Offset(128, top + 2.0)),
              isTrue,
            );
            expect(
              renderer.hitsShape(_nail, shape, Offset(128, top - 2.0)),
              isFalse,
            );
          }
        }
        expect(depths.toSet(), hasLength(shapes.length));
        expect(
          depths,
          orderedEquals([...depths]..sort((a, b) => b.compareTo(a))),
        );
        expect(await _pixels(renderer, _nail), orderedEquals(original));
      } finally {
        renderer.dispose();
      }
    });
  });

  testWidgets('square lengths keep straight walls and a flat French edge', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final renderer = await _renderer();
      try {
        final cream = NailStyle.byId('french')!;
        int lastTop = 90;
        const shape = PolishShape.square;
        for (final length in [.18, .44, .76]) {
          final plate = await _pixels(
            renderer,
            _nail,
            shape: shape,
            length: length,
          );
          int firstRow(int x) => List.generate(
            150,
            (i) => i,
          ).firstWhere((y) => _painted(plate, x, y));
          final top = firstRow(128);
          expect(top, lessThan(lastTop));
          lastTop = top;
          for (final x in [97, 110, 148, 158]) {
            expect(firstRow(x), top);
            expect(
              renderer.hitsShape(
                _nail,
                shape,
                Offset(x.toDouble(), top + 1.0),
                length: length,
              ),
              isTrue,
            );
          }
          int width(int y) =>
              Iterable.generate(256).where((x) => _painted(plate, x, y)).length;
          expect(width(top + 8), closeTo(width(118), 1));
          final result = await _pixels(
            renderer,
            _nail,
            shape: shape,
            style: cream,
            length: length,
          );
          final preview = await _pixels(
            renderer,
            _nail,
            shape: shape,
            style: cream,
            length: length,
            preview: true,
          );
          expect(result, orderedEquals(preview));
          // A cream smile line covers the new edge, with the nude bed below.
          int redMinusBlue(int x, int y) {
            final i = (y * 256 + x) * 4;
            return result[i] - result[i + 2];
          }

          for (final x in [99, 128, 156]) {
            expect(redMinusBlue(x, top + 6), lessThan(20));
            expect(redMinusBlue(x, 144), greaterThan(22));
          }
        }
      } finally {
        renderer.dispose();
      }
    });
  });

  testWidgets('a moved, hand-edited edge anchors the free tip', (tester) async {
    await tester.runAsync(() async {
      final renderer = await _renderer();
      try {
        // The measured bed occupies the right half of its mask and has a
        // notch in the cuticle. Neither feature should be recentered away.
        final mask = Uint8List(64 * 96 * 4);
        for (var y = 16; y < 88; y++) {
          for (var x = 32; x < 56; x++) {
            if (y > 70 && x < 40) continue;
            final offset = (y * 64 + x) * 4;
            mask.fillRange(offset, offset + 4, 255);
          }
        }
        final edit = _nail.copyWith(maskRgba: mask);
        const shape = PolishShape.almond;
        final out = await _pixels(renderer, edit, shape: shape);
        expect(_painted(out, 143, 98), isTrue);
        expect(_painted(out, 128, 98), isFalse);
        expect(_painted(out, 132, 190), isFalse);
        expect(_painted(out, 143, 190), isTrue);
        expect(renderer.hitsShape(edit, shape, const Offset(143, 98)), isTrue);
      } finally {
        renderer.dispose();
      }
    });
  });

  testWidgets('rotated pattern follows the extension in preview and export', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final renderer = await _renderer();
      try {
        final nail = _nail.copyWith(angle: math.pi / 2);
        final art = NailStyle.byId('micro_burgundy')!;
        const shape = PolishShape.ballerina;
        final out = await _pixels(renderer, nail, shape: shape, style: art);
        final preview = await _pixels(
          renderer,
          nail,
          shape: shape,
          style: art,
          preview: true,
        );
        expect(out, orderedEquals(preview));
        expect(_painted(out, 215, 150), isTrue);
        expect(_painted(out, 128, 60), isFalse);
        expect(renderer.hitsShape(nail, shape, const Offset(215, 150)), isTrue);
      } finally {
        renderer.dispose();
      }
    });
  });
}
