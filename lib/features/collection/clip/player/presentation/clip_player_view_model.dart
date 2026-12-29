import 'dart:async';
import 'package:audio_service/audio_service.dart' show PlaybackState;
import 'package:parrokit/core/content/clip_places.dart';
// ============================================================================
// lib/features/player/presentation/clip_player_view_model.dart
// ============================================================================
//
// [역할]
// 클립 플레이어 ViewModel (MVVM 패턴).
// 플레이어 상태 관리 및 비즈니스 로직 담당.
//
// [구성]
// - PlaybackControlMixin: 재생 제어, 세그먼트 탐색
// - AudioModeMixin: 오디오 전용 모드
// - UiControlMixin: 풀스크린, 오버레이
//
// [레이어]
// Presentation Layer - ViewModel
// ============================================================================

import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/missing_clip_file.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/shared/utils/audio_bg.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/domain/player_state.dart';
import 'package:parrokit/features/collection/clip/player/domain/segment_lines.dart';

import 'engine/clip_player_engine.dart';
import 'line_pause_gate.dart';
import 'view_model/playback_control_mixin.dart';
import 'view_model/audio_mode_mixin.dart';
import 'view_model/ui_control_mixin.dart';

/// 열려는 클립이 없을 때 플레이어가 하는 말(정리 잡 반복 397).
///
/// 뷰모델(못 찾았을 때)과 화면(클립이나 구간이 비었을 때) 두 곳에 같은 글이
/// 따로 적혀 있었다. 한쪽만 고치면 같은 일을 두 말로 하게 된다.
const String clipNotFoundMessage = '클립을 찾을 수 없어요.';

/// 클립은 있는데 자막 구간이 하나도 없을 때 하는 말(2026-12-03).
///
/// 전에는 이때도 '클립을 찾을 수 없어요.'라고 해서, 자막 없이 저장한 클립을
/// 없는 클립처럼 말했다(반복 397에서 찾음). '클립 편집에서 구간을 넣으면'이라고
/// 글로 시키던 것은 바로 가는 단추로 바꿨다(12-29).
const String clipHasNoSegmentsMessage = '이 클립에는 자막 구간이 없어요.';

/// 클립 플레이어 ViewModel.
///
/// 비디오/오디오 재생 상태, 세그먼트 탐색, UI 상태를 관리.
class ClipPlayerViewModel extends ChangeNotifier
    with PlaybackControlMixin, AudioModeMixin, UiControlMixin {
  ClipPlayerViewModel({
    required this.clipId,
    required this.clipProvider,
    this.background,
    this.initialIndex,
    ClipPlayerEngine? engine,
    this.engineAlreadyLoaded = false,
    BgAudioHandlerOf? audioHandler,
  })  : engine = engine ?? VideoPlayerEngine(),
        _ownsEngine = engine == null,
        bgAudioHandlerOf = audioHandler ?? BgAudio.instance.ensureAudioHandler {
    _init();
  }

  /// 영상을 다루는 창구. 지금은 video_player, 나중에 네이티브 플레이어(5차).
  @override
  final ClipPlayerEngine engine;

  /// 백그라운드 소리 핸들러를 얻는 길. 테스트는 가짜를 넘긴다.
  @override
  final BgAudioHandlerOf bgAudioHandlerOf;

  /// 창구를 우리가 만들었는지. 밖에서 받은 것이면 닫지 않는다 — 화면을
  /// 나가도 계속 돌아야 하기 때문이다(5차 4단계).
  final bool _ownsEngine;

  /// 받은 창구가 이미 이 클립을 읽어 둔 상태인지. 그러면 다시 읽지 않는다.
  final bool engineAlreadyLoaded;

  /// 들고 있던 것을 그대로 쓸 수 있는지. **처음 한 번만** 참이다.
  /// 편집하고 돌아오면 영상이 바뀌었을 수 있어 반드시 다시 읽어야 한다(5차).
  bool _canReuseLoaded = false;

  // ─────────────────────────────────────────────────────────────────
  // Dependencies
  // ─────────────────────────────────────────────────────────────────

  final int clipId;
  final ClipProvider clipProvider;

  /// 화면을 나가도 소리를 이어 가는 곳. 없으면 나갈 때 그냥 멈춘다(테스트).
  final BackgroundPlaybackProvider? background;

  /// 여기부터 열라고 고른 줄(쇼츠의 '연습', 찾은 문장). null이면 보던 자리에서
  /// 잇는다.
  final int? initialIndex;

  /// 영상 파일의 절대 경로. 나갈 때 소리로 넘기려면 그때 다시 찾을 수 없어
  /// 미리 들고 있는다(dispose는 기다릴 수 없다).
  String _resolvedPath = '';

  /// 표지 그림. 같은 까닭으로 미리 들고 있는다.
  Uri? _resolvedArtUri;

  /// 이어 듣다가 다시 들어왔을 때 돌아갈 자리.
  Duration? _resumeFrom;

  /// 한 줄만 이어 듣던 것이면 그 줄이 시작하는 시각.
  Duration? _heardFrom;

  // ─────────────────────────────────────────────────────────────────
  // State - Core
  // ─────────────────────────────────────────────────────────────────

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _isInitialized = false;
  @override
  bool get isInitialized => _isInitialized;

  Clip? _clip;
  @override
  Clip? get clip => _clip;

  List<Segment> _segments = const [];
  @override
  List<Segment> get segments => _segments;

  String _appBarTitle = '재생';
  String get appBarTitle => _appBarTitle;
  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// 영상 파일만 없고 자막은 남아 있는지. 화면이 '영상 다시 고르기'를 둔다.
  bool _videoMissing = false;
  bool get videoMissing => _videoMissing;

  /// 서버에만 있는 클립인데 인터넷이 없어서 못 받았는지. 전에는 '영상 파일이
  /// 지워졌거나…'라고만 해서 지워진 줄 알았다(손님 눈 목록 37 '베2', 12-26).
  bool _needsInternet = false;
  bool get needsInternet => _needsInternet;

  /// 못 연 클립을 다시 연다.
  void retry() {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    unawaited(loadClip());
  }

  // ─────────────────────────────────────────────────────────────────
  // State - Playback
  // ─────────────────────────────────────────────────────────────────

  PlayScope _scope = PlayScope.segment;
  @override
  PlayScope get scope => _scope;

  int _segIndex = 0;
  @override
  int get segIndex => _segIndex;

  @override
  Segment get currentSegment => _segments[_segIndex];

  bool _loopSegment = true;
  @override
  bool get loopSegment => _loopSegment;

  bool _showSubtitles = true;
  @override
  bool get showSubtitles => _showSubtitles;

  double _playbackRate = 1.0;
  @override
  double get playbackRate => _playbackRate;

  /// 전체 재생에서 자막 한 줄이 끝날 때마다 멈출지. 기기에 기억한다.
  bool _pauseEachLine = false;
  bool get pauseEachLine => _pauseEachLine;
  final LinePauseGate _lineGate = LinePauseGate();
  @override
  void forgetLineStop() {
    _moved = true;
    _lineGate.reset();
  }

  void togglePauseEachLine() {
    _pauseEachLine = !_pauseEachLine;
    AppConfig.pauseEachLine = _pauseEachLine;
    AppConfig.saveToPrefs();
    _lineGate.reset();
    notifyListeners();
  }

  bool get isPlaying => engine.isReady && engine.isPlaying;

  // ─────────────────────────────────────────────────────────────────
  // State - Audio Only Mode
  // ─────────────────────────────────────────────────────────────────

  bool _isBackground = false;
  @override
  bool get isBackground => _isBackground;

  bool _bgPlaying = false;
  @override
  bool get bgPlaying => _bgPlaying;

  // ─────────────────────────────────────────────────────────────────
  // Mixin Setters
  // ─────────────────────────────────────────────────────────────────

  @override
  set mutableSegIndex(int value) => _segIndex = value;

  @override
  set mutableScope(PlayScope value) {
    _scope = value;
    AppConfig.playWholeClip = value == PlayScope.full;
    AppConfig.saveToPrefs();
  }

  @override
  set mutableLoopSegment(bool value) {
    _loopSegment = value;
    AppConfig.loopSegment = value;
    AppConfig.saveToPrefs();
  }

  @override
  set mutableShowSubtitles(bool value) {
    _showSubtitles = value;
    AppConfig.showSubtitles = value;
    AppConfig.saveToPrefs();
  }

  @override
  set mutablePlaybackRate(double value) {
    _playbackRate = value;
    AppConfig.defaultPlaybackRate = value;
    AppConfig.saveToPrefs();
  }

  @override
  set mutableBgPlaying(bool value) => _bgPlaying = value;

  @override
  set mutableIsBackground(bool value) => _isBackground = value;

  // ─────────────────────────────────────────────────────────────────
  // Initialization
  // ─────────────────────────────────────────────────────────────────

  void _init() {
    _canReuseLoaded = engineAlreadyLoaded;
    _segIndex = initialIndex ?? 0;
    _scope = AppConfig.playWholeClip ? PlayScope.full : PlayScope.segment;
    _loopSegment = AppConfig.loopSegment;
    _showSubtitles = AppConfig.showSubtitles;
    _playbackRate = AppConfig.defaultPlaybackRate;
    _pauseEachLine = AppConfig.pauseEachLine;

    loadClip();
  }

  /// 화면을 닫아 dispose된 뒤인지. 로드 중에 뒤로 가면 await 뒤 코드가 이어
  /// 돌아서, 닫힌 화면에 네이티브 플레이어를 새로 만들어 놓지 못하고 남기거나
  /// dispose된 notifier를 다시 알렸다(5차).
  bool _disposed = false;

  /// 어디서부터 열지 아직 안 정했는지. 편집하고 돌아와 다시 읽을 때는 듣던
  /// 줄에 그대로 있는다.
  bool _choosingPlace = true;

  /// 열고 나서 틀거나 옮겼는지. 열어만 봤으면 보던 자리를 바꾸지 않는다.
  bool _moved = false;
  bool _wasPlaying = false;

  /// 지금 자리를 기기에 적는다. 멈출 때, 앱을 내릴 때, 화면을 나갈 때 부른다.
  void rememberPlace() {
    final clip = _clip;
    if (!_moved || !_isInitialized || _isBackground || movingSegment) return;
    if (clip == null || _segments.isEmpty || !engine.isReady) return;
    var place = engine.position;
    final line = currentSegment;
    final end = Duration(milliseconds: line.endMs);
    const near = Duration(milliseconds: 300);
    // 줄 끝에서 멈춘 자리는 다음 줄의 처음과 같을 수 있다. 보이는 줄로 적는다.
    if (stoppedAtSegmentEnd ||
        (_scope == PlayScope.segment &&
            !engine.isPlaying &&
            place >= end - near)) {
      place = _segIndex == _segments.length - 1
          ? end
          : Duration(milliseconds: line.startMs);
    }
    unawaited(ClipPlaces.save(clipId, place,
        length: Duration(milliseconds: clip.durationMs)));
  }

  /// 앱을 내리고 소리로 듣다가 알림에서 멈추면 그 자리를 적는다. 그대로 앱을
  /// 치우면 화면으로 돌아와 적을 때가 없다.
  StreamSubscription<PlaybackState>? _awaySub;
  Future<void> _rememberWhilePausedAway() async {
    try {
      final handler = await bgAudioHandlerOf();
      if (_disposed || !_isBackground) return;
      var playing = false;
      await _awaySub?.cancel();
      _awaySub = handler.playbackState.listen((state) {
        final paused = playing && !state.playing;
        playing = state.playing;
        if (!paused || !_isBackground) return;
        unawaited(ClipPlaces.save(
            clipId, (handler as LocalSourceAudioHandler).position,
            length: Duration(milliseconds: _clip?.durationMs ?? 0)));
      });
    } catch (_) {/* 소리를 못 얻으면 나갈 때 적은 자리로 둔다 */}
  }

  /// 클립 데이터 로드.
  Future<void> loadClip() async {
    _videoMissing = false;
    _needsInternet = false;
    try {
      // 이어 듣던 클립을 다시 열었으면 소리를 멈추고 들은 자리를 받는다(5차).
      final handOff = background;
      Duration? resumeFrom;
      if (handOff != null && handOff.current?.clipId == clipId) {
        resumeFrom = await handOff.handBack();
        _heardFrom = handOff.heardFrom;
      } else if (handOff != null && handOff.isActive) {
        // 다른 클립을 열면 듣던 것은 멈춘다. 둘이 같이 나지 않게.
        await handOff.stop();
      }
      if (_disposed) return;
      _resumeFrom = resumeFrom;
      final payload = await clipProvider.fetchClipById(clipId);
      if (_disposed) return;

      if (payload == null) {
        _errorMessage = clipNotFoundMessage;
        _isLoading = false;
        _clip = null;
        _segments = const [];
        notifyListeners();
        return;
      }

      _errorMessage = null;
      _clip = payload.clip;
      _segments = payload.segments;

      await _initVideo();
      if (_disposed) return;

      _isLoading = false;
      _isInitialized = true;
      _appBarTitle = (_clip?.title ?? '').isNotEmpty ? _clip!.title : '재생';
      notifyListeners();
    } catch (e) {
      if (_disposed) return; // dispose가 컨트롤러를 이미 놓았다.
      // _initVideo가 컨트롤러를 만든 뒤 initialize()에서 넘어졌을 수 있다.
      // 그대로 두면 오류 화면을 띄워 둔 내내 네이티브 플레이어를 붙잡고 있다.
      _disposeController();
      // 예외 원문을 보였다(5차). 원문은 로그로.
      AppLogger.e('클립 열기 실패', error: e);
      if (e is UserFileStorageException && !await hasInternet()) {
        if (_disposed) return;
        _needsInternet = true;
      }
      _videoMissing = e is MissingClipFileError;
      _errorMessage = userErrorMessage(e,
          fallback: '클립을 열지 못했어요. 영상 파일이 지워졌거나 아직 받지 못했을 수 있어요.');
      _isLoading = false;
      _clip = null;
      _segments = const [];
      notifyListeners();
    }
  }

  /// 편집 화면에서 돌아온 뒤 바뀐 제목·구간·영상을 다시 읽는다(5차). 쓰던
  /// 컨트롤러를 먼저 놓아 플레이어가 둘 붙잡히지 않게 한다.
  Future<void> reloadAfterEdit() async {
    // 영상이나 구간이 바뀌었을 수 있다. 들고 있던 것을 그대로 쓰지 않는다.
    _canReuseLoaded = false;
    _disposeController();
    _isLoading = true;
    notifyListeners();
    await loadClip();
  }

  /// 지금 영상을 놓는다. 읽기에 성공했는지와 무관하게 부를 수 있다.
  void _disposeController() {
    if (!engine.isReady) return;
    _isInitialized = false;
    engine.removeListener(_onTick);
    // 남의 창구는 닫지 않는다. 화면을 나가도 계속 돌아야 한다(5차 4단계).
    if (_ownsEngine) unawaited(engine.close());
  }

  Future<void> _initVideo() async {
    if (_clip == null) return;

    final resolvedPath = await resolvedSourcePath();
    if (_disposed) return;
    _resolvedPath = resolvedPath;
    // 표지는 없어도 재생에 지장이 없다. 나갈 때 쓰려고 미리 찾아 둔다.
    _findThumbUri().then((uri) => _resolvedArtUri = uri).catchError((_) {
      _resolvedArtUri = null;
      return null;
    });

    // 밖에서 받은 창구가 이미 이 클립을 들고 있으면 다시 읽지 않는다.
    // 다시 읽으면 듣던 자리가 끊긴다(5차 4단계).
    final keepPlaying = _canReuseLoaded && engine.isReady;
    // 한 번 쓰고 나면 더는 그대로 쓰지 않는다.
    _canReuseLoaded = false;
    if (!keepPlaying) {
      await engine.open(resolvedPath,
          speed: _playbackRate, title: _clip?.title ?? '');
      // 기다리는 사이 화면을 닫았으면 그만둔다.
      if (_disposed) return;
      // '전체'와 '반복'은 저번에 고른 대로 켜진 채 열린다. 전에는 늘 꺼진 것으로
      // 열어서, '반복'이 켜져 보이는데 끝에서 멈췄다('토2', 12-26 에뮬레이터).
      await engine.setLooping(_scope == PlayScope.full && _loopSegment);
      if (_disposed) return;
    }

    if (_segments.isNotEmpty) {
      _segIndex = _segIndex.clamp(0, _segments.length - 1);
      final choosing = _choosingPlace;
      _choosingPlace = false;
      // 열 줄을 골라 왔으면 이어 듣던 자리보다 그 줄이 먼저다.
      final picked = choosing && initialIndex != null;
      var resume = picked ? null : _resumeFrom;
      _resumeFrom = null;
      if (keepPlaying) {
        // 듣던 플레이어가 그대로 돌고 있다. 고른 줄이 있을 때만 옮긴다.
        if (picked) {
          await engine.seekTo(Duration(milliseconds: currentSegment.startMs));
          if (_disposed) return;
        } else {
          _segIndex = lineShownAt(_segments, engine.position);
        }
      } else {
        if (resume != null) {
          // 이어 듣다 들어왔으면 그 자리부터.
          _segIndex = segmentIndexStartingAt(_segments, _heardFrom) ??
              indexForPosition(resume) ??
              _segIndex;
        } else if (choosing && !picked) {
          final point = resumePoint(
              _segments,
              await ClipPlaces.of(clipId,
                  length: Duration(milliseconds: _clip!.durationMs)));
          if (_disposed) return;
          _segIndex = point?.index ?? _segIndex;
          resume = point?.at;
        }
        await engine
            .seekTo(resume ?? Duration(milliseconds: currentSegment.startMs));
        if (_disposed) return;
      }
    }

    engine.addListener(_onTick);
    await syncPlaybackRange();
  }

  /// 지금 보고 있는 구간과 반복을 플레이어에 알린다.
  ///
  /// 구간을 직접 다루는 플레이어면 끝을 정확히 잡아 준다. 화면 쪽에서
  /// 0.2초마다 보는 것으로는 구간 끝을 최대 0.2초까지 지나친다(5차).
  @override
  Future<void> syncPlaybackRange() async {
    if (!engine.handlesClipRange) return;
    final segmentScope = _scope == PlayScope.segment && _segments.isNotEmpty;
    await engine.setRange(
      clipBegin:
          segmentScope ? Duration(milliseconds: currentSegment.startMs) : null,
      clipEnd:
          segmentScope ? Duration(milliseconds: currentSegment.endMs) : null,
      loop: segmentScope
          ? _loopSegment
          : (_loopSegment && _scope == PlayScope.full),
    );
  }

  void _onTick() {
    KeepScreenOn.set(this, isPlaying);
    if (isPlaying) _moved = true;
    final paused = _wasPlaying && !isPlaying;
    _wasPlaying = isPlaying;
    if (!engine.isReady || _segments.isEmpty) return;
    // 줄을 옮기는 사이의 자리는 옮기기 전 줄의 것이다. 보지 않는다.
    if (movingSegment) {
      notifyListeners();
      return;
    }
    if (paused) rememberPlace();
    final pos = engine.position;

    final start = Duration(milliseconds: currentSegment.startMs);
    final end = Duration(milliseconds: currentSegment.endMs);

    if (_scope == PlayScope.segment) {
      // 구간을 플레이어가 직접 다루면 여기서 되돌리지 않는다. 두 곳이
      // 같이 하면 어긋난다(5차 4단계).
      if (engine.handlesClipRange) {
        notifyListeners();
        return;
      }
      if (pos >= end) {
        if (_loopSegment) {
          engine.seekTo(start);
          engine.play();
        } else {
          engine.pause();
          engine.seekTo(end);
          stoppedAtSegmentEnd = true;
        }
      }
      if (pos < start && engine.isPlaying) {
        engine.seekTo(start);
      }
    } else {
      // 한 줄씩 멈춤: 지금 줄이 끝나면 한 번 멈춘다. 다시 재생하면 이어서 간다.
      if (_pauseEachLine &&
          engine.isPlaying &&
          _lineGate.shouldPause(_segIndex, pos, end)) {
        // 알아챘을 때는 다음 줄에 0.1초쯤 들어가 있다. 전에는 그대로 멈춰서
        // 따라 말하려는데 다음 줄 자막이 떴고, '다음 구간'은 한 줄을 건너뛰었고,
        // 다시 틀면 다음 줄의 첫소리가 잘렸다(손님 눈 목록 28 '초2', 12-26).
        stoppedAtSegmentEnd = true;
        engine.pause();
        engine.seekTo(end);
        notifyListeners();
        return;
      }
      if (stoppedAtSegmentEnd) {
        // 멈춰 있는 동안은 방금 들은 줄을 보여 준다.
        const near = Duration(milliseconds: 300);
        if (!engine.isPlaying || (pos > end - near && pos < end + near)) {
          notifyListeners();
          return;
        }
        stoppedAtSegmentEnd = false;
      }
      final idx = indexForPosition(pos);
      if (idx != null && idx != _segIndex) {
        _segIndex = idx;
      }
    }

    notifyListeners();
  }

  // ─────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────

  /// 앱 생명주기 변화 처리.
  /// 앱을 내렸을 때 보던 영상이 틀어져 있었는지. 돌아오면 그대로 이어 준다.
  bool _wasPlayingBeforeBackground = false;

  /// 앱을 내리면 소리를 이어서 틀고, 돌아오면 영상으로 되돌린다(5차, 사용자 요청).
  ///
  /// 전에는 '소리만 듣기' 버튼을 눌러 둔 사람만 소리가 이어졌다. 누르지 않았으면
  /// 앱을 내리는 순간 멈췄다. 유튜브처럼 알아서 이어지게 한다.
  Future<void> handleAppLifecycleChange(AppLifecycleState state) async {
    if (!_isInitialized || _clip == null || _segments.isEmpty) return;
    if (state == AppLifecycleState.paused) rememberPlace();
    // 새 플레이어는 앱을 내려도 알아서 이어 간다. 넘기면 되레 끊긴다(5차).
    if (engine.keepsPlayingInBackground) return;

    if (state == AppLifecycleState.paused) {
      if (_isBackground) return;
      final playing = engine.isReady && engine.isPlaying;
      _wasPlayingBeforeBackground = playing;
      if (!playing) return;
      // 영상은 멈추고 소리만 이어 간다. enterAudioOnlyMode가 지금 위치부터 튼다.
      await enterAudioOnlyMode(autoPlay: true);
      await _rememberWhilePausedAway();
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (!_isBackground || !_wasPlayingBeforeBackground) return;
      _wasPlayingBeforeBackground = false;
      // 밖에 있는 동안 알림이나 이어폰으로 멈췄으면 돌아와서 저절로 틀지 않는다.
      // 전에는 나가기 전에 틀고 있었다는 것만 보고 다시 틀어, 알림에서 멈춘
      // 클립이 앱을 여는 순간 다시 재생됐다(손님 눈 목록 7 '조', 12-24
      // 에뮬레이터). 소리를 끄기 전에 물어야 한다 - 끄고 나면 늘 멈춤이다.
      final stillPlaying = await _backgroundStillPlaying();
      await exitAudioOnlyMode();
      if (stillPlaying && engine.isReady) {
        // 다른 앱에서 글을 공유해 돌아왔으면 문장 추가 창이 위에 떠 있다. 창 뒤에서
        // 틀지 않고, 닫히면 튼다.
        if (_covered) {
          _playWhenUncovered = true;
        } else {
          await engine.play();
        }
      }
    }
  }

  /// 멈춘 클립을 두고 앱을 나간 뒤 이어폰 단추를 눌렀다. 보던 자리부터 소리로 잇고,
  /// 끌 수 있게 재생 카드를 띄운다. 돌아오면 영상이 그 자리에서 이어진다.
  Future<void> continueWhileAway() async {
    if (!_isInitialized || _isBackground || _segments.isEmpty) return;
    if (!engine.isReady || engine.keepsPlayingInBackground) return;
    await rewindIfEnded();
    final length = engine.duration;
    if (length > Duration.zero && engine.position >= length) {
      await engine.seekTo(Duration.zero);
    }
    _wasPlayingBeforeBackground = true;
    await enterAudioOnlyMode(autoPlay: true);
    await _rememberWhilePausedAway();
  }

  /// 공유로 받은 글을 적는 창이 이 화면을 덮고 있는지.
  bool _covered = false;

  /// 덮여서 멈췄으면, 창이 닫힐 때 이어 튼다.
  bool _playWhenUncovered = false;

  /// 공유로 받은 글을 적는 창이 뜨거나 닫힐 때 부른다.
  ///
  /// 전에는 다른 앱에서 글을 공유하면, 멈춰 있던 클립이 문장 추가 창 뒤에서 다시
  /// 재생됐다(손님 눈 목록 21 '마2', 12-25 에뮬레이터). 쇼츠·홈 앵무새처럼 적는
  /// 동안 멈추고, 닫으면 그 자리에서 잇는다.
  Future<void> setCovered(bool covered) async {
    if (_covered == covered) return;
    _covered = covered;
    final playing =
        _isBackground ? _bgPlaying : engine.isReady && engine.isPlaying;
    if (covered) {
      if (!playing) return;
      _playWhenUncovered = true;
      await playPause();
      return;
    }
    if (!_playWhenUncovered) return;
    _playWhenUncovered = false;
    if (!playing) await playPause();
  }

  /// 소리로 넘겨 둔 재생이 아직 돌고 있는지. 알 수 없으면 돌고 있다고 본다
  /// (전처럼 이어 튼다).
  Future<bool> _backgroundStillPlaying() async {
    try {
      final handler = await bgAudioHandlerOf();
      return handler.playbackState.value.playing;
    } catch (_) {
      return true;
    }
  }

  /// 화면을 나갈 때 소리를 앱에 넘긴다. 넘겼으면 true.
  ///
  /// dispose는 기다릴 수 없으므로 필요한 값(경로·위치·속도)을 먼저 읽어
  /// 넘기고, 실제 재생은 provider가 이어서 한다(5차, 사용자 요청).
  bool _handOffToBackground() {
    // 스스로 이어 가는 플레이어면 넘길 것이 없다. 그대로 두면 계속 돈다.
    if (engine.keepsPlayingInBackground && !_ownsEngine) return true;
    final handOff = background;
    final clip = _clip;
    if (handOff == null || clip == null || _resolvedPath.isEmpty) return false;

    final playingVideo = engine.isReady && engine.isPlaying;
    // 앱을 내렸다가 바로 화면을 닫은 경우에도 소리는 이어 간다.
    if (!playingVideo && !_isBackground) return false;

    final position = engine.isReady
        ? engine.position
        : Duration(milliseconds: currentSegment.startMs);

    unawaited(handOff.takeOver(
      clipId: clipId,
      title: clip.title,
      absolutePath: _resolvedPath,
      position: position,
      speed: _playbackRate,
      clipBegin: _scope == PlayScope.segment
          ? Duration(milliseconds: currentSegment.startMs)
          : null,
      clipEnd: _scope == PlayScope.segment
          ? Duration(milliseconds: currentSegment.endMs)
          : null,
      loop: _loopSegment,
      artUri: _resolvedArtUri,
      lines: clipLinesOf(_segments),
    ));
    return true;
  }

  @override
  void dispose() {
    rememberPlace();
    unawaited(_awaySub?.cancel());
    _disposed = true;
    KeepScreenOn.set(this, false);
    final handedOff = _handOffToBackground();
    if (_isBackground && !handedOff) {
      bgAudioHandlerOf().then((h) async {
        try {
          await h.stop();
        } catch (_) {}
      });
    }

    // 전에는 `_isInitialized && controller != null`일 때만 놓았다. 파일이
    // 깨졌거나 없어서 initialize()가 던지면, 또는 초기화가 끝나기 전에
    // 사용자가 뒤로 가면 _isInitialized가 false라 컨트롤러를 영영 안 놓았다.
    // 네이티브 플레이어가 그대로 남는다.
    _disposeController();

    disposeUiMixin();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Helpers (AudioModeMixin에서 사용)
  // ─────────────────────────────────────────────────────────────────

  @override
  Future<String> resolvedSourcePath() async {
    final src = _clip!.filePath;
    if (src.startsWith('/')) return src;
    final docs = await getApplicationDocumentsDirectory();
    return '${docs.path}/$src';
  }

  /// 열 때 찾아 둔 표지. 앱을 내리는 순간에는 기다리지 않는다 - 소리가 늦어진다.
  @override
  Future<Uri?> resolvedThumbUri() async => _resolvedArtUri;

  /// 잠금 화면·알림에 띄울 표지를 찾는다.
  ///
  /// 전에는 옛 목록 화면이 채우던 `clipItems`에서만 찾아서, 지금 보관함에서 열면
  /// 늘 못 찾고 그림 없는 카드가 떴다(손님 눈 목록 27 '조2', 12-26).
  Future<Uri?> _findThumbUri() async {
    final thumbBytes = await clipProvider.loadThumbnail(clipId);
    if (thumbBytes == null || thumbBytes.isEmpty) return null;

    final tmpDir = await getTemporaryDirectory();
    final path = '${tmpDir.path}/clip_$clipId.jpg';
    final file = File(path);
    await file.writeAsBytes(thumbBytes, flush: true);

    return Uri.file(file.path);
  }
}
