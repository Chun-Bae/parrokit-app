import 'dart:async';

import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/utils/shared_text.dart';
import 'package:video_player/video_player.dart';

/// 만들기 화면의 미리 보기 플레이어. 공유로 받은 글을 적는 창이 떠 있는 동안에는
/// 틀지 않고, 창이 닫히면 잇는다.
///
/// `video_player`는 앱이 앞으로 돌아오면 보던 영상을 스스로 다시 튼다. 다른 앱에서
/// 글을 공유해 돌아오면 문장 추가 창 뒤에서 영상과 소리가 계속 나왔다(손님 눈 목록
/// 22 '차2', 12-25 에뮬레이터). 그 다시 틀기도 [play]를 거치므로 여기서 막는다.
class PreviewVideoController extends VideoPlayerController {
  PreviewVideoController.file(super.file)
      : super.file(
            videoPlayerOptions: AppAudioSession.videoOptions(mixed: false)) {
    sharedTextWindowOpen.addListener(_onSharedTextWindow);
  }

  PreviewVideoController.networkUrl(super.url)
      : super.networkUrl(
            videoPlayerOptions: AppAudioSession.videoOptions(mixed: false)) {
    sharedTextWindowOpen.addListener(_onSharedTextWindow);
  }

  /// 창이 닫히면 틀 차례인지.
  bool _playWhenClosed = false;
  bool _disposed = false;

  @override
  Future<void> play() async {
    if (sharedTextWindowOpen.value) {
      _playWhenClosed = true;
      return;
    }
    await super.play();
  }

  void _onSharedTextWindow() {
    if (sharedTextWindowOpen.value) {
      if (!value.isPlaying) return;
      _playWhenClosed = true;
      unawaited(pause());
    } else if (_playWhenClosed) {
      unawaited(_resume());
    }
  }

  /// 창을 적는 사이 이어 듣기가 시작됐을 수 있어, 먼저 멈추고 잇는다.
  Future<void> _resume() async {
    await AudioFocus.instance.claim();
    if (_disposed || !_playWhenClosed || sharedTextWindowOpen.value) return;
    _playWhenClosed = false;
    await play();
  }

  /// 창이 닫히고 잇기 직전에 사람이 멈췄으면 잇지 않는다.
  @override
  Future<void> pause() {
    if (!sharedTextWindowOpen.value) _playWhenClosed = false;
    return super.pause();
  }

  @override
  Future<void> dispose() {
    _disposed = true;
    sharedTextWindowOpen.removeListener(_onSharedTextWindow);
    return super.dispose();
  }
}
