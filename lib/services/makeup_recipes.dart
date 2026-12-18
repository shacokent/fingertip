import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'photo_makeup.dart';

extension MakeupLayers on MakeupDesign {
  bool get hasPigment =>
      lash(true).amount > 0 ||
      MakeupPart.values.any((part) => layer(part).amount > 0);
}

/// The reference strength always comes from the original mix. This keeps
/// adjusting 100% → 0% → 100% lossless, including on a saved custom palette.
@immutable
class MakeupRecipe {
  MakeupRecipe.builtIn(MakeupLook look)
    : this._(look.label, look.design, preset: look);

  MakeupRecipe.mix(MakeupDesign design)
    : this._('自定义', const MakeupDesign().replaceLayers(design));

  const MakeupRecipe._(this.label, this.design, {this.preset, this.id});

  final String label;
  final MakeupDesign design;
  final MakeupLook? preset;
  final int? id;

  MakeupDesign atStrength(double value) {
    if (preset case final look?) return look.atStrength(value);
    final strength = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    if (strength == 1) return design;
    var scaled = design;
    for (final part in MakeupPart.values) {
      final base = design.layer(part);
      if (base.amount > 0) {
        scaled = scaled.setLayer(
          part,
          base.copyWith(amount: base.amount * strength),
        );
      }
    }
    if (design.hasSplitLashes) {
      final right = design.lash(true);
      scaled = scaled.setLash(
        true,
        right.copyWith(amount: right.amount * strength),
      );
    }
    return scaled;
  }

  double strengthIn(MakeupDesign current) {
    if (preset case final look?) return look.strengthIn(current);
    for (final part in MakeupPart.values) {
      final base = design.layer(part).amount;
      if (base > 0) return (current.layer(part).amount / base).clamp(0.0, 1.0);
    }
    final right = design.lash(true).amount;
    return right == 0 ? 0 : (current.lash(true).amount / right).clamp(0.0, 1.0);
  }

  // Preserve the existing three-number representation for standard layers.
  static List<num> _encodeLayer(MakeupLayer layer) => [
    layer.color.toARGB32(),
    layer.amount,
    layer.style,
    if (layer.length != 1 || layer.curl != 1 || layer.sweep != 0) ...[
      layer.length,
      layer.curl,
      layer.sweep,
    ],
  ];

  // Intentionally whitelist the cosmetic fields. Face points, images, skin
  // samples and file paths never belong to a reusable look.
  Map<String, Object?> _encode() => {
    'id': id,
    'name': label,
    'layers': {
      for (final part in MakeupPart.values)
        if (design.layer(part) case final layer
            when layer.amount > 0 ||
                (part == MakeupPart.lashes && design.hasSplitLashes))
          part.name: _encodeLayer(layer),
      if (design.hasSplitLashes) 'lashRight': _encodeLayer(design.lash(true)),
    },
  };

  static MakeupLayer _decodeLayer(
    Object? raw,
    MakeupPart part, {
    bool mayBeOff = false,
  }) {
    if (raw case [int color, num amount, int style, ...final extras]
        when (amount > 0 || (mayBeOff && amount == 0)) &&
            amount <= 1 &&
            color >= 0xff000000 &&
            color <= 0xffffffff &&
            style >= 0 &&
            style < part.styleNames.length) {
      final layer = MakeupLayer(
        color: Color(color),
        amount: amount.toDouble(),
        style: style,
      );
      if (extras.isEmpty) return layer;
      if (extras case [num length, num curl, num sweep]
          when part == MakeupPart.lashes &&
              length >= .55 &&
              length <= 1.45 &&
              curl >= .6 &&
              curl <= 1.4 &&
              sweep >= -.5 &&
              sweep <= .5) {
        return layer.copyWith(
          length: length.toDouble(),
          curl: curl.toDouble(),
          sweep: sweep.toDouble(),
        );
      }
    }
    throw const FormatException('妆容的配色信息无法读取。');
  }

  // The per-photo workspace also retains inactive layers and strength bases.
  // This codec is deliberately separate from the reusable recipe format.
  static Map<String, Object> draftLayers(MakeupDesign design) => {
    for (final part in MakeupPart.values)
      part.name: _encodeLayer(design.layer(part)),
    if (design.hasSplitLashes) 'lashRight': _encodeLayer(design.lash(true)),
  };

  static MakeupDesign readDraftLayers(Map<dynamic, dynamic> layers) {
    var design = const MakeupDesign();
    for (final part in MakeupPart.values) {
      design = design.setLayer(
        part,
        _decodeLayer(layers[part.name], part, mayBeOff: true),
      );
    }
    if (layers.containsKey('lashRight')) {
      design = design.setLash(
        true,
        _decodeLayer(layers['lashRight'], MakeupPart.lashes, mayBeOff: true),
      );
    }
    return design;
  }

  static MakeupRecipe? _decode(Object? raw) {
    if (raw case {'id': int id, 'name': String name, 'layers': Map layers}) {
      // A look consisting solely of removed effects has no swatch to show.
      // Such an entry must not prevent opening the rest of the library.
      if (layers.isNotEmpty && layers.keys.every(retiredMakeupKeys.contains)) {
        return null;
      }
      var design = const MakeupDesign();
      final split = layers.containsKey('lashRight');
      for (final part in MakeupPart.values) {
        if (!layers.containsKey(part.name)) continue;
        design = design.setLayer(
          part,
          _decodeLayer(
            layers[part.name],
            part,
            mayBeOff: split && part == MakeupPart.lashes,
          ),
        );
      }
      if (split) {
        design = design.setLash(
          true,
          _decodeLayer(layers['lashRight'], MakeupPart.lashes, mayBeOff: true),
        );
      }
      if (design.hasPigment && name.trim().isNotEmpty) {
        return MakeupRecipe._(name, design, id: id);
      }
    }
    throw const FormatException('妆容信息无法读取。');
  }
}

/// One catalogue for the live view and the photo editor it opens. Writes are
/// serialized and changes become visible only after the atomic rename.
class MakeupRecipes extends ChangeNotifier {
  MakeupRecipes({this.file});
  static final local = MakeupRecipes();
  final File? file;
  Future<void> _tail = Future.value();
  List<MakeupRecipe>? _items;

  List<MakeupRecipe> get entries => _items ?? const [];
  bool get loaded => _items != null;

  Future<File> _resolve() async =>
      file ??
      File(
        '${(await getApplicationDocumentsDirectory()).path}/makeup_recipes.json',
      );

  Future<T> _queue<T>(Future<T> Function(File file) action) {
    final result = _tail.then((_) async {
      final file = await _resolve();
      if (!loaded) {
        final json = await file.exists()
            ? jsonDecode(await file.readAsString())
            : [];
        if (json is! List) throw const FormatException('无法读取我的妆容。');
        _items = List.unmodifiable(json.map(MakeupRecipe._decode).nonNulls);
        notifyListeners();
      }
      return action(file);
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> load() => loaded ? Future.value() : _queue((_) async {});

  Future<MakeupRecipe> save(String name, MakeupDesign design) =>
      _queue((file) async {
        final label = name.trim();
        if (label.isEmpty || !design.hasPigment) {
          throw const FormatException('缺少名称或妆效。');
        }
        if (entries.any((item) => item.label == label)) {
          throw const FormatException('妆容名称已存在。');
        }
        final recipe = MakeupRecipe._(
          label,
          const MakeupDesign().replaceLayers(design),
          id: DateTime.now().microsecondsSinceEpoch,
        );
        await _write(file, [recipe, ...entries]);
        return recipe;
      });

  Future<void> delete(int id) => _queue((file) async {
    final next = entries.where((entry) => entry.id != id).toList();
    if (next.length != entries.length) await _write(file, next);
  });

  Future<void> _write(File file, List<MakeupRecipe> items) async {
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(
      jsonEncode([for (final item in items) item._encode()]),
      flush: true,
    );
    await staged.rename(file.path);
    _items = List.unmodifiable(items);
    notifyListeners();
  }
}
