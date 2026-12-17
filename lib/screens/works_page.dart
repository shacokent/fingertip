import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/local_works.dart';

class WorksPage extends StatefulWidget {
  const WorksPage({super.key, this.root});
  final Directory? root;

  @override
  State<WorksPage> createState() => _WorksPageState();
}

class _WorksPageState extends State<WorksPage> {
  late Future<List<SavedWork>> _works = loadLocalWorks(root: widget.root);
  WorkKind? _filter;

  void _reload() {
    final next = loadLocalWorks(root: widget.root);
    setState(() {
      _works = next;
    });
  }

  Future<void> _show(SavedWork work) async {
    final deleted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _WorkDetail(work: work)),
    );
    if (!mounted || deleted != true) return;
    await FileImage(work.file).evict();
    await ResizeImage(FileImage(work.file), width: 480).evict();
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('我的作品')),
    body: SafeArea(
      top: false,
      child: FutureBuilder<List<SavedWork>>(
        future: _works,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('作品读取失败，点此重试'),
              ),
            );
          }
          final works = snapshot.data;
          if (works == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (works.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.collections_outlined,
                      size: 50,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 22),
                    Text(
                      '还没有作品',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '在美甲或美妆里保存效果图后，\n就可以在这里查看和分享。',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('去试一试'),
                    ),
                  ],
                ),
              ),
            );
          }
          final items = works
              .where((w) => _filter == null || w.kind == _filter)
              .toList();
          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: Row(
                  children: [
                    for (final kind in <WorkKind?>[null, ...WorkKind.values])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                          label: Text(kind?.label ?? '全部'),
                          selected: _filter == kind,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filter = kind),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(child: Text('还没有${_filter?.label}作品'))
                    : GridView.builder(
                        key: ValueKey(_filter),
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 234,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: .83,
                            ),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final item = items[i];
                          return Material(
                            borderRadius: BorderRadius.circular(18),
                            color: const Color(0xFFF2ECEB),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(
                                  item.file,
                                  fit: BoxFit.cover,
                                  cacheWidth: 480,
                                  errorBuilder: (_, _, _) =>
                                      const Icon(Icons.broken_image_outlined),
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Color(0xAA291D21),
                                        ],
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        11,
                                        26,
                                        8,
                                        11,
                                      ),
                                      child: Text(
                                        '${item.kind.label}   ${item.date}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    key: ValueKey(item.file.path),
                                    onTap: () => _show(item),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _WorkDetail extends StatefulWidget {
  const _WorkDetail({required this.work});
  final SavedWork work;
  @override
  State<_WorkDetail> createState() => _WorkDetailState();
}

class _WorkDetailState extends State<_WorkDetail> {
  bool _busy = false;
  final _anchor = GlobalKey();

  Future<void> _act({required bool delete}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final file = widget.work.file;
    try {
      if (delete) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('删除这张作品？'),
            content: const Text('将删除本机的这张效果图。原照片和已分享的副本都会保留。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('删除'),
              ),
            ],
          ),
        );
        if (!mounted || approved != true) return;
        await file.delete();
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context, true);
        }
      } else {
        final anchor = _anchor.currentContext!.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'image/png')],
            sharePositionOrigin:
                anchor.localToGlobal(Offset.zero) & anchor.size,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(delete ? '删除失败，请重试。' : '暂时无法分享，请重试。')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        '${widget.work.kind.label} · ${widget.work.date}',
        style: const TextStyle(fontSize: 17),
      ),
      actions: [
        IconButton(
          tooltip: '删除作品',
          onPressed: _busy ? null : () => _act(delete: true),
          icon: const Icon(Icons.delete_outline),
        ),
        IconButton(
          key: _anchor,
          tooltip: '分享作品',
          onPressed: _busy ? null : () => _act(delete: false),
          icon: const Icon(Icons.ios_share_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: SizedBox.expand(
        child: InteractiveViewer(
          maxScale: 7,
          child: Image.file(
            widget.work.file,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Center(child: Text('这张作品已损坏，无法打开。')),
          ),
        ),
      ),
    ),
  );
}
