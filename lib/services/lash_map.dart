/// Reference lash maps shared by the preview and the professional guide.
/// Six illustrative lengths, always from the inner to the outer corner.
/// Zero denotes an intentionally bare segment. Never inferred from a photo.
class LashMapSpec {
  const LashMapSpec._(
    this.title,
    this.lengths,
    this.curl,
    this.bundle,
    this.tip,
  );

  static LashMapSpec forStyle(int style) =>
      styles[style.clamp(0, styles.length - 1)];

  final String title;
  final List<int> lengths;
  final String curl;
  final LashBundle bundle;
  final String tip;
  String get technique => bundle.label;

  static const styles = [
    LashMapSpec._(
      '自然短密',
      [7, 8, 9, 10, 9, 8],
      'C',
      LashBundle.single,
      '沿原生弧线逐段加长，靠近眼尾再收短。先看根部的留白是否均匀。',
    ),
    LashMapSpec._(
      '眼尾拉长',
      [7, 8, 9, 10, 11, 9],
      'C',
      LashBundle.single,
      '把最长段放在外侧倒数第二区，最外角回短。弱细的尾睫可留空。',
    ),
    LashMapSpec._(
      '漫画束感',
      [7, 8, 10, 11, 10, 8],
      'CC',
      LashBundle.spike,
      '先定主束位置，再用更短的单根填在束间。保留长短落差，尖峰才清晰。',
    ),
    LashMapSpec._(
      '浓密卷翘',
      [7, 8, 10, 11, 10, 9],
      'D',
      LashBundle.fan,
      '用窄扇描出主轮廓，再看空隙补齐。先评估扇束总重量，避免堆叠。',
    ),
    LashMapSpec._(
      '圆眼加长',
      [7, 9, 11, 11, 9, 7],
      'CC',
      LashBundle.single,
      '把峰值放在中央两区，向内外角一起收短。对照两眼虹膜中心检查最高点。',
    ),
    LashMapSpec._(
      '下睫毛',
      [0, 5, 6, 6, 5, 0],
      'J',
      LashBundle.single,
      '仅示意下睫毛走向，两端留白，中间稀疏点缀。下睫需要专项培训和防护。',
    ),
    LashMapSpec._(
      '纤长羽感',
      [7, 8, 10, 11, 10, 8],
      'C',
      LashBundle.single,
      '主线之间穿插较短的单根，交替留出透光间隙。避免所有毛尖齐平。',
    ),
    LashMapSpec._(
      '半截眼尾',
      [0, 0, 0, 8, 10, 9],
      'C',
      LashBundle.single,
      '前半段保留原睫，后半段从短毛起步。重点检查原睫和嫁接段之间的高度差。',
    ),
    LashMapSpec._(
      '湿束轻翘',
      [7, 8, 9, 11, 10, 8],
      'CC',
      LashBundle.spike,
      '用合拢的窄束排出细密竖线，束间有疏密变化。根部保持独立。',
    ),
    LashMapSpec._(
      '柔弯短睫',
      [6, 7, 8, 9, 8, 7],
      'B',
      LashBundle.single,
      '短单根顺着原生毛流排列，逐段平缓过渡，侧面检查弯度是否自然。',
    ),
    LashMapSpec._(
      '松鼠翘尾',
      [7, 8, 9, 11, 10, 9],
      'CC',
      LashBundle.single,
      '峰值靠近眉峰下方，末段逐级回落。侧面观察眼尾是否仍有向上的弧度。',
    ),
    LashMapSpec._(
      '轻羽开花',
      [7, 8, 9, 10, 10, 8],
      'C',
      LashBundle.fan,
      '以舒展的轻扇填补视觉空隙。扇根聚拢，毛尖展开，保留轻透感。',
    ),
    LashMapSpec._(
      '交叉空气',
      [7, 8, 10, 10, 9, 8],
      'C',
      LashBundle.cross,
      '相邻两根各自独立，轻微改变尖端方向形成前后层次。根部保持分离。',
    ),
    LashMapSpec._(
      '朵感仙子',
      [7, 8, 10, 11, 10, 8],
      'CC',
      LashBundle.mixed,
      '先排合束尖峰，在峰间用短扇过渡。每个单元各自附着，避免连成厚边。',
    ),
  ];
}

enum LashBundle {
  single('单根'),
  fan('开花'),
  spike('合束'),
  cross('交叉'),
  mixed('束扇混搭');

  const LashBundle(this.label);
  final String label;
}
