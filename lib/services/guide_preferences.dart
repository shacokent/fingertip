import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import '../models/app_guide.dart';

// Separate keys let someone who saw the old text tips try the hands-on
// guide once, while still respecting the global opt-out.
enum GuidePractice {
  nailFit([GuideTopic.nailStyles, GuideTopic.nailEdges, GuideTopic.nailDetail]),
  makeupDetail([
    GuideTopic.photoMakeup,
    GuideTopic.makeupParts,
    GuideTopic.makeupDetail,
  ]),
  lashDetail([GuideTopic.lashDetail]);

  const GuidePractice(this.topics);
  final List<GuideTopic> topics;
  String get storageKey => 'practice.$name';
}

/// The app owns one store above the navigator. Only topic names and the
/// opt-out live here. Neither the photos nor any editing state are needed.
class GuidePreferences extends ChangeNotifier {
  GuidePreferences({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  final _seen = <String>{};
  File? _file;
  bool _enabled = true;
  bool _ready = false;
  Future<void>? _loading;
  Future<void> _pending = Future.value();

  bool get ready => _ready;
  bool get enabled => _enabled;
  Future<void> get flushed => _pending;
  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    try {
      final root = await _directory();
      final file = _file = File('${root.path}/first-use-v1.json');
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          _enabled = json['enabled'] != false;
          if (json['seen'] case final List seen) {
            _seen.addAll(seen.whereType<String>());
          }
        }
      }
    } on Exception {
      // A missing plugin or unreadable preference must never block the editor.
    } finally {
      _ready = true;
      notifyListeners();
    }
  }

  bool shouldShow(GuideTopic topic) =>
      ready && enabled && !_seen.contains(topic.name);

  bool shouldPractice(GuidePractice flow) =>
      ready && enabled && !_seen.contains(flow.storageKey);

  void complete(GuidePractice flow) {
    if (!shouldPractice(flow)) return;
    _seen.add(flow.storageKey);
    _seen.addAll(flow.topics.map((t) => t.name));
    _save();
    notifyListeners();
  }

  bool claim(GuideTopic topic) {
    if (!shouldShow(topic)) return false;
    _seen.add(topic.name);
    _save();
    return true;
  }

  void skipAll() {
    _enabled = false;
    _save();
    notifyListeners();
  }

  void restart() {
    _seen.clear();
    _enabled = true;
    _save();
    notifyListeners();
  }

  void _save() {
    final file = _file;
    if (file == null) return;
    final content = jsonEncode({'enabled': enabled, 'seen': _seen.toList()});
    _pending = _pending.then((_) async {
      try {
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(content, flush: true);
        await tmp.rename(file.path);
      } on FileSystemException {
        // Continue to respect the preferences in this session.
      }
    });
  }
}

class GuideScope extends InheritedNotifier<GuidePreferences> {
  const GuideScope({
    super.key,
    required GuidePreferences store,
    required super.child,
  }) : super(notifier: store);

  static GuidePreferences? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GuideScope>()?.notifier;
}
