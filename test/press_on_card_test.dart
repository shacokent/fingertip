import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:offline_nail_demo/services/press_on_art.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/press_on.dart';
import 'package:offline_nail_demo/models/press_on_card.dart';
import 'package:offline_nail_demo/widgets/press_on_browser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'approved sets have two rows and include no reference photographs',
    () async {
      expect(
        PressOnCard.values.map((c) => c.code),
        unorderedEquals([
          '01',
          '02',
          '03',
          '04',
          '05',
          '06',
          '07',
          '08',
          '09',
          '10',
          '11',
          '12',
          '13',
          '14',
          '15',
          '16+17',
          '18',
        ]),
      );
      expect(
        PressOnCard.kits.where((kit) => kit.design != null),
        hasLength(13),
      );
      for (final kit in PressOnCard.kits) {
        expect(kit.design?.id ?? kit.card.code, kit.card.code);
        expect(kit.design?.label ?? kit.title, kit.title);
      }
      expect(PressOnKit.duet.card, PressOnKit.azure.card);
      expect(PressOnKit.duet.forHand(TipHand.right), PressOnKit.azure);
      expect(PressOnCard.ruby.first, PressOnKit.ruby);
      expect(PressOnCard.frost.first, PressOnKit.frost);
      for (final kit in [PressOnKit.ruby, PressOnKit.frost]) {
        expect(kit.published, isTrue);
        expect(kit.shape, TipShape.oval);
        expect(kit.design!.id, kit.card.code);
      }
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      expect(
        manifest.listAssets().where(
          (path) => path.contains('assets/press_on/'),
        ),
        isEmpty,
      );
    },
  );

  test(
    'row selection updates art and preserves placement and chosen slot',
    () async {
      Future<List<int>> pixels(PressOnKit kit, int slot, TipHand hand) async {
        final image = renderTipTexture(kit, slot, thumbnail: true, hand: hand);
        try {
          return (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
        } finally {
          image.dispose();
        }
      }

      final left = PressOnStyle(
        PressOnKit.kiss,
        3,
        fit: defaultTipFit.rotated(47).resized(1.3),
      );
      final right = left.change(hand: TipHand.right);
      expect(left.id, isNot(right.id));
      expect(right.slot, left.slot);
      expect(right.samePlacement(left), isTrue);
      expect(right.resetFit().hand, TipHand.right);
      expect(
        await pixels(left.kit, 3, left.hand),
        isNot(equals(await pixels(right.kit, 3, right.hand))),
      );
      expect(
        await pixels(PressOnKit.lagoon, 1, TipHand.left),
        equals(await pixels(PressOnKit.lagoon, 3, TipHand.right)),
      );
    },
  );

  testWidgets(
    'filtering never applies a set, HD changes are local until confirmed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 620);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var active = PressOnKit.lagoon;
      var side = TipHand.left;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => PressOnBrowser(
                kit: active,
                single: false,
                selected: null,
                enabled: true,
                hand: side,
                onHand: (h) => setState(() {
                  side = h;
                  active = active.forHand(h);
                }),
                onKit: (kit, h) => setState(() {
                  active = kit;
                  side = h;
                }),
                onReverse: () {},
                onPiece: (_) {},
                onFinish: () {},
                browsing: null,
                onBrowse: (_) {},
                onReset: () {},
                onStart: () {},
                onFit: (_) {},
              ),
            ),
          ),
        ),
      );
      Finder key(String id) => find.byKey(ValueKey(id));
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> showKit(String kit) async {
        await tester.dragUntilVisible(
          key('tip-kit-$kit'),
          find.byKey(const PageStorageKey('press-on-kits')),
          const Offset(-154, 0),
        );
        await tester.pumpAndSettle();
      }

      expect(key('tip-card-02'), findsOneWidget);
      expect(find.textContaining('实物卡'), findsNothing);
      await tap(key('tip-filter-short'));
      expect(key('tip-kit-sky'), findsOneWidget);
      expect(key('tip-kit-lagoon'), findsNothing);
      expect(active, PressOnKit.lagoon);
      await tap(key('tip-kit-sky'));
      expect(active, PressOnKit.sky);
      await tap(key('tip-hand-right'));
      expect(side, TipHand.right);
      await tap(key('tip-filter-all'));
      await showKit('azure');
      await tap(key('tip-kit-azure'));
      expect(active, PressOnKit.azure);
      await tester.longPress(key('tip-kit-azure'));
      await tester.pumpAndSettle();
      expect(find.textContaining('蓝糖可可'), findsOneWidget);
      expect(key('tip-card-photo'), findsNothing);
      await tap(key('tip-hand-left'));
      expect(find.textContaining('粉糖可可'), findsOneWidget);
      expect(active, PressOnKit.azure);
      await tap(find.text('试戴整套'));
      expect(active, PressOnKit.duet);
      expect(side, TipHand.left);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'single swaps and HD support both approved sets and wrap through all right rows',
    (tester) async {
      var browsing = PressOnKit.frost;
      var selected = PressOnStyle(PressOnKit.ruby, 2);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => PressOnBrowser(
                kit: selected.kit,
                single: true,
                selected: selected,
                enabled: true,
                hand: selected.hand,
                onHand: (_) => fail('No whole-hand change'),
                onKit: (_, _) => fail('Expected single swaps only'),
                onReverse: () {},
                onPiece: (tip) => setState(() => selected = tip),
                onFinish: () {},
                browsing: browsing,
                onBrowse: (kit) => setState(() => browsing = kit!),
                onReset: () {},
                onStart: () {},
                onFit: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('红宝石冰钻'), findsOneWidget);
      expect(find.textContaining('雪蝶飞花'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tip-detail')));
      await tester.pumpAndSettle();
      expect(find.textContaining('雪蝶飞花'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tip-slot-4')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('换上这片'));
      await tester.pumpAndSettle();
      expect(selected.kit, PressOnKit.frost);
      expect(selected.slot, 4);
      await tester.tap(find.byKey(const ValueKey('tip-hand-right')));
      await tester.pumpAndSettle();
      expect(selected.hand, TipHand.left);
      for (final (arrow, kit) in [
        ('上一套', PressOnKit.tulle),
        for (var offset = 0; offset <= PressOnCard.values.length; offset++)
          (
            '下一套',
            PressOnCard
                .values[(PressOnCard.frost.index + offset) %
                    PressOnCard.values.length]
                .forHand(TipHand.right),
          ),
      ]) {
        await tester.tap(find.byTooltip(arrow));
        await tester.pumpAndSettle();
        expect(browsing, kit);
        await tester.tap(find.byKey(const ValueKey('tip-slot-1')));
        await tester.pumpAndSettle();
        expect(selected.kit, kit);
        expect(selected.slot, 1);
        expect(selected.hand, TipHand.right);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
