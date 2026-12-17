import 'package:flutter/material.dart';

import '../services/makeup_drafts.dart';
import 'photo_makeup_page.dart';

class MakeupDraftsPage extends StatelessWidget {
  const MakeupDraftsPage({super.key, required this.store});
  final MakeupDrafts store;

  Future<void> _delete(BuildContext context, MakeupDraft draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这份试妆草稿？'),
        content: const Text('将删除草稿中的照片副本和调整记录。相册原图、已保存的作品和妆容不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            key: const ValueKey('delete-draft-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await store.remove(draft);
      await ResizeImage(FileImage(draft.source), width: 180).evict();
      if (context.mounted &&
          store.items.isEmpty &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('草稿删除失败，请重试。')));
      }
    }
  }

  String _date(DateTime d) {
    String two(int i) => i.toString().padLeft(2, '0');
    return '${d.year}.${two(d.month)}.${two(d.day)}    ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('试妆草稿')),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          if (store.failed) {
            return Center(
              child: TextButton.icon(
                onPressed: store.load,
                icon: const Icon(Icons.refresh),
                label: const Text('草稿读取失败，点此重试'),
              ),
            );
          }
          if (store.items.isEmpty) return const Center(child: Text('还没有试妆草稿'));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                  '点开继续调整。草稿含照片副本，只在这台设备上保存。',
                  style: TextStyle(color: Color(0xFF725C60), fontSize: 13),
                ),
              ),
              for (final draft in store.items) _item(context, draft),
            ],
          );
        },
      ),
    ),
  );

  Widget _item(BuildContext context, MakeupDraft draft) {
    final session = draft.session;
    final title = session == null
        ? '草稿文件不完整'
        : session.current.$2?.label ?? '自由试妆';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('draft-${draft.id}'),
          onTap: session == null
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PhotoMakeupPage(
                      initialPath: draft.source.path,
                      draft: draft,
                      drafts: store,
                    ),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 68,
                    height: 84,
                    child: session == null
                        ? const Icon(Icons.broken_image_outlined)
                        : Image.file(
                            draft.source,
                            cacheWidth: 180,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        _date(draft.updated),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      if (session != null)
                        Text(
                          session.second == null ? '继续编辑  ›' : 'A / B 两套方案  ›',
                          style: const TextStyle(
                            color: Color(0xff803e50),
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '删除草稿',
                  icon: const Icon(Icons.delete_outline, size: 21),
                  onPressed: () => _delete(context, draft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
