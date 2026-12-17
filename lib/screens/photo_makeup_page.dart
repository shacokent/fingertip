import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../services/makeup_recipes.dart';
import '../services/photo_makeup.dart';
import '../services/local_works.dart';
import '../widgets/makeup_catalog_picker.dart';
import '../widgets/makeup_focus.dart';
import '../widgets/photo_viewport.dart';
import 'lash_studio_page.dart';
import 'makeup_inspect_page.dart';

class PhotoMakeupPage extends StatefulWidget {
  const PhotoMakeupPage({
    super.key,
    this.initialPath,
    this.initialDesign = const MakeupDesign(),
    this.initialLook,
    this.initialRecipe,
    this.initialLashRight,
  });

  final String? initialPath;
  final MakeupDesign initialDesign;
  final MakeupLook? initialLook;
  final MakeupRecipe? initialRecipe;
  final bool? initialLashRight;

  @override
  State<PhotoMakeupPage> createState() => _PhotoMakeupPageState();
}

class _PhotoMakeupPageState extends State<PhotoMakeupPage>
    with SingleTickerProviderStateMixin {
  final _viewport = TransformationController();
  final _shareAnchor = GlobalKey();
  final _preview = GlobalKey();
  final _undo = <(MakeupDesign, MakeupRecipe?)>[];
  final _redo = <(MakeupDesign, MakeupRecipe?)>[];
  MakeupPhoto? _photo;
  MakeupDesign _design = const MakeupDesign();
  MakeupPart _part = MakeupPart.foundation;
  Matrix4? _beforePoints, _beforeDetail;
  Matrix4Tween? _transition;
  late final AnimationController _motion =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 230),
      )..addListener(() {
        final tween = _transition;
        if (tween != null) {
          _viewport.value = tween.transform(
            Curves.easeOutCubic.transform(_motion.value),
          );
        }
      });
  GlobalKey _controlsKey = GlobalKey();
  MakeupRecipe? _recipe;
  int? _activePoint;
  (MakeupDesign, MakeupRecipe?)? _sliderStart;
  bool _busy = false, _saving = false, _original = false, _pointMode = false;
  String? _error;

  bool _lashOpened = false;
  bool get _blocked => _busy || _saving;

  @override
  void initState() {
    super.initState();
    final path = widget.initialPath;
    if (path != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pick(initialPath: path);
      });
    }
  }

  @override
  void dispose() {
    _photo?.dispose();
    _motion.dispose();
    _viewport.dispose();
    super.dispose();
  }

  Future<void> _pick({String? initialPath}) async {
    if (_blocked) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final path =
          initialPath ??
          (await ImagePicker().pickImage(
            source: ImageSource.gallery,
            maxWidth: 2400,
            maxHeight: 2400,
            requestFullMetadata: false,
          ))?.path;
      if (!mounted || path == null) return;
      final next = await prepareMakeupPhoto(path);
      if (!mounted) {
        next.dispose();
        return;
      }
      final previous = _photo;
      _motion.stop();
      _beforeDetail = null;
      _viewport.value = Matrix4.identity();
      setState(() {
        _photo = next;
        _design = initialPath == null
            ? const MakeupDesign()
            : widget.initialDesign;
        _undo.clear();
        _redo.clear();
        _recipe = initialPath == null
            ? null
            : widget.initialRecipe ??
                  (widget.initialLook != null
                      ? MakeupRecipe.builtIn(widget.initialLook!)
                      : _design.hasPigment
                      ? MakeupRecipe.mix(_design)
                      : null);
        _sliderStart = null;
        _controlsKey = GlobalKey();
        _beforePoints = null;
        _part = widget.initialLashRight == null
            ? MakeupPart.foundation
            : MakeupPart.lashes;
        _pointMode = false;
        _original = false;
      });
      if (initialPath != null &&
          !_lashOpened &&
          widget.initialLashRight != null) {
        _lashOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _photo == next) {
            _beforeDetail = _viewport.value.clone();
            _zoom();
            _openLash(widget.initialLashRight!);
          }
        });
      }
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    } on PlatformException {
      if (mounted) {
        setState(() => _error = '无法打开照片，请从相册重新选择。');
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = '照片未能读取，请换一张清晰的正面单人照。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _remember([(MakeupDesign, MakeupRecipe?)? snapshot]) {
    _undo.add(snapshot ?? (_design, _recipe));
    if (_undo.length > 32) _undo.removeAt(0);
    _redo.clear();
  }

  void _apply(MakeupDesign design, MakeupRecipe? recipe) {
    setState(() {
      // Saving a mix only names it. A slider drag is a single history step.
      if (_sliderStart == null && design != _design) _remember();
      _design = design;
      _recipe = recipe;
      _original = false;
    });
  }

  void _endStrength() {
    final before = _sliderStart;
    _sliderStart = null;
    if (before != null &&
        (before.$1.lash(true).amount != _design.lash(true).amount ||
            MakeupPart.values.any(
              (part) =>
                  before.$1.layer(part).amount != _design.layer(part).amount,
            ))) {
      setState(() => _remember(before));
    }
  }

  void _history(bool undo) {
    final from = undo ? _undo : _redo;
    final to = undo ? _redo : _undo;
    if (from.isEmpty || _blocked) return;
    setState(() {
      to.add((_design, _recipe));
      final (design, preset) = from.removeLast();
      _design = design;
      _recipe = preset;
      _original = false;
    });
  }

  Future<bool?> _openLash(bool right) async {
    final photo = _photo;
    if (photo == null || _blocked) return null;
    setState(() {
      _original = false;
      _finishPoints();
    });
    final result = await Navigator.of(context).push<LashResult>(
      MaterialPageRoute(
        builder: (_) =>
            LashStudioPage(photo: photo, design: _design, initialRight: right),
      ),
    );
    if (!mounted || result == null || _photo != photo) return null;
    final next = result.design;
    if (next != _design) {
      final samePigments =
          next.lash(false) == _design.lash(false) &&
          next.lash(true) == _design.lash(true);
      _apply(
        next,
        samePigments
            ? _recipe
            : next.hasPigment
            ? MakeupRecipe.mix(next)
            : null,
      );
    }
    return result.right;
  }

  void _inspect() {
    final photo = _photo;
    if (photo == null || _blocked) return;
    final focus = switch (MakeupFocus.forPart(_part)) {
      MakeupFocus.eyes => 2,
      MakeupFocus.lips => 5,
      MakeupFocus.face => 1,
    };
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MakeupInspectPage(
          photo: photo,
          design: _design,
          initialFocus: focus,
        ),
      ),
    );
  }

  Future<void> _save({bool share = false}) async {
    final photo = _photo;
    if (photo == null || _blocked) return;
    setState(() => _saving = true);
    try {
      final bytes = await encodeMakeupPhoto(photo, _design);
      if (!mounted) return;
      await exportWork(
        WorkKind.makeup,
        bytes,
        share: !share
            ? null
            : (file) async {
                if (!mounted) return;
                final box =
                    _shareAnchor.currentContext?.findRenderObject()
                        as RenderBox?;
                final origin = box == null
                    ? const Rect.fromLTWH(0, 0, 1, 1)
                    : box.localToGlobal(Offset.zero) & box.size;
                await SharePlus.instance.share(
                  ShareParams(
                    files: [XFile(file.path, mimeType: 'image/png')],
                    sharePositionOrigin: origin,
                  ),
                );
              },
      );
      if (mounted && !share) _message('已保存到首页的「我的作品」。');
    } catch (_) {
      if (mounted) _message(share ? '暂时无法分享，请重试。' : '暂时无法保存，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset: false,
    appBar: AppBar(
      leadingWidth: 44,
      titleSpacing: 4,
      title: const FittedBox(fit: BoxFit.scaleDown, child: Text('照片试妆')),
      actions: [
        if (_photo != null) ...[
          IconButton(
            tooltip: '撤销',
            onPressed: _blocked || _undo.isEmpty ? null : () => _history(true),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: '重做',
            onPressed: _blocked || _redo.isEmpty ? null : () => _history(false),
            icon: const Icon(Icons.redo_rounded),
          ),
          IconButton(
            tooltip: '更换照片',
            onPressed: _blocked ? null : _pick,
            icon: const Icon(Icons.add_photo_alternate_outlined),
          ),
        ],
      ],
    ),
    body: SafeArea(
      top: false,
      child: _photo == null ? _empty() : _editor(_photo!),
    ),
  );

  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.face_retouching_natural_rounded,
              size: 68,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 18),
            Text(
              '为自己搭一套妆造',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              '选一张清晰的正面单人照，试试美睫、眼妆和唇色。'
              '\n照片在本机处理。',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _blocked ? null : _pick,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('从相册选择'),
            ),
            if (_busy) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text('正在定位五官', textAlign: TextAlign.center),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _editor(MakeupPhoto photo) => LayoutBuilder(
    builder: (context, constraints) {
      final landscape =
          constraints.maxWidth > 590 &&
          constraints.maxWidth > constraints.maxHeight * 1.4;
      final controls = MakeupControls(
        key: _controlsKey,
        enabled: !_blocked,
        design: _design,
        recipe: _recipe,
        photo: photo,
        onChanged: _apply,
        initialLashRight: widget.initialLashRight,
        onLashStudio: _openLash,
        onPartChanged: _selectPart,
        onStrengthStart: () => _sliderStart = (_design, _recipe),
        onStrengthEnd: _endStrength,
        editingPoints: _pointMode,
        onTogglePoints: () => setState(() {
          if (_pointMode) {
            _finishPoints();
          } else {
            _pointMode = true;
            _beforePoints = _viewport.value.clone();
            _zoom();
          }
          _original = false;
        }),
        onResetPoints: () => _apply(_design.resetPoints(_part), _recipe),
      );
      final bar = Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
        child: Row(
          children: [
            OutlinedButton.icon(
              key: const ValueKey('photo-inspect'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 14,
                ),
              ),
              onPressed: _blocked ? null : _inspect,
              icon: const Icon(Icons.fullscreen_rounded, size: 20),
              label: const Text('看大图', style: TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 14,
                  ),
                ),
                onPressed: _blocked ? null : _save,
                icon: const Icon(Icons.download_outlined),
                label: Text(_saving ? '正在保存' : '保存照片'),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.outlined(
              key: _shareAnchor,
              tooltip: '分享妆造',
              onPressed: _blocked ? null : () => _save(share: true),
              icon: const Icon(Icons.ios_share_outlined),
            ),
          ],
        ),
      );
      final preview = Column(
        children: [
          Expanded(child: _photoView(photo)),
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(error, textAlign: TextAlign.center),
            ),
        ],
      );
      if (landscape) {
        return Row(
          children: [
            Expanded(child: preview),
            SizedBox(
              width: (constraints.maxWidth * .45).clamp(300, 410),
              child: Column(
                children: [
                  Expanded(child: controls),
                  bar,
                ],
              ),
            ),
          ],
        );
      }
      return Column(
        children: [
          Expanded(child: preview),
          SizedBox(
            height: (constraints.maxHeight * .44).clamp(0, 232),
            child: controls,
          ),
          bar,
        ],
      );
    },
  );

  Widget _photoView(MakeupPhoto photo) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: const Color(0xFFEDE6E3),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final source = Size(
              photo.image.width.toDouble(),
              photo.image.height.toDouble(),
            );
            final rect = Alignment.center.inscribe(
              applyBoxFit(BoxFit.contain, source, size).destination,
              Offset.zero & size,
            );
            final editing =
                _pointMode && !_original && !_blocked && !rect.isEmpty;
            final points = editing
                ? makeupPoints(photo, _design, _part)
                : const <Offset>[];
            return Stack(
              key: _preview,
              fit: StackFit.expand,
              children: [
                Listener(
                  onPointerDown: !editing
                      ? (_) => _motion.stop()
                      : (event) {
                          _activePoint = _nearestPoint(
                            event.localPosition,
                            rect,
                            points,
                          );
                        },
                  onPointerUp: (_) => _activePoint = null,
                  onPointerCancel: (_) => _activePoint = null,
                  child: PhotoViewport(
                    controller: _viewport,
                    minScale: .65,
                    maxScale: 7,
                    interactionBounds: editing ? rect : null,
                    onSceneDragStart: !editing
                        ? null
                        : () {
                            if (_activePoint != null) setState(_remember);
                          },
                    onSceneDrag: !editing
                        ? null
                        : (delta) {
                            final index = _activePoint;
                            if (index == null || index >= points.length) return;
                            final current = makeupPoints(
                              photo,
                              _design,
                              _part,
                            )[index];
                            final position =
                                current +
                                Offset(
                                  delta.dx / rect.width,
                                  delta.dy / rect.height,
                                );
                            setState(
                              () => _design = _design.setPoint(
                                photo,
                                _part,
                                index,
                                position,
                              ),
                            );
                          },
                    child: CustomPaint(
                      painter: _MakeupPreviewPainter(
                        photo,
                        _original ? null : _design,
                        rect,
                      ),
                    ),
                  ),
                ),
                if (points.isNotEmpty)
                  IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _viewport,
                      builder: (_, _) => CustomPaint(
                        painter: _MakeupPointPainter(
                          points
                              .map(
                                (p) => MatrixUtils.transformPoint(
                                  _viewport.value,
                                  Offset(
                                    rect.left + p.dx * rect.width,
                                    rect.top + p.dy * rect.height,
                                  ),
                                ),
                              )
                              .toList(growable: false),
                        ),
                      ),
                    ),
                  ),
                if (_original || editing)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: IgnorePointer(
                      child: _previewLabel(
                        _original ? '原图' : '拖动圆点微调${_part.label}',
                      ),
                    ),
                  ),
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        flex: 6,
                        child: Material(
                          color: const Color(0xEEFFFFFF),
                          borderRadius: BorderRadius.circular(24),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: TextButton.icon(
                                  onPressed: _zoom,
                                  icon: const Icon(Icons.zoom_in, size: 20),
                                  label: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      MakeupFocus.forPart(_part).label,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '查看全图',
                                onPressed: () {
                                  _motion.stop();
                                  _viewport.value = Matrix4.identity();
                                },
                                icon: const Icon(
                                  Icons.fit_screen_outlined,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        flex: 5,
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () =>
                              setState(() => _original = !_original),
                          icon: Icon(
                            _original
                                ? Icons.auto_awesome
                                : Icons.compare_outlined,
                          ),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(_original ? '查看妆效' : '对比原图'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  // Frame a detail once when the working area changes. Browsing colours,
  // swapping eyes and undoing an edit must not reset a hand-set close-up.
  void _selectPart(MakeupPart? part) {
    final old = MakeupFocus.forPart(_part);
    setState(() {
      _finishPoints();
      _original = false;
      _part = part ?? MakeupPart.foundation;
    });
    final focus = MakeupFocus.forPart(_part);
    if (focus == old) return;
    if (focus == MakeupFocus.face) {
      if (_beforeDetail case final view?) _moveView(view);
      _beforeDetail = null;
    } else {
      _beforeDetail ??= _viewport.value.clone();
      _zoom(animate: true);
    }
  }

  void _moveView(Matrix4 next) {
    _motion.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _viewport.value = next;
    } else {
      _transition = Matrix4Tween(begin: _viewport.value.clone(), end: next);
      _motion.forward(from: 0);
    }
  }

  void _zoom({bool animate = false}) {
    final box = _preview.currentContext?.findRenderObject() as RenderBox?;
    final photo = _photo;
    if (box == null || !box.hasSize || photo == null) return;
    final next = MakeupFocus.forPart(
      _part,
    ).transform(photo, _design, box.size, _viewport.value);
    if (animate) {
      _moveView(next);
    } else {
      _motion.stop();
      _viewport.value = next;
    }
  }

  void _finishPoints() {
    if (_beforePoints case final previous?) _viewport.value = previous;
    _beforePoints = null;
    _activePoint = null;
    _pointMode = false;
  }

  int? _nearestPoint(Offset target, Rect rect, List<Offset> points) {
    int? index;
    var nearest = 19.0 * 19;
    for (var i = 0; i < points.length; i++) {
      final point = points[i];
      final screen = MatrixUtils.transformPoint(
        _viewport.value,
        Offset(
          rect.left + point.dx * rect.width,
          rect.top + point.dy * rect.height,
        ),
      );
      final distance = (screen - target).distanceSquared;
      if (distance <= nearest) {
        nearest = distance;
        index = i;
      }
    }
    return index;
  }

  Widget _previewLabel(String label) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xEEFFFFFF),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(label, style: Theme.of(context).textTheme.labelMedium),
    ),
  );
}

class _MakeupPreviewPainter extends CustomPainter {
  const _MakeupPreviewPainter(this.photo, this.design, this.rect);

  final MakeupPhoto photo;
  final MakeupDesign? design;
  final Rect rect;

  @override
  void paint(Canvas canvas, Size size) {
    if (rect.isEmpty) return;
    if (design case final design?) {
      paintMakeup(canvas, rect, photo, design);
    } else {
      canvas.drawImageRect(
        photo.image,
        Rect.fromLTWH(
          0,
          0,
          photo.image.width.toDouble(),
          photo.image.height.toDouble(),
        ),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }

  @override
  bool shouldRepaint(_MakeupPreviewPainter oldDelegate) =>
      oldDelegate.photo != photo ||
      oldDelegate.design != design ||
      oldDelegate.rect != rect;
}

class _MakeupPointPainter extends CustomPainter {
  const _MakeupPointPainter(this.points);

  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    final border = Paint()..color = const Color(0xFF7C3A53);
    final fill = Paint()..color = Colors.white;
    for (final point in points) {
      canvas.drawCircle(point, 5.5, border);
      canvas.drawCircle(point, 3.5, fill);
    }
  }

  @override
  bool shouldRepaint(_MakeupPointPainter oldDelegate) =>
      oldDelegate.points != points;
}
