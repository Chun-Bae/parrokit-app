// 클립 플레이어의 소리 전용 모드: 화면을 끄고 백그라운드 소리 핸들러로
// 넘겼다가 돌아오기(정리 잡 반복 331).
//
// `audio_mode_mixin.dart`는 테스트에서 한 줄도 돌지 않았다(50줄). 소리 핸들러
// (`BgAudio`)를 곧바로 불러 audio_service 없이는 설 수 없었는데, 이번에 핸들러를
// 받게 고쳐(`bgAudioHandlerOf`) 가짜 핸들러로 돌린다. 깨지면 조용하다 - 구간만
// 듣던 사람이 영상 전체를 듣게 되거나, 넘기다 실패했는데 화면은 소리 모드로
// 남거나, 돌아왔을 때 영상이 엉뚱한 자리에 선다.
//
// 실행: flutter test test/features/player/audio_mode_mixin_test.dart
import 'package:audio_service/audio_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/shared/utils/clip_lines.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';
import 'package:parrokit/features/collection/clip/player/domain/segment_lines.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:parrokit/features/collection/clip/player/presentation/view_model/audio_mode_mixin.dart';

class _Engine extends ChangeNotifier implements ClipPlayerEngine {
  final calls = <String>[];
  bool ready = true;
  Duration pos = const Duration(milliseconds: 1500);

  @override
  bool get keepsPlayingInBackground => true;
  @override
  bool get handlesClipRange => true;
  @override
  bool get isReady => ready;
  @override
  bool get isPlaying => false;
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
      {double speed = 1.0, String title = ''}) async {}
  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seekTo(Duration position) async =>
      calls.add('seek ${position.inMilliseconds}');
  @override
  Future<void> setSpeed(double speed) async => calls.add('speed $speed');
  @override
  Future<void> setLooping(bool value) async {}
  @override
  Future<void> setRange(
      {Duration? clipBegin, Duration? clipEnd, bool loop = false}) async {}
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
  Map<String, Object?>? loaded;
  @override
  Duration position = Duration.zero;
  bool loadFails = false;
  bool stopFails = false;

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
  }) async {
    if (loadFails) throw StateError('못 읽음');
    calls.add('load');
    loaded = {
      'path': absolutePath,
      'speed': speed,
      'begin': clipBegin,
      'end': clipEnd,
      'loop': loop,
      'title': title,
      'art': artUri,
      'lines': lines,
    };
  }

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Duration? clipBegin;

  @override
  Future<void> seekInFile(Duration position) async =>
      calls.add('seek ${position.inMilliseconds}');
  @override
  Future<void> stop() async {
    if (stopFails) throw StateError('못 멈춤');
    calls.add('stop');
  }
}

Clip _clip(String title) => Clip(
    id: 1,
    title: title,
    filePath: 'clips/a.mp4',
    ownerScope: 'device',
    storageMode: 'local',
    storageBytes: 0,
    durationMs: 10000);

Segment _seg(int id, int startMs, int endMs) => Segment(
    id: id,
    clipId: 1,
    startMs: startMs,
    endMs: endMs,
    original: '',
    pron: '',
    trans: '');

class _Host extends ChangeNotifier with AudioModeMixin {
  _Host(this.engine);

  @override
  final _Engine engine;
  final handler = _Handler();
  int handlerAsked = 0;
  @override
  BgAudioHandlerOf get bgAudioHandlerOf => () async {
        handlerAsked++;
        return handler;
      };
  @override
  Clip? clip = _clip('아침 인사');
  @override
  Segment currentSegment = const Segment(
      id: 0,
      clipId: 1,
      startMs: 1000,
      endMs: 2000,
      original: '',
      pron: '',
      trans: '');
  @override
  List<Segment> segments = [_seg(0, 1000, 2000), _seg(1, 2000, 3000)];
  @override
  bool movingSegment = false;
  @override
  set mutableSegIndex(int value) => currentSegment = segments[value];
  @override
  bool isBackground = false;
  bool bgPlaying = false;
  @override
  PlayScope scope = PlayScope.segment;
  @override
  bool loopSegment = true;
  @override
  double playbackRate = 1.25;
  String source = '/docs/clips/a.mp4';
  Uri? art = Uri.parse('file:///docs/thumbs/a.jpg');
  int notified = 0;

  @override
  set mutableIsBackground(bool value) => isBackground = value;
  @override
  set mutableBgPlaying(bool value) => bgPlaying = value;
  @override
  Future<String> resolvedSourcePath() async => source;
  @override
  Future<Uri?> resolvedThumbUri() async => art;

  @override
  void notifyListeners() {
    notified++;
    super.notifyListeners();
  }
}

void main() {
  late _Engine engine;
  late _Host host;
  setUp(() {
    engine = _Engine();
    host = _Host(engine);
  });

  group('소리 모드로 넘기기', () {
    test('영상을 멈추고, 같은 파일·속도·구간·반복을 넘기고, 보던 자리에 세운다', () async {
      await host.enterAudioOnlyMode();

      expect(host.isBackground, isTrue);
      expect(host.bgPlaying, isFalse);
      expect(engine.calls, ['pause']);
      expect(host.handler.calls, ['load', 'seek 1500', 'pause']);
      expect(host.handler.loaded, {
        'path': '/docs/clips/a.mp4',
        'speed': 1.25,
        'begin': const Duration(milliseconds: 1000),
        'end': const Duration(milliseconds: 2000),
        'loop': true,
        'title': '아침 인사',
        'art': Uri.parse('file:///docs/thumbs/a.jpg'),
        'lines': clipLinesOf(host.segments),
      });
      // 누르자마자 한 번, 다 넘긴 뒤 한 번.
      expect(host.notified, 2);
    });

    test('이전·다음이 옮겨 다닐 자막 줄을 모두 넘긴다', () async {
      await host.enterAudioOnlyMode();
      expect(host.handler.loaded!['lines'], const [
        (start: Duration(seconds: 1), end: Duration(seconds: 2)),
        (start: Duration(seconds: 2), end: Duration(seconds: 3)),
      ]);
    });

    // 전체 모드에서 구간을 넘기면 소리가 그 구간만 돈다.
    test('전체 모드에서는 구간을 넘기지 않는다', () async {
      host.scope = PlayScope.full;
      await host.enterAudioOnlyMode();
      expect(host.handler.loaded!['begin'], isNull);
      expect(host.handler.loaded!['end'], isNull);
    });

    // 앱을 내려서 넘어갈 때다. 사용자가 다시 재생을 누를 일이 없어야 한다(5차).
    test('바로 틀기를 고르면 멈추지 않고 튼다', () async {
      await host.enterAudioOnlyMode(autoPlay: true);
      expect(host.handler.calls, ['load', 'seek 1500', 'play']);
      expect(host.bgPlaying, isTrue);
    });

    test('제목이 비면 "클립"이라고 적는다', () async {
      host.clip = _clip('');
      await host.enterAudioOnlyMode();
      expect(host.handler.loaded!['title'], '클립');
    });

    test('이미 소리 모드거나, 영상이 준비 안 됐거나, 클립이 없으면 아무 일도 없다', () async {
      host.isBackground = true;
      await host.enterAudioOnlyMode();
      host
        ..isBackground = false
        ..engine.ready = false;
      await host.enterAudioOnlyMode();
      host
        ..engine.ready = true
        ..clip = null;
      await host.enterAudioOnlyMode();

      expect(engine.calls, isEmpty);
      expect(host.handlerAsked, 0);
      expect(host.notified, 0);
      expect(host.isBackground, isFalse);
    });

    // 넘기다 실패하면 화면은 영상 모드로 돌아와야 한다. 안 그러면 소리도
    // 영상도 안 나오는데 화면만 소리 모드다.
    test('소리 쪽이 파일을 못 읽으면 영상 모드로 되돌린다', () async {
      host.handler.loadFails = true;
      await host.enterAudioOnlyMode(autoPlay: true);
      expect(host.isBackground, isFalse);
      expect(host.bgPlaying, isFalse);
      expect(host.handler.calls, isEmpty);
      expect(host.notified, 2, reason: '되돌린 것도 화면에 알린다');
    });

    // 지금 동작: 파일 경로를 못 찾으면 넘기지 않고 돌아오는데, 화면은 소리
    // 모드로 남는다(영상은 이미 멈췄다). 되돌리지도, 다시 알리지도 않는다.
    test('지금 동작: 파일 경로가 비면 소리 모드로 남고 핸들러는 안 부른다', () async {
      host.source = '';
      await host.enterAudioOnlyMode();
      expect(host.isBackground, isTrue);
      expect(host.bgPlaying, isFalse);
      expect(engine.calls, ['pause']);
      expect(host.handlerAsked, 0);
      expect(host.notified, 1);
    });
  });

  group('소리 모드에서 돌아오기', () {
    setUp(() {
      host
        ..isBackground = true
        ..bgPlaying = true;
    });

    test('소리를 멈추고, 듣던 자리에 영상을 세우고, 속도를 맞춘다', () async {
      host.handler.position = const Duration(milliseconds: 1800);
      await host.exitAudioOnlyMode();

      expect(host.isBackground, isFalse);
      expect(host.bgPlaying, isFalse);
      expect(host.handler.calls, ['stop']);
      expect(engine.calls, ['seek 1800', 'speed 1.25']);
      // 지금 동작: 누르자마자 한 번만 알린다(소리가 멈춘 뒤에는 안 알린다).
      expect(host.notified, 1);
    });

    // 구간을 끝까지 듣고 넘어간 자리(구간 밖)를 그대로 넘기면 영상이 끝에
    // 붙은 채 선다(5차, 사용자 신고).
    test('구간 모드에서 듣던 자리가 구간 밖이면 구간 처음에 세운다', () async {
      host.handler.position = const Duration(milliseconds: 2000);
      await host.exitAudioOnlyMode();
      expect(engine.calls.first, 'seek 1000');
    });

    // 잠금 화면에서 다음 줄로 넘기고 돌아오면 화면은 옛 줄에 서 있었다.
    test('밖에서 다음 줄로 넘겼으면 화면도 그 줄로 가서 듣던 자리에 선다', () async {
      host.handler
        ..clipBegin = const Duration(milliseconds: 2000)
        ..position = const Duration(milliseconds: 2400);
      await host.exitAudioOnlyMode();
      expect(host.currentSegment.startMs, 2000);
      expect(engine.calls.first, 'seek 2400');
    });

    test('전체 모드에서 끝까지 들었으면 처음에 세운다', () async {
      host
        ..scope = PlayScope.full
        ..handler.position = const Duration(milliseconds: 9900);
      await host.exitAudioOnlyMode();
      expect(engine.calls.first, 'seek 0');
    });

    test('영상이 준비 안 됐으면 소리만 멈춘다', () async {
      engine.ready = false;
      await host.exitAudioOnlyMode();
      expect(host.handler.calls, ['stop']);
      expect(engine.calls, isEmpty);
      expect(host.isBackground, isFalse);
    });

    test('소리 모드가 아니면 아무 일도 없다', () async {
      host.isBackground = false;
      await host.exitAudioOnlyMode();
      expect(host.handlerAsked, 0);
      expect(host.notified, 0);
    });

    // 소리를 못 멈췄는데 영상 모드로 가면 둘이 같이 난다.
    test('소리를 못 멈추면 소리 모드로 되돌린다', () async {
      host.handler.stopFails = true;
      await host.exitAudioOnlyMode();
      expect(host.isBackground, isTrue);
      expect(host.bgPlaying, isTrue);
      expect(engine.calls, isEmpty);
      expect(host.notified, 2);
    });
  });

  test('바꾸기 단추는 지금 모드의 반대로 넘긴다', () async {
    await host.toggleAudioOnlyMode();
    expect(host.isBackground, isTrue);
    expect(host.handler.calls, ['load', 'seek 1500', 'pause']);

    await host.toggleAudioOnlyMode();
    expect(host.isBackground, isFalse);
    expect(host.handler.calls.last, 'stop');
  });
}
