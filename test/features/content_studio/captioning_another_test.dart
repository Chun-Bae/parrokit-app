// 저장하고 같은 영상으로 클립을 하나 더 만드는 길(손님 눈 목록 49 '즈3', 12-27).
//
// 저장하면 화면이 닫히고 영상이 지워져서, 두 번째 클립부터도 영상을 처음부터 다시
// 골라야 했다. 틀리면 조용하다:
// - 앞 클립의 제목·자막이 섞여 들어간다
// - 앞 클립의 영상 파일까지 지워진다(앞 클립을 못 튼다)
// - 긴 영상이 기기에 남아 자리를 먹는다
//
// 실행: flutter test test/features/content_studio/captioning_another_test.dart
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/video_cut_service.dart';
import 'package:parrokit/features/content-studio/captioning/domain/models/video_part.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/sections/file_section.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _Wallet extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => null;
  @override
  int coins = 12;
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.root);
  final Directory root;
  @override
  Future<String?> getApplicationDocumentsPath() async => '${root.path}/docs';
  @override
  Future<String?> getApplicationSupportPath() async => root.path;
  @override
  Future<String?> getTemporaryPath() async => '${root.path}/tmp';
}

/// 잘라 낸 조각은 30초, 나머지는 한 시간.
class _Player extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  final lengths = <int, Duration>{};
  @override
  Future<void> init() async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = lengths.length + 1;
    lengths[id] = '${options.dataSource.uri}'.contains('_part')
        ? const Duration(seconds: 30)
        : const Duration(hours: 1);
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: lengths[playerId],
        size: const Size(640, 360),
      ));
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> seekTo(int playerId, Duration to) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

class _Picker extends FilePicker {
  String? path;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async =>
      FilePickerResult([PlatformFile(name: 'long.mp4', size: 3, path: path)]);
  @override
  Future<bool?> clearTemporaryFiles() async => true;
}

class _Vm extends CaptioningProvider {
  _Vm({
    required super.clipProvider,
    required super.userProvider,
    required super.collectionsDao,
  });
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);

  /// 어디를 잘랐는지 파일에 적어 둔다.
  @override
  final VideoCutService videoCut = VideoCutService(run: (arguments) async {
    await File(arguments.last)
        .writeAsString('from ${arguments[arguments.indexOf('-ss') + 1]}');
    return (ok: true, detail: '');
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppDatabase db;
  late _Picker picker;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('caption_another');
    for (final name in ['docs', 'tmp']) {
      Directory('${root.path}/$name').createSync();
    }
    PathProviderPlatform.instance = _Paths(root);
    VideoPlayerPlatform.instance = _Player();
    FilePicker.platform = picker = _Picker();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(
          const MethodChannel('plugins.justsoft.xyz/video_thumbnail'),
          (_) async => null)
      ..setMockStreamHandler(
          const EventChannel('flutter.arthenica.com/ffmpeg_kit_event'),
          MockStreamHandler.inline(onListen: (_, __) {}));
    db = AppDatabase.withExecutor(NativeDatabase.memory());
  });

  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 250 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  void write(CaptioningProvider vm, String title) {
    vm.titleCtl.text = title;
    vm.setSegmentAt(0,
        start: '00:00.000',
        end: '00:02.000',
        original: '$title line',
        pron: '',
        ko: '뜻');
  }

  Set<String> staged() {
    final dir = Directory('${root.path}/tmp/video_staging');
    if (!dir.existsSync()) return {};
    return {for (final f in dir.listSync()) f.path.split('/').last};
  }

  test('긴 영상 하나에서 앞 클립의 끝부터 이어 자르며 두 개를 만든다', () async {
    final vm = _Vm(
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
      collectionsDao: db.collectionsDao,
    );
    final asked = <int>[];
    VideoPart? next = const VideoPart(60000, 90000);
    vm.choosePart = (source, fromMs) async {
      asked.add(fromMs);
      return next;
    };
    picker.path = '${root.path}/tmp/long.mp4';
    File(picker.path!).writeAsBytesSync([1, 2, 3]);

    await vm.pickFromSandbox();
    expect(vm.picked, isNotNull);
    vm.collectionNameCtl.text = '드라마';
    vm.addTag('카페');
    vm.tagsCtl.text = '1화';
    write(vm, '첫 장면');
    next = const VideoPart(90000, 120000);
    await vm.save(another: true);

    expect(vm.toasts.last, '저장 완료!');
    expect(vm.shouldClose, isFalse);
    expect(vm.isSaving, isFalse);
    expect(asked, [0, 90000]);
    expect(vm.titleCtl.text, isEmpty);
    expect(vm.collectionNameCtl.text, '드라마');
    expect(vm.tags, ['카페', '1화']);
    expect(vm.tagsCtl.text, isEmpty);
    expect(vm.segmentForms, hasLength(1));
    expect(vm.segmentForms.single.originalCtl.text, isEmpty);
    expect(vm.another.value, 1);
    expect(vm.saveBlockedReason, isNotNull);

    write(vm, '둘째 장면');
    await vm.save();
    expect(vm.shouldClose, isTrue);

    final clips = await db.select(db.clips).get();
    expect(clips.map((c) => c.title), ['첫 장면', '둘째 장면']);
    expect(clips.map((c) => c.collectionId).toSet(), hasLength(1));
    expect([
      for (final c in clips)
        File('${root.path}/docs/${c.filePath}').readAsStringSync()
    ], [
      'from 60.000',
      'from 90.000'
    ], reason: '클립마다 제 부분이 남는다');
    expect((await db.select(db.segments).get()).map((s) => s.original),
        ['첫 장면 line', '둘째 장면 line']);

    vm.dispose();
    await until(() => staged().isEmpty);
    expect(staged(), isEmpty, reason: '긴 영상까지 치운다');
    await db.close();
    await deleteBusyFolder(root);
  });

  test('더 안 고르고 그만두면 묻지 않고 나갈 수 있고, 다음에 다시 나오지 않는다', () async {
    final vm = _Vm(
      clipProvider: ClipProvider(db, currentUid: () => null),
      userProvider: _Wallet(),
      collectionsDao: db.collectionsDao,
    );
    VideoPart? next = const VideoPart(60000, 90000);
    vm.choosePart = (source, fromMs) async => next;
    picker.path = '${root.path}/tmp/long.mp4';
    File(picker.path!).writeAsBytesSync([1, 2, 3]);
    await vm.pickFromSandbox();
    vm.collectionNameCtl.text = '드라마';
    write(vm, '첫 장면');
    next = null;
    await vm.save(another: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(vm.picked, isNotNull, reason: '쓰던 조각은 그대로');
    expect(vm.titleCtl.text, isEmpty, reason: '저장한 글이 되살아나지 않는다');
    expect(vm.isUntouchedNew, isTrue);
    expect(vm.closeResult, isTrue);
    vm.titleCtl.text = '둘째';
    expect(vm.isUntouchedNew, isFalse);
    vm.titleCtl.clear();

    vm.dispose();
    await until(() => staged().isEmpty);
    expect(staged(), isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((k) => k.startsWith('write_draft')), isEmpty);
    await db.close();
    await deleteBusyFolder(root);
  });

  // 자막 파일의 시각은 자르기 전 영상의 것이다(손님 눈 목록 50 '니3', 12-27).
  group('자른 영상의 자막 시각', () {
    late _Vm vm;
    late VideoPart next;

    String srt(Map<int, String> lines) => [
          for (final (i, line) in lines.entries.indexed)
            '${i + 1}\n'
                '00:${(line.key ~/ 60).toString().padLeft(2, '0')}:'
                '${(line.key % 60).toString().padLeft(2, '0')},000 --> '
                '00:${(line.key ~/ 60).toString().padLeft(2, '0')}:'
                '${(line.key % 60 + 2).toString().padLeft(2, '0')},000\n'
                '${line.value}\n',
        ].join('\n');

    List<String> rows() => [
          for (final f in vm.segmentForms)
            '${f.startCtl.text} ${f.originalCtl.text}|${f.koCtl.text}',
        ];

    Future<void> repick(VideoPart part) async {
      next = part;
      await vm.pickPart();
    }

    setUp(() async {
      vm = _Vm(
        clipProvider: ClipProvider(db, currentUid: () => null),
        userProvider: _Wallet(),
        collectionsDao: db.collectionsDao,
      );
      next = const VideoPart(600000, 630000);
      vm.choosePart = (source, fromMs) async => next;
      picker.path = '${root.path}/tmp/long.mp4';
      File(picker.path!).writeAsBytesSync([1, 2, 3]);
      await vm.pickFromSandbox();
      vm.collectionNameCtl.text = '드라마';
    });

    tearDown(() async {
      vm.dispose();
      await until(() => staged().isEmpty);
      await db.close();
      await deleteBusyFolder(root);
    });

    final movie = srt({
      1: 'Opening.',
      605: 'Hello.',
      620: 'Bye.',
      635: 'Next scene.',
      1200: 'The end.',
    });

    test('영화 자막에서 고른 부분의 줄만, 그 부분의 시각으로 들어간다', () {
      expect(vm.placeSubtitle(movie), '자막 2개를 넣었어요.');
      expect(rows(), ['00:05.000 Hello.|', '00:20.000 Bye.|']);
    });

    test('영상이 고른 시작보다 앞에서 시작하면 그만큼 뒤로 옮긴다', () async {
      // 자른 영상은 30초인데 25초를 달라고 했다. 5초 앞부터 든 것이다.
      await repick(const VideoPart(603000, 628000));
      expect(vm.partFromMs, 598000);
      vm.placeSubtitle(movie);
      expect(rows(), ['00:07.000 Hello.|', '00:22.000 Bye.|']);
    });

    test('파일에 그 부분이 없으면 어느 부분인지 말하고 그대로 둔다', () {
      write(vm, '손으로');
      expect(vm.placeSubtitle(srt({1: 'Opening.'})),
          '자막 파일에 이 부분(10:00 – 10:30)의 자막이 없어요.');
      expect(rows(), ['00:00.000 손으로 line|뜻']);
    });

    test('하나 더 만들면 다음 부분의 줄이 두 언어로 들어와 있다', () async {
      vm.placeSubtitle(movie);
      expect(vm.placeSubtitle(srt({605: '안녕.', 620: '잘 가.', 635: '다음 장면.'})),
          '해석 2개를 넣었어요.');
      vm.titleCtl.text = '첫 장면';
      next = const VideoPart(630000, 660000);
      await vm.save(another: true);
      expect(rows(), ['00:05.000 Next scene.|다음 장면.']);
      expect(vm.toasts.last, '자막 1개를 넣었어요.');
    });

    test('부분을 다시 고르면 구간이 따라 옮겨지고, 나간 줄은 돌아올 수 있다', () async {
      vm.placeSubtitle(movie);
      vm.segmentForms.first.pronCtl.text = '헬로';
      await repick(const VideoPart(615000, 645000));
      expect(rows(), ['00:05.000 Bye.|', '00:20.000 Next scene.|']);
      expect(vm.toasts.last, '자막 1개를 넣었어요. 이 부분 밖의 자막 1개는 뺐어요.');
      expect(vm.canUndoSegments, isFalse, reason: '되돌리면 옛 시각이 된다');

      await repick(const VideoPart(600000, 630000));
      expect(rows(), ['00:05.000 Hello.|', '00:20.000 Bye.|']);
      expect(vm.segmentForms.first.pronCtl.text, '헬로');
    });

    test('손으로 적은 구간도 따라가고, 시각이 없는 글은 남는다', () async {
      vm.setSegmentAt(0,
          start: '00:12.000',
          end: '00:14.000',
          original: 'Typed.',
          pron: '',
          ko: '');
      vm.addSegment();
      vm.segmentForms.last.originalCtl.text = 'No time yet.';
      await repick(const VideoPart(610000, 640000));
      expect(rows(), ['00:02.000 Typed.|', ' No time yet.|']);
    });

    test('아무것도 안 적었으면 다시 골라도 조용하다', () async {
      await repick(const VideoPart(610000, 640000));
      expect(vm.toasts, isEmpty);
      expect(vm.segmentForms, hasLength(1));
      expect(vm.segmentToShow.value, isNull);
    });

    test('넣은 것을 되돌리면 빼 둔 줄도 되돌아간다', () async {
      write(vm, '손으로');
      vm.placeSubtitle(movie);
      vm.undoSegments();
      expect(rows(), ['00:00.000 손으로 line|뜻']);
      await repick(const VideoPart(600000, 629000));
      expect(rows(), hasLength(1));
      expect(rows().single, contains('손으로'));
    });

    test('다른 영상을 고르면 앞 영상의 줄은 안 들어온다', () async {
      vm.placeSubtitle(movie);
      vm.replaceAllSegments(const []);
      vm.addSegment();
      File(picker.path!).writeAsBytesSync([4, 5, 6]);
      await vm.pickFromSandbox();
      expect(vm.toasts, isEmpty);
      await repick(const VideoPart(630000, 660000));
      expect(rows(), [' |']);
    });
  });

  testWidgets('단추를 누르면 닫히지 않고 빈 칸으로 다시 시작한다', (tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clips = ClipProvider(db, currentUid: () => null);
    final closed = <Object?>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<AppDatabase>.value(value: db),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        ChangeNotifierProvider<UserProvider>.value(value: _Wallet()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: CaptioningScreen(onClose: (result) async => closed.add(result)),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    final vm =
        tester.element(find.byType(FileSection)).read<CaptioningProvider>();
    final another =
        find.byKey(const ValueKey('save-and-another'), skipOffstage: false);
    expect(another, findsNothing, reason: '저장할 수 있을 때만 보인다');

    final video = File('${root.path}/v_part.mp4')..writeAsBytesSync([0, 1]);
    await tester.runAsync(() async {
      unawaited(vm.setExistingFile(video.path));
      await until(() => vm.picked != null && !vm.isVideoLoading);
    });
    vm.durationCtl.text = '30000';
    vm.collectionNameCtl.text = '드라마';
    write(vm, '첫 장면');
    await settle();
    await tester.ensureVisible(another);
    await settle();
    await tester.tap(another);
    // 컴퓨터가 바쁘면 저장이 오래 걸린다. 끝나면 바로 나온다.
    for (var i = 0; i < 200 && vm.another.value == 0; i++) {
      await settle();
    }

    expect(closed, isEmpty);
    expect(vm.titleCtl.text, isEmpty);
    expect(vm.picked?.path, video.path);
    expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        0);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('뒤로'));
    await settle();
    expect(closed, [true], reason: '묻지 않고, 저장한 것이 있다고 알리며 닫는다');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await pumpEventQueue();
      expect(await db.select(db.clips).get(), hasLength(1));
      clips.dispose();
      await db.close();
      await deleteBusyFolder(root);
    });
  });
}
