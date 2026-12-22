import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/app_guide.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/models/press_on_card.dart';
import 'package:offline_nail_demo/models/scanned_tip.dart';
import 'package:offline_nail_demo/services/press_on_art.dart';
import 'package:offline_nail_demo/services/scanned_kit_library.dart';

void main() {
  final tips = [
    for (int i = 0; i < 10; i++)
      ScannedTip.solid(
        Color(0xff801222 + i * 0x061001),
        aspect: 1.4 + .12 * i,
      ).adjusted(chain: i == 3 || i == 6, brightness: .9),
  ];

  test(
    'two independent kits with the same title survive restart without photos',
    () async {
      final root = await Directory.systemTemp.createTemp('tip_test');
      addTearDown(() => root.delete(recursive: true));
      final store = ScannedKitLibrary(directory: root);
      final a = await store.save('  蜜糖  ', tips);
      final b = await store.save('蜜糖', tips.reversed.toList());
      expect(a.name, isNot(b.name));
      expect(a.title, '蜜糖');
      expect(a.published, isTrue);
      expect(a.cardLabel, '自制');
      expect(PressOnCard.kits, isNot(contains(a)));
      for (final f in root.listSync().whereType<File>()) {
        expect(f.path, endsWith('.json'));
        final data = jsonDecode(await f.readAsString()) as Map;
        expect(data.keys, unorderedEquals(['schema', 'id', 'title', 'tips']));
        expect(data['tips'], hasLength(10));
      }
      await File('${root.path}/damaged.json').writeAsString('{"tips":');
      await File(
        '${root.path}/copy.json',
      ).writeAsString(await File('${root.path}/${a.name}.json').readAsString());
      final reload = ScannedKitLibrary(directory: root);
      final saved = await reload.load();
      expect(saved, hasLength(2));
      final same = saved.singleWhere((kit) => kit.name == a.name);
      expect(same.piece(3, TipHand.left)!.hasChain, isTrue);
      expect(same.piece(3, TipHand.right)!.hasChain, isFalse);
      expect(same.piece(1, TipHand.right)!.toJson(), equals(tips[6].toJson()));
      await expectLater(reload.delete(PressOnKit.lagoon), throwsArgumentError);
      await expectLater(
        reload.save('未满十片', tips.take(9).toList()),
        throwsFormatException,
      );
      await reload.delete(same);
      expect((await reload.load()).single.name, b.name);
      expect(same.piece(3, TipHand.left)!.hasChain, isTrue);
    },
  );

  test(
    'changing hands preserves placement but uses the proper plate geometry and art',
    () async {
      final kit = PressOnKit.scanned('scan_100_1', '渐变', tips);
      final left = PressOnStyle(
        kit,
        0,
      ).change(fit: defaultTipFit.resized(1.22).rotated(13));
      final right = left.change(hand: TipHand.right);
      expect(right.samePlacement(left), isTrue);
      expect(right.id, isNot(left.id));
      expect(right.resetFit().hasManualFit, isFalse);
      expect(kit.aspect(0, hand: TipHand.right), tips[5].aspect);
      expect(kit.aspect(0, hand: TipHand.left), tips[0].aspect);
      for (final side in TipHand.values) {
        final png = await tipPng(kit, 0, hand: side);
        final codec = await instantiateImageCodec(png);
        final image = (await codec.getNextFrame()).image;
        try {
          expect(image.width, 800);
          expect(image.height, (800 * tips[side.position(0)].aspect).round());
          final bytes = (await image.toByteData(
            format: ImageByteFormat.rawRgba,
          ))!;
          expect(bytes.getUint8(3), 0);
          expect(
            bytes.getUint8(4 * ((image.height ~/ 2) * 800 + 400) + 3),
            255,
          );
        } finally {
          image.dispose();
          codec.dispose();
        }
      }
    },
  );

  test(
    'photo guide explains confirmation and library deletion separately from try-on',
    () {
      final steps = GuideTopic.pressOnScan.steps.join();
      for (final word in [
        '添加',
        '从相册选择',
        '生成 10 片',
        '确认这片',
        '保存并试戴',
        '交换左右手',
        '删除',
        '撤销',
        '原照',
      ]) {
        expect(steps, contains(word));
      }
      expect(GuideTopic.pressOn.hint, contains('添加'));
    },
  );
}
