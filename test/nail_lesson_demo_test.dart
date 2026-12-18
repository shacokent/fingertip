import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/widgets/nail_lesson_demo.dart';

void main() {
  testWidgets('nail lessons show live coverage, density and light direction', (
    t,
  ) async {
    Future<void> show(int lesson) async {
      await t.pumpWidget(
        MaterialApp(
          home: Material(
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: Center(
                child: SizedBox(
                  width: 236,
                  child: NailLessonDemo(lesson: lesson),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    Future<void> adjust(double value, String expected) async {
      final slider = t.widget<Slider>(find.byType(Slider));
      slider.onChanged!(value);
      await t.pumpAndSettle();
      expect(find.text(expected), findsOneWidget);
      expect(slider.semanticFormatterCallback!(value), expected);
      expect(t.takeException(), isNull);
    }

    await show(0);
    expect(find.textContaining('漏涂'), findsOneWidget);
    await adjust(0, '恰好贴合');
    await adjust(3, '溢出  +3.0');
    await show(1);
    expect(find.text('厚薄  100%'), findsOneWidget);
    await adjust(0, '厚薄  0%');
    await adjust(200, '厚薄  200%');
    await show(2);
    expect(find.text('左上方光  -135°'), findsOneWidget);
    await adjust(45, '右下方光  45°');
    await show(0);
    expect(find.text('溢出  +3.0'), findsOneWidget);
  });
}
