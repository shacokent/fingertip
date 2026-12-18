import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/lash_advisor.dart';
import 'package:offline_nail_demo/services/lash_map.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';

/// Build in image-width units, then rotate and normalize as the camera does.
MakeupFaceGeometry _face({
  double aspect = .75,
  double roll = 0,
  double lift = 0,
  double opening = .30,
  double? otherOpening,
  double? otherLift,
  double otherWidth = .12,
  double yaw = 0,
  bool mirror = false,
  bool dense = false,
  bool swap = false,
}) {
  Offset point(double x, double y) {
    final dx = x * math.cos(roll) - y * math.sin(roll);
    final dy = x * math.sin(roll) + y * math.cos(roll);
    return Offset(.5 + (mirror ? -dx : dx), .43 + dy * aspect);
  }

  List<Offset> eye(double side, double width, double gap, double rise) {
    Offset p(double x, double y) =>
        point(.14 * side + width * x, width * (y * gap - side * x * rise));
    if (!dense) {
      return [
        p(-.5, 0),
        p(-.2, -.5),
        p(.2, -.5),
        p(.5, 0),
        p(.2, .5),
        p(-.2, .5),
      ];
    }
    return [
      for (var i = 0; i < 16; i++)
        p(.5 * math.cos(i * math.pi / 8), .5 * math.sin(i * math.pi / 8)),
    ];
  }

  return MakeupFaceGeometry({
    swap ? 'eyeB' : 'eyeA': eye(-1, .12, opening, lift),
    swap ? 'eyeA' : 'eyeB': eye(
      1,
      otherWidth,
      otherOpening ?? opening,
      otherLift ?? lift,
    ).reversed.toList(),
    'outerLips': [point(yaw - .05, .23), point(yaw + .05, .23)],
  }, aspect: aspect);
}

void main() {
  test(
    'five goals offer three distinct upper-lid maps and visible settings',
    () {
      for (final goal in LashGoal.values) {
        final advice = adviseLashes(_face(), goal);
        expect(advice.personalized, isTrue);
        expect(advice.summary.length, lessThanOrEqualTo(36));
        expect(advice.choices.length, 3);
        expect(advice.choices.map((c) => c.style).toSet().length, 3);
        for (final c in advice.choices) {
          expect(c.style, inInclusiveRange(0, LashMapSpec.styles.length - 1));
          expect(c.style, isNot(5));
          expect(c.reason.length, inInclusiveRange(5, 40));
          expect(c.left, c.right);
          expect(c.left.amount, inInclusiveRange(.5, .9));
          expect(c.left.color, isIn(MakeupPart.lashes.palette));
        }
      }
    },
  );

  test(
    'projection preserves tail trend across camera aspect, roll and loop order',
    () {
      for (final dense in [true, false]) {
        for (final aspect in [.55, 1.0, 1.6]) {
          final face = _face(
            dense: dense,
            aspect: aspect,
            lift: -.11,
            roll: .45,
            swap: true,
          );
          final advice = adviseLashes(face, LashGoal.extend);
          expect(advice.personalized, isTrue);
          expect(advice.summary, contains('向下'));
          expect(advice.choices.first.style, 10);
          expect(advice.choices.first.reason, contains('第四区'));
        }
      }
      expect(
        adviseLashes(_face(lift: .13), LashGoal.extend).summary,
        contains('上扬'),
      );
    },
  );

  test('opening changes rankings and the peak follows the goal', () {
    LashChoice first(LashGoal goal, double opening) =>
        adviseLashes(_face(opening: opening), goal).choices.first;
    expect(first(LashGoal.natural, .20).style, 6);
    expect(first(LashGoal.natural, .32).style, 0);
    expect(first(LashGoal.open, .4).style, 6);
    final open = LashMapSpec.forStyle(first(LashGoal.open, .3).style);
    expect(open.lengths.sublist(2, 4), [11, 11]);
    final extend = LashMapSpec.forStyle(first(LashGoal.extend, .3).style);
    expect(extend.lengths.indexOf(extend.lengths.reduce(math.max)), 4);
  });

  test('mirroring swaps subtle adjustments and keeps the shared style', () {
    LashChoice choice(bool mirror) => adviseLashes(
      _face(mirror: mirror, opening: .22, otherOpening: .30, roll: -.2),
      LashGoal.open,
    ).choices.first;
    final c = choice(false), flipped = choice(true);
    expect(c.left.amount, lessThan(c.right.amount));
    expect(c.left.style, c.right.style);
    expect(c.left, flipped.right);
    expect(c.right, flipped.left);
  });

  test(
    'invalid, clipped, blinking, asymmetric or turned eyes use generic advice',
    () {
      final good = _face();
      final left = good.region('eyeA');
      MakeupFaceGeometry invalid(List<Offset> points) => MakeupFaceGeometry({
        'eyeA': points,
        'eyeB': good.region('eyeB'),
      }, aspect: good.aspect);
      final empty = MakeupFaceGeometry({});
      final fallback = adviseLashes(empty, LashGoal.extend).choices.first;
      for (final face in [
        empty,
        invalid([]),
        invalid(left.take(5).toList()),
        invalid(List.filled(6, left.first)),
        invalid([...left]..[1] = const Offset(double.nan, .5)),
        invalid([...left]..[2] = const Offset(1, .2)),
        invalid([...left]..[1] = left[4]),
        invalid([...left]..[2] = left[1]),
        _face(aspect: 0),
        _face(aspect: double.nan),
        _face(otherOpening: .05),
        _face(opening: .01),
        _face(roll: 1),
        _face(yaw: .11),
        _face(otherWidth: .075),
        _face(otherLift: .16, lift: -.14),
        _face(otherOpening: .17),
      ]) {
        final advice = adviseLashes(face, LashGoal.extend);
        expect(advice.personalized, isFalse, reason: advice.summary);
        expect(advice.summary, contains('请'));
        expect(advice.choices.length, 3);
        expect(advice.choices.first.left, fallback.left);
        expect(advice.choices.first.right, fallback.right);
      }
    },
  );

  test('image quality overrides plausible geometry without using it', () {
    final face = _face(lift: -.15);
    const issue = '光线过暗，请移到窗边再拍。';
    final generic = adviseLashes(face, LashGoal.extend, qualityIssue: issue);
    expect(generic.personalized, isFalse);
    expect(generic.summary, issue);
    expect(generic.choices.first.style, 1);
    expect(
      adviseLashes(face, LashGoal.extend, qualityIssue: '  ').personalized,
      isTrue,
    );
  });

  test(
    'apply preserves facial makeup, manual anchors and the untargeted eye',
    () {
      final base = MakeupLook.hongKong.design.withManualEdits({
        'lashes': [
          [2, .01, -.01],
          [9, .01, .01],
        ],
        'lipstick': [
          [0, 0, .01],
        ],
      });
      final c = adviseLashes(
        _face(opening: .22, otherOpening: .30),
        LashGoal.open,
      ).choices.first;
      for (final target in [true, false, null]) {
        final edit = c.apply(base, onlyRight: target);
        expect(edit.lash(false), target == true ? base.lash(false) : c.left);
        expect(edit.lash(true), target == false ? base.lash(true) : c.right);
        expect(edit.manualEdits, base.manualEdits);
        for (final part in MakeupPart.values.where(
          (p) => p != MakeupPart.lashes,
        )) {
          expect(edit.layer(part), base.layer(part));
        }
      }
    },
  );
}
