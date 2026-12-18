import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/widgets/nail_lesson_demo.dart';

void main() {
  testWidgets(
    'nail diagrams teach leaving a margin, brush strokes and magnet angles',
    (t) async {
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
        expect(value, inInclusiveRange(slider.min, slider.max));
        slider.onChanged!(value);
        await t.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
        expect(slider.semanticFormatterCallback!(value), expected);
        expect(t.takeException(), isNull);
      }

      await show(0);
      expect(find.text('再靠近一点'), findsOneWidget);
      await adjust(0, '留边太宽');
      await adjust(2, '留一线空隙');
      await adjust(3, '贴到白线');
      await adjust(4, '刷到皮肤');
      await show(1);
      expect(find.text('先刷中间'), findsOneWidget);
      await adjust(1, '补左侧');
      await adjust(2, '补齐右侧');
      await adjust(3, '再薄涂一层');
      await show(2);
      expect(find.text('左低 30°'), findsOneWidget);
      await adjust(0, '水平光带');
      await adjust(45, '右低 45°');
      await show(0);
      expect(find.text('刷到皮肤'), findsOneWidget);
    },
  );
}
