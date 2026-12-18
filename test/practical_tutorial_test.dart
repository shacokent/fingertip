import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/tutorial_page.dart';

void main() {
  testWidgets('practical lessons work without a camera, even with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final starts = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: TutorialPage(
          onPractice: (_, {required camera, nail, makeup}) async {
            starts.add(camera);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('首页的「使用说明」'), findsOneWidget);
    expect(find.text('美睫教学'), findsOneWidget);

    const techniques = [
      ('甲缘留边', '先推再拉'),
      ('薄涂叠色', '左右各补一笔'),
      ('猫眼光带', '斜放磁棒'),
      ('腮红位置', '先点再扫'),
      ('眼影晕染', '只扫深浅交界'),
      ('唇色过渡', '向外拍出渐变'),
    ];

    for (final (name, step) in techniques) {
      final topic = find.text(name);
      await tester.ensureVisible(topic);
      await tester.pumpAndSettle();
      await tester.tap(topic);
      await tester.pumpAndSettle();
      expect(find.byType(CircleAvatar), findsNWidgets(3));
      expect(find.text(step), findsOneWidget);
      expect(
        find.textContaining(RegExp('扩边|灯光|薄厚|点选|单指|滑杆|修边贴合')),
        findsNothing,
      );
      final demo = find.byType(Slider);
      await tester.ensureVisible(demo);
      await tester.pumpAndSettle();
      await tester.drag(demo, const Offset(230, 0));
      await tester.pumpAndSettle();
      final gallery = find.byKey(const ValueKey('practice-gallery'));
      await tester.ensureVisible(gallery);
      await tester.pumpAndSettle();
      expect(gallery.hitTestable(), findsOneWidget);
      final lastStep = find.text('3');
      final optionalTryOn = find.text('想先看看效果？');
      expect(
        tester.getBottomLeft(lastStep).dy,
        lessThan(tester.getTopLeft(optionalTryOn).dy),
      );
      expect(
        tester.getBottomLeft(optionalTryOn).dy,
        lessThan(tester.getTopLeft(gallery).dy),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(starts, isEmpty);
  });
}
