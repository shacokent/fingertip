import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/services/makeup_drafts.dart';
import 'package:offline_nail_demo/services/makeup_recipes.dart';
import 'package:offline_nail_demo/services/photo_makeup.dart';
import 'package:offline_nail_demo/widgets/makeup_comparison.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ui.Image image;
  late MakeupDrafts store;
  final a = MakeupLook.hongKong.design
      .setLash(
        false,
        const MakeupLayer(
          color: Color(0xff755343),
          style: 5,
          amount: .7,
          sweep: -.2,
          length: 1.1,
          curl: .8,
        ),
      )
      .withManualEdits({
        'lashes': [
          [1, .03, -.02],
          [6, -.01, 0],
          [12, .02, .03],
        ],
        'lipstick': [
          [0, 0, .01],
        ],
      });
  final base = MakeupRecipe.mix(a);
  final session = MakeupSession(
    (a, base),
    second: (base.atStrength(0), base),
    useSecond: true,
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('makeup_draft_test_');
    store = MakeupDrafts(root: root);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(Colors.pink, BlendMode.src);
    final picture = recorder.endRecording();
    image = picture.toImageSync(72, 96);
    picture.dispose();
  });
  tearDown(() async {
    image.dispose();
    await root.delete(recursive: true);
    store.dispose();
  });

  test(
    'legacy eye edits are ignored without losing either plan or other points',
    () {
      final json = jsonDecode(jsonEncode(session.toJson())) as Map;
      final first = json['a'] as Map;
      final second = json['b'] as Map;
      second['base'] = MakeupRecipe.draftLayers(const MakeupDesign());
      for (final take in [first, second]) {
        for (final key in ['layers', 'base']) {
          take[key]['eyeCorner'] = [0xff71483e, .54, 0];
          take[key]['doubleLid'] = [0xff8a5b54, .34, 1];
        }
        take['edits']['eyeCorner'] = [
          [0, .008, .006],
        ];
        take['edits']['doubleLid'] = [
          [2, -.012, .003],
        ];
      }
      final restored = MakeupSession.fromJson(json);
      expect(restored.useSecond, isTrue);
      expect(restored.first.$1.manualEdits, a.manualEdits);
      expect(restored.first.$1.lash(false), a.lash(false));
      expect(restored.first.$1.lash(true), a.lash(true));
      expect(
        restored.first.$1.layer(MakeupPart.lipstick),
        a.layer(MakeupPart.lipstick),
      );
      expect(restored.second!.$1.hasPigment, isFalse);
      expect(restored.second!.$2, isNull);
      final clean = jsonEncode(restored.toJson());
      expect(clean, isNot(contains('eyeCorner')));
      expect(clean, isNot(contains('doubleLid')));
      first['edits']['unexpected'] = [];
      expect(() => MakeupSession.fromJson(json), throwsFormatException);
    },
  );

  test(
    'two plans, both eyelids, zero strength and individual corrections survive a new store',
    () async {
      await store.load();
      expect(root.listSync(), isEmpty);
      final draft = await store.save(session, image);
      final fresh = MakeupDrafts(root: root);
      await fresh.load();
      final restored = fresh.items.single;
      expect(restored.id, draft.id);
      final copy = restored.session!;
      expect(copy.useSecond, isTrue);
      expect(copy.first.$1.manualEdits, a.manualEdits);
      expect(copy.first.$1.lash(false), a.lash(false));
      expect(copy.first.$1.lash(true), a.lash(true));
      expect(copy.second!.$1.hasPigment, isFalse);
      expect(copy.second!.$2!.atStrength(1).lash(true), a.lash(true));
      expect(jsonEncode(copy.toJson()), isNot(contains(root.path)));
      expect(jsonEncode(copy.toJson()), isNot(contains('outline')));
      await fresh.remove(restored);
      expect(await draft.source.exists(), isFalse);
      expect(root.listSync(), isEmpty);
      fresh.dispose();
    },
  );

  test(
    'updates replace metadata only, old writers cannot overwrite later saves',
    () async {
      final original = await store.save(session, image);
      final data = await original.source.readAsBytes();
      final look = MakeupRecipe.builtIn(MakeupLook.fresh);
      final next = MakeupSession((look.atStrength(.44), look));
      final updated = await store.save(next, image, updating: original);
      expect(updated.id, original.id);
      expect(await updated.source.readAsBytes(), data);
      await expectLater(
        store.save(session, image, updating: original),
        throwsA(isA<FileSystemException>()),
      );
      await store.load();
      final item = store.items.single;
      expect(item.session!.first.$2!.preset, MakeupLook.fresh);
      expect(
        item.session!.first.$2!.strengthIn(item.session!.first.$1),
        closeTo(.44, 1e-6),
      );
      expect(item.source.parent.listSync(), hasLength(2));
    },
  );

  test(
    'corrupt sessions are removable and links stay out of the draft list',
    () async {
      final safe = await store.save(session, image);
      final corrupt = await store.save(session, image);
      await File(
        '${corrupt.source.parent.path}/session.json',
      ).writeAsString('{');
      await Link(
        '${root.path}/draft_1234567890123456',
      ).create(safe.source.parent.path);
      await store.load();
      expect(store.items, hasLength(2));
      final damaged = store.items.singleWhere((d) => d.session == null);
      expect(damaged.id, corrupt.id);
      await store.remove(damaged);
      expect(store.items.single.id, safe.id);
      expect(await safe.source.exists(), isTrue);
    },
  );

  test('bad offsets and absent active plan fail explicitly', () {
    for (final corrupt in [
      [20, .03, .01],
      [-1, 0, 0],
      [1, double.nan, 0],
      [1, 0, 4],
    ]) {
      expect(
        () => a.withManualEdits({
          'lashes': [corrupt],
        }),
        throwsFormatException,
      );
    }
    final data = session.toJson()..remove('b');
    expect(() => MakeupSession.fromJson(data), throwsFormatException);
  });

  test(
    'resume keeps the viewed location and rotation, including in landscape',
    () {
      final view = TransformationController(
        Matrix4.identity()
          ..translateByDouble(175, 200, 0, 1)
          ..rotateZ(.41)
          ..scaleByDouble(3.2, 3.2, 1, 1)
          ..translateByDouble(-175, -200, 0, 1),
      );
      final frame = DraftFrame.capture(view, const Size(350, 400), .75)!;
      final encoded = MakeupSession(session.first, frame: frame).toJson();
      final resumed = MakeupSession.fromJson(
        jsonDecode(jsonEncode(encoded)),
      ).frame!;
      final next = TransformationController(
        resumed.restore(const Size(720, 360), .75),
      );
      final center = next.toScene(const Offset(360, 180));
      expect(center.dx, closeTo(360, 1e-5));
      expect(center.dy, closeTo(180, 1e-5));
      expect(next.value.entry(1, 0), closeTo(view.value.entry(1, 0), 1e-6));
      expect(
        MakeupSession.fromJson({
          ...encoded,
          'view': [1, 2, 1000, 0],
        }).frame,
        isNull,
      );
      next.dispose();
      view.dispose();
    },
  );

  testWidgets(
    'in-place comparison slides independently of zoom and adapts to a narrow screen',
    (t) async {
      final view = TransformationController(Matrix4.rotationZ(.18));
      final before = view.value.clone();
      addTearDown(view.dispose);
      bool? selected;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 280,
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MakeupComparison(
                    view: view,
                    editingB: true,
                    close: () {},
                    reference: const ColoredBox(color: Colors.black),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final seam = find.byKey(const ValueKey('makeup-divider'));
      final x = t.getCenter(seam).dx;
      await t.drag(seam, const Offset(85, 0));
      await t.pumpAndSettle();
      expect(t.getCenter(seam).dx, greaterThan(x + 40));
      expect(view.value, before);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.65)),
              child: SizedBox(
                width: 270,
                child: MakeupPlansBar(
                  hasB: true,
                  editingB: true,
                  onSwitch: (b) => selected = b,
                  onCompare: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.byKey(const ValueKey('makeup-plan-A')));
      expect(selected, isFalse);
      expect(t.takeException(), isNull);
    },
  );
}
