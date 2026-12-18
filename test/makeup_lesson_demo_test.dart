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

    const positions = [
      ('靠近笑肌', '面颊中段', '颧骨外侧'),
      ('睫毛上方', '眼皮中段', '晕向眼窝'),
      ('加深唇心', '柔化唇缘', '勾出唇峰'),
    ];
    for (var i = 0; i < 3; i++) {
      final (start, middle, end) = positions[i];
      await show(i, 236, 2);
      expect(find.text(middle), findsOneWidget);
      final slider = find.byKey(ValueKey('makeup-lesson-slider-$i'));
      expect(slider, findsOneWidget);
      expect(tester.widget<Slider>(slider).value, lessThan(1));
      await tester.drag(slider, const Offset(230, 0));
      await tester.pumpAndSettle();
      expect(find.text(end), findsOneWidget);
      expect(
        tester.widget<Slider>(slider).semanticFormatterCallback!(1),
        '$end，100%',
      );
      await show(i, 510, 1);
      expect(find.text(end), findsOneWidget);
      expect(
        tester.getSize(find.byType(MakeupLessonDemo)).height,
        lessThanOrEqualTo(245),
      );
      await tester.drag(slider, const Offset(-510, 0));
      await tester.pumpAndSettle();
      expect(find.text(start), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await show(0, 320, 1);
    expect(find.text('靠近笑肌'), findsOneWidget);
  });
}
