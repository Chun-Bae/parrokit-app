// 멈춰 둔 영상은 앱에 돌아온 뒤에도 보던 그림이 남아 있어야 한다(손님 눈 목록 29
// '수2', 12-26). 안드로이드는 화면이 꺼지거나 앱을 나가면 영상을 그릴 자리를 거둔다.
//
// 실행: flutter test test/core/shared/widgets/paused_video_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/paused_video.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _Player extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  final seeks = <Duration>[];
  Duration position = Duration.zero;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 5),
        size: const Size(16, 9),
      ));
  @override
  Future<void> seekTo(int playerId, Duration to) async => seeks.add(to);
  @override
  Future<Duration> getPosition(int playerId) async => position;
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> dispose(int playerId) async {}
}

void main() {
  late _Player player;

  Future<VideoPlayerController> open(WidgetTester tester,
      {TargetPlatform platform = TargetPlatform.android}) async {
    player = _Player();
    VideoPlayerPlatform.instance = player;
    final controller = VideoPlayerController.file(File('/clip.mp4'));
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: platform), home: PausedVideo(controller)));
    return controller;
  }

  Future<void> goAwayAndBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(pausedVideoRedrawDelay);
  }

  testWidgets('멈춰 둔 영상은 돌아오면 보던 자리를 다시 그린다', (tester) async {
    final controller = await open(tester);
    await controller.seekTo(const Duration(seconds: 2));
    player.seeks.clear();
    await goAwayAndBack(tester);
    // 같은 자리로 가라고 하면 플레이어가 아무것도 안 한다.
    expect(player.seeks, [const Duration(milliseconds: 1999)]);
  });

  testWidgets('처음에 멈춰 있어도 다시 그린다', (tester) async {
    await open(tester);
    await goAwayAndBack(tester);
    expect(player.seeks, [const Duration(milliseconds: 1)]);
  });

  // 전에는 두 번째부터 이미 있는 1ms로 또 보내 검은 채였다.
  testWidgets('맨 앞에서 여러 번 나갔다 와도 매번 다른 자리로 옮긴다', (tester) async {
    await open(tester);
    for (var i = 0; i < 3; i++) {
      await goAwayAndBack(tester);
    }
    expect(player.seeks, [
      const Duration(milliseconds: 1),
      Duration.zero,
      const Duration(milliseconds: 1),
    ]);
  });

  testWidgets('돌아오자마자 틀면 자리를 옮기지 않는다', (tester) async {
    final controller = await open(tester);
    await controller.play();
    player.seeks.clear();
    await goAwayAndBack(tester);
    expect(player.seeks, isEmpty);
    await controller.pause();
  });

  testWidgets('아이폰은 그림이 남아 있어 그대로 둔다', (tester) async {
    await open(tester, platform: TargetPlatform.iOS);
    await goAwayAndBack(tester);
    expect(player.seeks, isEmpty);
  });

  test('영상을 그리는 곳은 모두 이것을 쓴다', () {
    final bare = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            !f.path.endsWith('paused_video.dart') &&
            RegExp(r'[^\w]VideoPlayer\(').hasMatch(f.readAsStringSync()))
          f.path
    ];
    expect(bare, isEmpty);
  });
}
