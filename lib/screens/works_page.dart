import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/local_works.dart';
import 'works_compare_page.dart';

class WorksPage extends StatefulWidget {
  const WorksPage({super.key, this.root});
  final Directory? root;

  @override
  State<WorksPage> createState() => _WorksPageState();
}

class _WorksPageState extends State<WorksPage> {
  List<SavedWork>? _works;
  String _filter = '全部';
  bool _failed = false, _selecting = false;
  final _chosen = <SavedWork>[];
  final _pending = <String>{};
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    if (_failed) setState(() => _failed = false);
    try {
      final works = await loadLocalWorks(root: widget.root);
      if (mounted) setState(() => _works = works);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _change(SavedWork next) {
    if (!mounted) return;
    final index = _works!.indexWhere((w) => w.file.path == next.file.path);
    if (index >= 0) setState(() => _works![index] = next);
  }

  Future<void> _toggleFavorite(SavedWork work) async {
    if (!_pending.add(work.file.path)) return;
    setState(() {});
    try {
      _change(await work.saveDetails(favorite: !work.favorite));
    } catch (_) {
      if (mounted) _message('收藏更新失败，请重试。');
    } finally {
      if (mounted) setState(() => _pending.remove(work.file.path));
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _show(SavedWork work) async {
    if (_selecting) {
      _choose(work);
      return;
    }
    if (_pending.contains(work.file.path)) return;
    final deleted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _WorkDetail(work: work, onChanged: _change),
      ),
    );
    if (!mounted || deleted != true) return;
    setState(
      () => _works!.removeWhere((item) => item.file.path == work.file.path),
    );
    await FileImage(work.file).evict();
    await ResizeImage(FileImage(work.file), width: 480).evict();
  }

  void _choose(SavedWork work) {
    if (_pending.contains(work.file.path)) return;
    final index = _chosen.indexOf(work);
    if (index < 0 && _chosen.length == 2) {
      _message('已选两张，点下方缩略图可以移除一张。');
      return;
    }
    setState(() {
      _selecting = true;
      if (index < 0) {
        _chosen.add(work);
      } else {
        _chosen.removeAt(index);
      }
    });
  }

  void _toggleSelection() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _selecting = !_selecting;
      _chosen.clear();
    });
  }

  void _compare() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            WorksComparePage(first: _chosen.first, second: _chosen.last),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final works = _works;
    final compare = works != null && works.length >= 2;
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _toggleSelection();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _selecting ? '选两张对比' : '我的作品',
            maxLines: 1,
            style: const TextStyle(fontSize: 20),
          ),
          actions: [
            if (compare)
              TextButton.icon(
                key: const ValueKey('works-compare'),
                icon: Icon(
                  _selecting ? Icons.close : Icons.compare_rounded,
                  size: 19,
                ),
                label: Text(_selecting ? '取消' : '对比'),
                onPressed: _toggleSelection,
              ),
            const SizedBox(width: 6),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: !_selecting,
          child: _failed
              ? Center(
                  child: TextButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: const Text('作品读取失败，点此重试'),
                  ),
                )
              : works == null
              ? const Center(child: CircularProgressIndicator())
              : works.isEmpty
              ? _empty()
              : _gallery(works),
        ),
        bottomNavigationBar: _selecting ? _tray() : null,
      ),
    );
  }

  Widget _empty() => Center(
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
          Text('还没有作品', style: Theme.of(context).textTheme.titleLarge),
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

  Widget _gallery(List<SavedWork> works) {
    final items = works
        .where(
          (w) => switch (_filter) {
            '全部' => true,
            '收藏' => w.favorite,
            _ => w.kind.label == _filter,
          },
        )
        .toList();
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              for (final name in [
                '全部',
                '收藏',
                ...WorkKind.values.map((k) => k.label),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(name),
                    avatar: name == '收藏'
                        ? const Icon(Icons.favorite_rounded, size: 15)
                        : null,
                    selected: _filter == name,
                    showCheckmark: false,
                    onSelected: (_) {
                      if (_filter == name) return;
                      if (_scroll.hasClients) _scroll.jumpTo(0);
                      setState(() => _filter = name);
                    },
                    shape: const StadiumBorder(),
                    side: BorderSide.none,
                    backgroundColor: const Color(0xfff3edec),
                    selectedColor: const Color(0xff803e50),
                    labelStyle: TextStyle(
                      color: _filter == name
                          ? Colors.white
                          : const Color(0xff544449),
                    ),
                    iconTheme: IconThemeData(
                      color: _filter == name
                          ? Colors.white
                          : const Color(0xff803e50),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(_filter == '收藏' ? '还没有收藏' : '还没有$_filter作品'),
                        if (_filter == '收藏')
                          const Text(
                            '在作品右上角点爱心，就能在这里找到它。',
                            textAlign: TextAlign.center,
                          ),
                        TextButton(
                          onPressed: () => setState(() => _filter = '全部'),
                          child: const Text('查看全部作品'),
                        ),
                      ],
                    ),
                  ),
                )
              : GridView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 230,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: .77,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _tile(items[i], works.length > 1),
                ),
        ),
      ],
    );
  }

  Widget _tile(SavedWork work, bool canCompare) {
    final n = _chosen.indexOf(work);
    final selected = n >= 0;
    final accent = Theme.of(context).colorScheme.primary;
    final busy = _pending.contains(work.file.path);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: selected ? BorderSide(color: accent, width: 3) : BorderSide.none,
      ),
      color: const Color(0xfff2eceb),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _thumbnail(work),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xe62f1d24)],
                ),
              ),
              padding: const EdgeInsets.fromLTRB(10, 25, 10, 11),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (work.name.isNotEmpty)
                    Text(
                      work.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      work.stamp,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: Semantics(
              button: true,
              selected: _selecting ? selected : null,
              label: _selecting ? '选择${work.title}' : '打开${work.title}',
              child: InkWell(
                key: ValueKey(work.file.path),
                onTap: busy ? null : () => _show(work),
                onLongPress: canCompare && !_selecting && !busy
                    ? () => _choose(work)
                    : null,
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: _selecting
                ? IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Container(
                        width: 27,
                        height: 27,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                          color: selected ? accent : Colors.black26,
                        ),
                        child: selected
                            ? Text(
                                '${n + 1}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                    ),
                  )
                : IconButton(
                    key: ValueKey('star-${work.file.path}'),
                    tooltip: work.favorite ? '取消收藏' : '收藏作品',
                    onPressed: busy ? null : () => _toggleFavorite(work),
                    icon: CircleAvatar(
                      radius: 15,
                      backgroundColor: work.favorite
                          ? Colors.white
                          : const Color(0x80291d21),
                      child: Icon(
                        work.favorite
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: work.favorite ? accent : Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _thumbnail(SavedWork work) => Image.file(
    work.file,
    fit: BoxFit.cover,
    cacheWidth: 480,
    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
  );

  Widget _tray() => SafeArea(
    top: false,
    minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
    child: Row(
      children: [
        for (var i = 0; i < 2; i++) ...[
          SizedBox.square(
            dimension: 52,
            child: _chosen.length <= i
                ? DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xfff3edec),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(child: Text('${i + 1}')),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _thumbnail(_chosen[i]),
                        Material(
                          color: Colors.black26,
                          child: IconButton(
                            tooltip: '移除第${i + 1}张',
                            onPressed: () => _choose(_chosen[i]),
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton(
            key: const ValueKey('works-compare-open'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            ),
            onPressed: _chosen.length == 2 ? _compare : null,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _chosen.length == 2
                    ? '查看对比'
                    : _chosen.isEmpty
                    ? '请选择两张'
                    : '再选一张',
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _WorkDetail extends StatefulWidget {
  const _WorkDetail({required this.work, required this.onChanged});
  final SavedWork work;
  final ValueChanged<SavedWork> onChanged;
  @override
  State<_WorkDetail> createState() => _WorkDetailState();
}

class _WorkDetailState extends State<_WorkDetail> {
  bool _busy = false;
  final _anchor = GlobalKey();
  late SavedWork _work = widget.work;

  Future<void> _edit({bool rename = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      String? name;
      if (rename) {
        name = await showDialog<String>(
          context: context,
          builder: (_) => _RenameDialog(name: _work.name),
        );
        if (!mounted || name == null) return;
      }
      final updated = await _work.saveDetails(
        name: name,
        favorite: rename ? null : !_work.favorite,
      );
      if (!mounted) return;
      widget.onChanged(updated);
      setState(() => _work = updated);
    } catch (_) {
      if (mounted) _message('更新失败，请检查存储空间后重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _act({required bool delete}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (delete) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('删除这张作品？'),
            content: Text('将删除本机的「${_work.title}」。原照片和已分享的副本都会保留。'),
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
        await _work.remove();
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context, true);
        }
      } else {
        final anchor = _anchor.currentContext!.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(_work.file.path, mimeType: 'image/png')],
            sharePositionOrigin:
                anchor.localToGlobal(Offset.zero) & anchor.size,
          ),
        );
      }
    } catch (_) {
      if (mounted) _message(delete ? '删除失败，请重试。' : '暂时无法分享，请重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          _work.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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
      body: SafeArea(bottom: false, child: WorkZoom(work: _work)),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: TextButton.icon(
                key: const ValueKey('work-rename'),
                onPressed: _busy ? null : () => _edit(rename: true),
                label: Text(_work.name.isEmpty ? '命名' : '改名'),
                icon: const Icon(Icons.edit_outlined),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                key: const ValueKey('work-favorite'),
                onPressed: _busy ? null : () => _edit(),
                label: Text(_work.favorite ? '已收藏' : '收藏'),
                icon: Icon(
                  _work.favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});
  final String name;
  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);
  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('作品名称'),
    scrollable: true,
    content: TextField(
      key: const ValueKey('work-name-input'),
      controller: _name,
      autofocus: true,
      maxLength: SavedWork.maxName,
      decoration: const InputDecoration(
        hintText: '如 晚宴红唇',
        helperText: '仅在本机显示，留空可恢复默认名称。',
        helperMaxLines: 2,
      ),
      onSubmitted: (text) => Navigator.pop(context, text),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const ValueKey('work-name-save'),
        onPressed: () => Navigator.pop(context, _name.text),
        child: const Text('保存'),
      ),
    ],
  );
}
