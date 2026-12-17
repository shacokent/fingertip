import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/lash_map.dart';
import 'package:offline_nail_demo/services/makeup_recipes.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';

const _left = [
  Offset(.22, .40),
  Offset(.27, .37),
  Offset(.36, .37),
  Offset(.41, .40),
  Offset(.36, .43),
  Offset(.27, .43),
];
final _regions = {
  'outline': const [
    Offset(.1, .4),
    Offset(.25, .16),
    Offset(.75, .16),
    Offset(.9, .4),
    Offset(.75, .7),
    Offset(.5, .84),
    Offset(.25, .7),
  ],
  'eyeA': _left,
  'eyeB': [for (final p in _left) p + const Offset(.37, 0)],
  'outerLips': const [
    Offset(.39, .62),
    Offset(.44, .59),
    Offset(.54, .59),
    Offset(.61, .62),
    Offset(.54, .65),
    Offset(.44, .65),
  ],
};
const _part = MakeupPart.lashes;
const _natural = MakeupLayer(color: Color(0xff382334), amount: .66);
const _fan = MakeupLayer(
  color: Color(0xff382334),
  amount: .82,
  style: 11,
  length: 1.24,
  curl: 1.18,
  sweep: -.16,
);

Future<ui.Image> _image({bool dark = false, bool rim = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(
    dark ? const Color(0xff101010) : const Color(0xffcc9973),
    BlendMode.src,
  );
  if (rim) {
    canvas.drawRect(
      const Rect.fromLTWH(127, 225, 69, 3),
      Paint()..color = const Color(0xff151515),
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(500, 600);
  picture.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late MakeupPhoto photo;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lash-pigments');
    photo = MakeupPhoto(await _image(), _regions);
  });
  tearDown(() async {
    photo.dispose();
    await temp.delete(recursive: true);
  });
  List<Offset> points(MakeupDesign design) =>
      makeupPoints(photo, design, _part);

  test('per-eye baseline, per-lid points and constrained translation', () {
    final base = const MakeupDesign().setLayer(_part, _natural);
    final original = points(base);
    const delta = Offset(.015, -.012);
    final moved = base.moveLash(photo, true, delta);
    final anchors = points(moved);
    for (var i = 0; i < 10; i++) {
      expect(
        (anchors[i] - original[i] - (i < 5 ? Offset.zero : delta)).distance,
        lessThan(1e-8),
      );
    }
    expect(moved.resetLashPoints(false), same(moved));
    final lower = moved.setLash(true, _natural.copyWith(style: 5));
    expect(points(lower)[7].dy, greaterThan(original[7].dy));
    final both = lower.setPoint(photo, _part, 7, const Offset(.68, .45));
    expect(points(both.setLash(true, _fan)), anchors);
    expect(points(both.resetLashPoints(true)), points(lower));
    expect(points(moved.resetLashPoints(true)), original);
    final extreme = moved.setPoint(photo, _part, 6, const Offset(.98, .14));
    expect(points(extreme)[6].dx, lessThan(anchors[7].dx));
    final drag = points(extreme.moveLash(photo, false, const Offset(8, -4)));
    for (var i = 1; i < 5; i++) {
      expect(
        (drag[i] - drag.first - (original[i] - original.first)).distance,
        lessThan(1e-8),
      );
    }
    expect(
      extreme.moveLash(photo, true, const Offset(double.nan, 0)),
      same(extreme),
    );
    expect(points(moved.replaceLayers(MakeupLook.fresh.design)), anchors);
  });

  test(
    'only a right lash can be saved, dimmed and reopened without geometry',
    () async {
      final file = File('${temp.path}/looks.json');
      final library = MakeupRecipes(file: file);
      final look = const MakeupDesign()
          .setLash(true, _fan)
          .moveLash(photo, true, const Offset(.01, .02));
      expect(look.hasPigment, isTrue);
      expect(look.lash(false).amount, 0);
      expect(look.hasSplitLashes, isTrue);
      await library.save('右侧轻羽', look);
      await library.save('双款', look.setLash(false, _natural));
      final json = jsonDecode(await file.readAsString()) as List;
      expect(
        (json.last['layers'] as Map).keys,
        unorderedEquals(['lashes', 'lashRight']),
      );
      final fresh = MakeupRecipes(file: file);
      await fresh.load();
      final recipe = fresh.entries.last;
      expect(points(recipe.design), points(const MakeupDesign()));
      final half = recipe.atStrength(.5);
      expect(half.lash(true).amount, .41);
      expect(half.lash(false).amount, 0);
      expect(recipe.strengthIn(half), .5);
      expect(recipe.atStrength(0).hasPigment, isFalse);
      expect(half.lash(true).curl, _fan.curl);
      expect(half.lash(true).length, _fan.length);
      expect(half.lash(true).sweep, _fan.sweep);
      expect(half.lash(true).style, _fan.style);
      expect(half.setLayer(MakeupPart.blush, _natural).hasSplitLashes, isTrue);
      expect(half.setLayer(_part, _natural).hasSplitLashes, isFalse);
      final pair = fresh.entries.first.atStrength(.25);
      expect(pair.lash(false).amount, .165);
      expect(pair.lash(true).amount, .205);
    },
  );

  test(
    'live mirror keeps a right-only look on screen right for all 14 maps',
    () async {
      expect(LashMapSpec.styles.map((m) => m.title), _part.styleNames);
      expect(LashMapSpec.styles, hasLength(14));
      final distinct = <String>{};
      for (var i = 0; i < 14; i++) {
        for (final mirrored in [false, true]) {
          final recorder = ui.PictureRecorder();
          paintLiveMakeup(
            Canvas(recorder),
            const Rect.fromLTWH(0, 0, 500, 600),
            photo,
            const MakeupDesign().setLash(true, _natural.copyWith(style: i)),
            mirrored: mirrored,
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(500, 600);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var left = 0, right = 0;
          for (var pos = 3; pos < data.lengthInBytes; pos += 4) {
            if ((pos ~/ 4) % 500 < 250) {
              left += data.getUint8(pos);
            } else {
              right += data.getUint8(pos);
            }
          }
          expect(left, 0);
          expect(right, greaterThan(0));
          if (!mirrored) {
            distinct.add(
              base64Encode(
                data.buffer.asUint8List(4 * 500 * 160, 4 * 500 * 150),
              ),
            );
          }
          image.dispose();
          picture.dispose();
        }
      }
      expect(distinct, hasLength(14));
    },
  );

  test('photo rim fit stays local and ignores flat or dark areas', () async {
    const path = MethodChannel('plugins.flutter.io/path_provider');
    const beauty = MethodChannel('yuying/beauty');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(path, (_) async => temp.path);
    messenger.setMockMethodCallHandler(
      beauty,
      (_) async => {
        'faceCount': 1,
        'width': 500,
        'height': 600,
        'makeupRegions': _regions.map(
          (name, list) => MapEntry(name, [
            for (final p in list) [p.dx, p.dy],
          ]),
        ),
      },
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(path, null);
      messenger.setMockMethodCallHandler(beauty, null);
    });
    const design = MakeupDesign();
    for (final dark in [true, false]) {
      final image = await _image(dark: dark, rim: true);
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final file = await File(
        '${temp.path}/face.png',
      ).writeAsBytes(data.buffer.asUint8List());
      image.dispose();
      final prepared = await prepareMakeupPhoto(file.path);
      final fit = makeupPoints(prepared, design, _part);
      final raw = points(design);
      if (dark) {
        expect(fit, raw);
      } else {
        expect(fit[2].dy, greaterThan(raw[2].dy));
        expect((fit[2] - raw[2]).distance, lessThan(.015));
        expect(fit.skip(5), raw.skip(5));
      }
      expect(makeupPoints(prepared, design, MakeupPart.liner), raw);
      prepared.dispose();
    }
  });
}
