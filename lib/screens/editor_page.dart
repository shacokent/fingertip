import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../models/app_guide.dart';
import '../widgets/first_use_tip.dart';
import '../widgets/practice_spotlight.dart';
import '../services/guide_preferences.dart';
import '../models/nail_models.dart';
import '../models/nail_sets.dart';
import '../models/polish_shape.dart';
import '../models/press_on.dart';
import '../models/press_on_card.dart';
import '../widgets/press_on_browser.dart';
import '../widgets/press_on_frame.dart';
import '../widgets/nail_set_browser.dart';
import '../widgets/polish_selection_frame.dart';
import '../widgets/polish_shape_picker.dart';
import '../models/diy_models.dart';
import '../services/diy_library.dart';
import '../services/scanned_kit_library.dart';
import '../services/local_works.dart';
import '../services/nail_favorites.dart';
import '../services/nail_mask_edit.dart';
import '../services/probability_contour.dart';
import '../services/nail_renderer.dart';
import '../widgets/inline_style_browser.dart';
import '../widgets/nail_plan_rail.dart';
import '../widgets/nail_exit_dialog.dart';
import '../widgets/nail_comparison.dart';
import '../widgets/photo_viewport.dart';
import 'diy_studio_page.dart';
import 'card_scan_page.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({
    super.key,
    required this.analysis,
    this.practice,
    this.library,
    this.kitLibrary = const ScannedKitLibrary(),
    this.favorites,
    this.diyImagePicker,
    this.refitNail,
  });
  final AnalysisResult analysis;
  final NailPractice? practice;
  final DiyLibrary? library;
  final ScannedKitLibrary kitLibrary;
  final NailFavorites? favorites;
  final Future<String?> Function()? diyImagePicker;
  final Future<NailRegion> Function(NailRegion current)? refitNail;
  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _TryOnLook {
  const _TryOnLook({
    required this.styles,
    this.shapes = const PolishShapes(),
    required this.coatAmounts,
    required this.handCoatAmount,
    required this.gloss,
    required this.lightDirection,
    required this.currentStyle,
  });

  final Map<int, NailStyle> styles;
  final PolishShapes shapes;
  final Map<int, double> coatAmounts;
  final double handCoatAmount;
  final double gloss;
  final double lightDirection;
  final NailStyle currentStyle;

  bool get pressOn => currentStyle is PressOnStyle;

  NailStyle styleFor(int id) {
    final fallback = currentStyle;
    return styles[id] ??
        (fallback is PressOnStyle ? fallback.resetFit() : fallback);
  }

  // Switching scope changes currentStyle, but it doesn't change the photo.
  bool sameFinish(_TryOnLook other, List<NailRegion> nails) =>
      pressOn == other.pressOn &&
      gloss == other.gloss &&
      lightDirection == other.lightDirection &&
      nails.where((n) => n.enabled).every((n) {
        final a = styleFor(n.id);
        final b = other.styleFor(n.id);
        if (a.id != b.id || a.texturePath != b.texturePath) return false;
        if (a is PressOnStyle) return b is PressOnStyle && a.samePlacement(b);
        if (shapes[n.id] != other.shapes[n.id] ||
            shapes.lengthOf(n.id) != other.shapes.lengthOf(n.id)) {
          return false;
        }
        return (coatAmounts[n.id] ?? handCoatAmount) ==
            (other.coatAmounts[n.id] ?? other.handCoatAmount);
      });

  _TryOnLook replaceStyle(String id, NailStyle replacement) => _TryOnLook(
    styles: {
      for (final entry in styles.entries)
        entry.key: entry.value.id == id ? replacement : entry.value,
    },
    shapes: shapes,
    coatAmounts: coatAmounts,
    handCoatAmount: handCoatAmount,
    gloss: gloss,
    lightDirection: lightDirection,
    currentStyle: currentStyle.id == id ? replacement : currentStyle,
  );
}

/// Each plan exports its visible look. Keep the other editor's choices in
/// the plan too, so a round trip never mixes coatings with finished tips.
typedef _TryOnPlan = ({String name, _TryOnLook look, _TryOnLook? other});

enum _ExportChoice { current, pending, share }

enum _EditorTool { styles, sets, shape, finish, edges }

enum _FitCue { turn, refit, manual, finish }

class _Snapshot {
  _Snapshot(
    List<NailRegion> nails,
    Set<int> confirmedEdges,
    Map<int, _TryOnPlan> plans,
    this.activePlanId,
  ) : nails = List.of(nails),
      confirmedEdges = Set.of(confirmedEdges),
      plans = Map.of(plans);

  final List<NailRegion> nails;
  final Set<int> confirmedEdges;
  final Map<int, _TryOnPlan> plans;
  final int activePlanId;
}

class _EditorPageState extends State<EditorPage> {
  NailRenderer? _renderer;
  late List<NailRegion> _nails;
  Map<int, NailStyle> _styles = {};
  PolishShapes _shapes = const PolishShapes();
  Map<int, double> _coatAmounts = {};
  final _history = <_Snapshot>[];
  final _redo = <_Snapshot>[];
  int? _compareWith;
  bool get _comparing => _compareWith != null;
  late Map<int, _TryOnPlan> _plans;
  final _saved = <int, (List<NailRegion>, _TryOnLook)>{};
  late final _TryOnLook _initialLook;
  int _activePlanId = 1, _nextPlanId = 2;
  Set<int> _confirmedEdges = {};
  late final DiyLibrary _library;
  final _normalTransform = TransformationController();
  final _largeTransform = TransformationController();
  bool _large = false, _largeEdges = false;
  TransformationController get _photoTransform =>
      _large ? _largeTransform : _normalTransform;
  final _toolsScroll = ScrollController();
  final _edgeTab = GlobalKey(), _fitImage = GlobalKey(), _addNail = GlobalKey();
  final _turnSlider = GlobalKey(), _refitButton = GlobalKey();
  final _manualTab = GlobalKey(), _fitDone = GlobalKey();
  _FitCue _fitCue = _FitCue.turn;
  double? _turnStart;
  bool _movedHandle = false;
  Size? _photoViewportSize;
  List<DiySavedStyle> _customStyles = [];
  NailStyle _currentStyle = NailStyle.all.first;
  int? _selected;
  int? _originalPreviewPointer;
  int _nextId = 100;
  _EditorTool _tool = _EditorTool.styles;
  PressOnKit? _browsing;
  List<PressOnKit> _scanned = const [];
  Future<void>? _scannedLoad;
  bool get _wearing => _currentStyle is PressOnStyle;
  bool get _swapping =>
      _wearing &&
      _tool == _EditorTool.sets &&
      _selected != null &&
      _browsing != null;
  bool _all = true,
      _adding = false,
      _saving = false,
      _fitting = false,
      _refine = false,
      _restoring = false,
      _deleting = false,
      _styleLoading = false;
  int _styleGeneration = 0, _fitGeneration = 0, _maskGeneration = 0;
  int _libraryGeneration = 0;
  NailRegion? _maskBase;
  List<Offset> _contourPoints = [];
  List<List<Offset>> _edgePaths = [];
  double _edgeExpansion = 0, _edgeFeather = .35;
  double _handCoatAmount = defaultNailCoatAmount;
  (bool, int?)? _coatGestureScope;
  bool _coatUndoRecorded = false;
  (int, bool, int?)? _lengthScope;
  bool _lengthUndoRecorded = false;
  double _gloss = .65;
  double _lightDirection = defaultNailLightDirection;
  String? _loadError;

  bool get _editingLocked => _restoring || _saving || _deleting;
  bool get _saveBlocked =>
      _renderer == null || _editingLocked || _fitting || _styleLoading;
  bool get _planBlocked => _saveBlocked || _adding;
  bool get _adjust => _tool == _EditorTool.edges;
  bool get _original => _originalPreviewPointer != null;
  bool get _editingTip =>
      (_large || (_wearing && _tool == _EditorTool.sets)) &&
      !_comparing &&
      !_original &&
      _selectedNail?.enabled == true &&
      _pressOn(_selected) != null;
  bool get _showContour =>
      !_wearing && (_large ? _largeEdges : _adjust && _refine);

  NailRegion? get _selectedNail =>
      _nails.where((n) => n.id == _selected).firstOrNull;

  NailEdgeReviewReason? _edgeReviewReason(NailRegion nail) =>
      _confirmedEdges.contains(nail.id)
      ? null
      : widget.analysis.edgeReviewById[nail.id];

  double get _activeCoatAmount =>
      _all ? _handCoatAmount : (_coatAmounts[_selected] ?? _handCoatAmount);

  bool get _canEditPolishScope =>
      !_wearing &&
      _renderer != null &&
      !_editingLocked &&
      !_fitting &&
      (_all
          ? _nails.any((nail) => nail.enabled)
          : _selectedNail?.enabled == true);

  @override
  void initState() {
    super.initState();
    _library = widget.library ?? DiyLibrary();
    _nails = List.of(widget.analysis.nails);
    if (widget.practice case final practice?) {
      _tool = practice == NailPractice.edges || !_nails.any((n) => n.enabled)
          ? _EditorTool.edges
          : _EditorTool.finish;
      if (practice == NailPractice.catEye) {
        _currentStyle = NailStyle.all.firstWhere(
          (s) => s.pattern == NailPattern.catEye,
        );
      } else if (practice == NailPractice.squareFrench) {
        _currentStyle = NailStyle.byId('french')!;
        _shapes = const PolishShapes(PolishShape.square);
        if (_tool != _EditorTool.edges) _tool = _EditorTool.shape;
      }
    }
    _styles = {for (final nail in _nails) nail.id: _currentStyle};
    final startWithTips =
        widget.practice == NailPractice.pressOn && _nails.any((n) => n.enabled);
    final initialPolish = _captureLook();
    _initialLook = startWithTips ? _firstTips() : initialPolish;
    if (startWithTips) _applyLook(_initialLook);
    _plans = {
      1: (
        name: '方案 1',
        look: _initialLook,
        other: startWithTips ? initialPolish : null,
      ),
    };
    _load();
    unawaited(_loadDiyLibrary());
  }

  Future<void> _load() async {
    NailRenderer? renderer;
    try {
      final codec = await ui.instantiateImageCodec(widget.analysis.pngBytes);
      final photo = (await codec.getNextFrame()).image;
      codec.dispose();
      final program = await ui.FragmentProgram.fromAsset('shaders/nail.frag');
      renderer = NailRenderer(photo, program);
      for (final nail in _nails) {
        await renderer.addMask(nail);
      }
      if (!mounted) {
        renderer.dispose();
        return;
      }
      setState(() => _renderer = renderer);
    } catch (e) {
      renderer?.dispose();
      if (mounted) setState(() => _loadError = '试戴画面暂时无法加载，请返回后重试。');
    }
  }

  // Track rendered output rather than the history depth. Undo can return to
  // an already saved look, while a shared edge edit affects every plan.
  List<int> get _pending {
    if (_renderer == null || !_nails.any((n) => n.enabled)) return [];
    return _capturePlans().entries
        .where((entry) {
          final saved = _saved[entry.key];
          if (saved == null) {
            return _plans.length > 1 ||
                !_sameGeometry(widget.analysis.nails) ||
                !entry.value.look.sameFinish(_initialLook, _nails);
          }
          return !_sameGeometry(saved.$1) ||
              !entry.value.look.sameFinish(saved.$2, _nails);
        })
        .map((entry) => entry.key)
        .toList();
  }

  Future<void> _leave() async {
    if (_saveBlocked) return;
    final pending = _pending;
    if (pending.isEmpty) return;
    final result = await confirmNailExit(
      context,
      diy: false,
      pending: pending.length,
    );
    if (!mounted || result == null || _saveBlocked) return;
    if (result == NailExit.discard) {
      Navigator.of(context).pop();
    } else {
      await _save(_ExportChoice.pending, leave: true);
    }
  }

  void _remember() {
    if (_editingLocked) return;
    _record(_Snapshot(_nails, _confirmedEdges, _capturePlans(), _activePlanId));
  }

  void _record(_Snapshot snapshot) {
    _redo.clear();
    _history.add(snapshot);
    if (_history.length > 30) _history.removeAt(0);
  }

  Map<int, _TryOnPlan> _capturePlans() => {
    ..._plans,
    _activePlanId: _capturePlan(),
  };

  _TryOnPlan _capturePlan({String? name}) {
    final plan = _plans[_activePlanId]!;
    return (name: name ?? plan.name, look: _captureLook(), other: plan.other);
  }

  _TryOnLook _captureLook() => _TryOnLook(
    styles: Map.of(_styles),
    shapes: _shapes,
    coatAmounts: Map.of(_coatAmounts),
    handCoatAmount: _handCoatAmount,
    gloss: _gloss,
    lightDirection: _lightDirection,
    currentStyle: _currentStyle,
  );

  void _applyLook(_TryOnLook look) {
    if (_wearing != look.pressOn) {
      _selected = null;
      _all = true;
      _refine = _adding = _largeEdges = false;
      _browsing = null;
      _fitCue = _FitCue.turn;
      _tool = look.pressOn ? _EditorTool.sets : _EditorTool.styles;
      _resetMaskEditing(null);
      _resetToolsScroll();
    }
    _styles = {for (final nail in _nails) nail.id: look.styleFor(nail.id)};
    _shapes = look.shapes;
    _coatAmounts = {
      for (final nail in _nails)
        if (look.coatAmounts.containsKey(nail.id) ||
            look.handCoatAmount != defaultNailCoatAmount)
          nail.id: look.coatAmounts[nail.id] ?? look.handCoatAmount,
    };
    _handCoatAmount = look.handCoatAmount;
    _gloss = look.gloss;
    _lightDirection = look.lightDirection;
    // The selected finger belongs to the view, not to the undo snapshot.
    _currentStyle = _all
        ? look.currentStyle
        : _styles[_selected] ?? look.currentStyle;
  }

  void _addPlan() {
    if (_planBlocked) return;
    final id = _nextPlanId++;
    _remember();
    setState(() {
      _plans = {..._capturePlans(), id: _capturePlan(name: '方案 $id')};
      _activePlanId = id;
      _coatGestureScope = null;
    });
  }

  Future<void> _switchPlan(int id, {bool removeCurrent = false}) async {
    final target = _plans[id];
    if (_planBlocked || target == null || id == _activePlanId) return;
    final plans = _capturePlans();
    final previous = _activePlanId;
    final snapshot = removeCurrent
        ? _Snapshot(_nails, _confirmedEdges, plans, previous)
        : null;
    setState(() => _restoring = true);
    try {
      await _prepareLook(target.look, _nails);
      if (!mounted) return;
      setState(() {
        if (snapshot != null) {
          _record(snapshot);
          plans.remove(previous);
        }
        // Tapping the left plan makes it the editable side. Keep the pair
        // visible unless the other plan was explicitly deleted.
        if (_compareWith == id) _compareWith = removeCurrent ? 0 : previous;
        _plans = plans;
        _activePlanId = id;
        _browsing = null;
        _applyLook(target.look);
        _coatGestureScope = null;
      });
    } catch (_) {
      if (mounted) _message('该方案的款式图片暂时无法读取。');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _prepareLook(_TryOnLook look, List<NailRegion> nails) async {
    await _renderer?.prepareStyles([
      for (final nail in nails) look.styleFor(nail.id),
      look.currentStyle,
    ]);
  }

  Future<void> _renamePlan() async {
    if (_planBlocked) return;
    final id = _activePlanId;
    final previousName = _plans[id]!.name;
    var name = previousName;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重命名方案'),
        content: TextFormField(
          key: const ValueKey('nail-plan-name'),
          initialValue: previousName,
          autofocus: true,
          maxLength: 24,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: '方案名称'),
          onChanged: (value) => name = value,
          onFieldSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (!mounted ||
        _planBlocked ||
        _activePlanId != id ||
        result == null ||
        result.isEmpty ||
        result == previousName) {
      return;
    }
    _remember();
    setState(() {
      _plans = {..._plans, id: _capturePlan(name: result)};
    });
  }

  Future<void> _deletePlan() async {
    if (_planBlocked || _plans.length < 2) return;
    final ids = _plans.keys.toList();
    final index = ids.indexOf(_activePlanId);
    await _switchPlan(ids[index == 0 ? 1 : index - 1], removeCurrent: true);
  }

  void _replacePlanStyle(String id, NailStyle replacement) {
    _plans = {
      for (final entry in _capturePlans().entries)
        entry.key: (
          name: entry.value.name,
          look: entry.value.look.replaceStyle(id, replacement),
          other: entry.value.other?.replaceStyle(id, replacement),
        ),
    };
    _applyLook(_plans[_activePlanId]!.look);
  }

  Future<void> _restore({bool redo = false}) async {
    final from = redo ? _redo : _history;
    final to = redo ? _history : _redo;
    if (from.isEmpty || _editingLocked || _fitting) return;
    final snapshot = from.last;
    _maskGeneration++;
    _styleGeneration++;
    setState(() {
      _restoring = true;
      _styleLoading = false;
    });
    try {
      final look = snapshot.plans[snapshot.activePlanId]!.look;
      await _prepareLook(look, snapshot.nails);
      for (final nail in snapshot.nails) {
        await _renderer?.addMask(nail);
      }
      if (!mounted) return;
      setState(() {
        to.add(
          _Snapshot(_nails, _confirmedEdges, _capturePlans(), _activePlanId),
        );
        from.removeLast();
        if (_comparing &&
            (_compareWith == snapshot.activePlanId ||
                !snapshot.plans.containsKey(_compareWith) ||
                _plans[_compareWith]?.look !=
                    snapshot.plans[_compareWith]?.look ||
                !_sameGeometry(snapshot.nails))) {
          _compareWith = 0;
        }
        _nails = List.of(snapshot.nails);
        if (!_nails.any((n) => n.enabled)) _compareWith = null;
        _confirmedEdges = Set.of(snapshot.confirmedEdges);
        _plans = Map.of(snapshot.plans);
        _activePlanId = snapshot.activePlanId;
        _applyLook(look);
        _coatGestureScope = null;
        if (!_nails.any((n) => n.id == _selected)) {
          _selected = null;
          _browsing = null;
          _refine = false;
        }
        _resetMaskEditing(_selectedNail);
      });
    } catch (_) {
      if (mounted) _message('这次操作未完成，请再试一次。');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  bool _sameGeometry(List<NailRegion> other) =>
      other.length == _nails.length &&
      other.indexed.every((e) => identical(_nails[e.$1], e.$2));

  Future<ui.Image> _renderReference(int id) => _renderLook(_plans[id]!.look);

  Future<ui.Image> _renderLook(_TryOnLook look) {
    // A shared, newly added nail might not have an explicit style in this plan yet.
    return _renderer!.export(
      _nails,
      {for (final nail in _nails) nail.id: look.styleFor(nail.id)},
      look.gloss,
      shapes: look.shapes.forNails(_nails),
      shapeLengths: look.shapes.lengthsForNails(_nails),
      coatAmounts: {
        for (final nail in _nails)
          nail.id: look.coatAmounts[nail.id] ?? look.handCoatAmount,
      },
      lightDirection: look.lightDirection,
    );
  }

  void _toggleComparison() {
    if (_comparing) {
      setState(() => _compareWith = null);
      return;
    }
    if (_planBlocked || _original || _adjust) return;
    setState(() {
      _compareWith =
          _plans.keys.where((id) => id != _activePlanId).lastOrNull ?? 0;
    });
  }

  Future<void> _loadScannedKits() async {
    try {
      final saved = await widget.kitLibrary.load();
      if (mounted) setState(() => _scanned = saved);
    } catch (_) {
      if (mounted) _message('自制套系暂时无法读取，仍可使用内置套系。');
    }
  }

  Future<bool> _scanKit(TipHand hand) async {
    if (_planBlocked || _original || !_wearing) return false;
    PressOnKit? saved;
    final success = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CardScanPage(
          onSave: (name, tips) async {
            await _scannedLoad;
            saved = await widget.kitLibrary.save(name, tips);
          },
        ),
      ),
    );
    if (!mounted || success != true || saved == null) return false;
    final kit = saved!;
    setState(() => _scanned = [kit, ..._scanned]);
    _applyKit(kit, hand);
    _message('已保存「${kit.title}」，可在套系中再次试戴');
    return true;
  }

  Future<void> _forgetKit(PressOnKit kit) async {
    await widget.kitLibrary.delete(kit);
    if (!mounted) return;
    // Current plans retain their drawings, just like an exported result.
    setState(() {
      _scanned = _scanned.where((item) => item != kit).toList();
      if (_browsing == kit) _browsing = null;
    });
  }

  _TryOnLook _firstTips() {
    _scannedLoad ??= _loadScannedKits();
    final kit = PressOnCard.kits.first;
    final pieces = kit.arrange(_nails);
    return _TryOnLook(
      styles: pieces,
      coatAmounts: const {},
      handCoatAmount: defaultNailCoatAmount,
      gloss: .65,
      lightDirection: defaultNailLightDirection,
      currentStyle: pieces.values.firstOrNull ?? PressOnStyle(kit, 0),
    );
  }

  Future<void> _switchBranch(bool wear) async {
    if (_saveBlocked || _original) return;
    if (_wearing == wear) {
      _setTool(wear ? _EditorTool.sets : _EditorTool.styles);
      return;
    }
    FocusScope.of(context).unfocus();
    final previous = _capturePlan();
    final next = previous.other ?? (wear ? _firstTips() : _initialLook);
    final before = _Snapshot(
      _nails,
      _confirmedEdges,
      _capturePlans(),
      _activePlanId,
    );
    setState(() => _restoring = true);
    try {
      await _prepareLook(next, _nails);
      if (!mounted) return;
      setState(() {
        _record(before);
        _plans = {
          ..._plans,
          _activePlanId: (
            name: previous.name,
            look: next,
            other: previous.look,
          ),
        };
        _coatGestureScope = null;
        _applyLook(next);
      });
    } catch (_) {
      if (mounted) _message('当前款式暂时无法读取，请重试。');
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  void _applyArrangement(Map<int, NailStyle> styles) {
    if (_planBlocked || styles.isEmpty) return;
    final first = styles.values.first;
    if (styles.entries.every((e) {
      final previous = _styles[e.key];
      final next = e.value;
      return next == previous ||
          (next is PressOnStyle &&
              previous is PressOnStyle &&
              previous.id == next.id &&
              previous.samePlacement(next));
    })) {
      return;
    }
    _remember();
    setState(() {
      _styles = {..._styles, ...styles};
      _currentStyle = first;
      _browsing = null;
      _all = true;
      _selected = null;
      _coatGestureScope = null;
    });
  }

  PressOnStyle? _pressOn(int? id) {
    final style = _styles[id];
    return style is PressOnStyle ? style : null;
  }

  void _changePiece(PressOnStyle next, {bool record = false}) {
    if (!next.kit.published) return;
    final id = _selected;
    if (id == null || !_wearing || _planBlocked || _original) return;
    final current = _pressOn(id);
    if (current != null &&
        current.id == next.id &&
        current.samePlacement(next)) {
      return;
    }
    if (record) _remember();
    setState(() {
      _styles = {..._styles, id: next};
      _currentStyle = next;
    });
  }

  void _setTipFit(TipFit fit) {
    final current = _pressOn(_selected);
    if (current != null) _changePiece(current.change(fit: fit));
  }

  void _resetTip() {
    final current = _pressOn(_selected);
    if (current != null) _changePiece(current.resetFit(), record: true);
  }

  void _switchTipHand(TipHand hand) {
    if (!_wearing || _original) return;
    _applyArrangement({
      for (final nail in _nails.where((n) => n.enabled))
        if (_pressOn(nail.id) case final piece?)
          nail.id: piece.change(hand: hand),
    });
  }

  void _applyKit(PressOnKit kit, TipHand hand) {
    if (!kit.published) return;
    final arrangement = kit.arrange(_nails, hand: hand);
    _applyArrangement({
      for (final e in arrangement.entries)
        e.key: e.value.replacing(_pressOn(e.key)),
    });
  }

  // Reverse only the designs in each group. Position corrections belong to
  // the photograph's nails and should stay attached to those nails.
  void _reversePieces() {
    final ordered = NailSet.ordered(
      _nails,
    ).where((n) => _pressOn(n.id) != null).toList();
    final next = <int, NailStyle>{};
    for (var i = 0; i < ordered.length; i += 5) {
      final group = ordered.skip(i).take(5).toList();
      for (final (j, nail) in group.indexed) {
        next[nail.id] = _pressOn(
          group[group.length - 1 - j].id,
        )!.replacing(_pressOn(nail.id));
      }
    }
    _applyArrangement(next);
  }

  void _shiftArrangement() {
    final visible = NailSet.ordered(_nails);
    _applyArrangement({
      for (var i = 0; i < visible.length; i++)
        visible[(i + 1) % visible.length].id:
            _styles[visible[i].id] ?? _currentStyle,
    });
  }

  Future<void> _chooseStyle(NailStyle style) async {
    if (_renderer == null || _editingLocked || _fitting) return;
    if (!_all && _selected == null) {
      _message('先点选照片中的一片甲面');
      return;
    }
    final generation = ++_styleGeneration;
    if (_nails.where((n) => _all || n.id == _selected).every((n) {
      final applied = _styles[n.id];
      return applied?.id == style.id &&
          applied?.texturePath == style.texturePath;
    })) {
      setState(() {
        _currentStyle = style;
        _styleLoading = false;
      });
      return;
    }
    final all = _all, selected = _selected;
    setState(() => _styleLoading = true);
    try {
      await _renderer!.prepareStyle(style);
      if (!mounted ||
          generation != _styleGeneration ||
          all != _all ||
          selected != _selected ||
          _editingLocked ||
          _fitting) {
        return;
      }
      _remember();
      setState(() {
        _currentStyle = style;
        _styles = Map.of(_styles);
        for (final nail in _nails) {
          if (_all || nail.id == _selected) _styles[nail.id] = style;
        }
      });
    } catch (_) {
      if (mounted) _message('这款图片暂时无法读取，请编辑后重新保存。');
    } finally {
      if (mounted && generation == _styleGeneration) {
        setState(() => _styleLoading = false);
      }
    }
  }

  Future<void> _loadDiyLibrary() async {
    final generation = ++_libraryGeneration;
    try {
      final styles = await _library.load();
      if (!mounted || generation != _libraryGeneration) return;
      setState(() => _customStyles = styles);
    } catch (_) {
      if (mounted) _message('自建款式暂时无法读取，请稍后再试。');
    }
  }

  Future<void> _openDiy([DiySavedStyle? initial]) async {
    if (_editingLocked || _fitting || _renderer == null) return;
    _styleGeneration++;
    setState(() => _styleLoading = false);
    final saved = await Navigator.of(context).push<DiySavedStyle>(
      MaterialPageRoute(
        builder: (_) => DiyStudioPage(
          initial: initial,
          library: _library,
          pickImage: widget.diyImagePicker,
        ),
      ),
    );
    if (!mounted || saved == null) return;
    final generation = ++_styleGeneration;
    final all = _all, selected = _selected;
    setState(() => _styleLoading = true);
    try {
      await _loadDiyLibrary();
      if (!mounted) return;
      await _renderer?.prepareStyle(saved.style);
      if (!mounted || generation != _styleGeneration || _editingLocked) return;
      if (initial != null && saved.id == initial.id) {
        setState(() {
          _replacePlanStyle(saved.id, saved.style);
          // Old image revisions can be removed by library maintenance.
          _history.clear();
          _redo.clear();
          _compareWith = null;
        });
      }
      if (generation == _styleGeneration &&
          all == _all &&
          selected == _selected) {
        await _chooseStyle(saved.style);
      }
    } catch (_) {
      if (mounted) _message('款式已保存，试戴图片暂时无法加载，请重新选择。');
    } finally {
      if (mounted && generation == _styleGeneration) {
        setState(() => _styleLoading = false);
      }
    }
  }

  Future<void> _deleteDiy(DiySavedStyle saved) async {
    if (_editingLocked || _fitting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除自建款式？'),
        content: Text('“${saved.name}”将从我的DIY中删除，已导出的效果图会保留。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _editingLocked || _fitting) return;
    _libraryGeneration++;
    _styleGeneration++;
    setState(() {
      _styleLoading = false;
      _deleting = true;
    });
    try {
      await _library.delete(saved.id);
      if (!mounted) return;
      final fallback = NailStyle.all.first;
      setState(() {
        _customStyles = _customStyles.where((s) => s.id != saved.id).toList();
        _replacePlanStyle(saved.id, fallback);
        _styleLoading = false;
        _history.clear();
        _redo.clear();
        _compareWith = null;
      });
    } catch (_) {
      if (mounted) _message('删除未完成，请稍后重试。');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _tapPhoto(Offset point) async {
    if (_editingLocked || _fitting) return;
    if (_adding) {
      final renderer = _renderer;
      if (renderer == null) return;
      final generation = ++_fitGeneration;
      setState(() => _fitting = true);
      try {
        final nail = await fitManualNail(
          pngBytes: widget.analysis.pngBytes,
          id: _nextId++,
          center: point,
          imageWidth: widget.analysis.width,
          imageHeight: widget.analysis.height,
        );
        await renderer.addMask(nail);
        if (!mounted || generation != _fitGeneration) return;
        _remember();
        setState(() {
          _nails = [..._nails, nail];
          _styles = {..._styles, nail.id: _currentStyle};
          _coatAmounts = {..._coatAmounts, nail.id: _handCoatAmount};
          _selected = nail.id;
          _adding = false;
          _tool = _EditorTool.edges;
          _all = false;
          _fitCue = _FitCue.turn;
          _refine = !_guidingFit;
          _resetMaskEditing(nail);
        });
        if (_guidingFit) return;
        _message(
          nail.label == '局部贴合'
              ? '已按附近甲面贴合，可继续拖动控制点修边。'
              : '已添加可调甲面，请拖动控制点贴合真实甲缘。',
        );
      } catch (_) {
        if (mounted) _message('暂时无法补选，请重新点一下甲面中心。');
      } finally {
        if (mounted && generation == _fitGeneration) {
          setState(() => _fitting = false);
        }
      }
      return;
    }
    final visible = _nails.reversed.where((n) => n.enabled);
    final tipHit = _adjust && !_large
        ? null
        : visible.where((n) {
            final style = _pressOn(n.id);
            return style != null && _renderer!.hitsTip(n, style, point);
          }).firstOrNull;
    final hit =
        tipHit ??
        visible.where((n) {
          // Frontmost visible outline wins. A transparent corner of the
          // segmentation crop must never steal a neighbouring fingertip.
          if (_wearing) return n.contains(point);
          return n.covers(point) ||
              _renderer?.hitsShape(
                    n,
                    _shapes[n.id],
                    point,
                    length: _shapes.lengthOf(n.id),
                  ) ==
                  true;
        }).firstOrNull;
    setState(() {
      if (_selected != hit?.id) _fitCue = _FitCue.turn;
      _lengthScope = null;
      _selected = hit?.id;
      if (hit != null) {
        if (_tool == _EditorTool.sets && !_large && !_wearing) {
          _tool = _EditorTool.styles;
        }
        if (_wearing && !_large && !_comparing) _tool = _EditorTool.sets;
        _all = false;
        _currentStyle = _styles[hit.id] ?? _currentStyle;
      }
      if (hit == null && (!_adjust || _large)) _all = true;
      if (hit == null) _browsing = null;
      if (hit == null || tipHit != null) _largeEdges = false;
      _maskGeneration++;
      _resetMaskEditing(hit);
    });
  }

  void _confirmEdge(NailRegion nail) {
    if (_editingLocked || _fitting || _edgeReviewReason(nail) == null) return;
    _finishFitPractice();
    _remember();
    setState(() {
      _confirmedEdges = {..._confirmedEdges, nail.id};
      _tool = _EditorTool.styles;
      _refine = false;
    });
    _resetPhotoZoom();
    _resetToolsScroll();
  }

  void _resetMaskEditing(NailRegion? nail) {
    _maskBase = nail;
    _edgePaths = nail == null ? [] : nailMaskContours(nail);
    _contourPoints = nail == null
        ? []
        : contourFromMask(nail, paths: _edgePaths);
    _edgeExpansion = 0;
    _edgeFeather = .35;
  }

  Future<void> _replaceMask(
    NailRegion nail, {
    bool updateContour = false,
  }) async {
    if (!mounted || _selected != nail.id || _editingLocked || _fitting) return;
    final generation = ++_maskGeneration;
    final before = _selectedNail;
    if (before != null && _shapes[before.id] != PolishShape.natural) {
      nail = _renderer!.preservePolishTip(before, nail);
    }
    // Publish geometry before the asynchronous upload, so moving to another
    // nail cannot leave the cache and the current region referring to different
    // masks. The renderer drops superseded uploads for the same region ID.
    setState(() {
      _nails = _nails.map((n) => n.id == nail.id ? nail : n).toList();
      _edgePaths = nailMaskContours(nail);
      if (updateContour) {
        _contourPoints = contourFromMask(nail, paths: _edgePaths);
      }
    });
    try {
      await _renderer?.addMask(nail);
      if (mounted && generation == _maskGeneration) setState(() {});
    } catch (_) {
      if (!mounted || generation != _maskGeneration) return;
      if (before != null) {
        setState(() {
          _nails = _nails.map((n) => n.id == before.id ? before : n).toList();
          _resetMaskEditing(before);
        });
      }
      _message('边缘暂时无法更新，请再试一次。');
    }
  }

  void _tuneEdge() {
    if (_editingLocked || _fitting) return;
    final base = _maskBase;
    if (base == null) return;
    unawaited(
      _replaceMask(
        tuneMask(base, expansion: _edgeExpansion, feather: _edgeFeather),
        updateContour: true,
      ),
    );
  }

  Future<void> _refitSelected() async {
    final old = _selectedNail;
    if (old == null || _editingLocked || _fitting) return;
    final generation = ++_fitGeneration;
    setState(() => _fitting = true);
    try {
      final fitted = widget.refitNail != null
          ? await widget.refitNail!(old)
          : await fitManualNail(
              pngBytes: widget.analysis.pngBytes,
              id: old.id,
              center: old.center,
              imageWidth: widget.analysis.width,
              imageHeight: widget.analysis.height,
            );
      if (!mounted || generation != _fitGeneration || _selected != old.id) {
        return;
      }
      var nail = preserveRefitOrientation(fitted, old);
      if (identical(nail, old)) {
        if (_guidingFit && !_refine) {
          _fitCue = _FitCue.manual;
          return;
        }
        _message('没有找到可靠的新甲缘，已保留当前角度和轮廓，可继续手动修边。');
        return;
      }
      if (_shapes[old.id] != PolishShape.natural) {
        nail = _renderer!.preservePolishTip(old, nail);
      }
      await _renderer?.addMask(nail);
      if (!mounted || generation != _fitGeneration || _selected != old.id) {
        return;
      }
      _remember();
      setState(() {
        _nails = _nails.map((n) => n.id == old.id ? nail : n).toList();
        _confirmedEdges = Set.of(_confirmedEdges)..remove(old.id);
        _refine = true;
        _resetMaskEditing(nail);
      });
      if (_guidingFit) {
        _fitCue = _FitCue.turn;
      } else {
        _message(
          _shapes[old.id] == PolishShape.natural
              ? '甲缘已更新，保留了您调整的角度和位置。'
              : '甲缘已更新，甲尖形状和延长保持不变。',
        );
      }
    } catch (_) {
      if (!mounted || generation != _fitGeneration) return;
      if (_guidingFit && !_refine) {
        _fitCue = _FitCue.manual;
      } else {
        _message('暂时无法重新贴合，可拖动控制点手动修边。');
      }
    } finally {
      if (mounted && generation == _fitGeneration) {
        setState(() => _fitting = false);
        if (_refine && _guidingFit) _focusSelected();
      }
    }
  }

  void _updateSelected(NailRegion Function(NailRegion) update) {
    if (_editingLocked || _fitting) return;
    final selected = _selectedNail;
    if (selected == null) return;
    setState(
      () => _nails = _nails
          .map((n) => n.id == selected.id ? update(n) : n)
          .toList(),
    );
  }

  void _changeCoatAmount(double value) {
    if (!_canEditPolishScope ||
        _coatGestureScope != (_all, _selected) ||
        value == _activeCoatAmount) {
      return;
    }
    if (!_coatUndoRecorded) {
      _remember();
      _coatUndoRecorded = true;
    }
    final selected = _selected;
    if (_all) {
      setState(() {
        _handCoatAmount = value;
        _coatAmounts = {for (final nail in _nails) nail.id: value};
      });
    } else if (selected != null) {
      setState(() => _coatAmounts = {..._coatAmounts, selected: value});
    }
  }

  PolishShape? get _activeShape {
    final current = {
      for (final n in _nails)
        if (n.enabled && (_all || n.id == _selected)) _shapes[n.id],
    };
    return current.length == 1 ? current.first : null;
  }

  void _selectShape(PolishShape shape) {
    if (_planBlocked ||
        _original ||
        !_canEditPolishScope ||
        _activeShape == shape) {
      return;
    }
    _remember();
    setState(() {
      _shapes = _all
          ? _shapes.setHand(shape)
          : _shapes.setFinger(_selected!, shape);
    });
  }

  double? get _activeLength {
    final lengths = {
      for (final n in _nails)
        if (n.enabled && (_all || n.id == _selected)) _shapes.lengthOf(n.id),
    };
    return lengths.length == 1 ? lengths.first : null;
  }

  void _nudgeMixedLengths(double delta) {
    if (!_all ||
        !_canEditPolishScope ||
        _planBlocked ||
        _original ||
        _tool != _EditorTool.shape) {
      return;
    }
    var next = _shapes;
    for (final n in _nails.where((n) => n.enabled)) {
      final length = _shapes.lengthOf(n.id);
      if (length == 0 && delta < 0) continue;
      final target = ((length + delta) * 100).round() / 100;
      next = next.setLength(target, id: n.id);
    }
    if (identical(next, _shapes)) return;
    _remember();
    setState(() => _shapes = next);
  }

  void _beginLength() {
    _lengthScope = (_activePlanId, _all, _selected);
    _lengthUndoRecorded = false;
  }

  void _changeLength(double value) {
    if (_planBlocked ||
        _original ||
        !_canEditPolishScope ||
        _lengthScope != (_activePlanId, _all, _selected) ||
        _tool != _EditorTool.shape ||
        value == _activeLength) {
      return;
    }
    if (!_lengthUndoRecorded) {
      _remember();
      _lengthUndoRecorded = true;
    }
    setState(
      () => _shapes = _shapes.setLength(value, id: _all ? null : _selected),
    );
  }

  Future<void> _shareFile(XFile file) async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [file],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _save(_ExportChoice choice, {bool leave = false}) async {
    if (_saveBlocked) return;
    if (!_nails.any((n) => n.enabled)) {
      _message('请先识别或添加一片甲面');
      return;
    }
    final plans = _capturePlans();
    final share = choice == _ExportChoice.share;
    final ids = choice == _ExportChoice.pending ? _pending : [_activePlanId];
    if (ids.isEmpty) return;
    var done = 0;
    setState(() => _saving = true);
    try {
      // Render serially to bound memory, and record each successful write so
      // a retry after a full disk never duplicates the earlier photographs.
      for (final id in ids) {
        final look = plans[id]!.look;
        final output = await _renderLook(look);
        try {
          final data = await output.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) throw StateError('图片编码失败');
          if (!mounted) return;
          await exportWork(
            WorkKind.nails,
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            name: share || plans[id]!.name == '方案 $id' ? null : plans[id]!.name,
            share: share
                ? (file) => _shareFile(XFile(file.path, mimeType: 'image/png'))
                : null,
          );
        } finally {
          output.dispose();
        }
        if (!mounted) return;
        if (!share) _saved[id] = (_nails, look);
        done++;
      }
      if (!share) {
        _message(done == 1 ? '已保存到首页的「我的作品」' : '已保存 $done 张效果图到「我的作品」');
      }
      if (leave && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        _message(
          share
              ? '分享失败，请重试。'
              : done == 0
              ? '保存失败，请检查可用空间后重试。'
              : '已保存 $done 张，还有 ${ids.length - done} 张未保存。',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void _holdOriginalPreview(PointerDownEvent event) {
    if (_originalPreviewPointer != null ||
        (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    setState(() => _originalPreviewPointer = event.pointer);
  }

  void _releaseOriginalPreview(PointerEvent event) {
    if (mounted && _originalPreviewPointer == event.pointer) {
      setState(() => _originalPreviewPointer = null);
    }
  }

  @override
  void dispose() {
    _styleGeneration++;
    _maskGeneration++;
    _fitGeneration++;
    _libraryGeneration++;
    _normalTransform.dispose();
    _largeTransform.dispose();
    _toolsScroll.dispose();
    _renderer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final renderer = _renderer;
    final count = _nails.where((n) => n.enabled).length;
    final pending = _pending;
    return PopScope(
      canPop: !_large && !_swapping && pending.isEmpty && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_large) {
          _closeLarge();
        } else if (_swapping) {
          setState(() => _browsing = null);
        } else {
          _leave();
        }
      },
      child: _editor(count, renderer, pending),
    );
  }

  bool get _guidingFit =>
      GuideScope.of(context)?.shouldPractice(GuidePractice.nailFit) ?? false;

  // Recompute the frame in the same fitted image space as PhotoViewport.
  // The example is a suggestion: tapping any actual nail can start the edit.
  Rect? _practiceArea(RenderBox box) {
    final natural = Size(
      widget.analysis.width.toDouble(),
      widget.analysis.height.toDouble(),
    );
    final view = Offset.zero & box.size;
    final fitted = applyBoxFit(BoxFit.contain, natural, box.size).destination;
    final origin = Alignment.center.inscribe(fitted, view).topLeft;
    final scale = fitted.width / natural.width;
    final selected = _selectedNail;
    Rect? best;
    for (final nail in _nails) {
      if (!nail.enabled || (selected != null && selected != nail)) continue;
      final at = origin + nail.center * scale;
      final transform = _photoTransform.value.clone()
        ..translateByDouble(at.dx, at.dy, 0, 1)
        ..rotateZ(nail.angle);
      final rect = MatrixUtils.transformRect(
        transform,
        Rect.fromCenter(
          center: Offset.zero,
          width: nail.width * scale,
          height: nail.height * scale,
        ),
      );
      if (!view.contains(rect.center)) continue;
      if (best == null ||
          (rect.center - view.center).distance <
              (best.center - view.center).distance) {
        best = rect;
      }
    }
    if (best == null) return view.deflate(10);
    return best.inflate(10).intersect(view);
  }

  PracticeStep? _fitPractice(int count) {
    if (!_guidingFit || _saveBlocked || _comparing || _typing || _original) {
      return null;
    }
    const flow = GuidePractice.nailFit;
    if (!_adjust) {
      if (_tool != _EditorTool.styles) return null;
      return PracticeStep(
        flow: flow,
        id: 'fit-open',
        number: 1,
        total: 6,
        target: _edgeTab,
        title: '试一次单片精修',
        instruction: '点「甲缘」，试着调方向、贴合和修边。',
      );
    }
    final nail = _selectedNail;
    if (_adding || (count == 0 && nail == null)) {
      return PracticeStep(
        flow: flow,
        id: _adding ? 'fit-place' : 'fit-add',
        number: 2,
        total: 6,
        target: _adding ? _fitImage : _addNail,
        reveal: !_adding,
        title: _adding ? '点一下甲面中心' : '先补选一片',
        instruction: _adding ? '在照片里点指甲中心，等待贴合后再调方向。' : '点「补选」，就可以在照片里指定一片甲面。',
      );
    }
    if (nail == null) {
      return PracticeStep(
        flow: flow,
        id: 'fit-select',
        clearance: 92,
        number: 2,
        total: 6,
        target: _fitImage,
        focusRect: _practiceArea,
        motion: _photoTransform,
        title: '选一片指甲',
        instruction: '点亮框内的甲面，也可以选其他指甲。',
      );
    }
    if (!_refine) {
      if (_fitCue == _FitCue.manual) {
        return PracticeStep(
          flow: flow,
          id: 'fit-manual',
          number: 4,
          total: 6,
          target: _manualTab,
          reveal: true,
          title: '改用手动修边',
          instruction: '已保留当前角度。点「修边贴合」，用圆点对齐甲缘。',
        );
      }
      if (_fitCue == _FitCue.turn) {
        return PracticeStep(
          flow: flow,
          id: 'fit-turn',
          number: 3,
          total: 6,
          target: _turnSlider,
          reveal: true,
          icon: Icons.rotate_right_rounded,
          title: '对齐甲面方向',
          instruction: '左右拖动「旋转」，让甲片对准指尖。',
          actionLabel: '角度已合适',
          onAction: () => setState(() => _fitCue = _FitCue.refit),
        );
      }
      return PracticeStep(
        flow: flow,
        id: 'fit-refit',
        number: 4,
        total: 6,
        target: _refitButton,
        reveal: true,
        icon: Icons.auto_fix_high_rounded,
        title: '按当前角度贴合',
        instruction: '点「重新贴合」，沿刚才的方向重新寻找甲缘。',
        actionLabel: '直接手动修边',
        onAction: () => _startManual(nail),
      );
    }
    if (_fitCue != _FitCue.finish) {
      return PracticeStep(
        flow: flow,
        id: 'fit-drag',
        number: 5,
        total: 6,
        target: _fitImage,
        focusRect: _practiceArea,
        motion: _photoTransform,
        icon: Icons.pan_tool_alt_rounded,
        title: '微调甲缘',
        instruction: '拖白点贴合甲缘，双指可放大查看。',
        actionLabel: '边缘已贴合',
        onAction: () => setState(() => _fitCue = _FitCue.finish),
      );
    }
    final label = _edgeReviewReason(nail) == null ? '完成' : '确认甲缘';
    return PracticeStep(
      flow: flow,
      id: 'fit-finish',
      number: 6,
      total: 6,
      target: _fitDone,
      reveal: true,
      title: '检查这片甲面',
      icon: Icons.check_rounded,
      instruction: '确认颜色没超出指甲，点「$label」回到试戴。',
    );
  }

  void _startManual(NailRegion nail) {
    setState(() {
      _refine = true;
      _fitCue = _FitCue.turn;
      _resetMaskEditing(nail);
    });
    if (_guidingFit) _focusSelected();
  }

  void _finishFitPractice() {
    if (!_guidingFit) return;
    GuideScope.of(context)?.complete(GuidePractice.nailFit);
    _resetPhotoZoom();
  }

  GuideTopic? _guideTopic(int count) {
    if (_saveBlocked || _original || _adding) return null;
    if (_adjust) {
      return _refine && _selectedNail != null
          ? GuideTopic.nailDetail
          : GuideTopic.nailEdges;
    }
    if (_comparing) return GuideTopic.nailPlans;
    if (_wearing) {
      return _tool == _EditorTool.finish
          ? GuideTopic.pressOnEffects
          : GuideTopic.pressOn;
    }
    if (count == 0) return GuideTopic.nailEdges;
    return switch (_tool) {
      _EditorTool.styles || _EditorTool.shape => GuideTopic.nailStyles,
      _EditorTool.sets => GuideTopic.nailSets,
      _EditorTool.finish => GuideTopic.nailEffects,
      _EditorTool.edges => GuideTopic.nailEdges,
    };
  }

  List<Widget> _historyButtons() => [
    IconButton(
      tooltip: '撤销',
      onPressed: _history.isEmpty || _editingLocked || _fitting
          ? null
          : () => _restore(),
      icon: const Icon(Icons.undo_rounded),
    ),
    IconButton(
      tooltip: '重做',
      onPressed: _redo.isEmpty || _editingLocked || _fitting
          ? null
          : () => _restore(redo: true),
      icon: const Icon(Icons.redo_rounded),
    ),
  ];

  void _openLarge() {
    if (_planBlocked || _comparing || _original) return;
    FocusScope.of(context).unfocus();
    _largeTransform.value = Matrix4.identity();
    setState(() {
      _large = true;
      _largeEdges = _adjust && _selected != null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _large) _focusSelected(initial: true);
    });
  }

  void _closeLarge() {
    setState(() {
      _large = false;
      _largeEdges = false;
      _originalPreviewPointer = null;
      _coatGestureScope = null;
    });
  }

  AppBar _largeBar() => AppBar(
    automaticallyImplyLeading: false,
    title: const FittedBox(
      fit: BoxFit.scaleDown,
      child: Text('大图试戴', style: TextStyle(fontSize: 18)),
    ),
    actions: [
      ..._historyButtons(),
      IconButton(
        tooltip: '查看全图',
        key: const ValueKey('reset-photo-view'),
        onPressed: _resetPhotoZoom,
        icon: const Icon(Icons.fit_screen_rounded),
      ),
      TextButton(
        key: const ValueKey('nail-large-done'),
        onPressed: _closeLarge,
        child: const Text('完成'),
      ),
    ],
  );

  // Keep the viewport size constant while changing fingers. A jump here
  // would displace the photo under a pinch or a precision adjustment.
  Widget _largeControls(BoxConstraints constraints) {
    final tip = _pressOn(_selected);
    final single = _selectedNail?.enabled == true;
    final enabled = !_planBlocked && !_original;
    final compact = constraints.maxWidth >= 600 && constraints.maxHeight < 450;
    final row = Row(
      children: [
        if (single)
          IconButton(
            tooltip: '聚焦当前甲片',
            key: const ValueKey('nail-large-focus'),
            onPressed: enabled ? _focusSelected : null,
            icon: const Icon(Icons.center_focus_strong_rounded, size: 22),
          ),
        Expanded(
          child: Text(
            tip != null
                ? '${tip.name}  ·  ${tip.fit.degrees.round()}°'
                : !single
                ? '点选甲片精修，双指缩放照片'
                : _largeEdges
                ? '拖动白点贴合甲缘'
                : '单指 · ${_currentStyle.name}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: single ? TextAlign.start : TextAlign.center,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        if (tip != null) ...[
          TextButton(
            key: const ValueKey('tip-flip'),
            onPressed: enabled
                ? () => _changePiece(
                    tip.change(fit: tip.fit.flip()),
                    record: true,
                  )
                : null,
            child: const Text('掉头'),
          ),
          IconButton(
            key: const ValueKey('tip-reset'),
            tooltip: '还原这片的尺寸、位置和角度',
            onPressed: enabled && tip.hasManualFit ? _resetTip : null,
            icon: const Icon(Icons.restart_alt, size: 21),
          ),
        ] else if (single && !_wearing)
          TextButton(
            key: const ValueKey('nail-large-contour'),
            onPressed: enabled
                ? () => setState(() => _largeEdges = !_largeEdges)
                : null,
            child: Text(_largeEdges ? '收起修边' : '修边'),
          ),
      ],
    );
    final Widget tuning = tip != null
        ? TipSizeSlider(
            fit: tip.fit,
            enabled: enabled,
            onStart: _remember,
            onFit: _setTipFit,
          )
        : _wearing
        ? const Center(child: Text('拖动空白处平移照片', style: TextStyle(fontSize: 13)))
        : _coatRow();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: SizedBox(
        height: compact ? 48 : 96,
        child: compact
            ? Row(
                children: [
                  Expanded(child: row),
                  Expanded(child: tuning),
                ],
              )
            : Column(
                children: [
                  Expanded(child: row),
                  Expanded(child: tuning),
                ],
              ),
      ),
    );
  }

  Widget _editor(int count, NailRenderer? renderer, List<int> pending) {
    final practice = _large ? null : _fitPractice(count);
    final singlePolish =
        !_all &&
        !_wearing &&
        !_original &&
        !_comparing &&
        (_large ? !_largeEdges : !_adjust && _tool != _EditorTool.sets);
    final selected = singlePolish ? _selectedNail : null;
    return Scaffold(
      appBar: _large
          ? _largeBar()
          : AppBar(
              leadingWidth: 44,
              centerTitle: false,
              titleSpacing: 0,
              title: _branchPicker(),
              actions: [
                ..._historyButtons(),
                PopupMenuButton<_ExportChoice>(
                  tooltip: '保存或导出',
                  enabled: !_saveBlocked,
                  icon: const Icon(Icons.ios_share_rounded),
                  onSelected: _save,
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: _ExportChoice.current,
                      child: Text(_comparing ? '保存右侧方案' : '保存到本机'),
                    ),
                    if (_plans.length > 1 &&
                        pending.isNotEmpty &&
                        (pending.length > 1 || pending.first != _activePlanId))
                      PopupMenuItem(
                        key: const ValueKey('nail-save-pending'),
                        value: _ExportChoice.pending,
                        child: Text('保存未存方案（${pending.length} 张）'),
                      ),
                    PopupMenuItem(
                      value: _ExportChoice.share,
                      child: Text(_comparing ? '导出右侧方案' : '导出'),
                    ),
                  ],
                ),
              ],
            ),
      body:
          AbsorbPointer(
            key: const ValueKey('editor-operation-lock'),
            absorbing: _editingLocked,
            child: SafeArea(
              top: false,
              child: _fitEditor(
                photo: Container(
                  margin: EdgeInsets.symmetric(horizontal: _large ? 0 : 10),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1ECEA),
                    borderRadius: BorderRadius.circular(_large ? 0 : 24),
                  ),
                  child: Stack(
                    key: _fitImage,
                    children: [
                      Positioned.fill(
                        child: LayoutBuilder(
                          builder: (context, box) {
                            _photoViewportSize = box.biggest;
                            final photoSize = Size(
                              widget.analysis.width.toDouble(),
                              widget.analysis.height.toDouble(),
                            );
                            final fitted = applyBoxFit(
                              BoxFit.contain,
                              photoSize,
                              box.biggest,
                            ).destination;
                            final photoOrigin = Offset(
                              (box.maxWidth - fitted.width) / 2,
                              (box.maxHeight - fitted.height) / 2,
                            );
                            final photoScale = photoSize.width / fitted.width;
                            final photoScene = renderer == null
                                ? Center(
                                    child: _loadError == null
                                        ? const CircularProgressIndicator()
                                        : Padding(
                                            padding: const EdgeInsets.all(24),
                                            child: Text(_loadError!),
                                          ),
                                  )
                                : NailScene(
                                    renderer: renderer,
                                    nails: _nails,
                                    styles: _styles,
                                    gloss: _gloss,
                                    shapes: _shapes.forNails(_nails),
                                    shapeLengths: _shapes.lengthsForNails(
                                      _nails,
                                    ),
                                    coatAmounts: _coatAmounts,
                                    lightDirection: _lightDirection,
                                    original: _original,
                                    outlines: !_large && _adjust && !_refine,
                                    selectedId: _selected,
                                  );
                            final frame = _editingTip && renderer != null
                                ? PressOnFrame(
                                    nail: _selectedNail!,
                                    style: _pressOn(_selected)!,
                                    renderer: renderer,
                                    view: _photoTransform,
                                    viewport: box.biggest,
                                    origin: photoOrigin,
                                    scale: 1 / photoScale,
                                    onChange: (style, first) {
                                      if (_editingTip) {
                                        _changePiece(style, record: first);
                                      }
                                    },
                                  )
                                : null;
                            final selection =
                                selected != null &&
                                    selected.enabled &&
                                    renderer != null
                                ? PolishSelectionFrame(
                                    nail: selected,
                                    shape: _shapes[selected.id],
                                    length: _shapes.lengthOf(selected.id),
                                    renderer: renderer,
                                    view: _photoTransform,
                                    origin: photoOrigin,
                                    scale: 1 / photoScale,
                                  )
                                : null;
                            return Stack(
                              fit: StackFit.expand,
                              children: [
                                PhotoViewport(
                                  controller: _photoTransform,
                                  overlay: frame ?? selection,
                                  pickOverlayDrag: frame?.pickDrag,
                                  enabled:
                                      renderer != null &&
                                      !_editingLocked &&
                                      !_fitting,
                                  interactionBounds: photoOrigin & fitted,
                                  onTap: (point) {
                                    if (_original ||
                                        frame?.onHandle(point) == true) {
                                      return;
                                    }
                                    _tapPhoto(
                                      (point - photoOrigin) * photoScale,
                                    );
                                  },
                                  onSceneDragStart: _remember,
                                  onSceneDrag:
                                      !_large &&
                                          _adjust &&
                                          !_refine &&
                                          _selected != null &&
                                          !_adding
                                      ? (delta) => _updateSelected(
                                          (n) => n.copyWith(
                                            center: Offset(
                                              (n.center.dx +
                                                      delta.dx * photoScale)
                                                  .clamp(0.0, photoSize.width),
                                              (n.center.dy +
                                                      delta.dy * photoScale)
                                                  .clamp(0.0, photoSize.height),
                                            ),
                                          ),
                                        )
                                      : null,
                                  child: photoScene,
                                ),
                                if (renderer != null &&
                                    _showContour &&
                                    !_original &&
                                    _selectedNail != null)
                                  _contourOverlay(_selectedNail!, box.biggest),
                              ],
                            );
                          },
                        ),
                      ),
                      if (_comparing && renderer != null)
                        Positioned.fill(
                          child: NailComparison(
                            original: renderer.photo,
                            transform: _photoTransform,
                            labels: {
                              0: '原图',
                              for (final e in _plans.entries)
                                e.key: e.value.name,
                            },
                            active: _activePlanId,
                            reference: _compareWith!,
                            onReference: (id) {
                              if (!_planBlocked &&
                                  _comparing &&
                                  id != _activePlanId &&
                                  (id == 0 || _plans.containsKey(id))) {
                                setState(() => _compareWith = id);
                              }
                            },
                            renderReference: _renderReference,
                            onError: () {
                              setState(() => _compareWith = 0);
                              _message('方案图片读取失败，已切换到原图。');
                            },
                          ),
                        ),
                      if (_saving)
                        const Positioned.fill(
                          child: ColoredBox(
                            color: Color(0x55000000),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      if (_original)
                        Positioned(top: 12, left: 12, child: _tag('原始照片')),
                      if (singlePolish &&
                          selected == null &&
                          count > 0 &&
                          !_large &&
                          _tool != _EditorTool.shape)
                        Positioned(
                          left: 12,
                          top: 10,
                          right: 100,
                          child: IgnorePointer(
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: _tag('轻点照片中的一片指甲'),
                            ),
                          ),
                        ),
                      if (!_comparing)
                        Positioned(
                          key: const ValueKey('hold-original-preview'),
                          bottom: 12,
                          right: 12,
                          child: Listener(
                            onPointerDown: _holdOriginalPreview,
                            onPointerUp: _releaseOriginalPreview,
                            onPointerCancel: _releaseOriginalPreview,
                            child: Semantics(
                              label: '按住查看原图',
                              button: true,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .93),
                                  borderRadius: BorderRadius.circular(24),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.compare_rounded, size: 17),
                                    SizedBox(width: 6),
                                    Text('按住看原图'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_fitting && !_adding)
                        Positioned(
                          left: 12,
                          bottom: 64,
                          child: _tag('正在重新贴合甲面…'),
                        ),
                      if (!_large)
                        Positioned(
                          right: 8,
                          top: _comparing ? null : 6,
                          bottom: _comparing ? 6 : null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!_comparing && !_adding && !_typing)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: TextButton.icon(
                                    key: const ValueKey('nail-large-view'),
                                    style: TextButton.styleFrom(
                                      backgroundColor: Colors.white.withValues(
                                        alpha: .95,
                                      ),
                                      foregroundColor: const Color(0xff803e50),
                                      minimumSize: const Size(68, 40),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                    ),
                                    onPressed: _planBlocked || _original
                                        ? null
                                        : _openLarge,
                                    icon: const Icon(
                                      Icons.open_in_full_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('大图'),
                                  ),
                                ),
                              if (_adjust && _refine) ...[
                                IconButton.filledTonal(
                                  tooltip: '放大修边',
                                  onPressed: _focusSelected,
                                  icon: const Icon(Icons.zoom_in_rounded),
                                ),
                                const SizedBox(width: 4),
                              ],
                              IconButton.filledTonal(
                                tooltip: '查看全图',
                                key: const ValueKey('reset-photo-view'),
                                onPressed: _resetPhotoZoom,
                                icon: const Icon(Icons.fit_screen_rounded),
                              ),
                            ],
                          ),
                        ),
                      if (_adding)
                        Positioned(
                          left: 12,
                          bottom: 64,
                          right: 12,
                          child: _tag(
                            _fitting ? '正在贴合附近甲面…' : '点一下漏掉的指甲中心，再拖点修边',
                          ),
                        ),
                    ],
                  ),
                ),
                plans: NailPlanRail(
                  trailing: _adjust
                      ? null
                      : TextButton(
                          key: const ValueKey('compare-toggle'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          onPressed: count == 0 || _planBlocked || _original
                              ? null
                              : _toggleComparison,
                          child: SizedBox(
                            width: 60,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _comparing ? '完成对比' : '滑动对比',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                  swatches: {
                    for (final e in _plans.entries)
                      e.key:
                          (e.key == _activePlanId
                                  ? _styles
                                  : e.value.look.styles)
                              .entries
                              .where(
                                (item) => _nails.any(
                                  (n) => n.enabled && n.id == item.key,
                                ),
                              )
                              .map((e) => e.value.color)
                              .toSet()
                              .take(3)
                              .toList(),
                  },
                  plans: {
                    for (final entry in _plans.entries)
                      entry.key: entry.value.name,
                  },
                  activeId: _activePlanId,
                  enabled: !_planBlocked && count > 0,
                  onAdd: _addPlan,
                  onSelect: _switchPlan,
                  onRename: _renamePlan,
                  onDelete: _plans.length > 1 ? _deletePlan : null,
                ),
                tools: _large ? const SizedBox.shrink() : _toolPanel(count),
              ),
            ),
          ).withFirstUseTip(
            _large ? null : _guideTopic(count),
            top: 58,
            practice: practice,
          ),
    );
  }

  // Scaffold consumes the IME insets below its body. Read them here to keep
  // the preview and search field visible while typing, even on small phones.
  bool get _typing =>
      _tool == _EditorTool.styles &&
      MediaQuery.viewInsetsOf(context).bottom > 0;

  Widget _fitEditor({
    required Widget photo,
    required Widget plans,
    required Widget tools,
  }) => LayoutBuilder(
    builder: (context, constraints) {
      if (_large) {
        return Column(
          children: [
            Expanded(child: photo),
            _largeControls(constraints),
          ],
        );
      }
      final scroll = SingleChildScrollView(
        key: const ValueKey('editor-compact-scroll'),
        controller: _toolsScroll,
        padding: const EdgeInsets.only(bottom: 6),
        child: tools,
      );
      final tabs = _toolBar();
      final typing = _typing;
      final landscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      if ((!typing || landscape) &&
          constraints.maxHeight < 450 &&
          constraints.maxWidth > constraints.maxHeight * 1.4) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 6, child: photo),
            Expanded(
              flex: 5,
              child: Column(
                children: [
                  if (!typing) plans,
                  if (!typing) tabs,
                  Expanded(child: scroll),
                ],
              ),
            ),
          ],
        );
      }
      return Column(
        children: [
          Expanded(child: photo),
          if (!typing) plans,
          if (!typing) tabs,
          SizedBox(
            height: typing
                ? math.min(150, constraints.maxHeight * .64)
                : math.min(208, constraints.maxHeight * .36),
            child: scroll,
          ),
        ],
      );
    },
  );

  void _setTool(_EditorTool tool) {
    if (_tool == tool || _editingLocked || _fitting) return;
    if (_wearing && tool != _EditorTool.sets && tool != _EditorTool.finish) {
      return;
    }
    setState(() {
      if (tool == _EditorTool.edges) _compareWith = null;
      _tool = tool;
      _fitCue = _FitCue.turn;
      _adding = false;
      _refine = false;
      _coatGestureScope = null;
    });
    _resetToolsScroll();
  }

  void _resetToolsScroll() {
    if (_toolsScroll.hasClients) _toolsScroll.jumpTo(0);
  }

  Widget _branchPicker() => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 178),
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        color: const Color(0xfff2e7e8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final wear in [false, true])
              Expanded(
                child: Semantics(
                  selected: wear == _wearing,
                  child: TextButton(
                    key: ValueKey(
                      wear ? 'nail-tool-pressOn' : 'nail-tool-styles',
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      minimumSize: const Size(0, 38),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: const StadiumBorder(),
                      backgroundColor: wear == _wearing
                          ? const Color(0xff863e51)
                          : Colors.transparent,
                      foregroundColor: wear == _wearing
                          ? Colors.white
                          : const Color(0xff664b52),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: _saveBlocked || _original
                        ? null
                        : () => _switchBranch(wear),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(wear ? '穿戴甲' : '款式', maxLines: 1),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _toolBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
    child: Row(
      children: [
        for (final (tool, name, tooltip) in [
          if (!_wearing) (_EditorTool.styles, '选款', '选择款式'),
          (_EditorTool.sets, '套系', _wearing ? '穿戴甲套系与微调' : '整手搭配'),
          if (!_wearing) (_EditorTool.shape, '甲型', '选择甲片外形'),
          (_EditorTool.finish, '效果', '调整效果'),
          if (!_wearing) (_EditorTool.edges, '甲缘', '微调甲面'),
        ])
          Expanded(
            child: Tooltip(
              key: tool == _EditorTool.edges ? _edgeTab : null,
              message: tooltip,
              child: Semantics(
                selected: tool == _tool,
                child: TextButton(
                  key: ValueKey(
                    tool == _EditorTool.styles
                        ? 'nail-tool-choose'
                        : 'nail-tool-${tool.name}',
                  ),
                  onPressed: _fitting ? null : () => _setTool(tool),
                  style: TextButton.styleFrom(
                    textStyle: TextStyle(
                      fontWeight: tool == _tool
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 15,
                    ),
                    foregroundColor: tool == _tool
                        ? const Color(0xFF803E50)
                        : const Color(0xFF746568),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    backgroundColor: tool == _tool
                        ? const Color(0xFFF6E4E7)
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    minimumSize: const Size(0, 42),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(name, maxLines: 1),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _toolPanel(int count) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (count == 0 || (!_wearing && widget.analysis.notice != null))
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            _wearing
                ? '还没有识别到指甲，先切到「款式」补选，再回来试戴。'
                : count == 0
                ? '可在「甲缘」里点「补选」，添加漏掉的指甲。'
                : widget.analysis.notice!,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (_tool == _EditorTool.finish)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              if (_wearing)
                const Expanded(
                  child: Text(
                    '整手光效',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                )
              else ...[
                _scopeControls(),
                const Spacer(),
              ],
              TextButton(
                key: const ValueKey('reset-nail-finish'),
                onPressed:
                    _planBlocked ||
                        count == 0 ||
                        (!_wearing && !_canEditPolishScope)
                    ? null
                    : _resetFinish,
                child: const Text('恢复默认'),
              ),
            ],
          ),
        ),
      switch (_tool) {
        _EditorTool.styles => _stylePanel(),
        _EditorTool.sets when _wearing => PressOnBrowser(
          scanned: _scanned,
          onAdd: _scanKit,
          onDelete: _forgetKit,
          hand:
              _pressOn(_selected)?.hand ??
              _styles.values.whereType<PressOnStyle>().firstOrNull?.hand ??
              TipHand.left,
          onHand: _switchTipHand,
          kit:
              _pressOn(_selected)?.kit ??
              _styles.values.whereType<PressOnStyle>().firstOrNull?.kit,
          browsing: _browsing,
          onBrowse: (kit) => setState(() => _browsing = kit),
          onReset: _resetTip,
          single: _selectedNail?.enabled == true,
          selected: _pressOn(_selected),
          enabled: count > 0 && !_planBlocked && !_original,
          onKit: _applyKit,
          onReverse: _reversePieces,
          onPiece: (style) =>
              _changePiece(style.replacing(_pressOn(_selected)), record: true),
          onFinish: () => setState(() {
            _browsing = null;
            _selected = null;
            _all = true;
          }),
          onStart: _remember,
          onFit: _setTipFit,
        ),
        _EditorTool.sets => NailSetBrowser(
          styles: [
            for (final n in _nails)
              if (n.enabled) _styles[n.id] ?? _currentStyle,
          ],
          enabled: count > 0 && !_planBlocked,
          onApply: (set) => _applyArrangement(set.arrange(_nails)),
          onShift: _shiftArrangement,
        ),
        _EditorTool.shape when count == 0 => const SizedBox.shrink(),
        _EditorTool.shape => PolishShapePicker(
          active: _activeShape,
          length: _activeLength,
          onLengthNudge: _nudgeMixedLengths,
          onLengthStart: _beginLength,
          onLengthEnd: () => _lengthScope = null,
          onLengthChanged: _canEditPolishScope && !_planBlocked && !_original
              ? _changeLength
              : null,
          single: !_all,
          scope: _scopeControls(),
          onSelected: _canEditPolishScope && !_planBlocked && !_original
              ? _selectShape
              : null,
        ),
        _EditorTool.finish => _finishPanel(),
        _EditorTool.edges => _edgeTools(),
      },
    ],
  );

  void _resetFinish() {
    _remember();
    setState(() {
      if (!_wearing && _all) {
        _handCoatAmount = defaultNailCoatAmount;
        _coatAmounts = {};
      } else if (!_wearing && _selected != null) {
        final id = _selected!;
        _coatAmounts = {..._coatAmounts, id: defaultNailCoatAmount};
      }
      _gloss = .65;
      _lightDirection = defaultNailLightDirection;
    });
  }

  Widget _scopeControls() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final all in [true, false])
        ChoiceChip(
          label: Text(all ? '整手' : '单指'),
          selected: _all == all,
          onSelected: (_) {
            setState(() {
              _all = all;
              if (all) _selected = null;
            });
          },
          showCheckmark: false,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          labelPadding: const EdgeInsets.symmetric(horizontal: 10),
          visualDensity: VisualDensity.compact,
          side: BorderSide.none,
          labelStyle: TextStyle(
            fontSize: 12,
            color: _all == all ? Colors.white : const Color(0xFF625359),
          ),
          selectedColor: Theme.of(context).colorScheme.primary,
          backgroundColor: Colors.transparent,
        ),
    ],
  );

  Widget _edgeTools() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (_shapes.forNails(_nails).isNotEmpty)
              Expanded(
                child: Text(
                  '只调整真实甲缘，保留甲型和延长',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            TextButton.icon(
              key: _addNail,
              onPressed: _renderer == null
                  ? null
                  : () => setState(() {
                      _adding = !_adding;
                      _fitGeneration++;
                      _fitting = false;
                      _refine = false;
                    }),
              icon: Icon(_adding ? Icons.close : Icons.add_circle_outline),
              label: Text(_adding ? '取消补选' : '补选'),
            ),
          ],
        ),
      ),
      _adjustmentPanel(),
    ],
  );

  Widget _tag(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .94),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Color(0xFF51414A)),
    ),
  );

  Widget _stylePanel() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_styleLoading) const LinearProgressIndicator(minHeight: 2),
      InlineStyleBrowser(
        keyboardOpen: _typing,
        scope: _scopeControls(),
        selectedStyle: _currentStyle,
        customStyles: _customStyles,
        favorites: widget.favorites,
        enabled: _renderer != null && !_editingLocked && !_fitting,
        onSelected: _chooseStyle,
        onCreateDiy: () => _openDiy(),
        onEditDiy: (style) => _openDiy(style),
        onDeleteDiy: _deleteDiy,
      ),
    ],
  );

  Widget _coatRow() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      children: [
        const Text('薄涂', style: TextStyle(fontSize: 12)),
        Expanded(
          child: Semantics(
            label: '涂层厚薄',
            child: Slider(
              key: const ValueKey('nail-coat-amount'),
              max: 2,
              value: _activeCoatAmount,
              onChangeStart: (_) {
                _coatGestureScope = (_all, _selected);
                _coatUndoRecorded = false;
              },
              onChangeEnd: (_) => _coatGestureScope = null,
              onChanged: _canEditPolishScope ? _changeCoatAmount : null,
            ),
          ),
        ),
        SizedBox(
          width: 60,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              '厚涂 ${(_activeCoatAmount * 100).round()}%',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _finishPanel() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (!_wearing) _coatRow(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            const Text('光泽', style: TextStyle(fontSize: 12)),
            Expanded(
              child: Slider(
                key: const ValueKey('nail-gloss'),
                value: _gloss,
                onChangeStart: (_) => _remember(),
                onChanged: (value) {
                  if (_editingLocked || _fitting) return;
                  setState(() => _gloss = value);
                },
              ),
            ),
            SizedBox(
              width: 60,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '亮面 ${(_gloss * 100).round()}%',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Row(
          children: [
            const Text('灯光', style: TextStyle(fontSize: 12)),
            Expanded(
              child: Slider(
                key: const ValueKey('light-direction'),
                min: -math.pi,
                max: math.pi,
                value: _lightDirection,
                label: _lightDirectionLabel,
                onChangeStart: (_) => _remember(),
                onChanged: _renderer == null || _editingLocked || _fitting
                    ? null
                    : (value) => setState(() => _lightDirection = value),
              ),
            ),
            Semantics(
              label: '灯光来自$_lightDirectionLabel方',
              child: SizedBox(
                width: 60,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Transform.rotate(
                      angle: _lightDirection + math.pi / 2,
                      child: const Icon(Icons.north_rounded, size: 18),
                    ),
                    Flexible(
                      child: Text(
                        _lightDirectionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  String get _lightDirectionLabel {
    const labels = ['右', '右下', '下', '左下', '左', '左上', '上', '右上'];
    final index = (_lightDirection / (math.pi / 4)).round() % 8;
    return labels[index];
  }

  void _resetPhotoZoom() {
    _photoTransform.value = Matrix4.identity();
  }

  void _focusSelected({bool initial = false}) {
    if (_editingLocked || _fitting) return;
    final selected = _selectedNail;
    // Zoom around the whole visible plate, including a simulated free edge.
    NailRegion visibleArea(NailRegion n) {
      final tip = _pressOn(n.id);
      if (tip != null) return _renderer!.placedTip(n, tip);
      final profile = _renderer?.profileFor(
        n,
        _shapes[n.id],
        length: _shapes.lengthOf(n.id),
      );
      if (profile == null) return n;
      final extra = math.max(0.0, profile.growth - profile.bed.top) * n.height;
      final direction = Offset(math.sin(n.angle), -math.cos(n.angle));
      return n.copyWith(
        center: n.center + direction * (extra / 2),
        height: n.height + extra,
      );
    }

    final nail = selected == null ? null : visibleArea(selected);
    final viewport = _photoViewportSize;
    if (viewport == null || viewport.shortestSide <= 0) return;
    final natural = Size(
      widget.analysis.width.toDouble(),
      widget.analysis.height.toDouble(),
    );
    final fitted = applyBoxFit(BoxFit.contain, natural, viewport).destination;
    final scale = fitted.width / natural.width;
    final origin = Offset(
      (viewport.width - fitted.width) / 2,
      (viewport.height - fitted.height) / 2,
    );
    final Offset target;
    final double zoom;
    final current = initial ? _normalTransform.value : _photoTransform.value;
    final rotation = math.atan2(current.entry(1, 0), current.entry(0, 0));
    if (nail == null) {
      if (!initial) return;
      // Frame all visible nails on first opening, including long extensions.
      Rect? area;
      final orientation = Matrix4.rotationZ(rotation);
      for (final n in _nails.where((n) => n.enabled)) {
        final region = visibleArea(n);
        final box = Rect.fromCircle(
          center: MatrixUtils.transformPoint(
            orientation,
            origin + region.center * scale,
          ),
          radius: math.max(region.width, region.height) * scale * .62,
        );
        area = area?.expandToInclude(box) ?? box;
      }
      if (area == null || area.isEmpty) return;
      target = MatrixUtils.transformPoint(
        Matrix4.rotationZ(-rotation),
        area.center,
      );
      zoom =
          (.84 *
                  math.min(
                    viewport.width / area.width,
                    viewport.height / area.height,
                  ))
              .clamp(1.0, 2.5);
    } else {
      target = origin + nail.center * scale;
      zoom =
          (viewport.shortestSide /
                  (math.max(nail.width, nail.height) * scale * 1.7))
              .clamp(_large ? .8 : 1.5, 7.0);
    }
    _photoTransform.value = Matrix4.identity()
      ..translateByDouble(viewport.width / 2, viewport.height / 2, 0, 1)
      ..rotateZ(rotation)
      ..scaleByDouble(zoom, zoom, 1, 1)
      ..translateByDouble(-target.dx, -target.dy, 0, 1);
  }

  Widget _contourOverlay(NailRegion nail, Size viewport) {
    final natural = Size(
      widget.analysis.width.toDouble(),
      widget.analysis.height.toDouble(),
    );
    final fitted = applyBoxFit(BoxFit.contain, natural, viewport).destination;
    final scale = fitted.width / natural.width;
    final origin = Offset(
      (viewport.width - fitted.width) / 2,
      (viewport.height - fitted.height) / 2,
    );
    Offset toViewport(Offset uv) {
      final local = Offset(
        (uv.dx - .5) * nail.width,
        (uv.dy - .5) * nail.height,
      );
      final c = math.cos(nail.angle), s = math.sin(nail.angle);
      return origin +
          (nail.center +
                  Offset(
                    c * local.dx - s * local.dy,
                    s * local.dx + c * local.dy,
                  )) *
              scale;
    }

    final points = _contourPoints.map(toViewport).toList();
    // The handles edit the shape. Trace the actual painted edge for the
    // guide, including concavities between handles. Keep it across zooms.
    final outline = Path()..fillType = PathFillType.evenOdd;
    for (final path in _edgePaths) {
      outline.addPolygon([
        for (final p in path)
          toViewport(Offset(p.dx / nail.maskWidth, p.dy / nail.maskHeight)),
      ], true);
    }
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 6)),
      child: ValueListenableBuilder<Matrix4>(
        valueListenable: _photoTransform,
        builder: (context, transform, _) {
          const hitSize = 24.0;
          final displayed = points
              .map((p) => MatrixUtils.transformPoint(transform, p))
              .toList();
          return Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: CustomPaint(
                  painter: _ContourPainter(
                    outline.transform(transform.storage),
                  ),
                ),
              ),
              for (var i = 0; i < points.length; i++)
                Positioned(
                  left: displayed[i].dx - hitSize / 2,
                  top: displayed[i].dy - hitSize / 2,
                  child: GestureDetector(
                    key: ValueKey('contour-point-$i'),
                    onTapUp: (details) {
                      // A handle can overlap another nail when zoomed out.
                      // A tap selects the visible nail, only a drag edits.
                      final hit =
                          displayed[i] +
                          details.localPosition -
                          const Offset(hitSize / 2, hitSize / 2);
                      final point =
                          (_photoTransform.toScene(hit) - origin) / scale;
                      if (_nails.any(
                        (n) =>
                            n.enabled &&
                            n.id != nail.id &&
                            (n.covers(point) ||
                                _renderer!.hitsShape(
                                  n,
                                  _shapes[n.id],
                                  point,
                                  length: _shapes.lengthOf(n.id),
                                )),
                      )) {
                        _tapPhoto(point);
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (_) {
                      if (_editingLocked || _fitting) return;
                      _movedHandle = false;
                      _remember();
                      final current = _selectedNail;
                      if (current != null) {
                        _maskBase = current;
                        _edgeExpansion = 0;
                      }
                    },
                    onPanUpdate: (details) {
                      if (_editingLocked || _fitting) return;
                      final c = math.cos(nail.angle), s = math.sin(nail.angle);
                      // A view rotation changes the direction as well as the
                      // length of a screen drag. Invert the entire view matrix.
                      final inverse = Matrix4.inverted(transform);
                      final delta =
                          (MatrixUtils.transformPoint(inverse, details.delta) -
                              MatrixUtils.transformPoint(
                                inverse,
                                Offset.zero,
                              )) /
                          scale;
                      final local = Offset(
                        c * delta.dx + s * delta.dy,
                        -s * delta.dx + c * delta.dy,
                      );
                      final nextPoints = List<Offset>.of(_contourPoints);
                      final next =
                          nextPoints[i] +
                          Offset(local.dx / nail.width, local.dy / nail.height);
                      nextPoints[i] = Offset(
                        next.dx.clamp(.005, .995),
                        next.dy.clamp(.005, .995),
                      );
                      if (nextPoints[i] != _contourPoints[i]) {
                        _movedHandle = true;
                      }
                      setState(() {
                        _contourPoints = nextPoints;
                        _edgeExpansion = 0;
                      });
                      final updated = applyContour(
                        _maskBase ?? nail,
                        nextPoints,
                        feather: _edgeFeather,
                      );
                      _maskBase = updated;
                      unawaited(_replaceMask(updated));
                    },
                    onPanEnd: (_) {
                      if (_movedHandle && _guidingFit) {
                        setState(() => _fitCue = _FitCue.finish);
                      }
                    },
                    child: Container(
                      width: hitSize,
                      height: hitSize,
                      alignment: Alignment.center,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFFFF),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF7A3F4E),
                            width: 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x5534222B), blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _adjustmentPanel() {
    final nail = _selectedNail;
    if (nail == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        child: Column(
          children: [
            const Text('点选一片甲面后，可拖动位置并调整大小与方向。'),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _setTool(_EditorTool.styles),
              child: const Text('返回款式'),
            ),
          ],
        ),
      );
    }
    final review = _refine ? _edgeReviewReason(nail) : null;
    final maxSize = math
        .max(widget.analysis.width, widget.analysis.height)
        .toDouble();
    Widget slider(
      String label,
      double value,
      double min,
      double max,
      void Function(double) change,
    ) => Row(
      key: label == '旋转' ? _turnSlider : null,
      children: [
        SizedBox(
          width: 62,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
        ),
        Expanded(
          child: Slider(
            key: ValueKey('nail-adjust-$label'),
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChangeStart: (start) {
              if (label == '旋转') _turnStart = start;
              _remember();
            },
            onChangeEnd: (end) {
              if (label == '旋转' && _turnStart != end && _guidingFit) {
                setState(() => _fitCue = _FitCue.refit);
              }
            },
            onChanged: (value) {
              if (_editingLocked || _fitting) return;
              change(value);
            },
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  nail.isManual ? '补选甲面 · 可按真实甲缘修边' : '微调甲面',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  _remember();
                  _fitGeneration++;
                  _maskGeneration++;
                  setState(() {
                    _nails = _nails.where((n) => n.id != nail.id).toList();
                    _styles = Map.of(_styles)..remove(nail.id);
                    _coatAmounts = Map.of(_coatAmounts)..remove(nail.id);
                    _confirmedEdges = Set.of(_confirmedEdges)..remove(nail.id);
                    _selected = null;
                    _fitting = false;
                    _refine = false;
                    _resetMaskEditing(null);
                  });
                },
                child: const Text('删除'),
              ),
              KeyedSubtree(
                key: _fitDone,
                child: review != null
                    ? TextButton(
                        key: const ValueKey('nail-edge-confirm'),
                        onPressed: _fitting ? null : () => _confirmEdge(nail),
                        child: const Text('确认甲缘'),
                      )
                    : TextButton(
                        onPressed: () {
                          _finishFitPractice();
                          setState(() {
                            _tool = _EditorTool.styles;
                            _adding = false;
                            _refine = false;
                            _fitGeneration++;
                            _fitting = false;
                          });
                          _resetToolsScroll();
                        },
                        child: const Text('完成'),
                      ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(
                label: const Text('位置大小', style: TextStyle(fontSize: 11)),
                selected: !_refine,
                onSelected: (_) => setState(() {
                  _refine = false;
                  _fitCue = _FitCue.turn;
                }),
                visualDensity: VisualDensity.compact,
              ),
              KeyedSubtree(
                key: _manualTab,
                child: ChoiceChip(
                  key: const ValueKey('refine-nail-contour'),
                  label: const Text('修边贴合', style: TextStyle(fontSize: 11)),
                  selected: _refine,
                  onSelected: (_) => _startManual(nail),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              KeyedSubtree(
                key: _refitButton,
                child: TextButton.icon(
                  key: const ValueKey('refit-nail'),
                  onPressed: _fitting ? null : _refitSelected,
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                  label: Text(
                    _fitting ? '贴合中' : '重新贴合',
                    style: const TextStyle(fontSize: 11),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
          if (_refine) ...[
            if (review != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '建议检查 · ${review.label}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF986116),
                  ),
                ),
              ),
            slider('扩边', _edgeExpansion, -3, 3, (value) {
              setState(() => _edgeExpansion = value);
              _tuneEdge();
            }),
            slider('柔边', _edgeFeather, .3, 3, (value) {
              setState(() => _edgeFeather = value);
              _tuneEdge();
            }),
            const Padding(
              padding: EdgeInsets.only(bottom: 7),
              child: Text(
                '点击放大修边，可拖动8个控制点；双指缩放查看细节',
                style: TextStyle(fontSize: 11, color: Color(0xFF907883)),
              ),
            ),
          ] else ...[
            slider(
              '宽度',
              nail.width,
              5,
              maxSize * .45,
              (value) => _updateSelected((n) => n.copyWith(width: value)),
            ),
            slider(
              '甲面长度',
              nail.height,
              5,
              maxSize * .5,
              (value) => _updateSelected((n) => n.copyWith(height: value)),
            ),
            slider(
              '旋转',
              nail.angle,
              -math.pi,
              math.pi,
              (value) => _updateSelected((n) => n.copyWith(angle: value)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContourPainter extends CustomPainter {
  _ContourPainter(this.path);
  final Path path;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(path, Paint()..color = const Color(0x228B4D64));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFAF5F7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) =>
      path != oldDelegate.path;
}
