// ============================================================================
// lib/features/player/presentation/mixins/playback_control_mixin.dart
// ============================================================================
//
// [역할]
// 재생 제어 관련 상태와 메소드.
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/features/collection/clip/player/presentation/engine/clip_player_engine.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';

/// 재생 제어 믹스인.
///
/// 재생/일시정지, 세그먼트 탐색, 시크, 설정 관련 기능 제공.
mixin PlaybackControlMixin on ChangeNotifier {
  // ─────────────────────────────────────────────────────────────────
  // Abstract getters (메인 클래스에서 구현)
  // ─────────────────────────────────────────────────────────────────

  ClipPlayerEngine get engine;

  /// 백그라운드 소리 핸들러를 얻는 길(메인 클래스가 정한다).
  BgAudioHandlerOf get bgAudioHandlerOf;

  /// 지금 구간과 반복을 플레이어에 알린다(메인 클래스에서 구현).
  Future<void> syncPlaybackRange();
  List<Segment> get segments;
  Segment get currentSegment;
  bool get isInitialized;
  bool get isBackground;
  PlayScope get scope;
  bool get loopSegment;
  double get playbackRate;
  int get segIndex;

  // Setters (abstract - 메인 클래스에서 override)
  set mutableSegIndex(int value);
  set mutableScope(PlayScope value);
  set mutableLoopSegment(bool value);
  set mutableShowSubtitles(bool value);
  set mutablePlaybackRate(double value);
  set mutableBgPlaying(bool value);
  bool get bgPlaying;
  bool get showSubtitles;

  // ─────────────────────────────────────────────────────────────────
  // Playback Control
  // ─────────────────────────────────────────────────────────────────

  /// 구간이 끝나서 멈춰 있는지. '구간'이면 다시 틀 때 구간 처음부터고, '전체'의
  /// '한 줄씩 멈춤'이면 다음 줄로 이어 간다.
  ///
  /// 전에는 자리가 구간 끝을 넘었는지만 봤다. 끝나고 멈춘 자리가 끝에서 0.2초쯤
  /// 못 미치게 읽힐 때가 있어, 재생을 눌러도 그 0.2초만 틀고 바로 멈춰 단추가 안
  /// 먹는 것처럼 보였다(손님 눈 목록 27 '조2', 12-26 에뮬레이터).
  bool stoppedAtSegmentEnd = false;

  /// 다른 구간으로 옮기는 중인지. 이때는 구간 끝을 지키지 않는다.
  ///
  /// 고른 구간은 곧바로 바뀌는데 영상 자리는 조금 뒤에 옮겨진다. 그 사이에 자리를
  /// 보면 '새 구간의 끝을 넘었다'로 읽혀, 뒤 구간에서 앞 구간으로 갈 때 새 구간
  /// 끝에 멈춰 서는 일이 있었다('조2', 12-26 에뮬레이터).
  bool movingSegment = false;

  /// 자리를 옮겼으니 '한 줄씩 멈춤'이 멈췄던 줄을 잊는다(메인 클래스에서 구현).
  void forgetLineStop() {}

  Future<void> _moveTo(Duration target) async {
    forgetLineStop();
    movingSegment = true;
    try {
      await engine.seekTo(target);
    } finally {
      movingSegment = false;
    }
  }

  /// 재생/일시정지 토글.
  Future<void> playPause() async {
    if (isBackground) {
      await _playPauseBg();
    } else {
      await _playPauseVideo();
    }
  }

  Future<void> _playPauseVideo() async {
    if (!isInitialized || segments.isEmpty || !engine.isReady) return;
    if (isBackground) return;

    if (engine.isPlaying) {
      await engine.pause();
    } else {
      await rewindIfEnded();
      await engine.play();
    }
    notifyListeners();
  }

  /// 다시 틀 자리를 맞춘다. 한 줄만 듣다 끝에 멈춰 있었으면 그 줄 처음으로 간다.
  /// 영상 끝은 플레이어가 스스로 처음으로 돌린다.
  @protected
  Future<void> rewindIfEnded() async {
    if (scope == PlayScope.segment) {
      final pos = engine.position;
      final st = Duration(milliseconds: currentSegment.startMs);
      final en = Duration(milliseconds: currentSegment.endMs);
      if (stoppedAtSegmentEnd || pos < st || pos >= en) {
        await engine.seekTo(st);
      }
    }
    stoppedAtSegmentEnd = false;
  }

  Future<void> _playPauseBg() async {
    if (!isInitialized || segments.isEmpty) return;
    if (!isBackground) return;

    final h = await bgAudioHandlerOf();

    if (bgPlaying) {
      mutableBgPlaying = false;
      notifyListeners();
      await h.pause();
    } else {
      mutableBgPlaying = true;
      notifyListeners();
      await h.play();
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Segment Navigation
  // ─────────────────────────────────────────────────────────────────

  /// 이전 세그먼트로 이동.
  Future<void> prevSegment() async {
    if (isBackground) return;
    await jumpToSegment((segIndex - 1).clamp(0, segments.length - 1));
  }

  /// 다음 세그먼트로 이동.
  Future<void> nextSegment() async {
    if (isBackground) return;
    await jumpToSegment((segIndex + 1).clamp(0, segments.length - 1));
  }

  /// 특정 세그먼트로 이동.
  Future<void> jumpToSegment(int index, {bool autoplay = false}) async {
    if (isBackground || segments.isEmpty || !engine.isReady) return;
    stoppedAtSegmentEnd = false;
    // 옮기기 전에 묻는다. 옮기는 동안 플레이어가 잠깐 '재생 아님'이 돼서, 뒤에
    // 물으면 틀던 중에 구간을 옮겨도 멈춰 섰다('조2', 12-26 에뮬레이터).
    final keepPlaying = autoplay || engine.isPlaying;

    if (index != segIndex) mutableSegIndex = index;
    await _moveTo(Duration(milliseconds: segments[index].startMs));

    await syncPlaybackRange();
    if (keepPlaying) {
      await engine.play();
    } else {
      await engine.pause();
    }
    notifyListeners();
  }

  /// 사용자 시크.
  Future<void> seekTo(Duration target) async {
    if (!isInitialized || segments.isEmpty || !engine.isReady) return;

    stoppedAtSegmentEnd = false;
    final total = engine.duration;
    Duration clamp(Duration x, Duration lo, Duration hi) =>
        x < lo ? lo : (x > hi ? hi : x);

    Duration finalTarget;
    if (scope == PlayScope.segment) {
      final newIdx = indexForPosition(target);
      if (newIdx != null && newIdx != segIndex) {
        mutableSegIndex = newIdx;
      }
      final st = Duration(milliseconds: currentSegment.startMs);
      final en = Duration(milliseconds: currentSegment.endMs);
      finalTarget = clamp(target, st, en);
    } else {
      finalTarget = clamp(target, Duration.zero, total);
      // 멈춰 있으면 옮긴 뒤에 자리를 다시 보지 않는다. 여기서 줄을 정한다.
      final newIdx = indexForPosition(finalTarget);
      if (newIdx != null) mutableSegIndex = newIdx;
    }

    await _moveTo(finalTarget);
    notifyListeners();

    final h = await bgAudioHandlerOf();
    await (h as LocalSourceAudioHandler).seekInFile(finalTarget);
  }

  /// 위치로 세그먼트 인덱스 찾기.
  int? indexForPosition(Duration pos) {
    for (int i = 0; i < segments.length; i++) {
      final s = segments[i];
      final start = Duration(milliseconds: s.startMs);
      final end = Duration(milliseconds: s.endMs);
      if (pos >= start && pos < end) return i;
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────────
  // Settings
  // ─────────────────────────────────────────────────────────────────

  /// 구간/전체 재생 모드 토글.
  Future<void> toggleScope() async {
    if (isBackground || !engine.isReady) return;
    stoppedAtSegmentEnd = false;

    if (scope == PlayScope.full) {
      final pos = engine.position;
      final st = Duration(milliseconds: currentSegment.startMs);
      final en = Duration(milliseconds: currentSegment.endMs);
      if (!(pos >= st && pos < en)) {
        await engine.seekTo(st);
      }
      await engine.setLooping(false);
      mutableScope = PlayScope.segment;
    } else {
      await engine.setLooping(loopSegment);
      mutableScope = PlayScope.full;
    }
    await syncPlaybackRange();
    notifyListeners();
  }

  /// 루프 토글.
  Future<void> toggleLoop() async {
    if (isBackground || !engine.isReady) return;
    mutableLoopSegment = !loopSegment;
    await engine.setLooping(scope == PlayScope.full && loopSegment);
    await syncPlaybackRange();
    notifyListeners();
  }

  /// 자막 토글.
  void toggleSubtitles() {
    if (isBackground) return;
    mutableShowSubtitles = !showSubtitles;
    notifyListeners();
  }

  /// 재생 속도 설정.
  Future<void> setPlaybackRate(double rate) async {
    if (isBackground || !engine.isReady) return;
    mutablePlaybackRate = rate;
    await engine.setSpeed(rate);
    notifyListeners();
  }
}
