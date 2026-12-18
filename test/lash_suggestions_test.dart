import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/lash_map.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_stage.dart';
import 'package:offline_nail_demo/widgets/lash_suggestions.dart';

MakeupPhoto _fixture() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xffe8d5cc), BlendMode.src);
  final picture = recorder.endRecording();
  const eye = [
    Offset(.23, .40),
    Offset(.27, .38),
    Offset(.32, .38),
    Offset(.38, .40),
    Offset(.33, .43),
    Offset(.26, .43),
  ];
  final photo = MakeupPhoto(picture.toImageSync(480, 680), {
    'eyeA': eye.map((x) => x + const Offset(.34, .0)).toList(),
    'eyeB': eye,
  });
  picture.dispose();
  addTearDown(photo.dispose);
  return photo;
}

const _styles = [0, 2, 10];
Finder _option(int i) => find.byKey(ValueKey('lash-option-$i'));

Widget _gallery(
  MakeupPhoto photo, {
  double width = 358,
  double scale = 1,
  bool right = true,
}) {
  final designs = [
    for (final i in _styles)
      const MakeupDesign().setLash(
        right,
        MakeupLayer(color: Colors.black, amount: .7, style: i),
      ),
  ];
  int active = 0;
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: SizedBox(
            width: width,
            child: StatefulBuilder(
              builder: (context, setState) => LashSuggestions(
                photo: photo,
                designs: designs,
                styles: _styles,
                selected: active,
                onSelected: (value) => setState(() => active = value),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('three previews share the source and crop of the edited eye', (
    t,
  ) async {
    final photo = _fixture();
    for (final right in [false, true]) {
      await t.pumpWidget(_gallery(photo, right: right));
      final previews = t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .whereType<LashEyePainter>()
          .toList();
      expect(previews, hasLength(3));
      expect(previews.map((p) => p.frame).toSet(), hasLength(1));
      expect(
        previews.first.frame.center.dx,
        right ? lessThan(0) : greaterThan(0),
      );
      for (var i = 0; i < 3; i++) {
        final p = previews[i];
        expect(p.photo, same(photo));
        expect(p.design!.lash(right).style, _styles[i]);
        expect(
          find.text(LashMapSpec.forStyle(_styles[i]).title),
          findsOneWidget,
        );
      }
    }
  });
  testWidgets(
    'equal cards remain selectable on small screens and at large text',
    (t) async {
      final photo = _fixture();
      for (final width in [250.0, 358.0, 520.0]) {
        await t.pumpWidget(_gallery(photo, width: width, scale: 2));
        expect(find.text('推荐'), findsOneWidget);
        expect(t.getSize(_option(0)).height, inInclusiveRange(100, 116));
        for (var i = 0; i < 3; i++) {
          expect(
            t.getSize(_option(i)).width,
            closeTo(t.getSize(_option(0)).width, .01),
          );
          await t.tap(_option(i));
          await t.pumpAndSettle();
          expect(
            find.descendant(
              of: _option(i),
              matching: find.byIcon(Icons.check_rounded),
            ),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.check_rounded), findsOneWidget);
          expect(t.takeException(), isNull);
        }
      }
    },
  );
}
