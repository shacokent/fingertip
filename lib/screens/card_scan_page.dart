import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../models/scanned_tip.dart';
import '../services/card_detection.dart';
import '../services/card_reconstruction.dart';
import 'card_scan_board.dart';
import 'card_scan_review.dart';

class CardScanPage extends StatefulWidget {
  const CardScanPage({super.key, required this.onSave, this.initialBytes});

  final Future<void> Function(String title, List<ScannedTip> tips) onSave;
  final Uint8List? initialBytes;

  @override
  State<CardScanPage> createState() => _CardScanPageState();
}

class _CardScanPageState extends State<CardScanPage> {
  ui.Image? _image;
  late Uint8List _rgba;
  List<Rect> _boxes = [];
  List<Rect> _initial = [];
  bool _manual = false;
  int _selected = 0;
  String? _busy;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialBytes case final bytes?) {
      _load(() => decodeCardPhoto(bytes));
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _pick(ImageSource source) => _load(() async {
    final file = await ImagePicker().pickImage(
      source: source,
      requestFullMetadata: false,
      maxWidth: 1536,
      maxHeight: 1536,
      imageQuality: 98,
    );
    if (file == null) return null;
    try {
      return await decodeCardPhoto(await file.readAsBytes());
    } finally {
      // Never remove an original outside this app's private temporary folder.
      try {
        // image_picker writes to NSTemporaryDirectory on iOS, but
        // path_provider's temporary directory there is Library/Caches.
        final directory = Platform.isIOS
            ? Directory.systemTemp
            : await getTemporaryDirectory();
        final temp = await directory.resolveSymbolicLinks();
        final path = await File(file.path).resolveSymbolicLinks();
        final prefix = temp.endsWith('/') ? temp : '$temp/';
        if (path.startsWith(prefix)) await File(path).delete();
      } catch (_) {
        // The platform may already have removed its transient copy.
      }
    }
  });

  Future<void> _load(Future<ui.Image?> Function() source) async {
    if (_busy != null) return;
    setState(() {
      _error = null;
      _busy = '正在打开照片';
    });
    ui.Image? image;
    try {
      image = await source();
      if (!mounted || image == null) return;
      final w = image.width, h = image.height;
      if (math.min(w, h) < 96) {
        throw const FormatException('图片太小，请换用完整清晰的实物卡照片。');
      }
      setState(() => _busy = '正在定位两排甲片');
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted) return;
      if (data == null) throw const FormatException('照片解码失败，请换张照片。');
      final rgba = Uint8List.sublistView(data);
      if (!_hasContrast(rgba)) {
        throw const FormatException('照片中没有清晰的甲片，请重新拍摄实物卡。');
      }
      final located = await locateCardTips(rgba, w, h);
      if (!mounted) return;
      final bounds = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
      final manual =
          located.length != 10 ||
          located.any(
            (b) => !b.isFinite || b.isEmpty || b.intersect(bounds) != b,
          );
      final initial = manual ? _grid(w, h) : located;
      _image?.dispose();
      setState(() {
        _image = image;
        _rgba = rgba;
        _manual = manual;
        _initial = initial;
        _boxes = initial.toList();
        _selected = 0;
      });
      image = null; // Ownership moved to the page.
    } on PlatformException {
      if (mounted) setState(() => _error = '无法打开相机或相册，请检查权限后重试。');
    } on FormatException catch (ex) {
      if (mounted) setState(() => _error = ex.message);
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取这张照片，请换一张或重新拍摄。');
    } finally {
      image?.dispose();
      if (mounted) setState(() => _busy = null);
    }
  }

  static bool _hasContrast(Uint8List data) {
    final lo = [255, 255, 255], hi = [0, 0, 0];
    for (int i = 0; i < data.length; i += 16) {
      for (int j = 0; j < 3; j++) {
        lo[j] = math.min(lo[j], data[i + j]);
        hi[j] = math.max(hi[j], data[i + j]);
        if (hi[j] - lo[j] >= 12) return true;
      }
    }
    return false;
  }

  static List<Rect> _grid(int w, int h) {
    final width = math.min(w * .14, h * .15);
    final height = width * 2;
    return List.generate(
      10,
      (i) => Rect.fromCenter(
        center: Offset(
          w / 2 + (i % 5 - 2) * width * 1.04,
          h / 2 + (i < 5 ? -1 : 1) * height * .56,
        ),
        width: width,
        height: height,
      ),
    );
  }

  void _rotate() => _load(() async {
    final image = _image!;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..translate(image.height.toDouble(), 0)
      ..rotate(math.pi / 2)
      ..drawImage(image, Offset.zero, Paint());
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(image.height, image.width);
    } finally {
      picture.dispose();
    }
  });

  Future<void> _generate() async {
    if (_busy != null) return;
    final image = _image!;
    final w = image.width, h = image.height;
    final boxes = List<Rect>.unmodifiable(_boxes);
    for (final (i, a) in boxes.indexed) {
      for (final b in boxes.take(i)) {
        final overlap = a.intersect(b);
        if (!overlap.isEmpty &&
            overlap.width * overlap.height >
                .6 * math.min(a.width * a.height, b.width * b.height)) {
          setState(() {
            _selected = i;
            _error = '两个框重叠太多，请让每片甲片各在一个框里。';
          });
          return;
        }
      }
    }
    if (_manual) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('请核对 10 个示意框'),
          content: const Text('照片未能自动定位完整套系。每个框都对齐了一片甲片，且甲尖朝下吗？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('继续调整'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('已对齐，继续'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _error = null;
      _busy = '正在分离甲片';
    });
    try {
      final result = await segmentCardTips(
        _rgba,
        w,
        h,
        boxes,
        onProgress: (n) {
          if (mounted) setState(() => _busy = '正在分离甲片  $n / 10');
        },
      );
      if (!mounted) return;
      setState(() => _busy = '正在重绘正视图');
      final masks = List.generate(10, (i) {
        if (result == null || i >= result.length || result[i].length != w * h) {
          return Uint8List(0);
        }
        return result[i];
      });
      final tips = await reconstructCardTips(_rgba, w, h, boxes, masks);
      if (!mounted) return;
      if (tips.length != 10) throw const FormatException();
      setState(() => _busy = null);
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => CardScanReview(
            image: image,
            boxes: boxes,
            tips: tips,
            estimated: {
              for (final (i, mask) in masks.indexed)
                if (mask.isEmpty) i,
            },
            onSave: widget.onSave,
          ),
        ),
      );
      if (mounted && saved == true) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _error = '未能生成完整套系，请核对框选范围或换张照片重试。');
    } finally {
      if (mounted && _busy != null) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final hasImage = image != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(hasImage ? '校准甲片' : '添加穿戴甲'),
        actions: [
          if (hasImage) ...[
            TextButton(
              onPressed: _busy == null ? () => _pick(ImageSource.camera) : null,
              child: const Text('重拍'),
            ),
            IconButton(
              tooltip: '换图',
              onPressed: _busy == null
                  ? () => _pick(ImageSource.gallery)
                  : null,
              icon: const Icon(Icons.photo_library_outlined),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: _busy != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 20),
                      Text(_busy!),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxHeight < 540;
                        final button = FilledButton.icon(
                          key: ValueKey(
                            hasImage ? 'card-generate' : 'card-camera',
                          ),
                          onPressed: hasImage
                              ? _generate
                              : () => _pick(ImageSource.camera),
                          icon: Icon(
                            hasImage
                                ? Icons.auto_awesome_outlined
                                : Icons.photo_camera_outlined,
                          ),
                          label: Text(hasImage ? '生成 10 片' : '拍摄实物卡'),
                        );
                        final body = SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (image == null)
                                const _CardIntro()
                              else ...[
                                Row(
                                  children: [
                                    const Expanded(
                                      child: Text('1 / 2    两排各 5 片，甲尖朝下'),
                                    ),
                                    IconButton(
                                      tooltip: '旋转照片',
                                      icon: const Icon(Icons.rotate_right),
                                      onPressed: _rotate,
                                    ),
                                  ],
                                ),
                                if (_manual)
                                  const Text(
                                    '未定位完整，请将示意框逐一对齐甲片。',
                                    style: TextStyle(color: Color(0xff99550f)),
                                  ),
                                CardScanBoard(
                                  key: ObjectKey(image),
                                  image: image,
                                  boxes: _boxes,
                                  height:
                                      (constraints.maxHeight -
                                              (_manual ? 285 : 245))
                                          .clamp(265, 590),
                                  selected: _selected,
                                  onSelect: (i) =>
                                      setState(() => _selected = i),
                                  onChange: (rect) => setState(() {
                                    _boxes = [..._boxes]..[_selected] = rect;
                                    _error = null;
                                  }),
                                  onReset: () => setState(
                                    () =>
                                        _boxes = [..._boxes]
                                          ..[_selected] = _initial[_selected],
                                  ),
                                ),
                                Text(
                                  '点选甲片，拖框移动，拉动角点调整大小。',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              if (_error != null)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    _error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 16),
                              if (compact) button,
                              if (!hasImage && compact) _albumButton(),
                            ],
                          ),
                        );
                        if (compact) return body;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: body),
                            const SizedBox(height: 8),
                            button,
                            if (!hasImage) _albumButton(),
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _albumButton() => TextButton.icon(
    key: const ValueKey('card-album'),
    onPressed: () => _pick(ImageSource.gallery),
    icon: const Icon(Icons.photo_library_outlined),
    label: const Text('从相册选择'),
  );
}

/// The native codec handles EXIF orientation before the same pixels go to the
/// calibration image, detector and reconstruction. Never upsample a small card.
Future<ui.Image> decodeCardPhoto(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final scale = math.min(1.0, 1024 / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

class _CardIntro extends StatelessWidget {
  const _CardIntro();
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        const SizedBox(height: 12),
        Container(
          height: (MediaQuery.sizeOf(context).height * .34).clamp(140, 340),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer.withValues(alpha: .52),
            borderRadius: BorderRadius.circular(24),
          ),
          child: AspectRatio(
            aspectRatio: 1.15,
            child: CustomPaint(painter: _CardIllustration()),
          ),
        ),
        const SizedBox(height: 22),
        Text('两排各 5 片，甲尖朝下', style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        const Text('选浅色底卡，镜头正对甲片。\n让整套入镜，避开塑封反光。', textAlign: TextAlign.center),
        const SizedBox(height: 15),
        Text('在本机重绘，核对后只保存款式。', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _CardIllustration extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 230, size.height / 200);
    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(38, 17, 154, 166),
      const Radius.circular(12),
    );
    canvas.drawShadow(Path()..addRRect(card), const Color(0x44803e50), 8, true);
    canvas.drawRRect(card, Paint()..color = const Color(0xfffffcfa));
    for (int i = 0; i < 10; i++) {
      canvas.save();
      canvas.translate(55 + (i % 5) * 24.0, i < 5 ? 46 : 105);
      canvas.scale(1 - .055 * (i % 5), 1 - .035 * (i % 5));
      final path = Path()
        ..moveTo(10, 0)
        ..cubicTo(0, 0, -2, 4, 2, 29)
        ..cubicTo(6, 56, 14, 56, 18, 29)
        ..cubicTo(22, 4, 20, 0, 10, 0);
      canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffa85868), Color(0xffebb9ae)],
          ).createShader(path.getBounds()),
      );
      for (final y in [9.0, 22.0, 35.0]) {
        canvas.drawCircle(
          Offset(10, y),
          i.isEven ? 1.7 : 2.4,
          Paint()..color = i.isEven ? const Color(0xff6e3041) : Colors.white,
        );
      }
      canvas.restore();
    }
    for (int i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(i.isEven ? 24 : 206, i < 2 ? 10 : 190);
      canvas.scale(i.isEven ? 1 : -1, i < 2 ? 1 : -1);
      canvas.drawPath(
        Path()
          ..moveTo(0, 12)
          ..lineTo(0, 0)
          ..lineTo(12, 0),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0xff803e50)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_CardIllustration oldDelegate) => false;
}
