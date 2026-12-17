import 'package:flutter/material.dart';

enum NailExit { discard, save }

/// Back or tapping outside this dialog leaves the editor intact.
Future<NailExit?> confirmNailExit(
  BuildContext context, {
  required bool diy,
  bool updating = false,
  int pending = 1,
}) {
  final multiple = pending > 1;
  final prefix = diy ? 'diy' : 'nail';
  return showDialog<NailExit>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(
        diy
            ? '保存这款 DIY？'
            : multiple
            ? '有 $pending 个方案未保存'
            : '还有一个方案未保存',
      ),
      content: Text(
        diy
            ? updating
                  ? '保存会更新原款。想保留两款，请继续编辑后点「另存新款」。'
                  : '保存后会加入「我的DIY」，并回到试戴页。'
            : '保存后可在首页「我的作品」查看${multiple ? '这 $pending 张效果图' : '效果图'}。离开后不能继续编辑这次试戴。',
      ),
      actions: [
        TextButton(
          key: ValueKey('$prefix-discard'),
          onPressed: () => Navigator.pop(dialog, NailExit.discard),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          child: const Text('放弃修改'),
        ),
        TextButton(
          key: ValueKey('$prefix-continue'),
          onPressed: () => Navigator.pop(dialog),
          child: const Text('继续编辑'),
        ),
        FilledButton(
          key: ValueKey('$prefix-save-exit'),
          onPressed: () => Navigator.pop(dialog, NailExit.save),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          ),
          child: Text(
            diy
                ? '保存并试戴'
                : multiple
                ? '保存 $pending 张并离开'
                : '保存并离开',
          ),
        ),
      ],
    ),
  );
}
