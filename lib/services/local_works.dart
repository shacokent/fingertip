import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:path_provider/path_provider.dart';

enum WorkKind {
  nails('美甲', 'NailStudio', 'nail'),
  makeup('美妆', 'beauty_works', 'makeup');

  const WorkKind(this.label, this.folder, this.prefix);
  final String label, folder, prefix;
}

/// A share uses a short-lived source file. Only explicit saves enter the
/// library. Rename within the same directory so partial writes stay hidden.
Future<void> exportWork(
  WorkKind kind,
  Uint8List data, {
  Future<void> Function(File)? share,
  String? name,
  Directory? root,
}) async {
  final base =
      root ??
      (share == null
          ? await getApplicationDocumentsDirectory()
          : await getTemporaryDirectory());
  final folder = share == null
      ? Directory('${base.path}/${kind.folder}')
      : await base.createTemp('studio_share_');
  if (await FileSystemEntity.isLink(folder.path)) {
    throw const FileSystemException('无效的导出目录');
  }
  await folder.create(recursive: true);
  final id = DateTime.now().microsecondsSinceEpoch;
  final file = File('${folder.path}/${kind.prefix}_$id.png');
  final staging = File('${file.path}.tmp');
  try {
    await staging.writeAsBytes(data, flush: true);
    await staging.rename(file.path);
    if (share != null) {
      await share(file);
    } else if (name != null && name.trim().isNotEmpty) {
      try {
        await SavedWork._(
          file,
          kind,
          DateTime.fromMicrosecondsSinceEpoch(id),
        ).saveDetails(name: name);
      } on FileSystemException {
        // The export is already complete. Its default title remains usable.
      }
    }
  } finally {
    try {
      if (share != null) {
        await folder.delete(recursive: true);
      } else if (await staging.exists()) {
        await staging.delete();
      }
    } on FileSystemException {
      // A cache eviction or interrupted write must not mask the export result.
    }
  }
}

class SavedWork {
  const SavedWork._(
    this.file,
    this.kind,
    this.savedAt, {
    this.name = '',
    this.favorite = false,
  });
  final File file;
  final WorkKind kind;
  final DateTime savedAt;

  final String name;
  final bool favorite;
  static const maxName = 24;
  String get title => name.isEmpty ? '${kind.label} · $date' : name;
  String get stamp =>
      '${kind.label}  $date   ${_two(savedAt.hour)}:${_two(savedAt.minute)}';
  String _two(int n) => n.toString().padLeft(2, '0');
  String get date {
    return '${savedAt.year}.${_two(savedAt.month)}.${_two(savedAt.day)}';
  }

  // Keep the PNG and its original file name immutable. Only a user edit
  // creates a small sidecar. No absolute path, thumbnail, or source is stored.
  File get _sidecar => File('${file.path}.json');
  Future<SavedWork> _readDetails() async {
    try {
      if (await _sidecar.length() > 8192) return this;
      final json = jsonDecode(await _sidecar.readAsString());
      if (json case {'name': String title, 'favorite': bool star}) {
        return SavedWork._(
          file,
          kind,
          savedAt,
          name: _clean(title),
          favorite: star,
        );
      }
    } on FormatException {
      // A damaged label should never hide the original photo.
    } on FileSystemException {
      // The image may still be readable.
    }
    return this;
  }

  static String _clean(String value) => value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .trim()
      .characters
      .take(maxName)
      .toString();

  Future<void> _checkFile() async {
    if (await FileSystemEntity.type(file.parent.path, followLinks: false) !=
            FileSystemEntityType.directory ||
        await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
      throw const FileSystemException('作品已不可用');
    }
  }

  Future<void> _removeDetails() async {
    if (await FileSystemEntity.type(_sidecar.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await _sidecar.delete();
    }
  }

  Future<SavedWork> saveDetails({String? name, bool? favorite}) async {
    final next = SavedWork._(
      file,
      kind,
      savedAt,
      name: _clean(name ?? this.name),
      favorite: favorite ?? this.favorite,
    );
    await _checkFile();
    if (next.name.isEmpty && !next.favorite) {
      await _removeDetails();
      return next;
    }
    final temporary = await file.parent.createTemp('.work-');
    try {
      final staged = File('${temporary.path}/label.json');
      await staged.writeAsString(
        jsonEncode({'name': next.name, 'favorite': next.favorite}),
        flush: true,
      );
      await staged.rename(_sidecar.path);
    } finally {
      try {
        await temporary.delete(recursive: true);
      } on FileSystemException {
        // Report the write result even if the temporary folder cannot be removed.
      }
    }
    return next;
  }

  Future<void> remove() async {
    await _checkFile();
    await file.delete();
    try {
      await _removeDetails();
    } on FileSystemException {
      // The export itself was removed, so never invite a second delete.
    }
  }
}

/// Only list exported PNGs made by this app. No gallery permission, photo
/// index, thumbnail cache on disk, or writes to the user's source photos.
Future<List<SavedWork>> loadLocalWorks({Directory? root}) async {
  final base = root ?? await getApplicationDocumentsDirectory();
  final results = <SavedWork>[];
  for (final kind in WorkKind.values) {
    final dir = Directory('${base.path}/${kind.folder}');
    if (await FileSystemEntity.type(dir.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      continue;
    }
    final pattern = RegExp('^${kind.prefix}_([0-9]{13,16})[.]png\$');
    final files = await dir
        .list(followLinks: false)
        .where((entry) => entry is File)
        .cast<File>()
        .toList();
    final sidecars = {
      for (final file in files)
        if (file.path.endsWith('.png.json')) file.path,
    };
    for (final file in files) {
      final digits = pattern.firstMatch(file.uri.pathSegments.last)?.group(1);
      if (digits == null || (digits.length != 13 && digits.length != 16)) {
        continue;
      }
      // Nail exports used milliseconds, makeup exports microseconds.
      final value = int.parse(digits);
      final savedAt = DateTime.fromMicrosecondsSinceEpoch(
        digits.length == 13 ? value * 1000 : value,
      );
      final work = SavedWork._(file, kind, savedAt);
      results.add(
        sidecars.contains(work._sidecar.path)
            ? await work._readDetails()
            : work,
      );
    }
  }
  return results..sort((a, b) => b.savedAt.compareTo(a.savedAt));
}
