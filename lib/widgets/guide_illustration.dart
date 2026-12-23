import 'package:flutter/material.dart';

import '../models/app_guide.dart';
import '../models/polish_shape.dart';
import '../models/press_on.dart';
import '../services/press_on_art.dart';
import 'makeup_style_illustration.dart';
import 'polish_selection_frame.dart';
import 'polish_shape_picker.dart';

const _wine = Color(0xff873d52);
const _rose = Color(0xffc95e73);
const _peach = Color(0xffe29984);
const _mauve = Color(0xff855678);
const _cream = Color(0xfffff9f7);
const _ink = Color(0xff5c3741);

/// Miniatures use a fixed coordinate system so the control points remain
/// aligned with the pictured feature even when text scaling is enabled.
class GuideIllustration extends StatelessWidget {
  const GuideIllustration({super.key, required this.topic});

  final GuideTopic topic;

  @override
  Widget build(BuildContext context) {
    final (picture, controls) = _scene();
    return ExcludeSemantics(
      child: FittedBox(
        child: SizedBox(
          width: 344,
          height: 160,
          child: IconTheme(
            data: const IconThemeData(color: _wine, size: 21),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                SizedBox(width: 164, height: 144, child: picture),
                Container(
                  width: 148,
                  height: 126,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .83),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: controls,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  (Widget, List<Widget>) _scene() {
    const face = MakeupStyleIllustration(lashStyle: 2, lip: _wine);
    const eye = MakeupStyleIllustration(lashStyle: 2, lashesOnly: true);
    const polish = [_wine, _peach, _mauve, _rose];
    const bare = Color(0xffe6ad9d);
    const fingers = [bare, bare, bare];
    return switch (topic) {
      GuideTopic.nailCamera => (
        _overlay(_nails(fingers), const Icon(Icons.crop_free, size: 57)),
        [
          _label('点按甲面对焦'),
          const Icon(Icons.camera_alt_outlined, size: 35),
          _label('拍照'),
        ],
      ),
      GuideTopic.nailStyles => (
        Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _path('款式', '甲型'),
            SizedBox(
              height: 82,
              child: _overlay(
                _row([
                  for (final shape in const [
                    PolishShape.natural,
                    PolishShape.square,
                    PolishShape.natural,
                  ])
                    CustomPaint(
                      size: const Size(42, 80),
                      painter: PolishShapePainter(shape),
                    ),
                ]),
                _overlay(
                  const CustomPaint(
                    size: Size(49, 82),
                    painter: PolishCorners(),
                  ),
                  Align(alignment: const Alignment(0, -.55), child: _tap()),
                ),
              ),
            ),
          ],
        ),
        [
          _row([_label('整手'), _pill('单指'), _label('延长')]),
          _row([
            _label('缩短'),
            SizedBox(width: 54, child: _slider()),
            _label('拉长'),
          ]),
          _rowCompact([
            for (final shape in const [
              PolishShape.natural,
              PolishShape.square,
              PolishShape.almond,
              PolishShape.ballerina,
            ])
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    size: const Size(22, 42),
                    painter: PolishShapePainter(shape),
                  ),
                  _label(shape.label),
                ],
              ),
          ]),
        ],
      ),
      GuideTopic.nailEdges => (
        _overlay(_nails([_wine, bare, _wine]), _tap()),
        [
          _path('款式', '甲缘'),
          _label('补选', icon: Icons.add),
          _row([_label('甲面长度'), SizedBox(width: 54, child: _slider())]),
          _pill('重新贴合'),
        ],
      ),
      GuideTopic.nailDetail => (
        _nails([_rose], width: 88, points: true),
        [
          _label('放大修边'),
          _pill('拖动圆点', Icons.touch_app_outlined),
          _label('确认甲缘'),
        ],
      ),
      GuideTopic.nailEffects => (
        _overlay(
          _nails([const Color(0xffe6abb3), _rose, _wine], width: 43),
          const CustomPaint(size: Size(43, 65), painter: PolishCorners()),
        ),
        [
          _path('款式', '效果'),
          _row([
            _label('薄涂'),
            SizedBox(width: 54, child: _slider()),
            _label('厚涂'),
          ]),
          _row([_label('光泽'), _label('灯光', icon: Icons.wb_sunny_outlined)]),
        ],
      ),
      GuideTopic.pressOn => (
        _pressOnFrame(),
        [
          _path('穿戴甲', '套系'),
          _row([
            _pill(TipHand.left.label),
            _label(TipHand.right.label),
            _label('高清'),
          ]),
          _row([_label('尺寸'), SizedBox(width: 85, child: _slider())]),
          _rowCompact([
            _pill('换片'),
            const Icon(Icons.arrow_forward_rounded, size: 16),
            _label('返回微调'),
          ]),
        ],
      ),
      GuideTopic.pressOnScan => (
        const CustomPaint(size: Size(164, 144), painter: _ScanGuideCard()),
        [
          _path('穿戴甲', '套系'),
          _pill('添加', Icons.add_a_photo_outlined),
          _path('校准', '核对'),
          _label('保存并试戴'),
        ],
      ),
      GuideTopic.pressOnEffects => (
        const CustomPaint(
          size: Size(164, 144),
          painter: _PressOnTrio(PressOnKit.lagoon),
        ),
        [
          _path('穿戴甲', '效果'),
          _row([_label('光泽'), SizedBox(width: 85, child: _slider())]),
          _row([
            _label('灯光'),
            SizedBox(width: 60, child: _slider()),
            const Icon(Icons.north_west_rounded),
          ]),
        ],
      ),
      GuideTopic.nailSets => (
        _nails([_wine, _peach, _rose, _wine, _peach], width: 29),
        [
          _path('款式', '套系'),
          _nails([_peach, _rose, _wine], width: 23),
          _pill('换个顺序', Icons.shuffle),
        ],
      ),
      GuideTopic.nailDiy => (
        _overlay(
          _nails([_wine], width: 87),
          const Icon(Icons.local_florist_outlined, size: 49, color: _cream),
        ),
        [
          _row([const Icon(Icons.local_florist_outlined), _label('素材')]),
          _pill('图层', Icons.layers_outlined),
          _row([const Icon(Icons.arrow_upward), _label('上移图层')]),
        ],
      ),
      GuideTopic.nailPlans => (
        _split(_nails([_rose, _rose, _rose]), _nails([_wine, _wine, _wine])),
        [
          _row([_label('方案 1'), const Icon(Icons.add_circle_outline)]),
          _pill('方案 2'),
          _label('滑动对比'),
        ],
      ),
      GuideTopic.liveMakeup => (
        _overlay(
          face,
          const Icon(Icons.crop_free, size: 140, color: Color(0x667c3949)),
        ),
        [
          _label('实时妆效'),
          _row([
            const Icon(Icons.flip),
            const Icon(Icons.cameraswitch_outlined),
          ]),
          _pill('拍照', Icons.camera_alt_outlined),
        ],
      ),
      GuideTopic.photoMakeup => (
        _overlay(
          face,
          const Align(
            alignment: Alignment.bottomRight,
            child: Icon(Icons.zoom_in, size: 30),
          ),
        ),
        [_pill('从相册选择', Icons.photo_outlined), _label('看大图'), _label('保存照片')],
      ),
      GuideTopic.makeupParts => (
        _lips(),
        [
          _label('口红'),
          _row([
            for (final c in polish)
              Container(
                width: 23,
                height: 23,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c),
              ),
          ]),
          _slider(),
        ],
      ),
      GuideTopic.makeupDetail => (
        _lips(points: true),
        [_label('看唇色'), _pill('微调', Icons.touch_app_outlined), _label('拖动圆点')],
      ),
      GuideTopic.makeupPlans => (
        _split(const MakeupStyleIllustration(lashStyle: 0, lip: _peach), face),
        [
          _label('再试一版'),
          _row([_label('A'), const Icon(Icons.arrow_forward), _pill('B')]),
          _label('滑动对比'),
        ],
      ),
      GuideTopic.lashChoice => (
        eye,
        [
          _label('美睫'),
          _row([
            for (final i in [0, 2])
              SizedBox(
                width: 57,
                height: 42,
                child: MakeupStyleIllustration(lashStyle: i, lashesOnly: true),
              ),
          ]),
          _pill('画面左'),
        ],
      ),
      GuideTopic.lashAdvisor => (
        Column(
          children: [
            for (final i in [-1, 2])
              Expanded(
                child: MakeupStyleIllustration(lashStyle: i, lashesOnly: true),
              ),
          ],
        ),
        [
          _row([_label('自然'), _pill('拉长')]),
          _slider(),
          _label('应用到双眼'),
        ],
      ),
      GuideTopic.lashDetail => (
        _overlay(
          eye,
          const CustomPaint(size: Size(164, 144), painter: _CurvePoints()),
        ),
        [
          _label('画面左眼'),
          _pill('五点修弧'),
          _row([
            for (final i in [
              Icons.arrow_back,
              Icons.arrow_upward,
              Icons.arrow_downward,
              Icons.arrow_forward,
            ])
              Icon(i),
          ]),
        ],
      ),
      GuideTopic.lashCard => (
        _sheet([
          _label('美睫设计卡'),
          for (final label in ['画面左', '画面右'])
            _row([
              const SizedBox(width: 63, height: 42, child: eye),
              _label(label),
            ]),
        ]),
        [
          const Icon(Icons.open_in_full, size: 30),
          _label('双指放大'),
          _pill('保存高清设计卡'),
        ],
      ),
      GuideTopic.drafts => (
        _sheet([
          const SizedBox(width: 116, height: 84, child: face),
          _row([const Icon(Icons.edit_outlined), _label('继续编辑')]),
        ]),
        [_pill('存草稿'), const Icon(Icons.arrow_downward), _label('继续试妆')],
      ),
      GuideTopic.works => (
        _row([
          for (final c in [_wine, _peach])
            _overlay(
              _nails([c], width: 58),
              const Align(
                alignment: Alignment.topRight,
                child: Icon(Icons.check_circle),
              ),
            ),
        ]),
        [_label('选两张对比'), _pill('查看对比', Icons.compare_rounded)],
      ),
      GuideTopic.privacy => (
        _overlay(
          _sheet([
            const Icon(Icons.phone_iphone_rounded, size: 49),
            _label('保存在本机'),
          ]),
          const Align(
            alignment: Alignment.bottomRight,
            child: Icon(Icons.lock, size: 34),
          ),
        ),
        [
          _label('使用说明'),
          _row([_label('首次引导'), const Icon(Icons.expand_more_rounded)]),
          _pill('重新开启引导'),
        ],
      ),
    };
  }

  Widget _row(List<Widget> items) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 7,
    children: items,
  );

  Widget _label(String text, {IconData? icon, Color color = _ink}) =>
      _rowCompact([
        if (icon != null) Icon(icon, size: 18, color: color),
        Text(
          text,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            inherit: false,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: color,
            height: 1.25,
          ),
        ),
      ]);

  Widget _rowCompact(List<Widget> items) =>
      Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: items);

  Widget _path(String branch, String tool) => _rowCompact([
    _label(branch),
    const Icon(Icons.chevron_right_rounded, size: 18),
    _pill(tool),
  ]);

  Widget _pill(String text, [IconData? icon]) => DecoratedBox(
    decoration: BoxDecoration(
      color: _wine,
      borderRadius: BorderRadius.circular(30),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: _label(text, color: Colors.white, icon: icon),
    ),
  );

  Widget _sheet(List<Widget> items) => Center(
    child: Container(
      width: 140,
      height: 136,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: _cream,
        boxShadow: const [
          BoxShadow(
            color: Color(0x1e874052),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: items,
      ),
    ),
  );

  Widget _slider() => SizedBox(
    width: 112,
    height: 22,
    child: _overlay(
      Container(height: 5, color: const Color(0xffead6d8)),
      Align(
        alignment: const Alignment(.38, 0),
        child: const Icon(Icons.circle, size: 17),
      ),
    ),
  );

  Widget _overlay(Widget base, Widget top) =>
      Stack(alignment: Alignment.center, children: [base, top]);

  Widget _pressOnFrame() {
    Widget handle(IconData icon) => CircleAvatar(
      radius: 16,
      backgroundColor: _wine,
      child: Icon(icon, size: 21, color: Colors.white),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        const CustomPaint(
          size: Size(164, 144),
          painter: _PressOnTrio(PressOnKit.butter),
        ),
        Container(
          width: 64,
          height: 108,
          decoration: BoxDecoration(
            border: Border.all(color: _wine, width: 1.6),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        Positioned(left: 34, bottom: 2, child: handle(Icons.open_with)),
        Positioned(
          right: 34,
          top: 2,
          child: handle(Icons.rotate_right_rounded),
        ),
      ],
    );
  }

  Widget _tap() => const Icon(
    Icons.touch_app_rounded,
    color: Colors.white,
    size: 33,
    shadows: [Shadow(color: _wine, blurRadius: 5)],
  );

  Widget _split(Widget a, Widget b) => Stack(
    fit: StackFit.expand,
    children: [
      a,
      ClipRect(
        clipper: const _RightHalf(),
        child: ColoredBox(color: const Color(0xfffbf1ed), child: b),
      ),
      Center(child: Container(width: 2, height: 138, color: Colors.white)),
      const Center(
        child: CircleAvatar(
          radius: 14,
          backgroundColor: _wine,
          child: Icon(Icons.swap_horiz, color: Colors.white),
        ),
      ),
    ],
  );

  Widget _nails(List<Color> colors, {double width = 46, bool points = false}) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 2,
        children: [
          for (final c in colors)
            CustomPaint(
              size: Size(width, width * 1.5),
              painter: _Feature(c, points: points),
            ),
        ],
      );

  Widget _lips({bool points = false}) => Center(
    child: CustomPaint(
      size: const Size(150, 110),
      painter: _Feature(_rose, lips: true, points: points),
    ),
  );
}

class _ScanGuideCard extends CustomPainter {
  const _ScanGuideCard();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, 4, 152, 136),
        const Radius.circular(14),
      ),
      Paint()..color = Colors.white,
    );
    for (var i = 0; i < 10; i++) {
      final w = 22.0 - (i % 5) * 1.5;
      final x = 26.0 + 28 * (i % 5);
      final y = 44.0 + 58 * (i ~/ 5);
      final tip = Size(w, w * 2.1);
      canvas.save();
      canvas.translate(x + w / 2, y + tip.height / 2);
      canvas.scale(-1, -1);
      paintPressOn(canvas, PressOnKit.duet, i % 5, tip);
      canvas.restore();
      if (i == 1 || i == 8) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, y),
              width: w + 6,
              height: tip.height + 6,
            ),
            const Radius.circular(5),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = _wine
            ..strokeWidth = 1.3,
        );
        canvas.drawCircle(
          Offset(x + w / 2 + 3, y - tip.height / 2 - 3),
          3.4,
          Paint()..color = const Color(0xffce7515),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScanGuideCard oldDelegate) => false;
}

class _PressOnTrio extends CustomPainter {
  const _PressOnTrio(this.kit);

  final PressOnKit kit;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (slot, x, width) in [
      (2, 22.0, 36.0),
      (3, 82.0, 50.0),
      (4, 142.0, 36.0),
    ]) {
      final tip = Size(width, width * kit.aspect(slot));
      canvas.save();
      canvas.translate(x - width / 2, (size.height - tip.height) / 2);
      paintPressOn(canvas, kit, slot, tip, shadow: true);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PressOnTrio old) => old.kit != kit;
}

class _RightHalf extends CustomClipper<Rect> {
  const _RightHalf();
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width / 2, 0, size.width, size.height);
  @override
  bool shouldReclip(_RightHalf old) => false;
}

class _Feature extends CustomPainter {
  const _Feature(this.color, {this.points = false, this.lips = false});
  final Color color;
  final bool points, lips;

  @override
  void paint(Canvas canvas, Size size) {
    final path = lips
        ? (Path()
            ..moveTo(0, 55)
            ..cubicTo(38, 38, 44, 13, 75, 31)
            ..cubicTo(106, 13, 112, 38, 150, 55)
            ..cubicTo(106, 108, 44, 108, 0, 55)
            ..close())
        : (Path()
            ..moveTo(50, 8)
            ..cubicTo(82, 8, 91, 17, 91, 44)
            ..lineTo(91, 98)
            ..cubicTo(91, 155, 9, 155, 9, 98)
            ..lineTo(9, 44)
            ..cubicTo(9, 17, 18, 8, 50, 8)
            ..close());
    if (!lips) canvas.scale(size.width / 100);
    final rect = path.getBounds();
    canvas.drawShadow(path, _ink, 3, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Color.lerp(color, _ink, .35)!,
            Color.lerp(color, Colors.white, .28)!,
            color,
            Color.lerp(color, _ink, .3)!,
          ],
          stops: const [0, .24, .56, 1],
        ).createShader(rect),
    );
    if (lips) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 55)
          ..quadraticBezierTo(75, 65, 150, 55),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _wine,
      );
      canvas.drawOval(
        const Rect.fromLTWH(48, 68, 48, 5),
        Paint()..color = Colors.white38,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(20, 27, 7, 51),
          const Radius.circular(4),
        ),
        Paint()..color = Colors.white54,
      );
    }
    if (!points) return;
    final curve = path.computeMetrics().first;
    final count = lips ? 12 : 8;
    for (var i = 0; i < count; i++) {
      final point = curve
          .getTangentForOffset(i * curve.length / count)!
          .position;
      _node(
        canvas,
        point,
        active: i == (lips ? 4 : 2),
        direction: lips ? const Offset(0, -1) : const Offset(1, 0),
      );
    }
  }

  @override
  bool shouldRepaint(_Feature old) =>
      color != old.color || points != old.points || lips != old.lips;
}

class _CurvePoints extends CustomPainter {
  const _CurvePoints();
  @override
  void paint(Canvas canvas, Size size) {
    // Map the same five upper-lid samples used by MakeupStyleIllustration.
    final scale = size.width / 100;
    final origin = Offset(
      11 * scale,
      (size.height - 72 * scale) / 2 + 29 * scale,
    );
    for (var i = 0; i < 5; i++) {
      final t = i / 4;
      _node(
        canvas,
        origin + Offset(50 * t, 12 - 46 * t * (1 - t)) * (scale * 1.59),
        active: i == 2,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePoints old) => false;
}

void _node(
  Canvas canvas,
  Offset p, {
  required bool active,
  Offset direction = const Offset(0, -1),
}) {
  canvas.drawCircle(p, 6, Paint()..color = Colors.white);
  canvas.drawCircle(p, 4.2, Paint()..color = _wine);
  if (!active) return;
  final pen = Paint()
    ..color = _wine
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  canvas.drawCircle(p, 9, pen);
  final normal = Offset(-direction.dy, direction.dx);
  final end = p + direction * 32;
  final tip = end - direction * 6;
  final arrow = Path()
    ..moveTo(p.dx + direction.dx * 14, p.dy + direction.dy * 14)
    ..lineTo(end.dx, end.dy)
    ..addPolygon([tip - normal * 6, end, tip + normal * 6], false);
  canvas.drawPath(
    arrow,
    pen
      ..strokeWidth = 6
      ..color = Colors.white,
  );
  canvas.drawPath(
    arrow,
    pen
      ..strokeWidth = 3
      ..color = _wine,
  );
}
