import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/widgets/press_on_browser.dart';

void main() {
  final nail = NailRegion.manual(
    1,
    const Offset(150, 200),
    1000,
  ).copyWith(width: 50, height: 75, angle: math.pi / 3);
  const bounds = Rect.fromLTWH(.12, .04, .8, .8);

  test('sizing and rotating each shape preserve its centre and aspect', () {
    for (final kit in PressOnKit.values) {
      final style = PressOnStyle(kit, 2).move(const Offset(5, -7), nail);
      final start = style.place(nail, bounds);
      for (final scale in [.55, 1.0, 1.01, 1.75]) {
        final fit = style.fit.resized(scale).rotated(-121);
        final tip = style.change(fit: fit).place(nail, bounds);
        expect(tip.center, start.center);
        expect(tip.height / tip.width, closeTo(kit.aspect(2), 1e-9));
        expect(tip.width, closeTo(start.width * scale, 1e-9));
        expect(tip.height, closeTo(start.height * scale, 1e-9));
        expect(tip.angle, closeTo(nail.angle - 121 * math.pi / 180, 1e-9));
      }
    }
  });

  test('a flip redirects the extension and preserves manual adjustments', () {
    final moved = PressOnStyle(
      PressOnKit.silk,
      1,
    ).move(const Offset(-8, 12), nail);
    final fit = moved.fit.resized(1.12).rotated(15);
    final flipped = fit.flip();
    expect(flipped.flip(), fit);
    expect(flipped.shift, fit.shift);
    expect(flipped.scale, fit.scale);
    expect(flipped.degrees, -165);
    final a = moved.change(fit: fit).place(nail, bounds);
    final b = moved.change(fit: flipped).place(nail, bounds);
    final difference = nail.toLocal(b.center) - nail.toLocal(a.center);
    expect(difference.dx, closeTo(0, 1e-9));
    expect(
      difference.dy,
      closeTo(a.height / fit.scale - bounds.height * nail.height, 1e-9),
    );
    final adjusted = flipped.rotated(14).resized(.62);
    expect(moved.change(fit: adjusted).place(nail, bounds).center, b.center);
  });

  test('size limits and angle wrapping preserve the positive half turn', () {
    expect(defaultTipFit.resized(.1).scale, .55);
    expect(defaultTipFit.resized(9).scale, 1.75);
    expect(defaultTipFit.rotated(540).degrees, 180);
    expect(defaultTipFit.rotated(361).degrees, 1);
    expect(defaultTipFit.rotated(-190).degrees, 170);
    expect(defaultTipFit.rotated(190).degrees, -170);
    expect(defaultTipFit.flip().degrees, 180);
    expect(defaultTipFit.flip().flip(), defaultTipFit);
  });

  test('a very thin mask cannot multiply the width of a short tip', () {
    final narrow = nail.copyWith(width: 12, height: 70);
    final style = PressOnStyle(PressOnKit.sky, 2);
    final tip = style.place(narrow, const Rect.fromLTWH(0, 0, 1, 1));
    expect(tip.width, lessThanOrEqualTo(narrow.width * 1.20));
    expect(tip.height, closeTo(tip.width * style.kit.aspect(style.slot), 1e-9));
    expect(tip.center, narrow.center);
  });

  test(
    'repeated cross-shape swaps keep the adjusted width, centre and angle',
    () {
      final moved = PressOnStyle(
        PressOnKit.sky,
        2,
      ).move(const Offset(-7, 9), nail);
      final original = moved.change(
        fit: moved.fit.resized(1.21).rotated(34).flip(),
      );
      final start = original.place(nail, bounds);
      var current = original;
      for (final kit in PressOnKit.values) {
        final slot = kit.index % 5;
        current = PressOnStyle(kit, slot).replacing(current);
        final tip = current.place(nail, bounds);
        expect(current.kit, kit);
        expect(current.slot, slot);
        expect(current.fit, original.fit);
        expect(tip.angle, start.angle);
        expect(tip.width, start.width);
        expect(tip.center, start.center);
        expect(tip.height / tip.width, closeTo(kit.aspect(slot), 1e-9));
      }
      final edited = current
          .change(fit: current.fit.resized(1.16))
          .move(const Offset(3, -5), nail);
      final plate = edited.place(nail, bounds);
      expect(plate.width, closeTo(start.width / 1.21 * 1.16, 1e-9));
      expect(
        (plate.center - start.center - const Offset(3, -5)).distance,
        lessThan(1e-9),
      );
    },
  );

  test('passing through 100% preserves calibration until explicit reset', () {
    // Avoid clamping both native widths to the same minimum.
    final longer = nail.copyWith(height: 100);
    final edited = PressOnStyle(
      PressOnKit.sky,
      1,
      fit: defaultTipFit.resized(.99),
    );
    final target = PressOnStyle(PressOnKit.pearl, 3);
    final swapped = target.replacing(edited);
    final at100 = swapped.change(fit: swapped.fit.resized(1));
    final original = edited.place(longer, bounds);
    final preview = at100.place(longer, bounds);
    expect(at100.fit, defaultTipFit);
    expect(at100.hasManualFit, isTrue);
    expect(at100.samePlacement(target), isFalse);
    expect(preview.center, original.center);
    expect(preview.width, closeTo(original.width / .99, 1e-9));
    final reset = at100.resetFit();
    expect(reset.hasManualFit, isFalse);
    expect(reset.samePlacement(target), isTrue);
    final natural = target.place(longer, bounds);
    expect(reset.place(longer, bounds).center, natural.center);
    expect(reset.place(longer, bounds).width, natural.width);
    expect(natural.center, isNot(preview.center));
    expect(natural.width, isNot(preview.width));
  });

  test('reversing a set never copies the donor finger calibration', () {
    final donor = PressOnStyle(
      PressOnKit.silk,
      3,
      fit: defaultTipFit.resized(.75),
    );
    final unedited = PressOnStyle(PressOnKit.sky, 0);
    final target = unedited.move(const Offset(6, 0), nail);
    final swapped = donor.replacing(target);
    expect(swapped.slot, donor.slot);
    expect(swapped.fit, target.fit);
    expect(swapped.place(nail, bounds).width, target.place(nail, bounds).width);
    for (final previous in [null, unedited]) {
      final result = donor.replacing(previous);
      expect(result.hasManualFit, isFalse);
      expect(result.samePlacement(PressOnStyle(donor.kit, donor.slot)), isTrue);
    }
  });

  testWidgets('a single size slider works with large text on a narrow phone', (
    tester,
  ) async {
    var tip = PressOnStyle(PressOnKit.butter, 0);
    var starts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (_, rebuild) => PressOnBrowser(
                  browsing: null,
                  onBrowse: (_) {},
                  onReset: () => rebuild(() => tip = tip.resetFit()),
                  kit: tip.kit,
                  single: true,
                  selected: tip,
                  enabled: true,
                  onKit: (_, _) {},
                  hand: tip.hand,
                  onHand: (_) {},
                  onReverse: () {},
                  onPiece: (_) {},
                  onFinish: () {},
                  onStart: () => starts++,
                  onFit: (fit) => rebuild(() => tip = tip.change(fit: fit)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('尺寸'), findsOneWidget);
    for (final old in ['宽度', '长度', '旋转', '左右', '上下']) {
      expect(find.text(old), findsNothing);
    }
    await tester.tap(find.byTooltip('增大'));
    await tester.pumpAndSettle();
    expect(find.text('101%'), findsOneWidget);
    expect(tip.fit.scale, 1.01);
    await tester.tap(find.byTooltip('减小'));
    await tester.pumpAndSettle();
    expect(tip.fit, defaultTipFit);
    expect(starts, 2);
    expect(tester.takeException(), isNull);
  });
}
