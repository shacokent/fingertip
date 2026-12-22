import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../services/nail_analysis.dart';
import '../services/live_nail_detection.dart';
import 'editor_page.dart';

/// The picker and camera both land here. Keep a single route, so Back from
/// editing takes the user straight home and cannot restart recognition.
class NailHomePage extends StatefulWidget {
  const NailHomePage({
    super.key,
    required this.path,
    this.mirror = false,
    this.preview,
    this.practice,
  });

  final String path;
  final bool mirror;
  final LiveNailFrame? preview;
  final NailPractice? practice;

  @override
  State<NailHomePage> createState() => _NailHomePageState();
}

class _NailHomePageState extends State<NailHomePage> {
  final _engine = NailAnalysisEngine();
  AnalysisResult? _result;
  String _stage = '正在读取照片';
  String? _error;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  Future<void> _analyze() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      if (!mounted) return;
      final result = await _engine.analyze(
        bytes,
        mirror: widget.mirror,
        preview: widget.preview,
        onStage: (stage) {
          if (mounted && stage != _stage) setState(() => _stage = stage);
        },
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException || error is FileSystemException
            ? '照片无法读取，请换一张 JPEG 或 PNG 照片。'
            : '暂时无法完成识别，请换一张甲面清晰的照片。';
      });
    } finally {
      await _engine.close();
    }
  }

  @override
  void dispose() {
    unawaited(_engine.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result != null) {
      return EditorPage(analysis: result, practice: widget.practice);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('美甲')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Transform.flip(
                      flipX: widget.mirror,
                      child: Image.file(
                        File(widget.path),
                        cacheWidth: 720,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.image_not_supported_outlined,
                          size: 40,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_error == null) ...[
                const SizedBox(width: 150, child: LinearProgressIndicator()),
                const SizedBox(height: 16),
                Text(_stage, textAlign: TextAlign.center),
              ] else ...[
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('返回重新选择'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
