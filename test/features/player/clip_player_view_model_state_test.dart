// 클립 플레이어 ViewModel: 설정 기억, 못 여는 클립, 화면 쪽 구간 지키기(정리 잡 반복 247).
//
// 재사용·dispose 테스트가 '다시 읽느냐'만 봤다. 여기서는 그 밖을 본다.
//
// - 처음 열 때 기기에 기억한 설정(전체 재생·반복·자막·속도·한 줄씩 멈춤)을 따른다
// - 바꾸면 기기에 기억한다(다음에 열 때 그대로)
// - 클립이 없으면 '찾을 수 없어요', 읽다 넘어지면 원문 대신 풀어 쓴 말
// - 제목이 비면 '재생'
// - 구간을 **직접 다루지 않는** 플레이어(옛 video_player)면 화면이 0.2초마다
//   보며 구간 끝에서 되돌리거나 멈춘다. 새 플레이어면 손대지 않는다
// - 전체 재생에서는 자리에 맞춰 지금 구간이 따라가고, 한 줄씩 멈춤이면 줄 끝에서 멈춘다
// - (반복 332) 스스로 이어 가지 않는 플레이어면 앱을 내릴 때 소리로 넘기고 돌아오면
//   영상으로 되돌린다. 화면을 나갈 때는 듣던 것을 앱에 넘긴다(이어 듣기)
//
// 실행: flutter test test/features/player/clip_player_view_model_state_test.dart
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';
import 'package:parrokit/features/collection/clip/player/domain/segment_lines.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_player_view_model.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Engine extends ChangeNotifier implements ClipPlayerEngine {
  final calls = <String>[];
  bool ready = true;
  bool playing = false;
  bool clipRange = false;
  Duration pos = Duration.zero;

  /// 앱을 내려도 스스로 이어 가는지(새 플레이어는 참, 옛 video_player는 거짓).
  bool keepsBg = true;

  @override
  bool get keepsPlayingInBackground => keepsBg;
  @override
  bool get handlesClipRange => clipRange;
  @override
  bool get isReady => ready;
  @override
  bool get isPlaying => playing;
  @override
  Duration get position => pos;
  @override
  Duration get duration => const Duration(seconds: 10);
  @override
  double get aspectRatio => 16 / 9;
  @override
  Size get size => const Size(1280, 720);
  @override
  String get title => '';
  @override
  Future<void> open(String absolutePath,
      {double speed = 1.0, String title = ''}) async {
    calls.add('open speed=$speed title=$title');
  }

  @override
  Future<void> play() async {
    calls.add('play');
    playing = true;
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
  }

  @override
  Future<void> seekTo(Duration position) async {
    calls.add('seek ${position.inMilliseconds}');
    onSeek?.call();
  }

  /// 옮기는 중에(자리는 아직 옛날 그대로) 할 일.
  void Function()? onSeek;
  @override
  Future<void> setSpeed(double speed) async => calls.add('speed $speed');
  @override
  Future<void> setLooping(bool value) async => calls.add('looping $value');
  @override
  Future<void> setRange(
          {Duration? clipBegin, Duration? clipEnd, bool loop = false}) async =>
      calls.add('range');
  @override
  Future<void> close() async {}
  @override
  Widget surface() => const SizedBox();
  @override
  Future<void> dispose() async => super.dispose();
}

/// 소리를 내지 않고 부른 것만 적는 가짜 핸들러.
class _Handler extends BaseAudioHandler implements LocalSourceAudioHandler {
  final calls = <String>[];
  @override
  Duration position = Duration.zero;

  @override
  Future<void> prepareSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
  }) async =>
      calls.add('prepare');

  @override
  Future<void> loadSourceLocal({
    required String absolutePath,
    double speed = 1.0,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
    String? title,
    String? subtitle,
    Uri? artUri,
    bool sourceReady = false,
    List<ClipLine> lines = const [],
  }) async =>
      calls.add('load');

  // 진짜 핸들러처럼 틀고 있는지를 상태로도 알린다. 앱으로 돌아올 때 이것을 보고
  // 이어 틀지 정한다.
  @override
  Future<void> play() async {
    calls.add('play');
    playbackState.add(playbackState.value.copyWith(playing: true));
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playbackState.add(playbackState.value.copyWith(playing: false));
  }

  @override
  Duration? clipBegin;

  @override
  Future<void> seekInFile(Duration position) async =>
      calls.add('seek ${position.inMilliseconds}');
  @override
  Future<void> stop() async => calls.add('stop');
}

/// 앱 폴더를 임시 폴더로.
class _Folders extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Folders(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getTemporaryPath() async => path;
}

/// 화면을 나갈 때 넘겨받은 것만 적는 '이어 듣기'.
class _Background extends BackgroundPlaybackProvider {
  _Background() : super(handler: () async => _Handler());

  final taken = <Map<String, Object?>>[];

  @override
  Future<void> takeOver({
    required int clipId,
    required String title,
    required String absolutePath,
    required Duration position,
    required double speed,
    Duration? clipBegin,
    Duration? clipEnd,
    bool loop = false,
    Uri? artUri,
    List<ClipLine> lines = const [],
  }) async {
    taken.add({
      'clipId': clipId,
      'title': title,
      'path': absolutePath,
      'position': position,
      'speed': speed,
      'begin': clipBegin,
      'end': clipEnd,
      'loop': loop,
      'art': artUri,
      'lines': lines,
    });
  }
}

class _Throwing extends ClipProvider {
  _Throwing(super.db);
  @override
  Future<ClipView?> fetchClipById(int clipId) async =>
      throw StateError('Bad state: sqlite internal');
}

/// 서버에만 있는 클립. [online]이 아니면 못 받는다.
class _ServerOnly extends ClipProvider {
  _ServerOnly(super.db);
  bool online = false;
  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    if (!online) throw const UserFileStorageException('파일을 받지 못했어요.');
    return super.fetchClipById(clipId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late String videoPath;
  late AppDatabase db;

  // AppConfig는 앱 전체가 나눠 쓰는 값이다. 테스트마다 처음으로 되돌린다.
  void resetConfig() {
    AppConfig.playWholeClip = false;
    AppConfig.loopSegment = false;
    AppConfig.showSubtitles = true;
    AppConfig.defaultPlaybackRate = 1.0;
    AppConfig.pauseEachLine = false;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetConfig();
    final file =
        File('${Directory.systemTemp.path}/parrokit_vm_state_test.mp4');
    file.writeAsBytesSync(<int>[0]);
    videoPath = file.path;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
  });
  tearDown(() async {
    resetConfig();
    await db.close();
  });

  Future<int> seed({String title = '여행'}) async {
    final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: title,
          filePath: videoPath,
          durationMs: 10000,
          collectionId: const Value(null),
        ));
    for (final (s, e) in [(1000, 2000), (3000, 4000)]) {
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: clipId,
          startMs: s,
          endMs: e,
          original: '',
          pron: '',
          trans: ''));
    }
    return clipId;
  }

  Future<ClipPlayerViewModel> open(_Engine engine, int clipId,
      {ClipProvider? provider}) async {
    final vm = ClipPlayerViewModel(
        clipId: clipId,
        clipProvider: provider ?? ClipProvider(db),
        audioHandler: () async => _Handler(),
        engine: engine);
    addTearDown(vm.dispose);
    // 전체 테스트를 돌려 컴퓨터가 바쁘면 50ms 안에 못 열 때가 있다(12-26).
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!vm.isLoading) break;
    }
    return vm;
  }

  group('설정', () {
    test('처음 열 때 기억한 설정을 따른다', () async {
      AppConfig.playWholeClip = true;
      AppConfig.loopSegment = true;
      AppConfig.showSubtitles = false;
      AppConfig.defaultPlaybackRate = 0.75;
      AppConfig.pauseEachLine = true;
      final engine = _Engine();
      final vm = await open(engine, await seed());
      expect(vm.scope, PlayScope.full);
      expect(vm.loopSegment, isTrue);
      expect(vm.showSubtitles, isFalse);
      expect(vm.playbackRate, 0.75);
      expect(vm.pauseEachLine, isTrue);
      expect(engine.calls.first, 'open speed=0.75 title=여행');
    });

    test('바꾸면 기기에 기억한다', () async {
      final vm = await open(_Engine(), await seed());
      await vm.toggleScope();
      await vm.toggleLoop();
      vm.toggleSubtitles();
      await vm.setPlaybackRate(1.25);
      vm.togglePauseEachLine();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(AppConfig.playWholeClip, isTrue);
      expect(AppConfig.loopSegment, isTrue);
      expect(AppConfig.showSubtitles, isFalse);
      expect(AppConfig.defaultPlaybackRate, 1.25);
      expect(AppConfig.pauseEachLine, isTrue);
      final prefs = await SharedPreferences.getInstance();
      // 저장 이름이 값 이름과 다르다(segmentLoop = 전체 재생, repeatAll = 반복).
      // 바꾸면 이미 기억한 설정을 잃는다 — 지금 이름 그대로 둔다.
      expect(prefs.getBool('segmentLoop'), isTrue);
      expect(prefs.getBool('repeatAll'), isTrue);
      expect(prefs.getBool('showSubtitles'), isFalse);
      expect(prefs.getDouble('defaultPlaybackRate'), 1.25);
      expect(prefs.getBool('pauseEachLine'), isTrue);
    });

    test('모드만 바꿔도 기억한다', () async {
      final vm = await open(_Engine(), await seed());
      await vm.toggleScope();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('segmentLoop'), isTrue);
    });

    test('두 번 뒤집으면 처음 값으로 기억한다', () async {
      final vm = await open(_Engine(), await seed());
      await vm.toggleLoop();
      await vm.toggleLoop();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(AppConfig.loopSegment, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('repeatAll'), isFalse);
    });
  });

  group('여는 길', () {
    test('열리면 첫 구간 처음으로 가고 제목을 단다', () async {
      final engine = _Engine();
      final vm = await open(engine, await seed());
      expect(vm.isLoading, isFalse);
      expect(vm.isInitialized, isTrue);
      expect(vm.appBarTitle, '여행');
      expect(vm.segments, hasLength(2));
      expect(vm.clip?.title, '여행');
      expect(engine.calls, contains('seek 1000'));
    });

    // '전체'와 '반복'을 켜 둔 채 새로 열면, 켜져 보이는데 끝에서 멈췄다(손님 눈
    // 목록 28 '토2', 12-26 에뮬레이터).
    test('전체를 반복하도록 골라 뒀으면 연 뒤에도 끝에서 되돌린다', () async {
      for (final (whole, loop, expected) in [
        (true, true, true),
        (true, false, false),
        (false, true, false), // 한 줄만 들을 때는 화면이 되돌린다
      ]) {
        AppConfig.playWholeClip = whole;
        AppConfig.loopSegment = loop;
        final engine = _Engine();
        await open(engine, await seed());
        expect(engine.calls.where((c) => c.startsWith('looping')),
            ['looping $expected'],
            reason: '전체 $whole 반복 $loop');
      }
    });

    test('제목이 비면 재생', () async {
      final vm = await open(_Engine(), await seed(title: ''));
      expect(vm.appBarTitle, '재생');
    });

    test('클립이 없으면 찾을 수 없다고 하고 비운다', () async {
      final vm = await open(_Engine(), 999);
      expect(vm.errorMessage, '클립을 찾을 수 없어요.');
      expect(vm.isLoading, isFalse);
      expect(vm.isInitialized, isFalse);
      expect(vm.clip, isNull);
      expect(vm.segments, isEmpty);
    });

    test('영상 파일만 없으면 다시 고를 수 있다고 알린다', () async {
      final id = await seed();
      File(videoPath).deleteSync();
      final vm = await open(_Engine(), id);
      expect(vm.videoMissing, isTrue);
      expect(vm.errorMessage, '이 기기에 영상 파일이 없어요.');

      // 다시 골라 저장하고 돌아오면 그대로 열린다.
      File(videoPath).writeAsBytesSync([0]);
      await vm.reloadAfterEdit();
      expect(vm.videoMissing, isFalse);
      expect(vm.errorMessage, isNull);
      expect(vm.segments, hasLength(2));
    });

    // 비행기에서 안 받아 둔 클립을 열면 지워진 줄 알았다(손님 눈 목록 37 '베2').
    test('인터넷이 없어 못 받은 것은 따로 알리고, 이어지면 다시 연다', () async {
      final provider = _ServerOnly(db);
      final real = internetLookup;
      addTearDown(() => internetLookup = real);
      internetLookup = () async => provider.online;
      final vm = await open(_Engine(), await seed(), provider: provider);
      expect(vm.needsInternet, isTrue);
      expect(vm.videoMissing, isFalse);

      provider.online = true;
      vm.retry();
      expect(vm.errorMessage, isNull);
      expect(vm.isLoading, isTrue);
      for (var i = 0; i < 100 && vm.isLoading; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(vm.needsInternet, isFalse);
      expect(vm.segments, hasLength(2));
    });

    test('인터넷이 되는데 못 받은 것은 인터넷 탓을 하지 않는다', () async {
      final real = internetLookup;
      addTearDown(() => internetLookup = real);
      internetLookup = () async => true;
      final vm = await open(_Engine(), await seed(), provider: _ServerOnly(db));
      expect(vm.needsInternet, isFalse);
      expect(vm.errorMessage, isNotNull);
    });

    test('읽다 넘어지면 원문 대신 풀어 쓴 말', () async {
      final vm = await open(_Engine(), 1, provider: _Throwing(db));
      expect(vm.errorMessage, isNot(contains('sqlite')));
      expect(vm.errorMessage, contains('클립을 열지 못했어요'));
      expect(vm.videoMissing, isFalse);
      expect(vm.isLoading, isFalse);
      expect(vm.clip, isNull);
    });
  });

  group('화면 쪽 구간 지키기(구간을 직접 다루지 않는 플레이어)', () {
    // 되풀이해 보는 사람은 손을 안 댄다. 폰이 정한 시간에 화면이 꺼졌다(손님 눈
    // 목록 29 '수2', 12-26).
    test('트는 동안 화면을 켜 두고, 멈추거나 나가면 놓는다', () async {
      final sent = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('parrokit/screen_on'),
              (call) async {
        sent.add(call.arguments);
        return null;
      });
      addTearDown(KeepScreenOn.reset);
      KeepScreenOn.start();
      final engine = _Engine();
      final vm = ClipPlayerViewModel(
          clipId: await seed(),
          clipProvider: ClipProvider(db),
          audioHandler: () async => _Handler(),
          engine: engine);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      engine.playing = false;
      engine.notifyListeners();
      sent.clear();

      engine.playing = true;
      engine.notifyListeners();
      expect(sent, [true]);
      engine.playing = false;
      engine.notifyListeners();
      expect(sent, [true, false]);
      engine.playing = true;
      engine.notifyListeners();
      vm.dispose();
      expect(sent, [true, false, true, false]);
    });

    test('끝을 지나면 반복이면 처음으로 가서 튼다', () async {
      AppConfig.loopSegment = true;
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.pos = const Duration(milliseconds: 2000);
      engine.notifyListeners();
      expect(engine.calls, ['seek 1000', 'play']);
    });

    test('반복이 아니면 끝에서 멈추고 끝 자리에 둔다', () async {
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.pos = const Duration(milliseconds: 2100);
      engine.notifyListeners();
      expect(engine.calls, ['pause', 'seek 2000']);
    });

    // 끝나고 멈춘 자리가 끝에서 조금 못 미치게 읽힐 때가 있다. 그때 재생을 누르면
    // 남은 0.2초만 틀고 바로 멈춰 단추가 안 먹는 것 같았다(손님 눈 목록 27 '조2').
    test('끝나서 멈춘 뒤에 재생을 누르면 자리가 조금 모자라게 읽혀도 처음부터 튼다', () async {
      final engine = _Engine();
      final vm = await open(engine, await seed());
      engine.pos = const Duration(milliseconds: 2000);
      engine.notifyListeners();
      engine
        ..playing = false
        ..pos = const Duration(milliseconds: 1850)
        ..calls.clear();
      await vm.playPause();
      expect(engine.calls, ['seek 1000', 'play']);

      // 손으로 멈춘 자리에서는 그 자리부터 잇는다.
      engine
        ..playing = false
        ..pos = const Duration(milliseconds: 1850)
        ..calls.clear();
      await vm.playPause();
      expect(engine.calls, ['play']);
    });

    // 고른 구간이 먼저 바뀌고 자리는 조금 뒤에 옮겨진다. 그 사이에 자리를 보면
    // 새 구간의 끝을 넘은 것으로 읽혀 새 구간 끝에 멈춰 섰다('조2', 12-26).
    test('뒤 구간에서 앞 구간으로 옮기는 사이에는 끝을 지키지 않는다', () async {
      final engine = _Engine();
      final vm = await open(engine, await seed());
      await vm.nextSegment();
      engine
        ..playing = true
        ..pos = Duration(milliseconds: vm.currentSegment.startMs + 500)
        ..calls.clear()
        // 진짜 플레이어는 옮기는 동안 잠깐 '재생 아님'이라고 알린다.
        ..onSeek = () {
          engine.playing = false;
          engine.notifyListeners();
        };
      await vm.prevSegment();
      expect(vm.segIndex, 0);
      expect(engine.calls, ['seek 1000', 'play']);
      expect(vm.stoppedAtSegmentEnd, isFalse);
    });

    test('틀던 중 처음보다 앞이면 처음으로, 멈춰 있으면 그대로', () async {
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.pos = const Duration(milliseconds: 500);
      engine.notifyListeners();
      expect(engine.calls, isEmpty);
      engine.playing = true;
      engine.notifyListeners();
      expect(engine.calls, ['seek 1000']);
    });

    test('구간 안이면 손대지 않는다', () async {
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.playing = true;
      engine.pos = const Duration(milliseconds: 1500);
      engine.notifyListeners();
      expect(engine.calls, isEmpty);
    });

    test('구간을 직접 다루는 플레이어면 끝을 지나도 손대지 않는다', () async {
      final engine = _Engine()..clipRange = true;
      await open(engine, await seed());
      engine.calls.clear();
      engine.pos = const Duration(milliseconds: 2500);
      engine.notifyListeners();
      expect(engine.calls, isEmpty);
    });
  });

  group('전체 재생', () {
    test('자리에 맞춰 지금 구간이 따라간다', () async {
      AppConfig.playWholeClip = true;
      final engine = _Engine();
      final vm = await open(engine, await seed());
      engine.pos = const Duration(milliseconds: 3500);
      engine.notifyListeners();
      expect(vm.segIndex, 1);
      // 구간 사이에서는 그대로 둔다.
      engine.pos = const Duration(milliseconds: 4500);
      engine.notifyListeners();
      expect(vm.segIndex, 1);
    });

    test('한 줄씩 멈춤이면 틀던 줄 끝에서 멈춘다', () async {
      AppConfig.playWholeClip = true;
      AppConfig.pauseEachLine = true;
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.playing = true;
      engine.pos = const Duration(milliseconds: 1500);
      engine.notifyListeners();
      engine.pos = const Duration(milliseconds: 2050);
      engine.notifyListeners();
      expect(engine.calls, ['pause', 'seek 2000']);
    });

    // 끝을 알아챘을 때는 이미 다음 줄에 0.1초쯤 들어가 있다. 전에는 거기 멈춰서
    // 따라 말하려는데 다음 줄 자막이 떴다(손님 눈 목록 28 '초2', 12-26).
    group('한 줄씩 멈춤: 줄이 바로 이어질 때', () {
      late _Engine engine;
      late ClipPlayerViewModel vm;

      void at(int ms) {
        engine.pos = Duration(milliseconds: ms);
        engine.notifyListeners();
      }

      setUp(() async {
        AppConfig.playWholeClip = true;
        AppConfig.pauseEachLine = true;
        final clipId = await seed();
        // 1.0~2.0, 2.05~2.15(아주 짧은 줄), 3.0~4.0
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: clipId,
            startMs: 2050,
            endMs: 2150,
            original: '',
            pron: '',
            trans: ''));
        engine = _Engine();
        vm = await open(engine, clipId);
        engine
          ..playing = true
          ..onSeek = () {
            final to = int.parse(engine.calls.last.split(' ').last);
            engine.pos = Duration(milliseconds: to);
            engine.notifyListeners();
          };
        at(1500);
        engine.calls.clear();
        at(2120);
      });

      test('멈춘 동안 방금 들은 줄을 보여 주고, 다음 줄은 처음부터 들린다', () async {
        expect(engine.playing, isFalse);
        expect(vm.segIndex, 0);
        expect(engine.pos.inMilliseconds, 2000);
        at(2000);
        expect(vm.segIndex, 0);

        engine.calls.clear();
        await vm.playPause();
        expect(engine.calls, ['play']);
        // 다시 튼 자리가 끝보다 조금 앞으로 읽혀도 또 멈추지 않는다.
        at(1960);
        at(2010);
        expect(engine.calls, ['play']);
        at(2100);
        expect(vm.segIndex, 1);
        at(2200);
        expect(engine.playing, isFalse, reason: '짧은 줄 뒤에서도 멈춘다');
        expect(vm.segIndex, 1);
      });

      test('멈춘 뒤의 다음 구간은 바로 다음 줄이다', () async {
        await vm.nextSegment();
        expect(vm.segIndex, 1);
        expect(engine.pos.inMilliseconds, 2050);
      });

      test('같은 줄을 다시 들으면 그 줄 끝에서 또 멈춘다', () async {
        await vm.jumpToSegment(0, autoplay: true);
        expect(vm.segIndex, 0);
        expect(engine.playing, isTrue);
        at(1900);
        at(2080);
        expect(engine.playing, isFalse);
        expect(vm.segIndex, 0);
      });

      test('멈춘 채 막대를 끌면 그 자리의 줄로 간다', () async {
        await vm.seekTo(const Duration(milliseconds: 3500));
        expect(vm.segIndex, 2);
      });

      test('앞 줄을 누르면 옮기는 사이의 옛 자리 때문에 멈추지 않는다', () async {
        await vm.jumpToSegment(2, autoplay: true);
        at(3500);
        engine.calls.clear();
        await vm.jumpToSegment(0);
        expect(engine.calls, ['seek 1000', 'play']);
        expect(vm.segIndex, 0);
      });
    });

    test('한 줄씩 멈춤이 꺼져 있으면 멈추지 않는다', () async {
      AppConfig.playWholeClip = true;
      final engine = _Engine();
      await open(engine, await seed());
      engine.calls.clear();
      engine.playing = true;
      engine.pos = const Duration(milliseconds: 1500);
      engine.notifyListeners();
      engine.pos = const Duration(milliseconds: 2050);
      engine.notifyListeners();
      expect(engine.calls, isEmpty);
    });
  });

  test('스스로 이어 가는 플레이어면 앱을 내려도 소리 전용으로 안 넘긴다', () async {
    final engine = _Engine()..playing = true;
    final vm = await open(engine, await seed());
    engine.calls.clear();
    await vm.handleAppLifecycleChange(AppLifecycleState.paused);
    expect(vm.isBackground, isFalse);
    expect(engine.calls, isEmpty);
  });

  // ── 반복 332: 스스로 이어 가지 않는 플레이어(옛 video_player) ─────────
  //
  // 앱을 내리면 영상이 멈추므로 소리 핸들러로 넘겨 이어 듣게 하고, 돌아오면
  // 영상으로 되돌린다(5차, 사용자 요청).
  group('앱을 내렸다 돌아오기(스스로 이어 가지 않는 플레이어)', () {
    late _Engine engine;
    late _Handler handler;
    late ClipPlayerViewModel vm;

    Future<void> start({bool playing = true}) async {
      engine = _Engine()..keepsBg = false;
      handler = _Handler();
      vm = ClipPlayerViewModel(
          clipId: await seed(),
          clipProvider: ClipProvider(db),
          engine: engine,
          audioHandler: () async => handler);
      addTearDown(vm.dispose);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      engine
        ..playing = playing
        ..pos = const Duration(milliseconds: 1500)
        ..calls.clear();
    }

    test('틀던 중에 내리면 영상을 멈추고 소리로 넘겨 바로 튼다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);

      expect(vm.isBackground, isTrue);
      expect(vm.bgPlaying, isTrue);
      expect(engine.calls, ['pause']);
      expect(handler.calls, ['load', 'seek 1500', 'play']);
    });

    test('멈춰 있을 때 내리면 아무 일도 없다', () async {
      await start(playing: false);
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      expect(vm.isBackground, isFalse);
      expect(engine.calls, isEmpty);
      expect(handler.calls, isEmpty);
    });

    // 멈춘 클립을 두고 나간 뒤 이어폰 단추를 누르면 안 보이는 화면의 영상이 틀어져,
    // 재생 카드도 없이 소리만 났다('토2', 12-26 에뮬레이터).
    group('멈춘 채 나간 뒤 이어폰 단추로 이으면', () {
      test('영상이 아니라 소리로 잇고, 돌아오면 영상이 이어진다', () async {
        await start(playing: false);
        await vm.handleAppLifecycleChange(AppLifecycleState.paused);
        await vm.continueWhileAway();
        expect(vm.isBackground, isTrue);
        expect(engine.calls, isNot(contains('play')));
        expect(handler.calls, ['load', 'seek 1500', 'play']);

        engine.calls.clear();
        handler.position = const Duration(milliseconds: 1800);
        await vm.handleAppLifecycleChange(AppLifecycleState.resumed);
        expect(vm.isBackground, isFalse);
        expect(engine.calls, ['seek 1800', 'speed 1.0', 'play']);
      });

      test('줄 끝이나 영상 끝에 멈춰 있었으면 처음부터', () async {
        await start(playing: false);
        engine.pos = const Duration(milliseconds: 2000);
        await vm.continueWhileAway();
        expect(engine.calls, contains('seek 1000'));

        await start(playing: false);
        await vm.toggleScope();
        engine
          ..pos = engine.duration
          ..calls.clear();
        await vm.continueWhileAway();
        expect(engine.calls, contains('seek 0'));
      });

      test('이미 소리로 넘겼거나 스스로 이어 가는 플레이어면 아무 일도 없다', () async {
        await start();
        await vm.handleAppLifecycleChange(AppLifecycleState.paused);
        handler.calls.clear();
        await vm.continueWhileAway();
        expect(handler.calls, isEmpty);

        await start(playing: false);
        engine.keepsBg = true;
        await vm.continueWhileAway();
        expect(handler.calls, isEmpty);
      });
    });

    test('돌아오면 소리를 멈추고 듣던 자리에서 영상을 이어 튼다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      engine.calls.clear();
      handler
        ..calls.clear()
        ..position = const Duration(milliseconds: 1800);

      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(vm.isBackground, isFalse);
      expect(handler.calls, ['stop']);
      expect(engine.calls, ['seek 1800', 'speed 1.0', 'play']);
    });

    // 알림에서 멈춘 클립이 앱을 여는 순간 다시 재생됐다(손님 눈 목록 7 '조',
    // 12-24 에뮬레이터). 나가기 전에 틀고 있었다는 것만 보고 틀었다.
    test('밖에 있는 동안 알림·이어폰으로 멈췄으면 돌아와서 저절로 틀지 않는다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await handler.pause(); // 알림의 멈춤 단추
      engine.calls.clear();
      handler
        ..calls.clear()
        ..position = const Duration(milliseconds: 1800);

      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(vm.isBackground, isFalse);
      expect(handler.calls, ['stop']);
      // 듣던 자리로는 맞추되 틀지는 않는다.
      expect(engine.calls, ['seek 1800', 'speed 1.0']);
    });

    // 다른 앱에서 글을 공유하면 문장 추가 창 뒤에서 클립이 다시 재생됐다(손님 눈
    // 목록 21 '마2', 12-25 에뮬레이터).
    test('공유한 글을 적는 창이 떠 있으면 돌아와도 틀지 않고, 닫히면 튼다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      engine.calls.clear();
      // 돌아옴이 다 끝나기 전에 창이 뜬다.
      final back = vm.handleAppLifecycleChange(AppLifecycleState.resumed);
      await vm.setCovered(true);
      await back;
      expect(engine.playing, isFalse);
      expect(engine.calls, isNot(contains('play')));

      await vm.setCovered(false);
      expect(engine.playing, isTrue);
    });

    test('돌아와서 틀기 시작한 뒤에 창이 떠도 멈추고, 닫히면 잇는다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);
      expect(engine.playing, isTrue);

      await vm.setCovered(true);
      expect(engine.playing, isFalse);
      // 적다가 다른 앱에 한 번 더 다녀와도 그대로다.
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);
      expect(engine.playing, isFalse);

      await vm.setCovered(false);
      expect(engine.playing, isTrue);
    });

    test('멈춰 둔 클립은 창이 닫혀도 저절로 틀지 않는다', () async {
      await start(playing: false);
      await vm.setCovered(true);
      await vm.setCovered(false);
      expect(engine.calls, isEmpty);
      expect(handler.calls, isEmpty);
    });

    test('돌아온 뒤 한 번 더 돌아옴이 와도 다시 틀지 않는다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);
      engine.calls.clear();
      handler.calls.clear();

      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(engine.calls, isEmpty);
      expect(handler.calls, isEmpty);
    });

    // 내림 알림은 돌아옴 없이 두 번 올 수 있다. 두 번째가 '틀던 중이었다'를
    // 지우면 돌아와도 소리 모드에 남는다.
    test('내린 채로 내림이 한 번 더 와도 돌아오면 영상으로 되돌린다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      expect(handler.calls, ['load', 'seek 1500', 'play'], reason: '또 넘기지 않는다');

      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(vm.isBackground, isFalse);
      expect(engine.calls.last, 'play');
    });

    // 한 번 내렸다 돌아온 일이 다음 번까지 남으면, 그 뒤에 직접 켠 소리 모드가
    // 앱을 오갈 때 꺼진다.
    test('내렸다 돌아온 뒤에 직접 켠 소리 모드도 그대로다', () async {
      await start();
      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);
      await vm.enterAudioOnlyMode();
      engine.calls.clear();
      handler.calls.clear();

      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(vm.isBackground, isTrue);
      expect(engine.calls, isEmpty);
      expect(handler.calls, isEmpty);
    });

    // 사용자가 '소리만 듣기'를 직접 켜 둔 것은 앱을 오가도 그대로여야 한다.
    test('직접 켠 소리 모드는 내렸다 돌아와도 그대로다', () async {
      await start(playing: false);
      await vm.enterAudioOnlyMode();
      engine.calls.clear();
      handler.calls.clear();

      await vm.handleAppLifecycleChange(AppLifecycleState.paused);
      await vm.handleAppLifecycleChange(AppLifecycleState.resumed);

      expect(vm.isBackground, isTrue);
      expect(engine.calls, isEmpty);
      expect(handler.calls, isEmpty);
    });
  });

  // dispose는 기다릴 수 없어서, 필요한 값을 먼저 읽어 '이어 듣기'에 넘긴다.
  group('화면을 나갈 때 듣던 것을 넘긴다', () {
    late _Engine engine;
    late _Handler handler;
    late _Background background;

    Future<ClipPlayerViewModel> start(
        {bool keepsBg = false, bool withBackground = true}) async {
      engine = _Engine()..keepsBg = keepsBg;
      handler = _Handler();
      background = _Background();
      addTearDown(background.dispose);
      final vm = ClipPlayerViewModel(
          clipId: await seed(title: '아침 인사'),
          clipProvider: ClipProvider(db),
          background: withBackground ? background : null,
          engine: engine,
          audioHandler: () async => handler);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      engine
        ..playing = true
        ..pos = const Duration(milliseconds: 1500)
        ..calls.clear();
      return vm;
    }

    Future<void> leave(ClipPlayerViewModel vm) async {
      vm.dispose();
      await Future<void>.delayed(Duration.zero);
    }

    // 표지를 옛 목록 화면이 채우던 곳에서만 찾아, 지금 보관함에서 열면 잠금
    // 화면 카드에 늘 그림이 없었다(손님 눈 목록 27 '조2', 12-26).
    test('목록 화면을 거치지 않아도 표지를 찾아 넘기고, 저장된 클립은 그대로 둔다', () async {
      final folder = Directory.systemTemp.createTempSync('player_thumb');
      addTearDown(() => folder.deleteSync(recursive: true));
      final before = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Folders(folder.path);
      addTearDown(() => PathProviderPlatform.instance = before);
      File('${folder.path}/thumb.jpg').writeAsBytesSync([1, 2, 3]);
      File('${folder.path}/a.mp4').writeAsBytesSync([0]);

      engine = _Engine()..keepsBg = false;
      background = _Background();
      addTearDown(background.dispose);
      final clipId = await seed();
      await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
          const ClipsCompanion(
              filePath: Value('a.mp4'), thumbnailFilePath: Value('thumb.jpg')));
      final saved = await db.select(db.clips).getSingle();

      final vm = ClipPlayerViewModel(
          clipId: clipId,
          clipProvider: ClipProvider(db),
          background: background,
          engine: engine,
          audioHandler: () async => _Handler());
      // 시간을 정해 두고 기다리면 컴퓨터가 바쁠 때 표지보다 먼저 나갔다(12-26).
      for (var i = 0; i < 100 && await vm.resolvedThumbUri() == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      engine.playing = true;
      await leave(vm);

      final art = background.taken.single['art'] as Uri?;
      expect(art, isNotNull);
      expect(File.fromUri(art!).readAsBytesSync(), [1, 2, 3]);
      expect(await db.select(db.clips).getSingle(), saved);
    });

    test('틀던 중이면 클립·자리·속도·구간·반복을 넘긴다', () async {
      AppConfig.loopSegment = true;
      AppConfig.defaultPlaybackRate = 1.5;
      final vm = await start();
      final clipId = vm.clipId;
      await leave(vm);

      expect(background.taken, [
        {
          'clipId': clipId,
          'title': '아침 인사',
          'path': videoPath,
          'position': const Duration(milliseconds: 1500),
          'speed': 1.5,
          'begin': const Duration(milliseconds: 1000),
          'end': const Duration(milliseconds: 2000),
          'loop': true,
          'art': null,
          'lines': clipLinesOf(vm.segments),
        }
      ]);
      expect(handler.calls, isEmpty, reason: '넘겼으면 소리를 끄지 않는다');
    });

    test('전체 재생이면 구간 없이 넘긴다', () async {
      AppConfig.playWholeClip = true;
      final vm = await start();
      await leave(vm);
      expect(background.taken.single['begin'], isNull);
      expect(background.taken.single['end'], isNull);
    });

    test('멈춰 있었으면 넘기지 않는다', () async {
      final vm = await start();
      engine.playing = false;
      await leave(vm);
      expect(background.taken, isEmpty);
      expect(handler.calls, isEmpty);
    });

    // 앱을 내렸다가(소리 모드) 바로 화면을 닫은 경우에도 소리는 이어 간다.
    test('소리 모드에서 나가면 영상이 멈춰 있어도 넘긴다', () async {
      final vm = await start();
      await vm.enterAudioOnlyMode(autoPlay: true);
      handler.calls.clear();
      await leave(vm);
      expect(background.taken, hasLength(1));
      expect(handler.calls, isEmpty);
    });

    // 넘길 곳이 없는데 소리 모드면, 화면이 사라진 뒤에도 소리가 혼자 남는다.
    test('넘길 곳이 없고 소리 모드였으면 소리를 끈다', () async {
      final vm = await start(withBackground: false);
      await vm.enterAudioOnlyMode(autoPlay: true);
      handler.calls.clear();
      await leave(vm);
      expect(handler.calls, ['stop']);
    });

    // 새 플레이어는 화면을 나가도 그대로 돈다. 넘기면 되레 끊긴다(5차).
    test('스스로 이어 가는 받은 플레이어면 넘기지도 끄지도 않는다', () async {
      final vm = await start(keepsBg: true);
      await leave(vm);
      expect(background.taken, isEmpty);
      expect(handler.calls, isEmpty);
      expect(engine.calls, isEmpty);
    });
  });
}
