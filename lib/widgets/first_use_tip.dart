import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_guide.dart';
import '../screens/usage_guide_page.dart';
import '../services/guide_preferences.dart';
import 'practice_spotlight.dart';

extension FirstUse on Widget {
  Widget withFirstUseTip(
    GuideTopic? topic, {
    double top = 8,
    PracticeStep? practice,
  }) => GuidedView(topic: topic, top: top, practice: practice, child: this);
}

/// Keeps the editor mounted at the same size and position while a short hint
/// is on screen. A touch in the editor dismisses it without consuming the event.
class GuidedView extends StatefulWidget {
  const GuidedView({
    super.key,
    required this.topic,
    required this.child,
    this.top = 8,
    this.practice,
  });
  final GuideTopic? topic;
  final PracticeStep? practice;
  final Widget child;
  final double top;

  @override
  State<GuidedView> createState() => _GuidedViewState();
}

class _GuidedViewState extends State<GuidedView> with WidgetsBindingObserver {
  Timer? _timer;
  GuidePreferences? _store;
  bool _visible = false;
  bool _current = false;
  bool _active = true;
  final _touches = <int>{};

  PracticeStep? get _practice {
    final step = widget.practice;
    if (step == null ||
        !_active ||
        !_current ||
        _store?.shouldPractice(step.flow) != true) {
      return null;
    }
    return step;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _active =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = GuideScope.of(context);
    _current = ModalRoute.isCurrentOf(context) ?? true;
    _schedule();
  }

  @override
  void didUpdateWidget(GuidedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topic != widget.topic ||
        oldWidget.practice?.id != widget.practice?.id) {
      _cancel();
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_active == active) return;
    setState(() {
      _active = active;
      _touches.clear();
      _schedule();
    });
  }

  void _schedule() {
    final topic = widget.topic;
    final store = _store;
    if (_practice != null ||
        !_active ||
        !_current ||
        topic == null ||
        store == null ||
        !store.enabled) {
      _cancel();
      return;
    }
    if (_timer != null || !store.shouldShow(topic)) return;
    _timer = Timer(const Duration(milliseconds: 600), () {
      _timer = null;
      if (!mounted || !_current || !_active || !store.claim(topic)) return;
      setState(() => _visible = true);
      if (!MediaQuery.accessibleNavigationOf(context)) {
        _timer = Timer(const Duration(seconds: 7), _dismiss);
      }
    });
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _visible = false;
  }

  void _dismiss() {
    if (_visible) {
      setState(_cancel);
    } else {
      _cancel();
    }
  }

  void _releasePointer(PointerEvent event) {
    if (_touches.remove(event.pointer) && _touches.isEmpty) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_store == null) return widget.child;
    final practice = _practice;
    final hint = _visible ? widget.topic : null;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Listener(
          onPointerDown: (event) {
            _dismiss();
            if (practice != null &&
                _touches.add(event.pointer) &&
                _touches.length == 1) {
              setState(() {});
            }
          },
          onPointerUp: _releasePointer,
          onPointerCancel: _releasePointer,
          child: widget.child,
        ),
        if (practice != null)
          Positioned.fill(
            child: PracticeSpotlight(
              step: practice,
              touching: _touches.isNotEmpty,
              onSkip: () => _store!.complete(practice.flow),
            ),
          )
        else if (hint case final topic?)
          Positioned(
            top: widget.top,
            left: 10,
            right: 10,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Material(
                  key: const ValueKey('first-use-tip'),
                  color: const Color(0xFFFDF8F6),
                  elevation: 4,
                  shadowColor: const Color(0x550E0410),
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Semantics(
                    liveRegion: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const ValueKey('first-use-illustration'),
                            onTap: () {
                              _dismiss();
                              showGuideTopic(context, topic);
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      topic.hint,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        height: 1.45,
                                        color: Color(0xFF402832),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    '图解',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: Color(0xFF803E50),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: Color(0xFF803E50),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(
                          height: 18,
                          child: VerticalDivider(width: 1),
                        ),
                        TextButton(
                          key: const ValueKey('first-use-skip'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () {
                            _dismiss();
                            _store!.skipAll();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已跳过全部引导，可在首页「使用说明」里重新开启。'),
                              ),
                            );
                          },
                          child: const Text(
                            '全部跳过',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF705E63),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
