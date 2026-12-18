import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/nail_models.dart';
import '../services/makeup_drafts.dart';
import '../services/photo_makeup.dart';
import '../widgets/studio_illustration.dart';
import 'makeup_drafts_page.dart';
import 'camera_page.dart';
import 'live_makeup_page.dart';
import 'nail_home_page.dart';
import 'photo_makeup_page.dart';
import 'works_page.dart';
import 'tutorial_page.dart';

/// No camera, face or hand session is started until the user chooses a source.
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.pickPhoto});

  final Future<String?> Function(bool nails)? pickPhoto;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _version = '0.24.0';
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
    unawaited(MakeupDrafts.local.load());
  }

  Future<void> _loadVersion() async {
    try {
      final value = await const MethodChannel(
        'offline_nail/app_info',
      ).invokeMethod<String>('getVersion');
      if (mounted && value != null && value.trim().isNotEmpty) {
        setState(() => _version = value.trim());
      }
    } on PlatformException {
      // Fall back to the version bundled with this source.
    } on MissingPluginException {
      // Only Android and iOS register this channel.
    }
  }

  Future<String?> _gallery(bool nails) async {
    if (widget.pickPhoto case final pick?) return pick(nails);
    final limit = nails ? 2000.0 : 2400.0;
    return (await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: limit,
      maxHeight: limit,
      imageQuality: nails ? 95 : null,
      requestFullMetadata: false,
    ))?.path;
  }

  Future<void> _start(
    BuildContext origin, {
    required bool nails,
    required bool camera,
    NailPractice? nailPractice,
    MakeupPart? makeupPart,
  }) async {
    if (_opening) return;
    _opening = true;
    final nav = Navigator.of(origin);
    final sourceRoute = ModalRoute.of(origin);
    try {
      if (camera && !nails) {
        await nav.push<void>(
          MaterialPageRoute(
            builder: (_) => LiveMakeupPage(initialPart: makeupPart),
          ),
        );
        return;
      }
      final shot = camera
          ? await nav.push<NailCapture>(
              MaterialPageRoute(builder: (_) => const CameraPage()),
            )
          : null;
      final path = camera ? shot?.path : await _gallery(nails);
      if (!mounted ||
          !origin.mounted ||
          path == null ||
          sourceRoute?.isCurrent != true) {
        return;
      }
      await nav.push<void>(
        MaterialPageRoute(
          builder: (_) => nails
              ? NailHomePage(
                  path: path,
                  mirror: shot?.mirrored ?? false,
                  practice: nailPractice,
                )
              : PhotoMakeupPage(initialPath: path, initialPart: makeupPart),
        ),
      );
    } on PlatformException {
      if (origin.mounted && sourceRoute?.isCurrent == true) {
        ScaffoldMessenger.of(
          origin,
        ).showSnackBar(const SnackBar(content: Text('无法打开照片，请检查权限后重试。')));
      }
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxHeight < 700;
          final logoSize = (box.maxHeight * .16).clamp(84.0, 140.0);
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 22),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 460,
                  minHeight: box.maxHeight,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: compact ? 8 : 20),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF62283D),
                        borderRadius: BorderRadius.circular(logoSize * .25),
                      ),
                      child: FractionalTranslation(
                        // Center the ink within the PNG's uneven clear margins.
                        translation: const Offset(.007, -.017),
                        child: Image.asset(
                          'assets/branding/logo.png',
                          width: logoSize,
                          height: logoSize,
                          cacheWidth:
                              (logoSize *
                                      MediaQuery.devicePixelRatioOf(context))
                                  .ceil(),
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          semanticLabel: '煜莹 Logo',
                        ),
                      ),
                    ),
                    SizedBox(height: compact ? 10 : 24),
                    _module(nails: true, compact: compact),
                    const SizedBox(height: 14),
                    _module(nails: false, compact: compact),
                    ListenableBuilder(
                      listenable: MakeupDrafts.local,
                      builder: (_, _) {
                        final count = MakeupDrafts.local.items.length;
                        if (count == 0 && !MakeupDrafts.local.failed) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Material(
                            color: const Color(0xFFFBF3EF),
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              key: const ValueKey('home-drafts'),
                              visualDensity: VisualDensity.compact,
                              leading: const Icon(
                                Icons.edit_note_rounded,
                                color: Color(0xFF803E50),
                              ),
                              title: Text(
                                count > 0 ? '继续试妆  ·  $count 份草稿' : '查看试妆草稿',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () {
                                if (!_opening) {
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute(
                                      builder: (_) => MakeupDraftsPage(
                                        store: MakeupDrafts.local,
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            key: const ValueKey('home-works'),
                            onPressed: () {
                              if (!_opening) {
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => const WorksPage(),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.collections_outlined,
                              size: 19,
                            ),
                            label: const Text('我的作品'),
                          ),
                        ),
                        const SizedBox(
                          height: 18,
                          child: VerticalDivider(
                            width: 1,
                            color: Color(0xFFE9DCDF),
                          ),
                        ),
                        Expanded(
                          child: TextButton.icon(
                            key: const ValueKey('home-teaching'),
                            onPressed: () {
                              if (!_opening) {
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        TutorialPage(onPractice: _practice),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.auto_stories_outlined,
                              size: 19,
                            ),
                            label: const Text('教学'),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 6 : 20),
                    const Divider(height: 1, color: Color(0xFFECE6E4)),
                    const SizedBox(height: 15),
                    Padding(
                      key: const ValueKey('home-privacy-notice'),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.lock_outline,
                                color: Color(0xFF77686D),
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              const Expanded(
                                child: Text(
                                  '免责声明与隐私说明',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF5F5156),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '版本 $_version',
                                key: const ValueKey('home-app-version'),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF77686D),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          const Text(
                            '完全离线运行，不联网，不收集或上传照片及个人数据。主动保存的作品和草稿留在本机，主动分享的内容由所选应用处理。试戴效果仅供参考。',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.65,
                              color: Color(0xFF75686B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Future<void> _practice(
    BuildContext origin, {
    required bool camera,
    NailPractice? nail,
    MakeupPart? makeup,
  }) => _start(
    origin,
    nails: nail != null,
    camera: camera,
    nailPractice: nail,
    makeupPart: makeup,
  );

  Widget _module({required bool nails, required bool compact}) {
    final accent = nails ? const Color(0xFF803E50) : const Color(0xFF78503E);
    final name = nails ? 'nails' : 'beauty';
    final padding = compact ? 14.0 : 18.0;
    void capture() => _start(context, nails: nails, camera: true);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: nails
              ? const [Color(0xFFFCF4F5), Color(0xFFF3DDE2)]
              : const [Color(0xFFFCF7F0), Color(0xFFF4E4D5)],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.fromLTRB(padding, 8, padding, padding),
          child: Column(
            children: [
              InkWell(
                onTap: capture,
                borderRadius: BorderRadius.circular(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nails ? '美甲' : '美妆',
                              style: TextStyle(
                                fontSize: compact ? 22 : 25,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF36262A),
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              nails ? '换款试戴 · 自由 DIY' : '实时试妆 · 妆造与美睫',
                              style: TextStyle(fontSize: 12, color: accent),
                            ),
                          ],
                        ),
                      ),
                    ),
                    StudioIllustration(nails: nails, width: compact ? 94 : 116),
                  ],
                ),
              ),
              SizedBox(height: compact ? 6 : 10),
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: FilledButton.icon(
                      key: ValueKey('home-$name'),
                      onPressed: capture,
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 10,
                        ),
                        backgroundColor: accent,
                        minimumSize: const Size(0, 46),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt_outlined, size: 18),
                      label: Text(nails ? '拍照试戴' : '实时试妆'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: FilledButton.icon(
                      key: ValueKey('home-$name-gallery'),
                      onPressed: () =>
                          _start(context, nails: nails, camera: false),
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 10,
                        ),
                        backgroundColor: const Color(0xEFFFFFFF),
                        foregroundColor: accent,
                        minimumSize: const Size(0, 46),
                      ),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('相册'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
