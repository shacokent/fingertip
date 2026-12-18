import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:offline_nail_demo/screens/live_makeup_page.dart';
import 'package:offline_nail_demo/screens/photo_makeup_page.dart';
import 'package:offline_nail_demo/services/makeup_drafts.dart';
import 'package:offline_nail_demo/services/makeup_recipes.dart';
import 'package:offline_nail_demo/widgets/makeup_catalog_picker.dart';

const _beauty = MethodChannel('yuying/beauty');
const _paths = MethodChannel('plugins.flutter.io/path_provider');

List<List<double>> _oval(double x, double y, double w, double h) => [
  for (var i = 0; i < 12; i++)
    [x + w * math.cos(i * math.pi / 6), y + h * math.sin(i * math.pi / 6)],
];

final _photo = {
  'width': 240,
  'height': 320,
  'faceCount': 1,
  'makeupRegions': {
    'outline': _oval(.50, .50, .22, .30),
    'eyeA': _oval(.40, .46, .05, .018),
    'eyeB': _oval(.60, .46, .05, .018),
    'outerLips': _oval(.50, .62, .076, .026),
  },
};

// Only replace platform calls. The production camera session, editor route,
// photo decoding, foreground checks and file cleanup all run here.
class _Camera {
  final directory = Directory.systemTemp.createTempSync('retake_test_');
  final frames = StreamController<dynamic>.broadcast(sync: true);
  final sessions = <int>[];
  final lenses = <String>[];
  final captures = <File>[];
  bool recognize = true;
  bool active = false;

  void face({int? session}) => frames.add({
    ..._photo,
    'type': 'frame',
    'timestampMs': 100,
    'sessionId': session ?? sessions.last,
    'mirrored': false,
  });

  File createShot() {
    final file = File('${directory.path}/shot-${captures.length}.png');
    file.writeAsBytesSync(img.encodePng(img.Image(width: 240, height: 320)));
    captures.add(file);
    return file;
  }

  Future<Object?> _handle(MethodCall call) async {
    final args = call.arguments as Map?;
    switch (call.method) {
      case 'startMakeup':
        active = true;
        sessions.add(args!['sessionId'] as int);
        lenses.add(args['lens'] as String);
        return {'mirrored': false, 'width': 240, 'height': 320};
      case 'stop':
        active = false;
        return null;
      case 'capturePhoto':
        expect(active, isTrue);
        expect(args!['sessionId'], sessions.last);
        return createShot().path;
      case 'analyzeImage':
        expect(active, isFalse);
        expect(File(args!['path'] as String).existsSync(), isTrue);
        return recognize ? _photo : {'faceCount': 0};
      default:
        throw MissingPluginException(call.method);
    }
  }

  void install(WidgetTester tester, {Size size = const Size(350, 720)}) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(_paths, (_) async => directory.path);
    messenger.setMockMethodCallHandler(_beauty, _handle);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(_beauty, null);
      messenger.setMockMethodCallHandler(_paths, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      await frames.close();
      directory.deleteSync(recursive: true);
    });
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  Future<void> open(WidgetTester tester) async {
    install(tester);
    var created = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMakeupPage(
          cameraEvents: frames.stream,
          previewBuilder: (context, onCreate) {
            if (!created) {
              created = true;
              WidgetsBinding.instance.addPostFrameCallback((_) => onCreate(1));
            }
            return const SizedBox.expand();
          },
        ),
      ),
    );
    await _until(tester, find.text('请保持单人入镜'));
  }
}

Future<void> _until(WidgetTester tester, Finder target) async {
  // File I/O and compute() finish on real time, unlike widget animations.
  for (int i = 0; i < 400 && target.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(target, findsOneWidget);
  await tester.pumpAndSettle();
}

Future<void> _snap(WidgetTester t, _Camera camera) async {
  camera.face();
  await t.pump();
  await t.tap(find.text('拍照'));
  await _until(
    t,
    camera.recognize
        ? find.byKey(const ValueKey('photo-draft'))
        : find.textContaining('只有一张清晰正脸'),
  );
  expect(find.byType(PhotoMakeupPage), findsOneWidget);
}

final _retake = find.byKey(const ValueKey('photo-retake'));

MakeupControls _controls(WidgetTester t) =>
    t.widget<MakeupControls>(find.byType(MakeupControls));

Future<void> _previewAgain(WidgetTester t, _Camera camera) async {
  await _until(t, find.text('请保持单人入镜'));
  expect(find.byType(PhotoMakeupPage), findsNothing);
  // One start per lens before the first shot, then one per retake.
  expect(camera.sessions.toSet(), hasLength(camera.captures.length + 2));
  expect(camera.lenses.skip(1), everyElement('rear'));
  expect(camera.active, isTrue);
  expect(camera.directory.listSync(), isEmpty);
}

Future<void> _close(WidgetTester t, _Camera camera) async {
  await t.pumpWidget(const SizedBox());
  await t.pumpAndSettle();
  expect(camera.active, isFalse);
  expect(t.takeException(), isNull);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _retakeLashes(
  WidgetTester t,
  _Camera camera, {
  required bool advice,
}) async {
  Finder key(String name) => find.byKey(ValueKey(name));
  camera.face();
  await t.pump();
  await t.tap(key(advice ? 'open-lash-advice' : 'open-lash-studio'));
  final ready = key(advice ? 'advice-apply' : 'lash-tab-style');
  await _until(t, ready);
  expect(camera.active, isFalse);
  if (advice) {
    await _tap(t, key('lash-goal-volume'));
  } else {
    await _tap(t, ready);
    await _tap(t, key('lash-style-2'));
  }
  await _tap(t, _retake);
  await _tap(t, find.text('继续编辑'));
  expect(ready, findsOneWidget);
  expect(camera.active, isFalse);
  await _tap(t, _retake);
  await t.tap(key('lash-discard-retake'));
  await _previewAgain(t, camera);
}

void main() {
  testWidgets(
    'saving before retake keeps edits, a saved draft has no camera action',
    (t) async {
      final camera = _Camera()..install(t, size: const Size(320, 568));
      final source = camera.createShot();
      final drafts = MakeupDrafts(
        root: Directory('${camera.directory.path}/drafts'),
      );
      addTearDown(drafts.dispose);
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('取景页'))));
      final nav = Navigator.of(t.element(find.text('取景页')));
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) => PhotoMakeupPage(
            initialPath: source.path,
            fromCamera: true,
            drafts: drafts,
          ),
        ),
      );
      await _until(t, find.byType(MakeupControls));
      await _tap(t, find.text('清透日常'));
      await _tap(t, _retake);
      expect(find.text('重拍前保存草稿？'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('photo-keep')));
      await _until(t, find.text('取景页'));
      final saved = drafts.items.single;
      expect(saved.source.existsSync(), isTrue);
      expect(saved.source.path, isNot(source.path));
      expect(saved.session?.first.$1.hasPigment, isTrue);
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) => PhotoMakeupPage(
            initialPath: saved.source.path,
            drafts: drafts,
            draft: saved,
          ),
        ),
      );
      await _until(t, find.byType(MakeupControls));
      expect(_retake, findsNothing);
      expect(find.byTooltip('更换照片'), findsOneWidget);
      expect(_controls(t).design.hasPigment, isTrue);
      await _close(t, camera);
    },
  );
  testWidgets(
    'successive live retakes after a valid shot, failed detection, photo edits and direct lash captures',
    (t) async {
      final camera = _Camera();
      await camera.open(t);
      await _tap(t, find.byTooltip('切换后摄'));
      expect(camera.lenses, ['front', 'rear']);
      await _tap(t, find.text('清透日常'));
      final live = _controls(t).design;
      expect(live.hasPigment, isTrue);
      await _tap(t, find.text('对比原肤'));
      await _snap(t, camera);
      expect(_controls(t).design, same(live));
      expect(camera.active, isFalse);
      // System back keeps the normal save prompt. The explicit retake below
      // does not ask to save the untouched, already-selected live look.
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('离开前保存草稿？'), findsOneWidget);
      await _tap(t, find.text('继续编辑'));
      await t.tap(_retake);
      await _previewAgain(t, camera);
      expect(_controls(t).design, same(live));
      expect(find.text('对比原肤'), findsOneWidget);

      // A late event from the previous session must not unlock the shutter.
      camera.face(session: camera.sessions[camera.sessions.length - 2]);
      await t.pump();
      await t.tap(find.text('拍照'));
      await t.pump();
      expect(camera.captures, hasLength(1));

      // A failed detection has its own retry without opening a file picker.
      camera.recognize = false;
      await _snap(t, camera);
      expect(find.byType(MakeupControls), findsNothing);
      await t.tap(_retake);
      await _previewAgain(t, camera);

      // The next photo can be edited. Cancelling keeps that photo and its
      // changes. Discarding returns to the original live look.
      camera.recognize = true;
      await _snap(t, camera);
      expect(camera.captures, hasLength(3));
      expect(_controls(t).design, same(live));
      await _tap(t, find.text('燕麦裸妆'));
      final edited = _controls(t).design;
      expect(edited, isNot(same(live)));
      await _tap(t, _retake);
      await _tap(t, find.text('继续编辑'));
      expect(_controls(t).design, same(edited));
      expect(camera.active, isFalse);
      expect(camera.captures.last.existsSync(), isTrue);
      await _tap(t, _retake);
      await t.tap(find.byKey(const ValueKey('photo-discard')));
      await _previewAgain(t, camera);
      expect(_controls(t).design, same(live));

      // These camera shortcuts open a second route above the photo editor.
      await _tap(t, find.text('美睫'));
      for (final advice in [false, true]) {
        await _retakeLashes(t, camera, advice: advice);
        expect(_controls(t).design, same(live));
      }
      expect(camera.captures, hasLength(5));
      await _close(t, camera);
    },
  );
}
