import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/lash_advisor_page.dart';
import 'package:offline_nail_demo/screens/lash_guide_page.dart';
import 'package:offline_nail_demo/screens/makeup_inspect_page.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_stage.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.pumpAndSettle();
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

MakeupDesign _preview(WidgetTester t) =>
    (t.widget<CustomPaint>(_key('advice-preview')).painter! as LashEyePainter)
        .design!;

Future<void> _open(
  WidgetTester t, {
  Size size = const Size(390, 812),
  double scale = 1,
  bool? right,
  bool canFork = true,
  Future<String?> Function(MakeupPhoto)? check,
  ValueChanged<LashProposal?>? result,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  final r = ui.PictureRecorder();
  Canvas(r).drawColor(const Color(0xffe0c8c1), BlendMode.src);
  final pic = r.endRecording();
  const left = [
    Offset(.23, .4),
    Offset(.27, .384),
    Offset(.34, .384),
    Offset(.38, .4),
    Offset(.34, .416),
    Offset(.27, .416),
  ];
  final photo = MakeupPhoto(pic.toImageSync(500, 700), {
    'eyeA': [for (final p in left) p + const Offset(.34, 0)],
    'eyeB': left,
    'outline': const [
      Offset(.14, .16),
      Offset(.86, .16),
      Offset(.84, .4),
      Offset(.6, .76),
      Offset(.38, .76),
      Offset(.16, .4),
    ],
  });
  pic.dispose();
  addTearDown(photo.dispose);
  final base = const MakeupDesign()
      .setLayer(
        MakeupPart.lipstick,
        const MakeupLayer(color: Color(0xffaf3245), amount: .6),
      )
      .setPoint(photo, MakeupPart.lashes, 2, const Offset(.307, .392));
  await t.pumpWidget(
    MaterialApp(
      builder: (_, child) => MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final proposal = await Navigator.of(context).push<LashProposal>(
                MaterialPageRoute(
                  builder: (_) => LashAdvisorPage(
                    photo: photo,
                    base: base,
                    initialRight: right,
                    canFork: canFork,
                    checkPhoto: check ?? (_) async => null,
                  ),
                ),
              );
              result?.call(proposal);
            },
            child: const Text('打开'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('打开'));
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 400));
  await t.pump();
}

void main() {
  testWidgets(
    'trial stays local, preserves edits, and changes only the chosen eye',
    (t) async {
      LashProposal? proposal;
      await _open(t, result: (v) => proposal = v);
      expect(_key('lash-personalized'), findsOneWidget);
      final base = t.widget<LashAdvisorPage>(find.byType(LashAdvisorPage)).base;
      expect(base.manualEdits, isNotEmpty);
      await _tap(t, 'lash-target-right');
      await _tap(t, 'lash-goal-volume');
      await _tap(t, 'lash-option-1');
      final right = _preview(t);
      expect(right.lash(false), base.lash(false));
      expect(right.lash(true).amount, greaterThan(0));
      await _tap(t, 'lash-target-left');
      final left = _preview(t);
      expect(left.lash(true), base.lash(true));
      expect(left.manualEdits, base.manualEdits);
      expect(left.layer(MakeupPart.lipstick), base.layer(MakeupPart.lipstick));
      expect(proposal, isNull);
      await _tap(t, 'advice-fork');
      expect(proposal, (design: left, onlyRight: false, newPlan: true));
    },
  );

  testWidgets(
    'strength follows option, can reset, and confirms the visible trial',
    (t) async {
      LashProposal? proposal;
      await _open(t, canFork: false, result: (v) => proposal = v);
      expect(_key('advice-fork'), findsNothing);
      final normal = _preview(t);
      await t.tapAt(t.getTopLeft(_key('advice-amount')) + const Offset(40, 24));
      await t.pumpAndSettle();
      final light = _preview(t);
      expect(light.lash(true).amount, lessThan(normal.lash(true).amount));
      await _tap(t, 'lash-option-2');
      await _tap(t, 'lash-goal-open');
      await _tap(t, 'lash-goal-natural');
      expect(_preview(t).lash(true).style, isNot(normal.lash(true).style));
      await _tap(t, 'lash-option-0');
      for (final side in [true, false]) {
        expect(_preview(t).lash(side), light.lash(side));
      }
      await t.tap(find.text('还原'));
      await t.pumpAndSettle();
      final restored = _preview(t);
      for (final side in [true, false]) {
        expect(restored.lash(side), normal.lash(side));
      }
      await _tap(t, 'advice-apply');
      expect(proposal, (design: restored, onlyRight: null, newPlan: false));
    },
  );

  testWidgets(
    'a manual strength stays on the selected eye when comparing both',
    (t) async {
      await _open(t);
      final left = _preview(t).lash(false);
      await _tap(t, 'lash-target-right');
      t.widget<Slider>(_key('advice-amount')).onChanged!(.26);
      await t.pumpAndSettle();
      await _tap(t, 'lash-target-both');
      expect(_preview(t).lash(false), left);
      expect(_preview(t).lash(true).amount, .26);
      await _tap(t, 'lash-target-left');
      expect(_preview(t).lash(false), left);
      expect(_preview(t).lash(true).amount, 0);
      await _tap(t, 'lash-target-right');
      expect(_preview(t).lash(true).amount, .26);
    },
  );
  testWidgets('hold, cancel, inspect and back never commit a proposal', (
    t,
  ) async {
    var cancelled = false;
    await _open(t, right: true, result: (v) => cancelled = v == null);
    final trial = _preview(t);
    final original = t
        .widget<LashAdvisorPage>(find.byType(LashAdvisorPage))
        .base;
    for (final cancel in [false, true]) {
      final pointer = await t.startGesture(t.getCenter(_key('advice-inspect')));
      await t.pump(const Duration(milliseconds: 650));
      expect(_preview(t), original);
      if (cancel) {
        await pointer.cancel();
      } else {
        await pointer.up();
      }
      await t.pumpAndSettle();
      expect(_preview(t), trial);
    }
    await _tap(t, 'advice-inspect');
    final page = t.widget<MakeupInspectPage>(find.byType(MakeupInspectPage));
    expect(page.reference, original);
    expect(page.initialFocus, 4);
    expect(page.design, trial);
    await _tap(t, 'inspect-close');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(cancelled, isTrue);
  });

  for (final size in [const Size(320, 568), const Size(740, 340)]) {
    testWidgets('quality fallback allows browsing and guidance at $size', (
      t,
    ) async {
      int checks = 0;
      await _open(
        t,
        size: size,
        scale: 1.45,
        check: (_) async {
          checks++;
          return '请重新对焦。';
        },
      );
      expect(_key('lash-preference-only'), findsOneWidget);
      await _tap(t, 'lash-goal-texture');
      expect(_key('lash-personalized'), findsNothing);
      expect(find.textContaining('请重新对焦'), findsOneWidget);
      await _tap(t, 'lash-option-2');
      final trial = _preview(t);
      await _tap(t, 'advice-guide');
      expect(
        t.widget<LashGuidePage>(find.byType(LashGuidePage)).initialStyle,
        trial.lash(false).style,
      );
      await t.pageBack();
      await t.pumpAndSettle();
      expect(_preview(t), trial);
      expect(checks, 1);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('back during quality check never updates a disposed page', (
    t,
  ) async {
    final pending = Completer<String?>();
    await _open(t, check: (_) => pending.future);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    pending.complete(null);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
