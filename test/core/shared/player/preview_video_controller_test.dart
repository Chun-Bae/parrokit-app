// 만들기 화면의 미리 보기: 공유로 받은 글을 적는 창 뒤에서 틀지 않는다(손님 눈 목록
// 22 '차2', 12-25). 앱이 돌아올 때 `video_player`가 스스로 다시 트는 것까지 본다.
//
// 실행: flutter test test/core/shared/player/preview_video_controller_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/player/preview_video_controller.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/shared_text.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Player extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  final _events = StreamController<VideoEvent>();

  Future<int> _make() async {
    scheduleMicrotask(() => _events.add(VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 5),
          size: const Size(16, 9),
        )));
    return 1;
  }

  @override
  Future<void> init() async {}
  @override
  Future<int?> create(DataSource dataSource) => _make();
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) => _make();
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events.stream;
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> dispose(int playerId) async {}
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late PreviewVideoController player;

  Future<void> open() async {
    VideoPlayerPlatform.instance = _Player();
    AudioFocus.instance.prepareSession = () async {};
    sharedTextWindowOpen.value = false;
    addTearDown(() => sharedTextWindowOpen.value = false);
    player = PreviewVideoController.file(File('/tmp/v.mp4'));
    await player.initialize();
  }

  Future<void> state(List<AppLifecycleState> states) async {
    for (final s in states) {
      binding.handleAppLifecycleStateChanged(s);
    }
    await pumpEventQueue();
  }

  const leave = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const back = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  for (final windowFirst in [true, false]) {
    test(
        '보던 중에 공유하면 창이 떠 있는 동안 멈추고, 닫으면 잇는다 '
        '(창이 ${windowFirst ? '먼저' : '나중에'} 뜬다)', () async {
      await open();
      await player.play();
      await state(leave);
      expect(player.value.isPlaying, isFalse);
      if (windowFirst) sharedTextWindowOpen.value = true;
      await state(back);
      sharedTextWindowOpen.value = true;
      await pumpEventQueue();
      expect(player.value.isPlaying, isFalse);
      sharedTextWindowOpen.value = false;
      await pumpEventQueue();
      expect(player.value.isPlaying, isTrue);
      await player.dispose();
    });
  }

  test('멈춰 두고 공유했으면 창을 닫아도 틀지 않는다', () async {
    await open();
    await state(leave);
    sharedTextWindowOpen.value = true;
    await state(back);
    sharedTextWindowOpen.value = false;
    await pumpEventQueue();
    expect(player.value.isPlaying, isFalse);
    await player.dispose();
  });

  test('공유하지 않고 다녀오면 전처럼 잇는다', () async {
    await open();
    await player.play();
    await state(leave);
    await state(back);
    expect(player.value.isPlaying, isTrue);
    await player.dispose();
    sharedTextWindowOpen.value = true;
    await pumpEventQueue();
    expect(player.value.isPlaying, isTrue, reason: '치운 뒤에는 듣지 않는다');
  });

  test('창을 닫아 다시 틀 때는 듣던 다른 소리를 먼저 멈춘다', () async {
    await open();
    var stopped = 0;
    Future<void> stop() async => stopped++;
    AudioFocus.instance.registerBackground(stop);
    addTearDown(() => AudioFocus.instance.unregisterBackground(stop));
    await player.play();
    sharedTextWindowOpen.value = true;
    await pumpEventQueue();
    expect(stopped, 0);
    sharedTextWindowOpen.value = false;
    await pumpEventQueue();
    expect(stopped, 1);
    expect(player.value.isPlaying, isTrue);
    await player.dispose();
  });

  test('창을 닫자마자 화면을 떠나면 다시 틀지 않는다', () async {
    await open();
    await player.play();
    sharedTextWindowOpen.value = true;
    await pumpEventQueue();
    sharedTextWindowOpen.value = false;
    await player.dispose();
    await pumpEventQueue();
    expect(player.value.isPlaying, isFalse);
  });
}
