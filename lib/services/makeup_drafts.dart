import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import 'makeup_recipes.dart';
import 'photo_makeup.dart';

typedef MakeupTake = (MakeupDesign, MakeupRecipe?);

/// Store the viewed point in the source photo, not a screen-size-dependent
/// matrix. This is only for the editor. Rendering and export always use the
/// full, unrotated photo.
class DraftFrame {
  const DraftFrame._(this.x, this.y, this.scale, this.angle);
  final double x, y, scale, angle;

  static Rect _rect(Size size, double aspect) => Alignment.center.inscribe(
    applyBoxFit(BoxFit.contain, Size(aspect, 1), size).destination,
    Offset.zero & size,
  );

  static DraftFrame? capture(
    TransformationController view,
    Size size,
    double aspect,
  ) {
    if (size.isEmpty || view.value.isIdentity()) return null;
    final rect = _rect(size, aspect);
    final p = view.toScene(size.center(Offset.zero));
    final a = view.value.entry(0, 0), b = view.value.entry(1, 0);
    if (!p.isFinite || !a.isFinite || !b.isFinite) return null;
    return DraftFrame._(
      ((p.dx - rect.left) / rect.width).clamp(0, 1),
      ((p.dy - rect.top) / rect.height).clamp(0, 1),
      math.sqrt(a * a + b * b).clamp(.65, 7),
      math.atan2(b, a),
    );
  }

  Matrix4 restore(Size size, double aspect) {
    if (size.isEmpty) return Matrix4.identity();
    final r = _rect(size, aspect);
    return Matrix4.identity()
      ..translateByDouble(size.width / 2, size.height / 2, 0, 1)
      ..rotateZ(angle)
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-r.left - r.width * x, -r.top - r.height * y, 0, 1);
  }

  static DraftFrame? _read(Object? raw) => switch (raw) {
    [num x, num y, num scale, num angle]
        when x >= 0 &&
            x <= 1 &&
            y >= 0 &&
            y <= 1 &&
            scale >= .65 &&
            scale <= 7 &&
            angle.abs() <= math.pi =>
      DraftFrame._(
        x.toDouble(),
        y.toDouble(),
        scale.toDouble(),
        angle.toDouble(),
      ),
    _ => null,
  };
}

/// A and B share one clean source image. A recipe is a separate, reusable
/// object. The base strengths must survive resuming even with every slider at 0.
class MakeupSession {
  const MakeupSession(
    this.first, {
    this.second,
    this.useSecond = false,
    this.frame,
  }) : assert(!useSecond || second != null);
  final MakeupTake first;
  final MakeupTake? second;
  final bool useSecond;
  final DraftFrame? frame;
  MakeupTake get current => useSecond ? second! : first;

  static Map<String, Object> _write(MakeupTake take) => {
    'layers': MakeupRecipe.draftLayers(take.$1),
    'edits': take.$1.manualEdits,
    if (take.$2 case final recipe?) ...{
      'base': MakeupRecipe.draftLayers(recipe.design),
      if (recipe.preset != null) 'look': recipe.preset!.name,
    },
  };

  Map<String, Object> toJson() => {
    'version': 1,
    'a': _write(first),
    if (second case final other?) 'b': _write(other),
    'useB': useSecond,
    if (frame case final view?)
      'view': [view.x, view.y, view.scale, view.angle],
  };

  static MakeupTake _read(Object? data) {
    if (data case {'layers': Map layers, 'edits': Map edits}) {
      final design = MakeupRecipe.readDraftLayers(
        layers,
      ).withManualEdits(edits);
      final look = MakeupLook.values
          .where((l) => l.name == data['look'])
          .firstOrNull;
      if (look != null) return (design, MakeupRecipe.builtIn(look));
      final base = data['base'];
      // Keep the strength reference even at 0%, unless its only pigments
      // were retired. In that case the source photo is still editable.
      final mix = base is Map ? MakeupRecipe.readDraftLayers(base) : design;
      return (design, mix.hasPigment ? MakeupRecipe.mix(mix) : null);
    }
    throw const FormatException('草稿格式不完整');
  }

  factory MakeupSession.fromJson(Object? json) {
    if (json case {'version': 1, 'a': Map a, 'useB': bool second}) {
      final b = json['b'];
      if (b != null || !second) {
        return MakeupSession(
          _read(a),
          second: b == null ? null : _read(b),
          useSecond: second,
          frame: DraftFrame._read(json['view']),
        );
      }
    }
    throw const FormatException('无法读取这个版本的草稿');
  }
}

class MakeupDraft {
  const MakeupDraft._(this._folder, this.updated, this.session);
  final Directory _folder;
  final DateTime updated;
  final MakeupSession? session;
  String get id => _folder.uri.pathSegments.where((p) => p.isNotEmpty).last;
  File get source => File('${_folder.path}/source.png');
}

/// Only an explicit save writes to this store. First publish a whole folder,
/// then atomically replace only the small edit file on later saves. A crash
/// can never pair the wrong person's photo with an existing set of edits.
class MakeupDrafts extends ChangeNotifier {
  MakeupDrafts({this.root});
  static final local = MakeupDrafts();
  final Directory? root;
  List<MakeupDraft> items = const [];
  bool failed = false;
  Future<void> _tail = Future.value();
  static final _valid = RegExp(r'^draft_[0-9]{16}$');

  Future<Directory?> _directory() async {
    if (root != null) return root;
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    final dir = await const MethodChannel(
      'offline_nail/app_info',
    ).invokeMethod<String>('getDraftDirectory');
    if (dir == null || dir.isEmpty) throw const FileSystemException();
    return Directory(dir);
  }

  Future<T> _queue<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> load() => _queue(() async {
    try {
      final dir = await _directory();
      final drafts = <MakeupDraft>[];
      if (dir != null && await dir.exists()) {
        await for (final folder in dir.list(followLinks: false)) {
          if (folder is! Directory) continue;
          final id = folder.uri.pathSegments.where((p) => p.isNotEmpty).last;
          if (RegExp(r'^\.new_[0-9]{16}$').hasMatch(id)) {
            // Interrupted first save in the app's private staging directory.
            await folder.delete(recursive: true);
            continue;
          }
          if (!_valid.hasMatch(id)) continue;
          final meta = File('${folder.path}/session.json');
          final source = File('${folder.path}/source.png');
          MakeupSession? session;
          var date = DateTime.fromMicrosecondsSinceEpoch(
            int.parse(id.substring(6)),
          );
          try {
            if (await _regular(meta) &&
                await _regular(source) &&
                await meta.length() <= 256 * 1024 &&
                await source.length() > 0) {
              date = await meta.lastModified();
              session = MakeupSession.fromJson(
                jsonDecode(await meta.readAsString()),
              );
            }
          } on FormatException {
            // Leave a damaged entry removable without losing the other drafts.
          } on FileSystemException {
            // A missing or inaccessible file must not hide the other entries.
          }
          drafts.add(MakeupDraft._(folder, date, session));
        }
      }
      drafts.sort((a, b) => b.updated.compareTo(a.updated));
      items = List.unmodifiable(drafts);
      failed = false;
    } on Exception {
      failed = true;
    }
    notifyListeners();
  });

  static Future<bool> _regular(File f) async =>
      await FileSystemEntity.type(f.path, followLinks: false) ==
      FileSystemEntityType.file;

  static Future<void> _check(Directory folder) async {
    if (await FileSystemEntity.type(folder.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const FileSystemException('无效草稿目录');
    }
  }

  Future<MakeupDraft> save(
    MakeupSession session,
    ui.Image image, {
    MakeupDraft? updating,
  }) => _queue(() async {
    final root = await _directory();
    if (root == null) throw const FileSystemException();
    await root.create(recursive: true);
    await _check(root);
    final now = DateTime.now();
    final stamp = now.microsecondsSinceEpoch;
    final folder = Directory('${root.path}/${updating?.id ?? 'draft_$stamp'}');
    final json = jsonEncode(session.toJson());
    if (updating == null) {
      final temp = Directory('${root.path}/.new_$stamp');
      await temp.create();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw const FileSystemException();
        await File(
          '${temp.path}/source.png',
        ).writeAsBytes(Uint8List.sublistView(data), flush: true);
        await File(
          '${temp.path}/session.json',
        ).writeAsString(json, flush: true);
        await temp.rename(folder.path);
      } finally {
        if (await temp.exists()) await temp.delete(recursive: true);
      }
    } else {
      if (!items.contains(updating) || updating._folder.path != folder.path) {
        throw const FileSystemException('草稿已变更');
      }
      await _check(folder);
      if (!await _regular(updating.source)) throw const FileSystemException();
      final staging = File('${folder.path}/session_$stamp.tmp');
      try {
        await staging.writeAsString(json, flush: true);
        await staging.rename('${folder.path}/session.json');
      } finally {
        if (await staging.exists()) await staging.delete();
      }
    }
    final draft = MakeupDraft._(folder, now, session);
    items = List.unmodifiable([draft, ...items.where((d) => d.id != draft.id)]);
    failed = false;
    notifyListeners();
    return draft;
  });

  Future<void> remove(MakeupDraft draft) => _queue(() async {
    if (!items.contains(draft) || !_valid.hasMatch(draft.id)) return;
    await _check(draft._folder);
    await draft._folder.delete(recursive: true);
    items = List.unmodifiable(items.where((d) => d.id != draft.id));
    notifyListeners();
  });
}
