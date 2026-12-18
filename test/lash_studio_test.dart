import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/screens/lash_studio_page.dart';
import 'package:offline_nail_demo/screens/makeup_inspect_page.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/lash_stage.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';

Finder _key(String name) => find.byKey(ValueKey(name));
Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

MakeupPhoto _fixture() {
  final r = ui.PictureRecorder();
  Canvas(r).drawColor(const Color(0xffe8d5cc), BlendMode.src);
  final pic = r.endRecording();
  const left = [
    Offset(.23, .40),
    Offset(.27, .38),
    Offset(.32, .38),
    Offset(.38, .40),
    Offset(.33, .43),
    Offset(.26, .43),
  ];
  final p = MakeupPhoto(pic.toImageSync(480, 680), {
    'eyeA': left.map((x) => x + const Offset(.34, .0)).toList(),
    'eyeB': left,
    'outline': const [
      Offset(.13, .32),
      Offset(.20, .20),
      Offset(.55, .18),
      Offset(.84, .25),
      Offset(.85, .52),
      Offset(.60, .66),
      Offset(.28, .55),
    ],
    'outerLips': const [
      Offset(.41, .52),
      Offset(.45, .51),
      Offset(.51, .51),
      Offset(.56, .52),
      Offset(.53, .54),
      Offset(.46, .54),
    ],
  });
  pic.dispose();
  addTearDown(p.dispose);
  return p;
}

MakeupDesign get _look => const MakeupDesign().setLayer(
  MakeupPart.lashes,
  const MakeupLayer(color: Color(0xff2b2024), amount: .68, style: 3),
);

Future<void> _open(
  WidgetTester t, {
  Size size = const Size(390, 812),
  double text = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetPhysicalSize);
  final photo = _fixture();
  await t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
        child: LashStudioPage(photo: photo, design: _look),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'one drag is one history step, copy keeps the opposite baseline',
    (t) async {
      await _open(t);
      LashStage stage() => t.widget<LashStage>(find.byType(LashStage));
      List<Offset> points() =>
          makeupPoints(stage().photo, stage().design, MakeupPart.lashes);
      final original = points();
      await t.timedDrag(
        find.byType(LashStage),
        const Offset(22, -9),
        const Duration(milliseconds: 320),
      );
      await t.pumpAndSettle();
      final moved = points();
      expect(moved[2].dx, greaterThan(original[2].dx));
      expect(moved.skip(5), original.skip(5));
      await _tap(t, 'lash-undo');
      expect(points(), original);
      await _tap(t, 'lash-redo');
      expect(points(), moved);
      await _tap(t, 'lash-right');
      await _tap(t, 'lash-tab-style');
      await _tap(t, 'lash-style-1');
      expect(stage().design.lash(true).style, 1);
      expect(stage().design.lash(false).style, 3);
      await _tap(t, 'lash-copy');
      expect(stage().design.lash(false).style, 1);
      expect(points(), moved);
      expect(find.text('双眼款式相同'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await _tap(t, 'lash-tab-align');
      await _tap(t, 'lash-curve');
      await _tap(t, 'nudge-向下');
      expect(points().take(7), moved.take(7));
      expect(points()[7].dy, greaterThan(moved[7].dy));
      await _tap(t, 'lash-reset');
      expect(points(), moved);
      final finger = await t.startGesture(t.getCenter(_key('lash-hold')));
      await t.pump();
      LashEyePainter painter() =>
          t.widget<CustomPaint>(_key('lash-canvas')).painter! as LashEyePainter;
      expect(painter().design, isNull);
      await finger.cancel();
      await t.pumpAndSettle();
      expect(painter().design, isNotNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'pinch changes the eye view only, shape changes undo as a single gesture',
    (t) async {
      await _open(t);
      LashStage stage() => t.widget<LashStage>(find.byType(LashStage));
      final original = stage().design;
      final c = t.getCenter(find.byType(LashStage));
      final first = await t.startGesture(c - const Offset(30, 0));
      final second = await t.startGesture(c + const Offset(30, 0));
      for (var i = 0; i < 6; i++) {
        await first.moveBy(const Offset(-4, 0));
        await second.moveBy(const Offset(4, 0));
        await t.pump();
      }
      await first.up();
      await second.up();
      await t.pumpAndSettle();
      expect(stage().design, same(original));
      expect(stage().viewport.value.getMaxScaleOnAxis(), greaterThan(1));
      await _tap(t, 'lash-tab-shape');
      await t.drag(_key('lash-slider-长度'), const Offset(56, 0));
      await t.pumpAndSettle();
      expect(stage().design.lash(false).length, greaterThan(1));
      expect(stage().design.lash(true).length, 1);
      await _tap(t, 'lash-undo');
      expect(stage().design, same(original));
    },
  );

  testWidgets('switch and drag in the pair without moving the reference eye', (
    t,
  ) async {
    await _open(t);
    LashStage stage() => t.widget<LashStage>(find.byType(LashStage));
    final original = stage().design;
    final magnified = Matrix4.identity()
      ..scaleByDouble(1.4, 1.4, 1, 1)
      ..translateByDouble(-25, -30, 0, 1);
    stage().viewport.value = magnified;
    await t.pumpAndSettle();
    await _tap(t, 'lash-pair');
    expect(stage().pair, isTrue);
    expect(stage().viewport.value.isIdentity(), isTrue);
    Offset eye(bool right) {
      final canvas = _key('lash-canvas');
      final frame =
          (t.widget<CustomPaint>(canvas).painter! as LashEyePainter).frame;
      final scene =
          frame.topLeft +
          Offset(frame.width * (right ? .645 : .305), frame.height * .405);
      return t.getTopLeft(find.byType(LashStage)) +
          MatrixUtils.transformPoint(stage().viewport.value, scene);
    }

    await t.timedDragFrom(
      eye(true),
      const Offset(-20, 15),
      const Duration(milliseconds: 260),
    );
    await t.pumpAndSettle();
    expect(stage().right, isFalse);
    expect(stage().design, same(original));
    expect(stage().viewport.value.isIdentity(), isFalse);

    await t.tapAt(eye(true));
    await t.pumpAndSettle();
    expect(stage().right, isTrue);
    expect(stage().viewport.value.isIdentity(), isFalse);
    List<Offset> points() =>
        makeupPoints(stage().photo, stage().design, MakeupPart.lashes);
    final before = points();
    await t.timedDragFrom(
      eye(true),
      const Offset(-18, -8),
      const Duration(milliseconds: 260),
    );
    await t.pumpAndSettle();
    expect(points().take(5), before.take(5));
    expect(points()[7].dx, lessThan(before[7].dx));
    await _tap(t, 'lash-inspect');
    expect(
      t.widget<MakeupInspectPage>(find.byType(MakeupInspectPage)).initialFocus,
      2,
    );
    await _tap(t, 'inspect-close');
    await _tap(t, 'lash-pair');
    expect(stage().viewport.value.isIdentity(), isTrue);
    await _tap(t, 'lash-left');
    expect(stage().viewport.value, magnified);
    await _tap(t, 'lash-undo');
    expect(stage().right, isTrue);
    expect(stage().design, same(original));
  });

  testWidgets(
    'switching eyes, undo and redo restore the correct point and tool',
    (t) async {
      await _open(t);
      LashStage stage() => t.widget<LashStage>(find.byType(LashStage));
      final initial = stage().design;
      await _tap(t, 'lash-curve');
      stage().onSelect(4);
      await t.pumpAndSettle();
      await _tap(t, 'nudge-向上');
      final edited = stage().design;
      await _tap(t, 'lash-right');
      expect(stage().selected, 2);
      stage().onSelect(1);
      await t.pumpAndSettle();
      await _tap(t, 'lash-tab-shape');
      await _tap(t, 'lash-undo');
      expect(stage().design, same(initial));
      expect(stage().right, isFalse);
      expect(stage().selected, 4);
      expect(stage().tool, LashTool.curve);
      await _tap(t, 'lash-right');
      expect(stage().selected, 1);
      await _tap(t, 'lash-redo');
      expect(stage().right, isFalse);
      expect(stage().selected, 4);
      expect(stage().design, same(edited));
    },
  );

  testWidgets(
    'diagram try-on previews one eye, can be cancelled and applied once',
    (t) async {
      await _open(t, size: const Size(320, 568), text: 1.35);
      LashStage stage() => t.widget<LashStage>(find.byType(LashStage));
      final original = stage().design;
      await _tap(t, 'lash-guide');
      await _tap(t, 'lash-guide-switch');
      await _tap(t, 'lash-guide-style-2');
      await t.tap(find.text('右眼图解'));
      await t.pumpAndSettle();
      expect(find.text('试戴到画面左眼'), findsOneWidget);
      final painter =
          t.widget<CustomPaint>(_key('lash-guide-preview-image')).painter!
              as LashEyePainter;
      expect(painter.design!.lash(false).style, 2);
      expect(painter.design!.lash(true), original.lash(true));
      await _tap(t, 'lash-guide-preview');
      final detail = t.widget<MakeupInspectPage>(
        find.byType(MakeupInspectPage),
      );
      expect(detail.design.lash(false).style, 2);
      expect(detail.initialFocus, 2);
      await _tap(t, 'inspect-close');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(stage().design, same(original));
      await _tap(t, 'lash-guide');
      await _tap(t, 'lash-guide-switch');
      await _tap(t, 'lash-guide-style-2');
      await _tap(t, 'lash-guide-apply');
      expect(stage().design.lash(false).style, 2);
      expect(stage().design.lash(true), original.lash(true));
      await _tap(t, 'lash-undo');
      expect(stage().design, same(original));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('back can resume or apply a correction to the photo', (t) async {
    final photo = _fixture();
    LashResult? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.push<LashResult>(
                context,
                MaterialPageRoute(
                  builder: (_) => LashStudioPage(photo: photo, design: _look),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await _tap(t, 'nudge-向右');
    final design = t.widget<LashStage>(find.byType(LashStage)).design;
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('继续编辑'));
    await t.pumpAndSettle();
    expect(result, isNull);
    expect(t.widget<LashStage>(find.byType(LashStage)).design, same(design));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await _tap(t, 'lash-apply-exit');
    expect(result?.design, same(design));
    expect(result?.right, isFalse);
    expect(find.byType(LashStage), findsNothing);
  });

  testWidgets(
    'small and landscape studio keep tools reachable with larger text',
    (t) async {
      for (final size in [const Size(320, 568), const Size(688, 320)]) {
        await _open(t, size: size, text: 1.35);
        for (final tab in ['style', 'shape', 'align']) {
          await _tap(t, 'lash-tab-$tab');
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
      }
    },
  );
  testWidgets('shared lash controls retain individual shape and colour', (
    t,
  ) async {
    final left = _look.lash(false);
    final right = left.copyWith(
      color: const Color(0xff683c35),
      style: 0,
      curl: 1.13,
      sweep: .06,
      length: .88,
      amount: .48,
    );
    var design = _look.setLash(true, right);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 232,
            child: StatefulBuilder(
              builder: (_, set) => MakeupControls(
                initialLashes: true,
                enabled: true,
                recipe: null,
                design: design,
                onChanged: (value, _) => set(() => design = value),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('各异'), findsOneWidget);
    final slider = t.widget<Slider>(find.byType(Slider));
    expect(slider.value, closeTo(.58, .0001));
    slider.onChanged!(.75);
    await t.pumpAndSettle();
    expect(design.lash(true), right.copyWith(amount: .75));
    expect(design.lash(false), left.copyWith(amount: .75));
    expect(find.text('75%'), findsOneWidget);
    await t.tap(find.text('漫画束感'));
    await t.pumpAndSettle();
    expect(design.lash(true), right.copyWith(style: 2, amount: .75));
    expect(design.lash(false), left.copyWith(style: 2, amount: .75));
    await t.tap(find.byTooltip('卸除美睫'));
    await t.pumpAndSettle();
    expect(design.lash(true), right.copyWith(style: 2, amount: 0));
    expect(design.lash(false), left.copyWith(style: 2, amount: 0));
  });
  testWidgets(
    'single-eye quick choices, applied layers and recipe remain consistent',
    (t) async {
      var d = _look;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 370,
              height: 232,
              child: StatefulBuilder(
                builder: (_, set) => MakeupControls(
                  design: d,
                  enabled: true,
                  recipe: null,
                  onChanged: (look, _) => set(() => d = look),
                ),
              ),
            ),
          ),
        ),
      );
      for (final title in ['美睫', '画面右', '漫画束感', '已用']) {
        await t.tap(find.text(title));
        await t.pumpAndSettle();
      }
      expect(d.lash(false).style, 3);
      expect(d.lash(true).style, 2);
      await _tap(t, 'used-toggle-右侧美睫');
      expect(d.lash(true).amount, 0);
      expect(d.lash(false).amount, .68);
      await _tap(t, 'used-toggle-右侧美睫');
      expect(d.lash(true).amount, .68);
      expect(d.lash(true).style, 2);
      await _tap(t, 'used-edit-左侧美睫');
      await t.tap(find.byTooltip('卸除美睫'));
      await t.pumpAndSettle();
      expect(d.lash(false).amount, 0);
      expect(d.lash(true).amount, .68);
    },
  );
}
