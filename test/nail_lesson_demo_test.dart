import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/widgets/nail_lesson_demo.dart';

void main() {
  testWidgets(
    'nail diagrams teach margins, brush strokes, magnet angles and tip alignment',
    (t) async {
      Future<void> show(NailPractice lesson) async {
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

      await show(NailPractice.edges);
      expect(find.text('再靠近一点'), findsOneWidget);
      await adjust(0, '留边太宽');
      await adjust(2, '留一线空隙');
      await adjust(3, '贴到白线');
      await adjust(4, '刷到皮肤');
      await show(NailPractice.coat);
      expect(find.text('先刷中间'), findsOneWidget);
      await adjust(1, '补左侧');
      await adjust(2, '补齐右侧');
      await adjust(3, '再薄涂一层');
      await show(NailPractice.catEye);
      expect(find.text('左低 30°'), findsOneWidget);
      await adjust(0, '水平光带');
      await adjust(45, '右低 45°');
      await show(NailPractice.pressOn);
      expect(find.text('稍偏左'), findsOneWidget);
      await adjust(-2, '右侧露甲');
      await adjust(0, '中线对齐');
      await adjust(2, '左侧露甲');
      await show(NailPractice.squareFrench);
      expect(find.text('定三个点'), findsOneWidget);
      await adjust(0, '平头打底');
      await adjust(2, '连成弧线');
      await adjust(3, '填白甲尖');
      await show(NailPractice.edges);
      expect(find.text('刷到皮肤'), findsOneWidget);
    },
  );
}
