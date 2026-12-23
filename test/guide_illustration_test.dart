import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/app_guide.dart';
import 'package:offline_nail_demo/models/polish_shape.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/models/press_on_card.dart';
import 'package:offline_nail_demo/widgets/guide_illustration.dart';
import 'package:offline_nail_demo/widgets/polish_selection_frame.dart';

void main() {
  test('guide distinguishes virtual extension from measured nail length', () {
    final shapeSteps = GuideTopic.nailStyles.steps.join();
    for (final term in [
      '延长的甲尖',
      '四角框',
      '点「单指」',
      '取消选中',
      '缩短',
      '拉长',
      '${(PolishShapes.minLength * 100).round()}% 至 ${(PolishShapes.maxLength * 100).round()}%',
      '原甲',
      '短圆',
      '平头法式',
    ]) {
      expect(shapeSteps, contains(term));
    }
    expect(shapeSteps, isNot(contains('「短」「中」或「长」')));
    final edgeSteps = GuideTopic.nailEdges.steps.join();
    for (final term in ['甲面长度', '校准真甲', '重新贴合', '甲尖形状和延长设置都会保留']) {
      expect(edgeSteps, contains(term));
    }
    expect(GuideTopic.nailDetail.steps.join(), contains('真实甲缘'));
    expect(GuideTopic.nailEffects.steps.join(), contains('四角框'));
  });

  test(
    'manual covers every selectable shape and only available press-on filters',
    () {
      final polish = GuideTopic.nailStyles.steps.join();
      for (final shape in PolishShape.values) {
        expect(polish, contains(shape.label));
      }
      final tips = GuideTopic.pressOn;
      final steps = tips.steps.join();
      final filters = PressOnCard.kits.map((k) => k.shape).toSet();
      for (final shape in TipShape.values) {
        expect(
          steps.contains(shape.label),
          filters.contains(shape),
          reason: shape.label,
        );
      }
      for (final card in [PressOnCard.ruby, PressOnCard.frost]) {
        expect(steps, contains('${card.code}「${card.first.title}」'));
      }
      for (final hand in TipHand.values) {
        expect(tips.hint, contains(hand.label));
        expect(
          steps,
          contains('${hand.label}${PressOnCard.duet.forHand(hand).title}'),
        );
      }
      for (final topic in [tips, GuideTopic.pressOnEffects]) {
        final copy = [
          topic.title,
          topic.hint,
          ...topic.steps,
          topic.keywords,
        ].join();
        expect(copy, isNot(matches(RegExp(r'实物卡|实拍|原照片|上排|下排|薄涂|厚涂|甲缘'))));
      }
    },
  );

  testWidgets(
    'press-on diagrams show swapping and lighting without coat controls',
    (tester) async {
      Future<void> show(GuideTopic topic) => tester.pumpWidget(
        MaterialApp(
          home: Center(child: GuideIllustration(topic: topic)),
        ),
      );
      await show(GuideTopic.pressOn);
      for (final caption in [
        '穿戴甲',
        '套系',
        '左手',
        '右手',
        '高清',
        '换片',
        '返回微调',
        '尺寸',
      ]) {
        expect(find.text(caption), findsOneWidget);
      }
      await show(GuideTopic.pressOnEffects);
      for (final caption in ['穿戴甲', '效果', '光泽', '灯光']) {
        expect(find.text(caption), findsOneWidget);
      }
      expect(find.text('薄涂'), findsNothing);
      expect(find.text('厚涂'), findsNothing);
      final marker = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is PolishCorners,
      );
      expect(marker, findsNothing);
      await show(GuideTopic.nailStyles);
      expect(marker, findsOneWidget);
      for (final caption in [
        '款式',
        '甲型',
        '整手',
        '单指',
        '原甲',
        '平头',
        '杏仁',
        '延长',
        '缩短',
        '拉长',
      ]) {
        expect(find.text(caption), findsOneWidget);
      }
      expect(find.text('甲面长度'), findsNothing);
      await show(GuideTopic.nailEdges);
      for (final caption in ['款式', '甲缘', '甲面长度', '补选', '重新贴合']) {
        expect(find.text(caption), findsOneWidget);
      }
      expect(find.text('拉长'), findsNothing);
      await show(GuideTopic.nailEffects);
      expect(marker, findsOneWidget);
      for (final caption in ['款式', '效果', '薄涂', '厚涂']) {
        expect(find.text(caption), findsOneWidget);
      }
    },
  );

  testWidgets('every offline guide miniature fits narrow and wide cards', (
    tester,
  ) async {
    for (final width in [244.0, 500.0]) {
      for (final topic in GuideTopic.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Center(
                child: SizedBox(
                  width: width,
                  height: width / 2.15,
                  child: GuideIllustration(topic: topic),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: '$topic at $width');
      }
    }
  });
}
