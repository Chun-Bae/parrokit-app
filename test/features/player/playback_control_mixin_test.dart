// 클립 플레이어의 재생 제어: 재생·멈춤, 구간 넘기기, 모드·반복·자막·속도(정리 잡 반복 246).
//
// `playback_control_mixin.dart`는 테스트에서 한 줄도 돌지 않았다. 깨지면 구간
// 모드에서 엉뚱한 자리부터 틀거나 반복이 안 꺼지는데, 영상은 그대로 나와 조용하다.
//
// 가짜 창구로 부른 것만 적어 본다. 백그라운드 소리 핸들러를 부르는 길 —
// 백그라운드에서 재생·멈춤, 시크 끝의 소리 핸들러 맞추기 — 은 처음에는
// audio_service가 있어야 해서 못 다뤘다. 반복 331에서 핸들러를 받게 고쳐
// (`bgAudioHandlerOf`) 가짜 핸들러로 돌린다.
//
// 실행: flutter test test/features/player/playback_control_mixin_test.dart
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:parrokit/features/collection/clip/player/presentation/view_model/playback_control_mixin.dart';

class _Engine extends ChangeNotifier implements ClipPlayerEngine {
  final calls = <String>[];
  bool ready = true;
  bool playing = false;
  Duration pos = Duration.zero;

  @override
  bool get keepsPlayingInBackground => true;
  @override
  bool get handlesClipRange => true;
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
      {double speed = 1.0, String title = ''}) async {}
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
  Future<void> seekTo(Duration position) async =>
      calls.add('seek ${position.inMilliseconds}');
  @override
  Future<void> setSpeed(double speed) async => calls.add('speed $speed');
  @override
  Future<void> setLooping(bool value) async => calls.add('looping $value');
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

  @override
  Future<void> play() async => calls.add('play');
  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> seekInFile(Duration position) async =>
      calls.add('seek ${position.inMilliseconds}');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Segment _seg(int i, int start, int end) => Segment(
    id: i,
    clipId: 1,
    startMs: start,
    endMs: end,
    original: '',
    pron: '',
    trans: '');

class _Host extends ChangeNotifier with PlaybackControlMixin {
  _Host(this.engine);

  @override
  final _Engine engine;
  final handler = _Handler();

  /// 핸들러를 달라고 한 횟수.
  int handlerAsked = 0;
  @override
  BgAudioHandlerOf get bgAudioHandlerOf => () async {
        handlerAsked++;
        return handler;
      };
  @override
  List<Segment> segments = [_seg(0, 1000, 2000), _seg(1, 3000, 4000)];
  @override
  bool isInitialized = true;
  @override
  bool isBackground = false;
  @override
  PlayScope scope = PlayScope.segment;
  @override
  bool loopSegment = false;
  @override
  double playbackRate = 1.0;
  @override
  int segIndex = 0;
  @override
  bool bgPlaying = false;
  @override
  bool showSubtitles = true;
  int syncs = 0;
  int notified = 0;

  @override
  Segment get currentSegment => segments[segIndex];
  @override
  Future<void> syncPlaybackRange() async => syncs++;
  @override
  set mutableSegIndex(int value) => segIndex = value;
  @override
  set mutableScope(PlayScope value) => scope = value;
  @override
  set mutableLoopSegment(bool value) => loopSegment = value;
  @override
  set mutableShowSubtitles(bool value) => showSubtitles = value;
  @override
  set mutablePlaybackRate(double value) => playbackRate = value;
  @override
  set mutableBgPlaying(bool value) => bgPlaying = value;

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

  group('재생·멈춤', () {
    test('구간 모드에서 구간 밖이면 구간 처음으로 가서 튼다', () async {
      engine.pos = const Duration(milliseconds: 2500);
      await host.playPause();
      expect(engine.calls, ['seek 1000', 'play']);
      expect(host.notified, 1);
    });

    test('구간 끝 자리도 밖이다', () async {
      engine.pos = const Duration(milliseconds: 2000);
      await host.playPause();
      expect(engine.calls, ['seek 1000', 'play']);
    });

    test('구간 안이면 그 자리에서 튼다', () async {
      engine.pos = const Duration(milliseconds: 1500);
      await host.playPause();
      expect(engine.calls, ['play']);
    });

    test('전체 모드는 자리를 안 옮긴다', () async {
      host.scope = PlayScope.full;
      engine.pos = const Duration(milliseconds: 9000);
      await host.playPause();
      expect(engine.calls, ['play']);
    });

    test('틀고 있으면 멈춘다', () async {
      engine.playing = true;
      await host.playPause();
      expect(engine.calls, ['pause']);
    });

    test('준비 안 됨·구간 없음·초기화 전이면 아무 일도 없다', () async {
      engine.ready = false;
      await host.playPause();
      engine.ready = true;
      host.segments = [];
      await host.playPause();
      host.segments = [_seg(0, 0, 1)];
      host.isInitialized = false;
      await host.playPause();
      expect(engine.calls, isEmpty);
      expect(host.notified, 0);
    });
  });

  group('구간 넘기기', () {
    test('다음은 다음 구간 처음으로, 멈춘 채면 멈춘 채로', () async {
      await host.nextSegment();
      expect(host.segIndex, 1);
      expect(engine.calls, ['seek 3000', 'pause']);
      expect(host.syncs, 1);
    });

    test('틀던 중이면 계속 튼다', () async {
      engine.playing = true;
      await host.nextSegment();
      expect(engine.calls, ['seek 3000', 'play']);
    });

    test('끝에서 다음, 처음에서 이전은 제자리 처음으로', () async {
      host.segIndex = 1;
      await host.nextSegment();
      expect(host.segIndex, 1);
      host.segIndex = 0;
      await host.prevSegment();
      expect(host.segIndex, 0);
      expect(engine.calls, ['seek 3000', 'pause', 'seek 1000', 'pause']);
    });

    test('바로 틀기를 고르면 튼다', () async {
      await host.jumpToSegment(1, autoplay: true);
      expect(engine.calls, ['seek 3000', 'play']);
    });

    test('백그라운드거나 준비 안 됐으면 넘기지 않는다', () async {
      host.isBackground = true;
      await host.nextSegment();
      await host.prevSegment();
      await host.jumpToSegment(1);
      host.isBackground = false;
      engine.ready = false;
      await host.jumpToSegment(1);
      expect(host.segIndex, 0);
      expect(engine.calls, isEmpty);
    });
  });

  test('자리로 구간 찾기: 끝은 들지 않고, 사이는 없다', () {
    expect(host.indexForPosition(const Duration(milliseconds: 1000)), 0);
    expect(host.indexForPosition(const Duration(milliseconds: 1999)), 0);
    expect(host.indexForPosition(const Duration(milliseconds: 2000)), isNull);
    expect(host.indexForPosition(const Duration(milliseconds: 3500)), 1);
    expect(host.indexForPosition(Duration.zero), isNull);
  });

  test('시크: 준비 안 됐으면 아무 일도 없다', () async {
    engine.ready = false;
    await host.seekTo(const Duration(seconds: 1));
    expect(engine.calls, isEmpty);
  });

  // 위는 준비 안 된 때만 봐서 `!isInitialized || segments.isEmpty`의 `||`를
  // `&&`로 바꿔도 통과했다(정리 잡 반복 682). 그러면 구간이 비었을 때 지금
  // 구간을 찾다 넘어지고, 초기화 전에도 엔진을 옮긴다.
  test('시크: 구간이 없거나 초기화 전이면 아무 일도 없다', () async {
    host.segments = [];
    await host.seekTo(const Duration(seconds: 1));
    host
      ..segments = [_seg(0, 1000, 2000)]
      ..isInitialized = false;
    await host.seekTo(const Duration(seconds: 1));
    expect(engine.calls, isEmpty);
  });

  // 반복 331: 소리 전용 모드(화면 대신 백그라운드 소리 핸들러가 튼다).
  group('백그라운드에서 재생·멈춤', () {
    setUp(() => host.isBackground = true);

    test('멈춰 있으면 틀고, 영상 창구는 건드리지 않는다', () async {
      await host.playPause();
      expect(host.bgPlaying, isTrue);
      expect(host.handler.calls, ['play']);
      expect(engine.calls, isEmpty);
      expect(host.notified, 1);
    });

    test('틀고 있으면 멈춘다', () async {
      host.bgPlaying = true;
      await host.playPause();
      expect(host.bgPlaying, isFalse);
      expect(host.handler.calls, ['pause']);
      expect(host.notified, 1);
    });

    test('초기화 전이거나 구간이 없으면 핸들러를 찾지도 않는다', () async {
      host.isInitialized = false;
      await host.playPause();
      host
        ..isInitialized = true
        ..segments = [];
      await host.playPause();
      expect(host.handlerAsked, 0);
      expect(host.bgPlaying, isFalse);
      expect(host.notified, 0);
    });
  });

  group('시크', () {
    test('구간 모드: 다른 구간 안을 짚으면 그 구간으로 옮기고 그 자리로 간다', () async {
      await host.seekTo(const Duration(milliseconds: 3500));
      expect(host.segIndex, 1);
      expect(engine.calls, ['seek 3500']);
      expect(host.notified, 1);
    });

    // 구간 사이(2000~3000)는 어느 구간도 아니다. 지금 구간에 머물고, 자리는
    // 지금 구간 안으로 당긴다.
    test('구간 모드: 구간 사이나 밖을 짚으면 지금 구간 끝·처음으로 당긴다', () async {
      await host.seekTo(const Duration(milliseconds: 2500));
      expect(host.segIndex, 0);
      expect(engine.calls.last, 'seek 2000');

      await host.seekTo(const Duration(milliseconds: 200));
      expect(host.segIndex, 0);
      expect(engine.calls.last, 'seek 1000');
    });

    // 전에는 옮기는 사이의 알림이 구간을 정했다. 이제 그 사이의 자리는 안 보므로
    // (옛 자리라 엉뚱한 줄이 켜졌다, '초2' 12-26) 여기서 정한다.
    test('전체 모드: 영상 길이 안으로만 당기고, 짚은 자리의 구간을 켠다', () async {
      host.scope = PlayScope.full;
      await host.seekTo(const Duration(milliseconds: 3500));
      expect(host.segIndex, 1);
      expect(engine.calls.last, 'seek 3500');

      await host.seekTo(const Duration(seconds: 12));
      expect(engine.calls.last, 'seek 10000');

      await host.seekTo(const Duration(seconds: -1));
      expect(engine.calls.last, 'seek 0');
    });

    // 지금 동작: 화면으로 보고 있을 때도 소리 핸들러의 자리를 같이 맞춘다.
    test('지금 동작: 소리 핸들러도 같은 자리로 맞춘다', () async {
      await host.seekTo(const Duration(milliseconds: 2500));
      expect(host.handler.calls, ['seek 2000']);
      expect(host.handlerAsked, 1);
    });
  });

  // 플레이어 mixin이 싱글톤을 곧바로 부르면 위 테스트들이 audio_service 없이
  // 설 수 없다. 정하는 곳은 뷰모델 하나다.
  test('백그라운드 소리 핸들러는 뷰모델 한 곳에서만 정한다', () {
    String code(String name) =>
        File('lib/features/collection/clip/player/presentation/$name')
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'))
            .join('\n');
    for (final mixin in [
      'view_model/playback_control_mixin.dart',
      'view_model/audio_mode_mixin.dart',
    ]) {
      expect(code(mixin), isNot(contains('BgAudio.instance')), reason: mixin);
      expect('await bgAudioHandlerOf()'.allMatches(code(mixin)).length, 2,
          reason: mixin);
    }
    final viewModel = code('clip_player_view_model.dart');
    expect('BgAudio.instance'.allMatches(viewModel).length, 1);
    expect(
        viewModel.replaceAll(RegExp(r'\s+'), ' '),
        contains('bgAudioHandlerOf = audioHandler ?? '
            'BgAudio.instance.ensureAudioHandler'));
  });

  group('모드', () {
    test('전체 → 구간: 구간 밖이면 처음으로, 반복 끄고 구간 모드', () async {
      host.scope = PlayScope.full;
      engine.pos = const Duration(milliseconds: 5000);
      await host.toggleScope();
      expect(host.scope, PlayScope.segment);
      expect(engine.calls, ['seek 1000', 'looping false']);
      expect(host.syncs, 1);
    });

    test('전체 → 구간: 구간 안이면 자리 그대로', () async {
      host.scope = PlayScope.full;
      engine.pos = const Duration(milliseconds: 1500);
      await host.toggleScope();
      expect(engine.calls, ['looping false']);
    });

    // 구간 양 끝(정리 잡 반복 619). 위 둘은 5000·1500만 봐서 `pos >= st`를
    // `>`로, `pos < en`을 `<=`로 바꿔도 통과했다 - 딱 시작에서 쓸데없이 다시
    // 옮기거나, 딱 끝(다음 구간 자리)을 구간 안으로 본다.
    test('전체 → 구간: 딱 시작이면 그대로, 딱 끝이면 처음으로', () async {
      host.scope = PlayScope.full;
      engine.pos = const Duration(milliseconds: 1000);
      await host.toggleScope();
      expect(engine.calls, ['looping false']);

      engine.calls.clear();
      host.scope = PlayScope.full;
      engine.pos = const Duration(milliseconds: 2000);
      await host.toggleScope();
      expect(engine.calls, ['seek 1000', 'looping false']);
    });

    test('구간 → 전체: 반복 설정을 영상 반복에 싣는다', () async {
      host.loopSegment = true;
      await host.toggleScope();
      expect(host.scope, PlayScope.full);
      expect(engine.calls, ['looping true']);
    });
  });

  group('반복·자막·속도', () {
    test('반복은 전체 모드일 때만 영상 반복을 켠다', () async {
      await host.toggleLoop();
      expect(host.loopSegment, isTrue);
      host.scope = PlayScope.full;
      await host.toggleLoop();
      await host.toggleLoop();
      expect(engine.calls, ['looping false', 'looping false', 'looping true']);
      expect(host.syncs, 3);
    });

    test('자막을 켜고 끈다, 백그라운드에서는 그대로', () {
      host.toggleSubtitles();
      expect(host.showSubtitles, isFalse);
      host.isBackground = true;
      host.toggleSubtitles();
      expect(host.showSubtitles, isFalse);
    });

    test('속도를 적고 창구에 알린다, 준비 안 됐으면 그대로', () async {
      await host.setPlaybackRate(1.5);
      expect(host.playbackRate, 1.5);
      engine.ready = false;
      await host.setPlaybackRate(0.5);
      expect(host.playbackRate, 1.5);
      expect(engine.calls, ['speed 1.5']);
    });

    test('백그라운드에서는 모드·반복을 안 바꾼다', () async {
      host.isBackground = true;
      await host.toggleScope();
      await host.toggleLoop();
      expect(host.scope, PlayScope.segment);
      expect(host.loopSegment, isFalse);
      expect(engine.calls, isEmpty);
    });
  });
}
