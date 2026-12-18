import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/app_guide.dart';
import '../widgets/first_use_tip.dart';
import '../services/lash_map.dart';
import '../services/local_works.dart';
import '../services/photo_makeup.dart';
import '../widgets/lash_guide_diagram.dart';
import '../widgets/makeup_style_illustration.dart';

/// This route has no access to the customer's photograph. The printable sheet
/// is constructed solely from the two cosmetic layers, excluding corrections.
class LashRecordPage extends StatefulWidget {
  const LashRecordPage({super.key, required this.design});
  final MakeupDesign design;
  @override
  State<LashRecordPage> createState() => _LashRecordPageState();
}

class _LashRecordPageState extends State<LashRecordPage> {
  final _paper = GlobalKey();
  final _zoom = TransformationController();
  bool _full = false;
  bool _saving = false;
  Offset? _tap;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _fit() => _zoom.value = Matrix4.identity();

  void _toggleSize() {
    setState(() => _full = !_full);
    _fit();
  }

  void _focus(Size size) {
    if (_zoom.value.getMaxScaleOnAxis() > 1.01) {
      _fit();
      return;
    }
    final p = _tap ?? size.center(Offset.zero);
    const scale = 2.5;
    double shift(double span, double pos) =>
        (span / 2 - pos * scale).clamp(span * (1 - scale), 0.0);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(
        shift(size.width, p.dx),
        shift(size.height, p.dy),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Future<void> _save() async {
    if (_saving) return;
    final boundary =
        _paper.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || !boundary.attached) return;
    setState(() => _saving = true);
    ui.Image? image;
    try {
      // Capture the fixed-size sheet inside all viewing transforms. No
      // window pixels, toolbars or screen crops can enter the saved card.
      image = await boundary.toImage(pixelRatio: 4);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('图片编码失败');
      await exportWork(
        WorkKind.makeup,
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      if (mounted) _message('设计卡已保存到「我的作品」');
    } catch (_) {
      if (mounted) _message('设计卡保存失败，请重试。');
    } finally {
      image?.dispose();
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _full) _toggleSize();
      },
      child: Scaffold(
        backgroundColor: _full
            ? const Color(0xff281f23)
            : const Color(0xfff4eeee),
        appBar: _full
            ? null
            : AppBar(
                title: const Text(
                  '美睫设计卡',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.fit_screen_outlined),
                    tooltip: '还原大小',
                    onPressed: _fit,
                  ),
                  IconButton(
                    key: const ValueKey('lash-record-full'),
                    icon: const Icon(Icons.fullscreen_rounded),
                    tooltip: '全屏查看',
                    onPressed: _toggleSize,
                  ),
                ],
              ),
        body: SafeArea(
          top: _full,
          bottom: _full,
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  onDoubleTapDown: (event) => _tap = event.localPosition,
                  onDoubleTap: () => _focus(box.biggest),
                  child: InteractiveViewer(
                    key: const ValueKey('lash-record-zoom'),
                    maxScale: 7,
                    transformationController: _zoom,
                    child: Padding(
                      padding: EdgeInsets.all(_full ? 0 : 12),
                      child: FittedBox(
                        child: RepaintBoundary(
                          key: _paper,
                          child: MediaQuery.withNoTextScaling(
                            child: _Paper(
                              left: widget.design.lash(false),
                              right: widget.design.lash(true),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_full)
                Positioned(
                  right: 6,
                  top: 6,
                  child: IconButton.filled(
                    key: const ValueKey('lash-record-close'),
                    tooltip: '退出全屏',
                    onPressed: _toggleSize,
                    icon: const Icon(Icons.fullscreen_exit_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ).withFirstUseTip(_full ? null : GuideTopic.lashCard),
        bottomNavigationBar: _full
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (MediaQuery.sizeOf(context).height > 480)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Text(
                          '双击或双指放大　·　卡片不含照片和个人信息',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xff71595f),
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const ValueKey('lash-record-save'),
                        icon: _saving
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 20),
                        onPressed: _saving ? null : _save,
                        label: Text(
                          _saving ? '正在保存' : '保存高清设计卡',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

const _berry = Color(0xff833d53);
const _ink = Color(0xff39272e);
const _soft = Color(0xff755f67);

class _Paper extends StatelessWidget {
  const _Paper({required this.left, required this.right});
  final MakeupLayer left, right;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey('lash-record-paper'),
    width: 432,
    height: 620,
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffaefef), Color(0xfffdf6ef)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            const SizedBox(
              height: 76,
              child: Row(
                children: [
                  Text(
                    '煜莹',
                    style: TextStyle(
                      color: _berry,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  SizedBox(width: 14),
                  SizedBox(
                    height: 20,
                    child: VerticalDivider(color: Color(0xffcfa7ac), width: 1),
                  ),
                  SizedBox(width: 14),
                  Text(
                    '美睫设计卡',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Spacer(),
                  Text('双眼方案', style: TextStyle(color: _berry, fontSize: 14)),
                ],
              ),
            ),
            _EyePanel(effect: left, right: false),
            const SizedBox(height: 12),
            _EyePanel(effect: right, right: true),
            const Spacer(),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '分区数字为原款长度示例（mm），横线表示留空。\n百分比仅为试戴相对值。实际施作参数须由美睫师评估。',
                style: TextStyle(fontSize: 13.5, color: _soft, height: 1.55),
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    ),
  );
}

class _EyePanel extends StatelessWidget {
  const _EyePanel({required this.effect, required this.right});
  final MakeupLayer effect;
  final bool right;

  String get _color {
    const part = MakeupPart.lashes;
    final idx = part.palette.indexWhere(
      (c) => c.toARGB32() == effect.color.toARGB32(),
    );
    return idx < 0
        ? '#${(effect.color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, "0").toUpperCase()}'
        : part.shadeName(idx);
  }

  @override
  Widget build(BuildContext context) {
    final spec = LashMapSpec.forStyle(effect.style);
    final bare = effect.amount <= 0;
    return Container(
      key: ValueKey(right ? 'lash-record-right' : 'lash-record-left'),
      height: 224,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: _berry,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      right ? '画面右' : '画面左',
                      style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Text(
                  bare ? '原睫' : spec.title,
                  style: const TextStyle(
                    fontSize: 18,
                    color: _ink,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 12),
                if (!bare)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${spec.curl} 卷 · ${spec.technique}',
                          style: const TextStyle(fontSize: 14, color: _soft),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: 258,
                  child: Center(
                    child: bare
                        ? const SizedBox(
                            width: 160,
                            height: 96,
                            child: MakeupStyleIllustration(
                              lashStyle: -1,
                              lashesOnly: true,
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: LashGuideDiagram(
                              style: effect.style,
                              right: right,
                              figure: LashFigure.map,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: bare
                      ? const Text(
                          '保留原睫',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: _soft),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Row(
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: effect.color,
                                  ),
                                  child: const SizedBox.square(dimension: 15),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      _color,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            _metric('长度', effect.length),
                            _metric('卷翘', effect.curl),
                            _metric('浓淡', effect.amount),
                            _metric('外撇', effect.sweep, signed: true),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(String name, double number, {bool signed = false}) {
    final amount = (number * 100).round();
    return Row(
      children: [
        Text(name, style: const TextStyle(color: _soft, fontSize: 14)),
        const SizedBox(width: 4),
        Expanded(
          child: FittedBox(
            alignment: Alignment.centerRight,
            fit: BoxFit.scaleDown,
            child: Text(
              '${signed && amount > 0 ? "+" : ""}$amount%',
              style: const TextStyle(
                fontSize: 15,
                color: _ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
