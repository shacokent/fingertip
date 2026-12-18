import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_guide.dart';
import '../widgets/first_use_tip.dart';
import '../services/makeup_recipes.dart';
import '../services/photo_makeup.dart';
import '../widgets/makeup_catalog_picker.dart';
import 'camera_page.dart';
import 'photo_makeup_page.dart';

class LiveMakeupPage extends StatefulWidget {
  const LiveMakeupPage({
    super.key,
    this.cameraChannel = const MethodChannel('yuying/beauty'),
    this.cameraEvents,
    this.previewBuilder,
    this.initialPart,
  });

  final MethodChannel cameraChannel;
  final MakeupPart? initialPart;
  final Stream<dynamic>? cameraEvents;
  final Widget Function(BuildContext, PlatformViewCreatedCallback)?
  previewBuilder;

  @override
  State<LiveMakeupPage> createState() => _LiveMakeupPageState();
}

class _TrackedMakeupFrame {
  const _TrackedMakeupFrame(this.geometry, this.size, this.timestamp);

  final MakeupFaceGeometry geometry;
  final Size size;
  final int timestamp;
}

class _LiveMakeupPageState extends State<LiveMakeupPage>
    with WidgetsBindingObserver {
  static const _events = EventChannel('yuying/beauty_events');
  static const _viewType = 'yuying/beauty_preview';
  static Future<void>? _nativeQueue;
  static int _nextSession = 10000;

  final _tracking = ValueNotifier<_TrackedMakeupFrame?>(null);
  StreamSubscription<dynamic>? _subscription;
  Timer? _faceExpiry;
  Timer? _focusExpiry;
  Completer<void>? _abortStart;
  MakeupDesign _design = const MakeupDesign();
  MakeupRecipe? _look;
  final _undo = <(MakeupDesign, MakeupRecipe?)>[];
  final _redo = <(MakeupDesign, MakeupRecipe?)>[];
  (MakeupDesign, MakeupRecipe?)? _sliderStart;
  int _session = 0, _lastTimestamp = -1;
  bool _front = true, _mirrored = false, _viewReady = false;
  bool _opening = false, _ready = false, _foreground = true;
  bool _flipping = false, _busy = false, _covered = false, _closing = false;
  bool _allowPop = false, _orientationLocked = false, _compare = false;
  String? _error;
  String _notice = '请保持单人入镜';
  Offset? _focus;

  late MakeupPart? _visiblePart = widget.initialPart;

  GuideTopic? get _guideTopic {
    if (!_cameraAction || _error != null || _covered || !_foreground) {
      return null;
    }
    return switch (_visiblePart) {
      null => GuideTopic.liveMakeup,
      MakeupPart.lashes => GuideTopic.lashChoice,
      _ => GuideTopic.makeupParts,
    };
  }

  MethodChannel get _channel => widget.cameraChannel;
  bool get _supported =>
      widget.previewBuilder != null || Platform.isAndroid || Platform.isIOS;
  bool get _cameraAction => _ready && !_busy && !_closing && !_flipping;
  bool get _hasMakeup =>
      _design.lash(true).amount > 0 ||
      MakeupPart.values.any(
        (part) =>
            part != MakeupPart.eyeCorner && _design.layer(part).amount > 0,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_supported) {
      _subscription = (widget.cameraEvents ?? _events.receiveBroadcastStream())
          .listen(_receiveEvent, onError: (Object _) => _clearFace('暂时无法定位五官'));
    }
  }

  Future<void> _serial(Future<void> Function() work) {
    final next = (_nativeQueue ?? Future<void>.value()).then((_) => work());
    // Serialize stop/start calls across route changes, releasing the tail
    // as soon as there is no unfinished camera work left to await.
    late final Future<void> tail;
    tail = next.catchError((Object _) {}).whenComplete(() {
      if (identical(_nativeQueue, tail)) _nativeQueue = null;
    });
    _nativeQueue = tail;
    return next;
  }

  bool _current(int session) =>
      mounted && !_closing && !_covered && _foreground && _session == session;

  void _cancelStart() {
    final abort = _abortStart;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  Future<void> _nativeStop() async {
    try {
      await _channel
          .invokeMethod<void>('stop')
          .timeout(const Duration(seconds: 3));
    } on Exception {
      // The platform view also releases the camera when its route is removed.
    }
  }

  void _viewCreated(int _) {
    _viewReady = true;
    _open();
  }

  void _open() {
    if (!_supported ||
        !_viewReady ||
        !_foreground ||
        _busy ||
        _covered ||
        _closing) {
      return;
    }
    _cancelStart();
    final abort = _abortStart = Completer<void>();
    final session = _session = ++_nextSession;
    final lens = _front ? 'front' : 'rear';
    _resetTracking();
    setState(() {
      _opening = true;
      _ready = false;
      _flipping = false;
      _error = null;
    });
    unawaited(
      _serial(() async {
        if (!_current(session)) return;
        try {
          await CameraPage.waitForCameraRelease();
          if (!_current(session)) return;
          _orientationLocked = true;
          await SystemChrome.setPreferredOrientations([
            DeviceOrientation.portraitUp,
          ]);
          await _nativeStop();
          if (!_current(session)) return;
          final started = await Future.any<Map<Object?, Object?>?>([
            _channel
                .invokeMapMethod<Object?, Object?>('startMakeup', {
                  'sessionId': session,
                  'lens': lens,
                })
                .timeout(const Duration(seconds: 12)),
            abort.future.then((_) => null),
          ]);
          if (!_current(session)) return;
          if (started == null) {
            throw const FormatException('Camera start was not confirmed.');
          }
          setState(() {
            _mirrored = started['mirrored'] as bool? ?? _front;
            _ready = true;
          });
        } on PlatformException catch (error) {
          if (_current(session)) {
            setState(
              () => _error =
                  error.code.contains('PERMISSION') ||
                      error.code.contains('DENIED')
                  ? '请在系统设置中允许煜莹使用相机。'
                  : '所选镜头暂时无法打开，可切换镜头重试。',
            );
          }
        } on Exception {
          if (_current(session)) {
            setState(() => _error = '所选镜头暂时无法打开，可切换镜头重试。');
            await _nativeStop();
          }
        } finally {
          if (_current(session)) setState(() => _opening = false);
        }
      }),
    );
  }

  void _resetTracking() {
    _faceExpiry?.cancel();
    _focusExpiry?.cancel();
    _tracking.value = null;
    _lastTimestamp = -1;
    _notice = '请保持单人入镜';
    _focus = null;
  }

  void _clearFace(String notice) {
    _faceExpiry?.cancel();
    if (!mounted || _closing) return;
    _tracking.value = null;
    if (_notice != notice) setState(() => _notice = notice);
  }

  void _receiveEvent(dynamic event) {
    if (event is! Map<Object?, Object?> ||
        event['sessionId'] != _session ||
        !_current(_session)) {
      return;
    }
    if (event['type'] == 'status') {
      switch (event['status']) {
        case 'paused':
          unawaited(_recoverInterruptedPreview());
        case 'error':
        case 'cameraDenied':
          _clearFace('暂时无法定位五官');
          final message = event['message'];
          setState(() {
            _ready = false;
            _error = message is String ? message : '相机暂时不可用，请重试。';
          });
      }
      return;
    }
    if (!_ready ||
        event['type'] != 'frame' ||
        _flipping ||
        event['mirrored'] != _mirrored) {
      return;
    }
    final timestamp = event['timestampMs'];
    if (timestamp is! int || timestamp <= _lastTimestamp) return;
    _lastTimestamp = timestamp;
    final width = event['width'];
    final height = event['height'];
    final geometry = makeupFaceGeometryFromNative(event);
    if (geometry == null ||
        width is! int ||
        height is! int ||
        width <= 0 ||
        height <= 0) {
      final count = event['faceCount'];
      _clearFace(count is num && count > 1 ? '检测到多张脸，请单人试妆' : '请正对镜头，露出五官');
      return;
    }
    final size = Size(width.toDouble(), height.toDouble());
    final previous = _tracking.value;
    final elapsed = previous == null
        ? 0.0
        : (timestamp - previous.timestamp) / 1000;
    _tracking.value = _TrackedMakeupFrame(
      previous != null && previous.size == size && elapsed > 0 && elapsed < .35
          ? previous.geometry.smoothToward(geometry, elapsedSeconds: elapsed)
          : geometry,
      size,
      timestamp,
    );
    _faceExpiry?.cancel();
    final session = _session;
    _faceExpiry = Timer(const Duration(milliseconds: 450), () {
      if (_current(session)) _clearFace('请正对镜头，露出五官');
    });
  }

  void _switchLens() {
    if (_busy || _closing) return;
    setState(() => _front = !_front);
    _open();
  }

  Future<void> _flipPreview() async {
    if (!_cameraAction) return;
    final session = _session;
    _resetTracking();
    setState(() => _flipping = true);
    try {
      final value = await _channel
          .invokeMethod<bool>('setPhotoPreviewDirection', {
            'sessionId': session,
            'mirrored': !_mirrored,
          })
          .timeout(const Duration(seconds: 3));
      if (_current(session) && value != null) setState(() => _mirrored = value);
    } on Exception {
      if (_current(session)) _message('暂时无法切换取景方向，请重试。');
    } finally {
      if (_current(session)) setState(() => _flipping = false);
    }
  }

  void _focusAt(Offset offset, Size size) {
    if (!_cameraAction || size.isEmpty) return;
    final frame = _tracking.value;
    if (frame != null && !_previewRect(frame.size, size).contains(offset)) {
      return;
    }
    setState(() => _focus = offset);
    _focusExpiry?.cancel();
    _focusExpiry = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _focus = null);
    });
    unawaited(
      _channel
          .invokeMethod<void>('focusPhoto', {
            'sessionId': _session,
            'x': offset.dx / size.width,
            'y': offset.dy / size.height,
          })
          .catchError((Object _) {}),
    );
  }

  Future<void> _pause() {
    _cancelStart();
    _session = 0;
    _resetTracking();
    setState(() {
      _opening = false;
      _ready = false;
      _flipping = false;
    });
    return _supported ? _serial(_nativeStop) : Future<void>.value();
  }

  Future<void> _recoverInterruptedPreview() async {
    // CameraX may finish sending its pause status after Flutter has resumed.
    // Only the application lifecycle owns the foreground state.
    await _pause();
    final state = WidgetsBinding.instance.lifecycleState;
    if (_current(0) && (state == null || state == AppLifecycleState.resumed)) {
      _open();
    }
  }

  Future<void> _restoreOrientation() async {
    if (!_orientationLocked) return;
    _orientationLocked = false;
    await SystemChrome.setPreferredOrientations([]);
  }

  Future<void> _deleteCapture(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // A failed or cancelled native capture can already have removed its file.
    }
  }

  Future<void> _startLashes(bool? right, {bool advice = false}) async {
    final gallery = _error != null || !_supported;
    if (!gallery && (!_cameraAction || _tracking.value == null)) {
      _message('请让一张清晰的正脸入镜，或从相册选择照片。');
      return;
    }
    await _editPhoto(
      capture: !gallery,
      lashRight: right,
      suggestLashes: advice,
    );
  }

  Future<void> _editPhoto({
    required bool capture,
    bool? lashRight,
    bool suggestLashes = false,
  }) async {
    if (_busy ||
        _closing ||
        (capture && (!_cameraAction || _tracking.value == null))) {
      return;
    }
    final session = _session;
    final design = _design;
    final look = _look;
    // The same lens can be flipped either way. Freeze its actual direction
    // before stopping the camera or opening another route.
    final captureMirrored = capture && _mirrored;
    setState(() => _busy = true);
    String? path;
    try {
      if (capture) {
        final pending = _channel.invokeMethod<String>('capturePhoto', {
          'sessionId': session,
        });
        path = await pending.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            unawaited(pending.then(_deleteCapture).catchError((Object _) {}));
            throw TimeoutException('Camera did not return a photograph.');
          },
        );
        if (!_current(session)) return;
        if (path == null || path.isEmpty) throw StateError('No photograph.');
      }
      _covered = true;
      await _pause();
      if (!mounted) return;
      if (!capture) {
        final chosen = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 2400,
          maxHeight: 2400,
          requestFullMetadata: false,
        );
        path = chosen?.path;
      }
      if (!mounted || path == null) return;
      final photoPath = path;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => PhotoMakeupPage(
            initialPath: photoPath,
            fromCamera: capture,
            captureMirrored: captureMirrored,
            initialDesign: design,
            initialRecipe: look,
            initialLashRight: lashRight,
            initialLashAdvice: suggestLashes,
          ),
        ),
      );
    } catch (_) {
      if (mounted) _message(capture ? '这次没有拍摄成功，请重试。' : '无法打开相册，请重试。');
    } finally {
      if (capture) await _deleteCapture(path);
      if (mounted) {
        _covered = false;
        setState(() {
          _busy = false;
          if (capture) _compare = false;
        });
        if (!_ready) _open();
      }
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _close() async {
    if (_closing || _busy) return;
    setState(() => _closing = true);
    await _pause();
    await _restoreOrientation();
    if (!mounted) return;
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final needsPreview = !_foreground || (_session == 0 && !_ready);
      _foreground = true;
      if (needsPreview) _open();
    } else if (_foreground &&
        (state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached)) {
      _foreground = false;
      if (!_closing && _session != 0) unawaited(_pause());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelStart();
    _faceExpiry?.cancel();
    _focusExpiry?.cancel();
    unawaited(_subscription?.cancel());
    _tracking.dispose();
    if (_supported && !_closing) {
      unawaited(
        _serial(() async {
          await _nativeStop();
          await _restoreOrientation();
        }),
      );
    }
    super.dispose();
  }

  void _remember((MakeupDesign, MakeupRecipe?) before) {
    _undo.add(before);
    if (_undo.length > 32) _undo.removeAt(0);
    _redo.clear();
  }

  void _restoreOriginal() {
    if (_busy || _closing || _sliderStart != null) return;
    setState(() {
      _remember((_design, _look));
      _design = const MakeupDesign();
      _look = null;
      _compare = false;
    });
  }

  void _history(bool back) {
    final from = back ? _undo : _redo;
    if (_busy || _closing || _sliderStart != null || from.isEmpty) return;
    setState(() {
      (back ? _redo : _undo).add((_design, _look));
      final restored = from.removeLast();
      _design = restored.$1;
      _look = restored.$2;
      _compare = false;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: _allowPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_close());
    },
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leadingWidth: 44,
        titleSpacing: 4,
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('实时试妆')),
        actions: [
          for (final back in [true, false])
            IconButton(
              key: ValueKey(back ? 'live-undo' : 'live-redo'),
              tooltip: back ? '撤销' : '重做',
              onPressed: _busy || _closing || (back ? _undo : _redo).isEmpty
                  ? null
                  : () => _history(back),
              icon: Icon(back ? Icons.undo_rounded : Icons.redo_rounded),
            ),
          if (_supported) ...[
            IconButton(
              tooltip: '左右翻转取景',
              onPressed: _cameraAction ? _flipPreview : null,
              isSelected: _mirrored,
              icon: const Icon(Icons.flip),
            ),
            IconButton(
              tooltip: _front ? '切换后摄' : '切换前摄',
              onPressed: _busy || _closing ? null : _switchLens,
              icon: const Icon(Icons.cameraswitch_outlined),
            ),
          ],
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (_, constraints) => Column(
            children: [
              Expanded(child: _preview()),
              SizedBox(
                height: (constraints.maxHeight * .44).clamp(0, 232),
                child: MakeupControls(
                  initialPart: widget.initialPart,
                  onPartChanged: (part) => setState(() => _visiblePart = part),
                  design: _design,
                  recipe: _look,
                  enabled: !_busy && !_closing,
                  onRestore: _restoreOriginal,
                  adviceLabel: _error != null || !_supported ? '选图设计' : '拍照设计',
                  onLashAdvice: (right) async {
                    await _startLashes(right, advice: true);
                    return null;
                  },
                  onLashStudio: (right) async {
                    await _startLashes(right);
                    return null;
                  },
                  onStrengthStart: () => _sliderStart = (_design, _look),
                  onStrengthEnd: () {
                    final before = _sliderStart;
                    _sliderStart = null;
                    if (before != null && before.$1 != _design) {
                      setState(() => _remember(before));
                    }
                  },
                  onChanged: (design, recipe) => setState(() {
                    if (_sliderStart == null && design != _design) {
                      _remember((_design, _look));
                    }
                    _design = design;
                    _look = recipe;
                    _compare = false;
                  }),
                ),
              ),
              _captureBar(),
            ],
          ),
        ),
      ).withFirstUseTip(_guideTopic, top: 52),
    ),
  );

  Widget _preview() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: LayoutBuilder(
        builder: (_, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF171418)),
            if (widget.previewBuilder case final buildPreview?)
              buildPreview(context, _viewCreated)
            else if (Platform.isAndroid)
              AndroidView(
                viewType: _viewType,
                onPlatformViewCreated: _viewCreated,
              )
            else if (Platform.isIOS)
              UiKitView(
                viewType: _viewType,
                onPlatformViewCreated: _viewCreated,
              ),
            if (_ready) ...[
              IgnorePointer(
                child: CustomPaint(
                  painter: _LiveMakeupPainter(
                    _tracking,
                    _design,
                    _mirrored,
                    _compare,
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (event) =>
                    _focusAt(event.localPosition, constraints.biggest),
              ),
              Positioned(
                left: 10,
                top: 10,
                right: 10,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ValueListenableBuilder<_TrackedMakeupFrame?>(
                    valueListenable: _tracking,
                    builder: (_, frame, _) => _previewLabel(
                      frame == null
                          ? _notice
                          : _compare
                          ? '原肤对比'
                          : _hasMakeup
                          ? '实时妆效'
                          : '原肤 · 选择妆造开始',
                    ),
                  ),
                ),
              ),
            ],
            if (_focus case final focus?)
              Positioned(
                left: focus.dx - 19,
                top: focus.dy - 19,
                width: 38,
                height: 38,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 1.4),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ),
            if (!_supported || _error != null)
              ColoredBox(
                color: const Color(0xFF171418),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_camera_outlined,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 9),
                        Text(
                          _error ?? '此设备无法打开实时相机，可从相册试妆。',
                          style: const TextStyle(color: Colors.white),
                          textAlign: TextAlign.center,
                        ),
                        if (_supported)
                          if (_front)
                            FilledButton.icon(
                              onPressed: _busy || _closing ? null : _switchLens,
                              icon: const Icon(Icons.cameraswitch_outlined),
                              label: const Text('切换后摄'),
                            ),
                        if (_supported)
                          TextButton(
                            onPressed: _busy || _closing ? null : _open,
                            child: const Text('重试相机'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            if (_supported && (_opening || !_viewReady || _closing))
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    ),
  );

  Widget _previewLabel(String label) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x99000000),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    ),
  );

  Widget _captureBar() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
    child: Row(
      children: [
        IconButton.outlined(
          tooltip: '从相册选择',
          onPressed: _busy || _closing
              ? null
              : () => _editPhoto(capture: false),
          icon: const Icon(Icons.photo_library_outlined),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ValueListenableBuilder<_TrackedMakeupFrame?>(
            valueListenable: _tracking,
            builder: (_, frame, _) => FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
              ),
              onPressed: _cameraAction && frame != null
                  ? () => _editPhoto(capture: true)
                  : null,
              icon: const Icon(Icons.camera_alt_outlined),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_busy ? '正在处理' : '拍照'),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            ),
            onPressed: !_hasMakeup || _busy || _closing
                ? null
                : () => setState(() => _compare = !_compare),
            icon: const Icon(Icons.compare_outlined),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_compare ? '查看妆效' : '对比原肤'),
            ),
          ),
        ),
      ],
    ),
  );
}

Rect _previewRect(Size source, Size bounds) => Alignment.center.inscribe(
  applyBoxFit(BoxFit.contain, source, bounds).destination,
  Offset.zero & bounds,
);

class _LiveMakeupPainter extends CustomPainter {
  _LiveMakeupPainter(this.frames, this.design, this.mirrored, this.compare)
    : super(repaint: frames);

  final ValueNotifier<_TrackedMakeupFrame?> frames;
  final MakeupDesign design;
  final bool mirrored, compare;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = frames.value;
    if (frame == null || compare || size.isEmpty) return;
    final rect = _previewRect(frame.size, size);
    canvas.save();
    canvas.clipRect(rect);
    paintLiveMakeup(canvas, rect, frame.geometry, design, mirrored: mirrored);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiveMakeupPainter oldDelegate) =>
      oldDelegate.frames != frames ||
      oldDelegate.design != design ||
      oldDelegate.mirrored != mirrored ||
      oldDelegate.compare != compare;
}
