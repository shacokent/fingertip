import 'package:flutter_test/flutter_test.dart';
import 'package:offline_nail_demo/models/nail_models.dart';
import 'package:offline_nail_demo/models/nail_sets.dart';
import 'package:offline_nail_demo/widgets/inline_style_browser.dart';

void main() {
  test('all sets adapt to partial, sideways and two-hand photos', () {
    final nails = List.generate(
      11,
      (i) => NailRegion.manual(
        i,
        Offset(25, 30.0 * i),
        500,
      ).copyWith(enabled: i != 10),
    );
    expect(NailSet.values, hasLength(12));
    for (final set in NailSet.values) {
      expect(set.palette.toSet(), hasLength(3));
      for (var count = 0; count <= nails.length; count++) {
        final visible = nails.take(count).toList();
        final result = set.arrange(visible);
        expect(
          result.keys,
          orderedEquals(visible.where((n) => n.enabled).map((n) => n.id)),
        );
        expect(set.arrange(visible.reversed.toList()), result);
        expect(result, isNot(contains(10)));
        if (count >= 3) expect(result.values.toSet(), set.palette.toSet());
      }
    }
  });

  test(
    'base colour filters cover all designs, with trim for French designs',
    () {
      expect(NailStyle.all.map(NailTone.of).toSet(), NailTone.values.toSet());
      expect(NailTone.of(NailStyle.byId('micro_burgundy')!), NailTone.red);
      expect(NailTone.of(NailStyle.byId('classic_ebony')!), NailTone.neutral);
      expect(NailTone.of(NailStyle.byId('sage')!), NailTone.green);
      expect(NailTone.of(NailStyle.byId('blue')!), NailTone.blue);
    },
  );
}
