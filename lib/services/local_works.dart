import 'dart:io';
import 'dart:typed_data';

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
    if (share != null) await share(file);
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
  const SavedWork._(this.file, this.kind, this.savedAt);
  final File file;
  final WorkKind kind;
  final DateTime savedAt;

  String get date {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${savedAt.year}.${two(savedAt.month)}.${two(savedAt.day)}';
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
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File) continue;
      final digits = pattern.firstMatch(file.uri.pathSegments.last)?.group(1);
      if (digits == null || (digits.length != 13 && digits.length != 16)) {
        continue;
      }
      // Nail exports used milliseconds, makeup exports microseconds.
      final value = int.parse(digits);
      final savedAt = DateTime.fromMicrosecondsSinceEpoch(
        digits.length == 13 ? value * 1000 : value,
      );
      results.add(SavedWork._(file, kind, savedAt));
    }
  }
  return results..sort((a, b) => b.savedAt.compareTo(a.savedAt));
}
