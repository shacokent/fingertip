import 'dart:math' as math;
import 'dart:ui';
import 'nail_models.dart';

/// A primary shade, a companion finish and a single accent design.
/// Assign by the spread of the visible nails, without guessing finger names.
enum NailSet {
  merlot('微醺玫瑰', 'wine', 'velvet_garnet', 'micro_burgundy'),
  roseTea(
    '玫瑰下午茶',
    'salon_glaze_rose',
    'salon_diamond_pink',
    'painted_rose_blush',
  ),
  blueWing(
    '海盐薄荷糖',
    'salon_glaze_mint',
    'salon_diamond_lagoon',
    'painted_wing_mint',
  ),
  peachStar(
    '蜜桃软糖',
    'salon_glaze_blush',
    'salon_glaze_sky',
    'painted_star_peach',
  ),
  pond('初夏睡莲', 'salon_magnet_jade', 'salon_diamond_olive', 'painted_pond_jade'),
  seaside(
    '蓝瓷潮汐',
    'salon_magnet_peacock',
    'salon_magnet_silver',
    'painted_plume_blue',
  ),
  iris(
    '鸢尾夜窗',
    'salon_magnet_violet',
    'salon_diamond_plum',
    'painted_glass_iris',
  ),
  tea('山茶奶杏', 'nude_milktea', 'jewel_frost_opal', 'botanical_camellia'),
  porcelain('雨后青瓷', 'sage', 'sparkle_celadon', 'oriental_ink_green'),
  dusk('暮色星河', 'velvet_midnight', 'magnetic_silverriver', 'jewel_foil_silver'),
  ballet('芭蕾缎带', 'nude_ballet', 'sparkle_pinkshell', 'holiday_ribbon_nude'),
  latte('焦糖燕麦', 'cocoa', 'nude_oat', 'print_amber'),
  bridal('珍珠白纱', 'french', 'sparkle_shell', 'stone_whitegold'),
  blossom('雪里红梅', 'classic_cherry', 'velvet_plum', 'oriental_porcelain_plum'),
  ocean('雾蓝海岸', 'blue', 'gradient_blueaura', 'sparkle_bluemoon'),
  violet('紫藤花园', 'classic_iris', 'jewel_frost_lavender', 'botanical_wisteria'),
  ink('墨色金线', 'classic_ebony', 'magnetic_blackgold', 'stone_obsidiangold'),
  berry('莓果冬日', 'classic_garnet', 'jelly_cherry', 'holiday_snow_wine');

  const NailSet(this.title, this.base, this.companion, this.accent);
  final String title, base, companion, accent;

  List<NailStyle> get palette => [
    for (final id in [base, companion, accent]) NailStyle.byId(id)!,
  ];

  static List<NailRegion> ordered(List<NailRegion> nails) {
    final visible = nails.where((n) => n.enabled).toList();
    if (visible.isEmpty) return visible;
    final count = visible.length;
    final mean =
        visible.fold(Offset.zero, (p, n) => p + n.center) / count.toDouble();
    var xx = 0.0, xy = 0.0, yy = 0.0;
    for (final nail in visible) {
      final d = nail.center - mean;
      xx += d.dx * d.dx;
      xy += d.dx * d.dy;
      yy += d.dy * d.dy;
    }
    // Sort along the principal axis so upright and sideways pictures work.
    final angle = .5 * math.atan2(2 * xy, xx - yy);
    final c = math.cos(angle), s = math.sin(angle);
    double along(NailRegion n) => c * n.center.dx + s * n.center.dy;
    visible.sort((a, b) {
      final order = along(a).compareTo(along(b));
      return order != 0 ? order : a.id.compareTo(b.id);
    });
    return visible;
  }

  Map<int, NailStyle> arrange(List<NailRegion> nails) {
    final visible = ordered(nails);
    final count = visible.length;
    const sequence = [
      <int>[],
      [0],
      [0, 2],
      [0, 2, 1],
      [0, 1, 2, 0],
      [0, 1, 0, 2, 0],
    ];
    final colors = palette;
    final layout = <int>[];
    for (var start = 0; start < count; start += 5) {
      final block = sequence[math.min(count - start, 5)];
      layout.addAll((start ~/ 5).isEven ? block : block.reversed);
    }
    return {for (var i = 0; i < count; i++) visible[i].id: colors[layout[i]]};
  }
}
