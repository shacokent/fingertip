import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:path_provider/path_provider.dart';

import '../models/press_on.dart';
import '../models/scanned_tip.dart';

/// Only the confirmed vector drawings are saved. Every kit is independent,
/// so an interrupted write cannot make previously saved kits unavailable.
class ScannedKitLibrary {
  const ScannedKitLibrary({this.directory});
  final Directory? directory;

  Future<Directory> _folder() async {
    final root =
        directory ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}/PressOnKits',
        );
    if (await FileSystemEntity.isLink(root.path)) {
      throw const FileSystemException('套系路径无效');
    }
    return root;
  }

  String _clean(String value) => value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ')
      .trim()
      .characters
      .take(24)
      .toString();

  Future<List<PressOnKit>> load() async {
    final folder = await _folder();
    if (!await folder.exists()) return [];
    final kits = <PressOnKit>[];
    await for (final file in folder.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      try {
        if (await file.length() > 256 * 1024) continue;
        final data = jsonDecode(await file.readAsString());
        if (data case {
          'schema': 1,
          'id': String id,
          'title': String name,
          'tips': List pieces,
        }) {
          if (pieces.length != 10 || file.uri.pathSegments.last != '$id.json') {
            continue;
          }
          kits.add(
            PressOnKit.scanned(id, _clean(name), [
              for (final p in pieces)
                ScannedTip.fromJson(p as Map<String, dynamic>),
            ]),
          );
        }
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      } on FileSystemException {
        continue;
      }
    }
    return kits..sort((a, b) => b.name.compareTo(a.name));
  }

  Future<PressOnKit> save(String title, List<ScannedTip> tips) async {
    final id =
        'scan_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 30)}';
    final kit = PressOnKit.scanned(id, _clean(title), tips);
    final folder = await _folder();
    await folder.create(recursive: true);
    final path = '${folder.path}/$id.json';
    final temp = File('$path.tmp');
    try {
      await temp.writeAsString(
        jsonEncode({
          'schema': 1,
          'id': id,
          'title': kit.title,
          'tips': [for (final tip in kit.tips!) tip.toJson()],
        }),
        flush: true,
      );
      await temp.rename(path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    return kit;
  }

  Future<void> delete(PressOnKit kit) async {
    if (!kit.isScanned) throw ArgumentError('只能删除自己添加的套系');
    final folder = await _folder();
    final file = File('${folder.path}/${kit.name}.json');
    if (await file.exists()) await file.delete();
  }
}
