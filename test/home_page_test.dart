import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/main.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/screens/live_makeup_page.dart';
import 'package:offline_nail_demo/screens/home_page.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_guide_diagram.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';

void main() {
  const versionChannel = MethodChannel('offline_nail/app_info');
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(versionChannel, (call) async {
          expect(call.method, 'getVersion');
          return '9.8.7';
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(versionChannel, null);
  });

  testWidgets('brand chooser keeps logo privacy version and two modules', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const NailStudioApp());
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    final logo = tester.widget<Image>(find.byType(Image));
    final resized = logo.image as ResizeImage;
    expect(resized.imageProvider, const AssetImage('assets/branding/logo.png'));
    expect(logo.semanticLabel, '煜莹 Logo');
    expect(find.text('美甲'), findsOneWidget);
    expect(find.text('美妆'), findsOneWidget);
    expect(find.text('拍照试戴'), findsOneWidget);
    expect(find.text('相册'), findsNWidgets(2));
    expect(find.text('我的作品'), findsOneWidget);
    expect(find.text('教学'), findsOneWidget);
    expect(find.text('美睫教学'), findsNothing);
    expect(find.text('从相册选择'), findsNothing);
    expect(find.byKey(const ValueKey('home-privacy-notice')), findsOneWidget);
    expect(find.textContaining('完全离线运行，不联网'), findsOneWidget);
    expect(find.textContaining('不收集或上传'), findsOneWidget);
    expect(find.text('版本 9.8.7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('teaching groups all topics without a camera or photo', (
    tester,
  ) async {
    await tester.pumpWidget(const NailStudioApp());
    await tester.pumpAndSettle();
    final entry = find.byKey(const ValueKey('home-teaching'));
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    for (final category in ['美甲教学', '彩妆教学', '美睫教学']) {
      expect(find.text(category), findsOneWidget);
    }
    await tester.ensureVisible(find.text('美睫教学'));
    await tester.tap(find.text('美睫教学'));
    await tester.pumpAndSettle();
    expect(find.text('嫁接图解'), findsOneWidget);
    expect(find.text('分区排布'), findsWidgets);
    expect(find.text('根部接法'), findsWidgets);
    expect(find.byType(LiveMakeupPage), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('根部接法'));
    await tester.tap(find.text('根部接法'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<LashGuideDiagram>(find.byType(LashGuideDiagram)).figure,
      LashFigure.root,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('each lesson opens directly and practice returns to the lesson', (
    tester,
  ) async {
    final picks = <bool>[];
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(
          pickPhoto: (nails) async {
            picks.add(nails);
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tapKey(String key) async {
      final button = find.byKey(ValueKey(key));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tapKey('home-teaching');
    for (final group in ['nails', 'makeup']) {
      final count = group == 'nails' ? NailPractice.values.length : 3;
      for (var i = 0; i < count; i++) {
        await tapKey('topic-$group-$i');
        final slider = find.byKey(
          ValueKey('${group == 'nails' ? 'nail' : group}-lesson-slider-$i'),
        );
        expect(slider, findsOneWidget);
        final before = tester.widget<Slider>(slider);
        before.onChanged!(before.max);
        await tester.pumpAndSettle();
        if (i == 0) {
          await tester.ensureVisible(find.byType(Tab).last);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Tab).last);
          await tester.pumpAndSettle();
          expect(slider, findsNothing);
          await tester.ensureVisible(find.byType(Tab).first);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Tab).first);
          await tester.pumpAndSettle();
          expect(tester.widget<Slider>(slider).value, before.max);
        }
        await tapKey('practice-gallery');
        expect(picks.last, group == 'nails');
        expect(tester.widget<Slider>(slider).value, before.max);
        if (group == 'makeup' && i == 1) {
          await tapKey('practice-camera');
          expect(
            tester
                .widget<MakeupControls>(find.byType(MakeupControls))
                .initialPart,
            MakeupPart.shadow,
          );
          expect(find.text('眼影'), findsWidgets);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(tester.widget<Slider>(slider).value, before.max);
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
    expect(picks, [
      for (final _ in NailPractice.values) true,
      false,
      false,
      false,
    ]);
  });

  testWidgets(
    'gallery shortcuts are direct, cancellable and do not open a camera',
    (tester) async {
      var recognitionCalls = 0, beautyCalls = 0;
      const hands = MethodChannel('offline_nail/hand_landmarker');
      const beauty = MethodChannel('yuying/beauty');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(hands, (_) async {
            recognitionCalls++;
            return {};
          });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(beauty, (_) async {
            beautyCalls++;
            return {};
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(hands, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(beauty, null);
      });
      final requests = <bool>[];
      await tester.pumpWidget(
        MaterialApp(
          home: HomePage(
            pickPhoto: (nails) async {
              requests.add(nails);
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('用示例体验'), findsNothing);
      expect(find.text('手形引导'), findsNothing);
      expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
      expect(recognitionCalls, 0);
      expect(beautyCalls, 0);
      for (final module in ['nails', 'beauty']) {
        final key = find.byKey(ValueKey('home-$module-gallery'));
        await tester.ensureVisible(key);
        await tester.tap(key);
        await tester.pumpAndSettle();
        expect(find.byType(HomePage), findsOneWidget);
      }
      expect(requests, [true, false]);
      expect(recognitionCalls, 0);
      expect(beautyCalls, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'module chooser remains scrollable on a short large text display',
    (tester) async {
      tester.view.physicalSize = const Size(320, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: const NailStudioApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('home-beauty')));
      expect(find.text('美妆'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('lesson directory and practice links tolerate large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.65)),
          child: child!,
        ),
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['教学', '唇色过渡']) {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final target = find.byKey(const ValueKey('practice-gallery'));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('beauty entry offers live makeup and a gallery fallback', (
    tester,
  ) async {
    final calls = <String>[];
    const face = MethodChannel('yuying/beauty');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(face, (call) async {
          calls.add(call.method);
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(face, null);
    });
    await tester.pumpWidget(const NailStudioApp());
    await tester.pumpAndSettle();
    expect(find.text('实时试妆 · 妆造与美睫'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('home-beauty')));
    await tester.tap(find.byKey(const ValueKey('home-beauty')));
    await tester.pumpAndSettle();
    expect(find.byType(LiveMakeupPage), findsOneWidget);
    expect(find.byTooltip('从相册选择'), findsOneWidget);
    final compare = find.widgetWithText(OutlinedButton, '对比原肤');
    expect(compare, findsOneWidget);
    expect(tester.widget<OutlinedButton>(compare).onPressed, isNull);
    await tester.tap(find.text('清透日常'));
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(compare).onPressed, isNotNull);
    expect(calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
