// video_player 엔진(아이폰 밖에서 쓰는 쪽)의 '재생 중'(정리 잡 반복 681).
//
// `isPlaying => isReady && _controller!.value.isPlaying`. 열기 전(컨트롤러 없음)을
// 아무도 안 봐서 `||`로 바꿔도 통과했다 - 그러면 열기 전에 물으면 `_controller!`에서
// 넘어지고, 연 뒤에는 멈춰 있어도 늘 '재생 중'이 된다.
//
// 실행: flutter test test/features/player/video_player_engine_fresh_test.dart
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// 정한 크기의 영상을 여는 시늉만 하는 플랫폼.
class _Platform extends VideoPlayerPlatform with MockPlatformInterfaceMixin {
  _Platform(this.size);
  final Size size;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 7),
        size: size,
      ));
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> dispose(int playerId) async {}
}

void main() {
  test('열기 전에는 준비 안 됨·재생 안 함이고 넘어지지 않는다', () {
    final engine = VideoPlayerEngine();
    addTearDown(engine.dispose);
    expect(engine.isReady, isFalse);
    expect(engine.isPlaying, isFalse);
  });

  // video_player는 그림이 없으면 비율을 1로 준다. 그대로 쓰면 화면 절반이 빈
  // 네모가 된다(손님 눈 목록 28 '코2', 12-26).
  test('그림이 없는 파일이면 비율이 0이고, 있으면 그 비율이다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (size, aspect) in [
      (Size.zero, 0.0),
      (const Size(1280, 720), 1280 / 720),
    ]) {
      VideoPlayerPlatform.instance = _Platform(size);
      final engine = VideoPlayerEngine();
      await engine.open('/docs/a.mp4');
      expect(engine.isReady, isTrue);
      expect(engine.aspectRatio, aspect);
      await engine.dispose();
    }
  });
}
