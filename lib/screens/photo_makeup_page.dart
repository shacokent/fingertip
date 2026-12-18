import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_guide.dart';
import '../services/guide_preferences.dart';
import '../widgets/first_use_tip.dart';
import '../services/makeup_recipes.dart';
import '../services/makeup_drafts.dart';
import '../widgets/makeup_comparison.dart';
import '../services/photo_makeup.dart';
import '../services/local_works.dart';
import '../widgets/makeup_catalog_picker.dart';
import '../widgets/makeup_focus.dart';
import '../widgets/makeup_retake_button.dart';
import '../widgets/photo_viewport.dart';
import '../widgets/practice_spotlight.dart';
import 'lash_advisor_page.dart';
import 'lash_studio_page.dart';
import 'makeup_inspect_page.dart';

class PhotoMakeupPage extends StatefulWidget {
  const PhotoMakeupPage({
    super.key,
    this.initialPath,
    this.initialPart,
    this.fromCamera = false,
    this.captureMirrored = false,
    this.draft,
    this.drafts,
    this.initialDesign = const MakeupDesign(),
    this.initialLook,
    this.initialRecipe,
    this.initialLashRight,
    this.initialLashAdvice = false,
  });

  final String? initialPath;
  final MakeupPart? initialPart;

  /// True only for a temporary shot taken from the live preview.
  final bool fromCamera;

  /// Horizontal reflection of the viewfinder at shutter time.
  final bool captureMirrored;
  final MakeupDraft? draft;
  final MakeupDrafts? drafts;
  final MakeupDesign initialDesign;
  final MakeupLook? initialLook;
  final MakeupRecipe? initialRecipe;
  final bool? initialLashRight;
  final bool initialLashAdvice;

  @override
  State<PhotoMakeupPage> createState() => _PhotoMakeupPageState();
}

class _Plan {
  _Plan(this.design, this.recipe, {bool clean = true})
    : saved = clean ? design : null;
  MakeupDesign design;
  MakeupRecipe? recipe;
  MakeupDesign? saved;
  final undo = <MakeupTake>[];
  final redo = <MakeupTake>[];
  MakeupTake get take => (design, recipe);
  bool get changed =>
      design != saved &&
      (design.hasPigment ||
          saved?.hasPigment == true ||
          design.manualEdits.isNotEmpty);
}

enum _Leave { discard, draft }

enum _ExitAction { leave, replace, retake }

class _PhotoMakeupPageState extends State<PhotoMakeupPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _viewport = TransformationController();
  final _shareAnchor = GlobalKey();
  final _preview = GlobalKey();
  final _shadeStrip = GlobalKey();
  final _lipTab = GlobalKey();
  bool _offerDetail = false;
  final _pointButton = GlobalKey();
  _Plan _first = _Plan(const MakeupDesign(), null);
  _Plan? _second;
  bool _useB = false, _comparing = false, _storing = false, _leaving = false;
  _Plan get _active => _useB ? _second! : _first;
  _Plan? get _other => _useB ? _first : _second;
  List<MakeupTake> get _undo => _active.undo;
  List<MakeupTake> get _redo => _active.redo;
  MakeupDesign get _design => _active.design;
  set _design(MakeupDesign value) => _active.design = value;
  MakeupRecipe? get _recipe => _active.recipe;
  set _recipe(MakeupRecipe? value) => _active.recipe = value;
  MakeupPhoto? _photo;
  MakeupDraft? _draft;
  bool get _dirty => _first.changed || (_second?.changed ?? false);
  int? _hold;
  Timer? _dismiss;
  String? _notice;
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

  int? _activePoint;
  bool _draggedPoint = false, _practicedPoint = false;
  (MakeupDesign, MakeupRecipe?)? _sliderStart;
  bool _busy = false, _saving = false, _original = false, _pointMode = false;
  String? _error;

  bool _lashOpened = false;
  late bool _captured =
      widget.fromCamera && widget.initialPath != null && widget.draft == null;
  late bool? _initialEye = widget.initialLashRight;
  bool get _startInLashes =>
      widget.initialLashRight != null || widget.initialLashAdvice;
  bool _inParts = false;

  GuideTopic? get _guideTopic {
    if (_photo == null || _blocked || _leaving || _original) return null;
    if (_pointMode) return GuideTopic.makeupDetail;
    if (_comparing) return GuideTopic.makeupPlans;
    if (_part == MakeupPart.lashes) return GuideTopic.lashChoice;
    return _inParts ? GuideTopic.makeupParts : GuideTopic.photoMakeup;
  }

  bool get _blocked => _busy || _saving || _storing;

  PracticeStep? get _practice {
    const flow = GuidePractice.makeupDetail;
    final photo = _photo;
    if (photo == null ||
        _blocked ||
        _original ||
        _leaving ||
        _comparing ||
        _part == MakeupPart.lashes ||
        GuideScope.of(context)?.shouldPractice(flow) != true) {
      return null;
    }
    if (!_inParts) {
      if (!_offerDetail || photo.region('outerLips').isEmpty) return null;
      return PracticeStep(
        flow: flow,
        id: 'makeup-open',
        number: 1,
        total: 5,
        title: '试一次局部精修',
        instruction: '点「唇妆」试着修唇线，也可以选眼妆。',
        target: _lipTab,
        reveal: true,
      );
    }
    if (_part == MakeupPart.foundation ||
        _part == MakeupPart.powder ||
        _part == MakeupPart.concealer ||
        makeupPoints(photo, _design, _part).isEmpty) {
      return null;
    }
    if (_design.layer(_part).amount == 0) {
      return PracticeStep(
        flow: flow,
        id: 'makeup-shade',
        number: 2,
        total: 5,
        title: '选一种${_part.label}颜色',
        instruction: '左右滑动色板，点你喜欢的颜色。',
        target: _shadeStrip,
        reveal: true,
        icon: Icons.palette_outlined,
      );
    }
    if (_pointMode && !_practicedPoint) {
      return PracticeStep(
        flow: flow,
        id: 'makeup-drag',
        number: 4,
        total: 5,
        clearance: 105,
        title: '拖动白点',
        instruction: _part == MakeupPart.lipstick
            ? '按住圈内的白点，顺着唇线轻轻拖动，再松手。'
            : '按住圈内的白点，轻轻拖到合适的位置，再松手。',
        target: _preview,
        motion: _viewport,
        focusRect: _practicePointRect,
        icon: Icons.open_with_rounded,
        actionLabel: '位置已合适',
        onAction: () => setState(() => _practicedPoint = true),
      );
    }
    return PracticeStep(
      flow: flow,
      id: _pointMode ? 'makeup-done' : 'makeup-points',
      number: _pointMode ? 5 : 3,
      total: 5,
      title: _pointMode ? '完成精修' : '微调${_part.label}',
      instruction: _pointMode ? '还可以拖其他白点。满意后点「完成」。' : '点「微调」放大画面，看看哪里需要修正。',
      target: _pointButton,
      reveal: true,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final path = widget.initialPath;
    if (path != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pick(initialPath: path);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _original) {
      setState(() {
        _original = false;
        _hold = null;
      });
    }
  }

  @override
  void dispose() {
    _dismiss?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _photo?.dispose();
    _motion.dispose();
    _viewport.dispose();
    super.dispose();
  }

  Future<void> _pick({String? initialPath}) async {
    if (_blocked || _leaving) return;
    if (initialPath == null &&
        _dirty &&
        !await _resolveEdits(_ExitAction.replace)) {
      return;
    }
    if (!mounted || _blocked) return;
    setState(() {
      _busy = true;
      if (_photo != null) _error = null;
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
      final next = await prepareMakeupPhoto(
        path,
        mirror: initialPath != null && _captured && widget.captureMirrored,
      );
      if (!mounted) {
        next.dispose();
        return;
      }
      final previous = _photo;
      _motion.stop();
      _beforeDetail = null;
      _viewport.value = Matrix4.identity();
      setState(() {
        _notice = null;
        _error = null;
        _photo = next;
        if (initialPath == null) _captured = false;
        _draft = initialPath == null ? null : widget.draft;
        final session = _draft?.session;
        final design = initialPath == null
            ? const MakeupDesign()
            : widget.initialDesign;
        final recipe = initialPath == null
            ? null
            : widget.initialRecipe ??
                  (widget.initialLook != null
                      ? MakeupRecipe.builtIn(widget.initialLook!)
                      : design.hasPigment
                      ? MakeupRecipe.mix(design)
                      : null);
        _first = session == null
            ? _Plan(design, recipe, clean: !design.hasPigment)
            : _Plan(session.first.$1, session.first.$2);
        final b = session?.second;
        _second = b == null ? null : _Plan(b.$1, b.$2);
        _useB = session?.useSecond ?? false;
        _comparing = false;
        _hold = null;
        _sliderStart = null;
        _controlsKey = GlobalKey();
        _beforePoints = null;
        _inParts = widget.initialPart != null;
        _offerDetail = !_inParts && !_startInLashes && _draft == null;
        _part = initialPath != null && _startInLashes
            ? MakeupPart.lashes
            : widget.initialPart ?? MakeupPart.foundation;
        _finishPoints();
        _original = false;
      });
      if (_draft?.session?.frame case final frame?) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _photo != next) return;
          final preview = _preview.currentContext?.size;
          if (preview != null) {
            _viewport.value = frame.restore(preview, next.aspect);
          }
        });
      }
      if (initialPath != null && !_lashOpened && _startInLashes) {
        _lashOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              _photo == next &&
              ModalRoute.of(context)?.isCurrent == true) {
            _beforeDetail = _viewport.value.clone();
            _zoom();
            if (widget.initialLashAdvice) {
              _openAdvice(_initialEye, direct: true);
            } else {
              _openLash(widget.initialLashRight!, direct: true);
            }
          }
        });
      }
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
    } on PlatformException {
      if (mounted) {
        setState(
          () => _error = _captured && _photo == null
              ? '暂时无法读取照片，请重拍或从相册选择。'
              : '无法打开照片，请从相册重新选择。',
        );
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

  void _restoreOriginal() {
    if (_blocked || _sliderStart != null) return;
    setState(() {
      _remember();
      _finishPoints();
      _design = const MakeupDesign();
      _recipe = null;
      _hold = null;
      _original = false;
      _comparing = false;
      _notice = null;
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
      _practicedPoint = false;
      _original = false;
    });
  }

  Future<({bool? right})?> _openAdvice(
    bool? right, {
    bool direct = false,
  }) async {
    final photo = _photo;
    if (photo == null || _blocked || _sliderStart != null) return null;
    final base = _design;
    final canFork = _second == null && base.hasPigment;
    final proposal = await Navigator.of(context).push<LashProposal>(
      MaterialPageRoute(
        builder: (_) => LashAdvisorPage(
          photo: photo,
          base: base,
          initialRight: right,
          canFork: canFork,
          onRetake: direct && _captured ? _retakeFromDetail : null,
        ),
      ),
    );
    if (!mounted || proposal == null || _photo != photo || _blocked) {
      return null;
    }
    if (proposal.newPlan && canFork && _second == null) _switchPlan(true);
    _finishPoints();
    if (direct && proposal.onlyRight != _initialEye) {
      _initialEye = proposal.onlyRight;
      _controlsKey = GlobalKey();
    }
    _apply(
      proposal.design,
      proposal.design == base ? _recipe : MakeupRecipe.mix(proposal.design),
    );
    return (right: proposal.onlyRight);
  }

  Future<bool?> _openLash(bool right, {bool direct = false}) async {
    final photo = _photo;
    if (photo == null || _blocked) return null;
    setState(() {
      _original = false;
      _finishPoints();
    });
    final result = await Navigator.of(context).push<LashResult>(
      MaterialPageRoute(
        builder: (_) => LashStudioPage(
          photo: photo,
          design: _design,
          initialRight: right,
          onRetake: direct && _captured ? _retakeFromDetail : null,
        ),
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

  void _switchPlan(bool useB) {
    if (_blocked || _useB == useB || _sliderStart != null) return;
    setState(() {
      _finishPoints();
      _second ??= _Plan(_first.design, _first.recipe, clean: !_first.changed);
      _useB = useB;
      _original = false;
      _hold = null;
    });
  }

  Future<bool> _store({bool confirmed = false}) async {
    final photo = _photo;
    if (photo == null || _blocked) return false;
    if (_draft == null && !confirmed) {
      final allow = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('保存试妆草稿？'),
          content: const Text(
            '为方便下次继续，会在本机保留这张照片的副本、试妆方案和微调记录。可在首页「继续试妆」里删除。只想保留配色时，请用「存妆容」。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const ValueKey('draft-consent'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('保存到本机'),
            ),
          ],
        ),
      );
      if (allow != true || !mounted || _photo != photo || _blocked) {
        return false;
      }
    }
    setState(() => _storing = true);
    try {
      final session = MakeupSession(
        _first.take,
        second: _second?.take,
        useSecond: _useB,
        frame: DraftFrame.capture(
          _viewport,
          _preview.currentContext?.size ?? Size.zero,
          photo.aspect,
        ),
      );
      final saved = await (widget.drafts ?? MakeupDrafts.local).save(
        session,
        photo.image,
        updating: _draft,
      );
      if (!mounted) return false;
      _draft = saved;
      _first.saved = session.first.$1;
      _second?.saved = session.second?.$1;
      if (!confirmed) _message('草稿已保存，可从首页「继续试妆」打开。');
      return true;
    } catch (_) {
      if (mounted) _message('草稿未能保存。请检查存储空间，调整仍保留在这里。');
      return false;
    } finally {
      if (mounted) setState(() => _storing = false);
    }
  }

  Future<bool> _resolveEdits(_ExitAction action) async {
    if (_leaving || _blocked) return false;
    _leaving = true;
    try {
      final names = [
        if (_first.changed) 'A',
        if (_second?.changed == true) 'B',
      ].join('、');
      final choice = await showDialog<_Leave>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(switch (action) {
            _ExitAction.leave => '离开前保存草稿？',
            _ExitAction.replace => '换照片前保存吗？',
            _ExitAction.retake => '重拍前保存草稿？',
          }),
          content: Text(
            '${_second == null ? '这次试妆' : '方案 $names'}还有调整未保存。'
            '${action == _ExitAction.retake ? '直接重拍会放弃这些调整，保留拍照前的妆效。' : ''}'
            '${_draft == null ? '存草稿会在本机保留照片副本、试妆方案和微调记录，方便继续编辑。' : '更新草稿会替换之前的调整，已导出的成片不受影响。'}',
          ),
          actions: [
            TextButton(
              key: const ValueKey('photo-discard'),
              onPressed: () => Navigator.pop(context, _Leave.discard),
              child: Text(switch (action) {
                _ExitAction.leave => '不保存离开',
                _ExitAction.replace => '直接换图',
                _ExitAction.retake => '直接重拍',
              }),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('继续编辑'),
            ),
            FilledButton(
              key: const ValueKey('photo-keep'),
              onPressed: () => Navigator.pop(context, _Leave.draft),
              child: Text(_draft == null ? '存草稿' : '更新草稿'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return false;
      return choice == _Leave.discard || await _store(confirmed: true);
    } finally {
      _leaving = false;
    }
  }

  // Only attached to an auto-opened camera detail. That screen has
  // confirmed any local changes before handing off to the photo route.
  void _retakeFromDetail() {
    if (_blocked || _leaving) return;
    Navigator.of(context).pop();
    _back(retake: true);
  }

  Future<void> _back({bool retake = false}) async {
    if (_saving || _storing || _leaving) return;
    // A look chosen on the live preview is still present on return. Only
    // the explicit Retake action can skip the prompt for an untouched shot.
    final unchangedShot =
        retake &&
        _captured &&
        _second == null &&
        identical(_first.design, widget.initialDesign) &&
        _first.saved == null;
    if (!unchangedShot &&
        _dirty &&
        !await _resolveEdits(retake ? _ExitAction.retake : _ExitAction.leave)) {
      return;
    }
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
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
          reference: _comparing ? _other?.design : null,
          editingB: _useB,
        ),
      ),
    );
  }

  Future<void> _save({bool share = false}) async {
    final photo = _photo;
    if (photo == null || _blocked) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final rendered = _design;
      final bytes = await encodeMakeupPhoto(photo, rendered);
      if (!mounted) return;
      await exportWork(
        WorkKind.makeup,
        bytes,
        name: _second == null
            ? _recipe?.label
            : '方案 ${_useB ? "B" : "A"} · ${_recipe?.label ?? "原肤"}',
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
      if (mounted && !share) {
        _active.saved = rendered;
        if (_other?.design == rendered) _other?.saved = rendered;
        _message('已保存到首页的「我的作品」。');
      }
    } catch (_) {
      if (mounted) _message(share ? '暂时无法分享，请重试。' : '暂时无法保存，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Keep feedback on this photo, above the controls. It must never intercept
  // a tap or cover the next screen when the user immediately goes back.
  void _message(String message) {
    _dismiss?.cancel();
    setState(() => _notice = message);
    _dismiss = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_dirty && !_saving && !_storing,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leadingWidth: _captured && _photo != null ? 78 : 44,
        leading: _captured && _photo != null
            ? MakeupRetakeButton(
                onPressed: _blocked ? null : () => _back(retake: true),
              )
            : null,
        titleSpacing: 4,
        title: const FittedBox(fit: BoxFit.scaleDown, child: Text('照片试妆')),
        actions: [
          if (_photo != null) ...[
            IconButton(
              tooltip: '撤销',
              onPressed: _blocked || _undo.isEmpty
                  ? null
                  : () => _history(true),
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: '重做',
              onPressed: _blocked || _redo.isEmpty
                  ? null
                  : () => _history(false),
              icon: const Icon(Icons.redo_rounded),
            ),
            TextButton(
              key: const ValueKey('photo-draft'),
              onPressed: _blocked ? null : _store,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              child: Text(
                _storing
                    ? '保存中'
                    : _draft == null
                    ? '存草稿'
                    : '更新草稿',
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.3),
                style: const TextStyle(fontSize: 13),
              ),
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
      ).withFirstUseTip(_guideTopic, top: 54, practice: _practice),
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
              _captured
                  ? (_busy || _error == null ? '正在定位五官' : '请再拍一张')
                  : '为自己搭一套妆造',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (!_captured)
              const Text(
                '选一张清晰的正面单人照，试试美睫、眼妆和唇色。'
                '\n照片在本机处理。',
                textAlign: TextAlign.center,
              ),
            if (!_busy && _error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 24),
            if (_captured) ...[
              if (!_busy && _error != null) ...[
                FilledButton.icon(
                  key: const ValueKey('photo-retake'),
                  onPressed: () => _back(retake: true),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('重拍'),
                ),
                TextButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('从相册选择'),
                ),
              ],
            ] else
              FilledButton.icon(
                onPressed: _blocked ? null : _pick,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('从相册选择'),
              ),
            if (_busy) ...[
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
              if (!_captured) ...[
                const SizedBox(height: 8),
                const Text('正在定位五官', textAlign: TextAlign.center),
              ],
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
        onRestore: _restoreOriginal,
        initialLashes: _part == MakeupPart.lashes,
        initialPart: widget.initialPart,
        initialLashRight: _part == MakeupPart.lashes ? _initialEye : null,
        plan: _active,
        onLashStudio: _openLash,
        onLashAdvice: _openAdvice,
        onPartChanged: _selectPart,
        onStrengthStart: () => _sliderStart = (_design, _recipe),
        onStrengthEnd: _endStrength,
        editingPoints: _pointMode,
        shadeStripKey: _shadeStrip,
        lipTabKey: _lipTab,
        pointButtonKey: _pointButton,
        onTogglePoints: _togglePoints,
        onResetPoints: () {
          _practicedPoint = false;
          _apply(_design.resetPoints(_part), _recipe);
        },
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
            final rect = _photoRect(photo, size);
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
                          _draggedPoint = false;
                          _activePoint = _nearestPoint(
                            event.localPosition,
                            rect,
                            points,
                          );
                        },
                  onPointerUp: (_) {
                    _activePoint = null;
                    if (_draggedPoint &&
                        !_practicedPoint &&
                        _design.layer(_part).amount > 0 &&
                        _practice != null) {
                      setState(() => _practicedPoint = true);
                    }
                    _draggedPoint = false;
                  },
                  onPointerCancel: (_) {
                    _activePoint = null;
                    _draggedPoint = false;
                  },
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
                            if (index == null ||
                                index >= points.length ||
                                delta == Offset.zero) {
                              return;
                            }
                            _draggedPoint = true;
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
                if (_comparing && _other != null && !editing)
                  Offstage(
                    offstage: _original,
                    child: MakeupComparison(
                      view: _viewport,
                      editingB: _useB,
                      reference: CustomPaint(
                        painter: _MakeupPreviewPainter(
                          photo,
                          _other!.design,
                          rect,
                        ),
                      ),
                      close: () => setState(() => _comparing = false),
                    ),
                  ),
                if (!editing &&
                    !_original &&
                    !_comparing &&
                    size.height >= 122 &&
                    (_design.hasPigment || _second != null))
                  Positioned(
                    top: 6,
                    left: 8,
                    right: 8,
                    child: IgnorePointer(
                      ignoring: _blocked,
                      child: MakeupPlansBar(
                        hasB: _second != null,
                        editingB: _useB,
                        onSwitch: _switchPlan,
                        onCompare: () => setState(() => _comparing = true),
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
                              .map((p) => _screenPoint(rect, p))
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
                if (_notice case final notice?)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 62,
                    child: IgnorePointer(
                      child: Semantics(
                        liveRegion: true,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: const Color(0xe9322229),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Text(
                                notice,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  key: const ValueKey('photo-overlay-actions'),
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
                        child: Semantics(
                          label: _original ? '恢复试妆效果' : '显示原图',
                          button: true,
                          excludeSemantics: true,
                          onTap: () => setState(() => _original = !_original),
                          child: Listener(
                            key: const ValueKey('photo-hold'),
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (event) {
                              if (_hold != null || _blocked) return;
                              setState(() {
                                _hold = event.pointer;
                                _original = true;
                              });
                            },
                            onPointerCancel: (e) => _release(e.pointer),
                            onPointerUp: (e) => _release(e.pointer),
                            child: Container(
                              height: 46,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: const ShapeDecoration(
                                color: Color(0xfff7e3e6),
                                shape: StadiumBorder(),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.compare_outlined,
                                      size: 19,
                                      color: Color(0xff753047),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _original ? '松开恢复' : '按住原图',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xff753047),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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

  void _release(int pointer) {
    if (_hold == pointer) {
      setState(() {
        _original = false;
        _hold = null;
      });
    }
  }

  // Frame a detail once when the working area changes. Browsing colours,
  // swapping eyes and undoing an edit must not reset a hand-set close-up.
  void _selectPart(MakeupPart? part) {
    final old = MakeupFocus.forPart(_part);
    setState(() {
      _finishPoints();
      _original = false;
      _inParts = part != null;
      _offerDetail = false;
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

  void _togglePoints() {
    if (_pointMode && _practicedPoint && _design.layer(_part).amount > 0) {
      GuideScope.of(context)?.complete(GuidePractice.makeupDetail);
    }
    setState(() {
      if (_pointMode) {
        _finishPoints();
      } else {
        _comparing = false;
        _pointMode = true;
        _beforePoints = _viewport.value.clone();
        _zoom();
      }
      _original = false;
    });
  }

  void _finishPoints() {
    if (_beforePoints case final previous?) _viewport.value = previous;
    _beforePoints = null;
    _activePoint = null;
    _pointMode = false;
    _draggedPoint = false;
    _practicedPoint = false;
  }

  Rect _photoRect(MakeupPhoto photo, Size size) {
    final source = Size(
      photo.image.width.toDouble(),
      photo.image.height.toDouble(),
    );
    return Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, source, size).destination,
      Offset.zero & size,
    );
  }

  Offset _screenPoint(Rect rect, Offset p) => MatrixUtils.transformPoint(
    _viewport.value,
    Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height),
  );

  // Share projection with painting and hit testing, even after rotating or
  // pinching the photo. Keep the dragged handle in focus until release.
  Rect? _practicePointRect(RenderBox box) {
    final photo = _photo;
    if (photo == null || !_pointMode) return null;
    final rect = _photoRect(photo, box.size);
    final bounds = Offset.zero & box.size;
    final points = makeupPoints(photo, _design, _part);
    Offset? best;
    for (final (index, point) in points.indexed) {
      final location = _screenPoint(rect, point);
      if (!bounds.contains(location)) continue;
      if (index == _activePoint) {
        best = location;
        break;
      }
      if (best == null ||
          (location - bounds.center).distanceSquared <
              (best - bounds.center).distanceSquared) {
        best = location;
      }
    }
    return best == null ? null : Rect.fromCircle(center: best, radius: 21);
  }

  int? _nearestPoint(Offset target, Rect rect, List<Offset> points) {
    int? index;
    var nearest = 19.0 * 19;
    for (var i = 0; i < points.length; i++) {
      final screen = _screenPoint(rect, points[i]);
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
