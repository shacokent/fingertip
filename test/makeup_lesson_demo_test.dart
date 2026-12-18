import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/widgets/makeup_lesson_demo.dart';

void main() {
  testWidgets('each makeup chart can be practiced at narrow and wide sizes', (
    tester,
  ) async {
    Future<void> show(int lesson, double width, double textScale) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
                child: SizedBox(
                  width: width,
                  child: MakeupLessonDemo(lesson: lesson),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    for (var i = 0; i < 3; i++) {
      await show(i, 236, 2);
      final slider = find.byKey(ValueKey('makeup-lesson-slider-$i'));
      expect(slider, findsOneWidget);
      expect(tester.widget<Slider>(slider).value, lessThan(1));
      await tester.drag(slider, const Offset(230, 0));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      await show(i, 510, 1);
      expect(find.text('100%'), findsOneWidget);
      expect(
        tester.getSize(find.byType(MakeupLessonDemo)).height,
        lessThanOrEqualTo(245),
      );
      await tester.drag(slider, const Offset(-510, 0));
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await show(0, 320, 1);
    expect(find.text('0%'), findsOneWidget);
  });
}
