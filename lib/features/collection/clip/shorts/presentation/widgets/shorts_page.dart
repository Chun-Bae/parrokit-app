// ============================================================================
// lib/features/_content/shorts/presentation/widgets/shorts_page.dart
// ============================================================================
//
// [역할]
// 쇼츠 화면 내 개별 비디오 페이지 위젯.
//
// [레이어]
// Presentation Layer > Widgets
//
// ============================================================================

import 'dart:async';
import 'dart:io' show File;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import 'package:parrokit/core/shared/widgets/paused_video.dart';
import 'package:parrokit/data/local/app_database.dart'; // Segment 타입 사용
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/collection/clip/clip_opening.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/action_rail.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/sections/shorts_page_subtitle_section.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/sections/shorts_page_control_section.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/shared/utils/file_has_content.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';

/// 못 트는 클립을 보여 주다가 넘어가기까지.
const shortsFailedWait = Duration(seconds: 3);

/// 영상이 열리기를 기다리는 가장 긴 시간. 폰의 영상 재생기가 답이 없으면 끝없이
/// 돌기만 하고, 넘길 때마다 재생기가 쌓여 다음 클립도 안 열렸다(12-26 에뮬레이터).
const shortsOpenWait = Duration(seconds: 15);

/// [역할]
/// 쇼츠 리스트의 개별 아이템(비디오)을 표시하는 위젯.
///
/// 화면에 보일 때([isActive])만 비디오를 초기화하고 재생하며,
/// 화면에서 사라지면 리소스를 해제하여 메모리를 최적화합니다.
///
/// [기능]
/// - 로컬 비디오 파일 재생 ([VideoPlayerController])
/// - 제스처 제어 (탭하여 재생/일시정지)
/// - 하위 섹션([ShortsPageSubtitleSection], [ShortsPageControlSection]) 관리
/// - 오디오 루프 및 자동 넘김(AutoNext) 처리
class ShortsPage extends StatefulWidget {
  const ShortsPage({
    super.key,
    required this.clipId,
    required this.filePath, // 절대 경로
    required this.durationMs, // 영상 길이 (ms)
    required this.segments, // 자막 데이터 목록
    required this.onEnded, // 영상 종료 시 콜백
    required this.autoNextEnabled, // 자동 넘김 활성화 여부
    required this.isActive, // 현재 화면 노출 여부
    required this.pauseSignal, // 외부 일시정지 신호
    required this.showSubtilte, // 자막 표시 여부
    this.onFailed, // 못 튼 채로 잠깐 지났을 때 콜백
    this.line, // 지금 보고 있는 자막 줄 번호를 적을 곳
    this.startAt = Duration.zero, // 처음 틀 때 시작할 자리
    this.onLeave, // 보던 채로 화면을 떠날 때 콜백
  });

  /// 쇼츠를 떠났다 돌아온 클립이면 보던 자리.
  final Duration startAt;

  /// 이 클립을 보던 채로 쇼츠를 떠날 때, 어디까지 봤는지 알린다.
  final ValueChanged<Duration>? onLeave;

  /// 보고 있는 동안 지금 자막 줄 번호를 여기에 적는다. 줄 사이의 빈 때는 바로 앞
  /// 줄이다. '연습'이 이 줄에서 열린다.
  final ValueNotifier<int>? line;

  /// 자동 넘김 활성화 여부. true일 경우 영상 종료 시 [onEnded] 호출.
  final bool autoNextEnabled;

  /// 비디오 파일의 절대 경로.
  final int clipId;

  /// 비디오 파일의 절대 경로.
  final String filePath;

  /// 비디오 길이 (밀리초).
  final int durationMs;

  /// 자막(세그먼트) 리스트.
  final List<Segment> segments;

  /// 현재 이 페이지가 사용자에게 보이고 있는지 여부.
  /// (PageView의 currentIndex와 비교하여 결정됨)
  final bool isActive;

  /// 영상 종료 시 호출되는 콜백. (주로 다음 페이지로 이동)
  final VoidCallback onEnded;

  /// 자동 넘김인데 이 클립을 못 튼 채로 [shortsFailedWait]이 지났을 때.
  final VoidCallback? onFailed;

  /// 광고 등 외부 요인에 의한 일시정지 신호.
  final ValueListenable<bool> pauseSignal;

  /// 자막 표시 여부 스위치.
  final bool showSubtilte;

  @override
  State<ShortsPage> createState() => _ShortsPageState();
}

class _ShortsPageState extends State<ShortsPage>
    with AutomaticKeepAliveClientMixin
    implements EarphoneTarget {
  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────
  VideoPlayerController? _controller;
  bool _init = false;
  String? _error;
  bool _active = true;
  String? _resolvedPath;

  /// 동시에 여러 초기화가 겹칠 때를 막는 토큰 (세대 구분)
  int _loadGen = 0;
  bool _isDragging = false;
  bool _wasPlayingBeforeDrag = false;
  Timer? _failed;

  /// 다시 틀 때 시작할 자리. '연습'이나 광고에서 돌아왔을 때도 처음부터 틀었다
  /// (12-29). 다른 클립으로 넘겼다 오면 처음부터다.
  late Duration _resumeAt = widget.startAt;
  Duration get _position => _controller?.value.position ?? _resumeAt;

  /// 전화가 와서 멈췄다. 끝나면 그 자리부터 잇는다.
  bool _heldByCall = false;
  late final AppLifecycleListener _lifecycle;

  @override
  bool get wantKeepAlive => true;

  // ─────────────────────────────────────────────────────────────────
  // Init & Dispose
  // ─────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _active = widget.isActive;
    widget.pauseSignal.addListener(_onPauseSignalChanged);
    CallState.start();
    CallState.busy.addListener(_onCall);
    _lifecycle = AppLifecycleListener(onResume: _onCall);

    if (_active) {
      _initVideo();
    }
  }

  /// 음악과 겹쳐 나려고 소리 차례를 안 잡으니(안드로이드) 전화가 와도 시스템이
  /// 멈춰 주지 않는다. 벨이 울리면 멈추고, 끝나면 그 자리부터 잇는다. 통화 화면에
  /// 가 있는 동안 끝났으면 돌아왔을 때 잇는다.
  void _onCall() {
    final c = _controller;
    if (CallState.busy.value) {
      if (c == null || !c.value.isPlaying) return;
      _heldByCall = true;
      unawaited(c.pause());
    } else if (_heldByCall && !EarphoneButtons.appAway) {
      _heldByCall = false;
      if (c != null && _active && !widget.pauseSignal.value) {
        unawaited(c.play());
      }
    }
  }

  /// 통화 중이면 끝난 뒤에 튼다.
  Future<void> _playUnlessCall(VideoPlayerController c) async {
    if (CallState.busy.value) {
      _heldByCall = true;
      return;
    }
    await c.play();
  }

  void _onPauseSignalChanged() {
    final paused = widget.pauseSignal.value;
    if (paused) {
      // 외부로 나갈 때: 즉시 해제
      _resumeAt = _position;
      setActive(false);
    } else {
      // 복귀했을 때: 내가 활성 페이지면 다시 초기화/재생
      if (!widget.isActive) return;
      if (_controller == null || !_init) {
        setActive(true); // 내부에서 _initVideo 호출
      } else if (!_controller!.value.isPlaying) {
        // 넘기자마자 전면 광고가 뜨면 새 페이지는 광고가 떠 있는 사이 활성이
        // 된다. 전에는 그때 광고 뒤에서 틀기 시작했고, 안드로이드에선 광고가
        // 소리를 가져가 멈춘 채로 남아 광고를 닫아도 재생 단추만 보였다
        // (안드로이드 점검 45번, 12-21). 이제 만들어만 두었다가 여기서 튼다.
        unawaited(_playUnlessCall(_controller!));
      }
    }
  }

  /// 페이지 활성/비활성 상태를 변경하고 리소스를 관리합니다.
  ///
  /// - [v] == true: 비디오 컨트롤러를 초기화하고 재생을 준비합니다.
  /// - [v] == false: 재생을 중지하고 컨트롤러를 해제(dispose)하여 메모리를 확보합니다.
  /// 상태 변경 시 [_loadGen](세대 토큰)을 증가시켜, 이전 비동기 작업이 현재 상태를 덮어쓰지 않도록 방어합니다.
  Future<void> setActive(bool v) async {
    if (_active == v) return;
    _active = v;

    if (!_active) {
      // 보이지 않으면 완전 해제 (한 번에 하나만 살아 있도록)
      final c = _controller;
      _controller = null;
      EarphoneButtons.remove(this);
      _init = false;
      _loadGen++; // 이후 콜백 무효화
      _failed?.cancel();
      _heldByCall = false;
      KeepScreenOn.set(this, false);
      await c?.pause();
      await c?.dispose();
      if (mounted) setState(() {});
      return;
    } else {
      // 다시 보이면 재초기화
      await _initVideo();
    }
  }

  @override
  void didUpdateWidget(covariant ShortsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      setActive(widget.isActive);
      _resumeAt = Duration.zero;
    }
    if (oldWidget.pauseSignal != widget.pauseSignal) {
      oldWidget.pauseSignal.removeListener(_onPauseSignalChanged);
      widget.pauseSignal.addListener(_onPauseSignalChanged);
    }
    // autoNext 토글 시 루프 설정 즉시 반영
    if (oldWidget.autoNextEnabled != widget.autoNextEnabled &&
        _controller != null) {
      _controller!.setLooping(!widget.autoNextEnabled);
    }
    if (!oldWidget.autoNextEnabled && widget.autoNextEnabled) {
      if (_error != null) _skipFailedLater();
    }
  }

  /// 비디오 컨트롤러를 생성하고 초기화합니다.
  ///
  /// 1. 파일 경로로부터 컨트롤러 생성
  /// 2. [initialize] 호출
  /// 3. 세대 토큰([_loadGen]) 검사로 초기화 중 상태 변경 감지
  /// 4. 루프 설정 및 자동 재생 시작
  /// 5. 리스너 등록 (재생 위치 모니터링, 자동 넘김 감지)
  Future<void> _initVideo() async {
    final myGen = ++_loadGen;
    VideoPlayerController? opening;
    try {
      final sourcePath = await _resolveSourcePath();
      if (myGen != _loadGen) return;

      final c = opening = VideoPlayerController.file(File(sourcePath),
          videoPlayerOptions: AppAudioSession.videoOptions(mixed: true));
      await c.initialize().timeout(shortsOpenWait);

      if (myGen != _loadGen) {
        await c.dispose();
        return;
      }

      // 거의 다 보고 떠났으면 처음부터 튼다.
      final from = _resumeAt;
      if (from > Duration.zero &&
          from < c.value.duration - const Duration(seconds: 1)) {
        await c.seekTo(from);
      }
      await c.setLooping(!widget.autoNextEnabled);
      // 멈춤 신호(전면 광고 등) 중에 활성이 된 페이지는 만들어만 두고 틀지
      // 않는다. 신호가 풀리면 _onPauseSignalChanged가 튼다.
      if (_active && !widget.pauseSignal.value) await _playUnlessCall(c);

      c.addListener(() {
        if (!mounted) return;
        final v = c.value;
        // 놓은 뒤에 늦게 온 알림은 세지 않는다.
        if (identical(c, _controller)) KeepScreenOn.set(this, v.isPlaying);
        if (v.isPlaying) CallState.glance();
        if (_active) {
          final at = v.position.inMilliseconds;
          widget.line?.value =
              widget.segments.lastIndexWhere((s) => s.startMs <= at);
        }

        // ✅ 드래그 중에는 onEnded 방지
        if (_active && widget.autoNextEnabled && !_isDragging) {
          final pos = v.position.inMilliseconds;
          final dur = v.duration.inMilliseconds;
          if (dur > 0 && pos >= dur - 300) {
            widget.onEnded();
          }
        }
        setState(() {});
      });

      if (!mounted || myGen != _loadGen) {
        await c.dispose();
        return;
      }

      setState(() {
        _controller = c;
        _init = true;
        _error = null;
      });
      KeepScreenOn.set(this, c.value.isPlaying);
      EarphoneButtons.add(this);
    } catch (e) {
      if (opening != null && !identical(opening, _controller)) {
        unawaited(opening.dispose());
      }
      // 이미 넘어갔거나 다시 여는 중이면 이 실패는 지난 것이다.
      if (!mounted || myGen != _loadGen) return;
      setState(() => _error = '영상을 다시 불러오지 못했어요.');
      _skipFailedLater();
    }
  }

  /// 못 트는 클립이 하나 섞여 있으면 자동 넘김이 거기서 멈춰 섰다. 보고 있지 않은
  /// 사람은 왜 조용해졌는지 모른다. 잠깐 보여 주고 넘어간다(손님 눈 목록 29 '수2').
  void _skipFailedLater() {
    _failed?.cancel();
    if (!_active || !widget.autoNextEnabled) return;
    _failed = Timer(shortsFailedWait, () {
      if (!mounted || !_active || _error == null) return;
      // 화면이 꺼졌거나 광고가 떠 있으면 기다린다.
      final away = WidgetsBinding.instance.lifecycleState;
      if (widget.pauseSignal.value ||
          (away != null && away != AppLifecycleState.resumed)) {
        return _skipFailedLater();
      }
      if (widget.autoNextEnabled) widget.onFailed?.call();
    });
  }

  Future<String> _resolveSourcePath() async {
    final clipProvider = context.read<ClipProvider>();
    final current = _resolvedPath;
    if (current != null) {
      final currentFile = File(current);
      if (await fileHasContent(currentFile)) {
        return current;
      }
    }

    final directFile = File(widget.filePath);
    if (await fileHasContent(directFile)) {
      _resolvedPath = widget.filePath;
      return widget.filePath;
    }

    final payload = await clipProvider.fetchClipById(widget.clipId);
    final resolved = payload?.clip.filePath;
    if (resolved == null || resolved.isEmpty) {
      throw StateError('재생할 파일을 찾을 수 없습니다.');
    }

    _resolvedPath = resolved;
    return resolved;
  }

  @override
  void dispose() {
    if (widget.isActive) widget.onLeave?.call(_position);
    widget.pauseSignal.removeListener(_onPauseSignalChanged);
    CallState.busy.removeListener(_onCall);
    _lifecycle.dispose();
    EarphoneButtons.remove(this);
    KeepScreenOn.set(this, false);
    _failed?.cancel();
    _loadGen++;
    _controller?.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Actions
  // ─────────────────────────────────────────────────────────────────

  void _togglePlay() {
    final c = _controller;
    if (c == null) return;
    // 사람이 누른 것이 먼저다. 통화가 끝나도 저절로 바꾸지 않는다.
    _heldByCall = false;
    c.value.isPlaying ? c.pause() : c.play();
    setState(() {});
  }

  @override
  bool get earphonePlaying => _controller?.value.isPlaying ?? false;

  @override
  void earphoneToggle() {
    if (!mounted) return;
    // 쇼츠는 앱을 내리면 멈춘다. 밖에서 다시 틀지 않는다.
    if (!earphonePlaying && EarphoneButtons.appAway) return;
    _togglePlay();
  }

  /// 다음은 다 봤을 때처럼 다음 영상으로 넘긴다. 이전은 이 영상 처음부터.
  @override
  void earphoneSkip(int step) {
    if (!mounted || EarphoneButtons.appAway) return;
    step > 0 ? widget.onEnded() : unawaited(_seekToFraction(0));
  }

  Future<void> _seekToFraction(double f) async {
    final c = _controller;
    if (c == null) return;
    final dur = c.value.duration.inMilliseconds > 0
        ? c.value.duration
        : Duration(milliseconds: widget.durationMs);
    final targetMs = (dur.inMilliseconds * f).clamp(0, dur.inMilliseconds);
    await c.seekTo(Duration(milliseconds: targetMs.round()));
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);

    final c = _controller;
    final pos = c?.value.position ?? Duration.zero;

    // 비디오 에러/플레이스홀더/플레이어
    Widget videoLayer() {
      if (_error != null) {
        // 전에는 까닭만 적어 두고 끝이라, 넘기지 않는 한 되돌릴 길이
        // 없었다. 그 자리에서 다시 불러 본다(5차 394).
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Colors.white)),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const ValueKey('shorts-retry'),
                onPressed: () {
                  _failed?.cancel();
                  setState(() {
                    _error = null;
                    _init = false;
                  });
                  _initVideo();
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                ),
                child: const Text('다시 시도'),
              ),
            ],
          ),
        );
      }
      if (!_init || c == null) {
        return ClipOpening(clipId: widget.clipId, color: Colors.white70);
      }

      final aspect = c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio;

      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: AspectRatio(
          aspectRatio: aspect,
          child: PausedVideo(c),
        ),
      );
    }

    final currentSeg =
        c != null ? segmentForPosition(widget.segments, pos) : null;
    // 아래 떠 있는 탭 바가 덮는 높이. 예전엔 탐색 줄을 bottom: 0에 두어 탭 바
    // 뒤에 깔려 거의 안 보이고 잡을 수도 없었다(5차).
    final navInset = MediaQuery.paddingOf(context).bottom;
    final railLiesDown = shortsRailLiesDown(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: _togglePlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // --- Video ---
          // 재생 중에는 화면을 눌러 멈춘다. 화면 읽기에는 이름 없는 칸으로만
          // 있어 멈출 길을 알 수 없었다(고3, 12-27 아이폰). 멈춰 있을 때는
          // 가운데 '재생' 단추가 있어 또 두지 않는다.
          Semantics(
            container: true,
            button: c?.value.isPlaying ?? false,
            label: (c?.value.isPlaying ?? false) ? '일시정지' : null,
            onTap: (c?.value.isPlaying ?? false) ? _togglePlay : null,
            child: videoLayer(),
          ),

          // --- Subtitles Section ---
          if (currentSeg != null)
            Positioned(
              // 폭이 넉넉한 아이패드에서는 왼쪽도 같이 비워 가운데에 둔다.
              left: usesDrawnNavBar(MediaQuery.sizeOf(context))
                  ? shortsSubtitleRightInset
                  : 16,
              // 오른쪽은 액션 레일 자리를 비운다. 전에는 가로를 다 써서
              // 긴 자막의 첫 줄이 '연습' 단추 글자를 가로질렀다(5차 492).
              right: railLiesDown ? 16 : shortsSubtitleRightInset,
              bottom: navInset + 56,
              child: IgnorePointer(
                child: ShortsPageSubtitleSection(
                  segment: currentSeg,
                  showSubtitle: widget.showSubtilte,
                ),
              ),
            ),

          // --- Center Play 버튼 ---
          // 낮은 화면에서는 한가운데가 자막 자리라 탭 바를 뺀 자리의 가운데에 둔다.
          if (c != null && !c.value.isPlaying)
            Padding(
              padding: EdgeInsets.only(bottom: railLiesDown ? navInset : 0),
              child: Center(
                child: Semantics(
                    container: true,
                    button: true,
                    label: '재생',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _togglePlay,
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          size: 36,
                          color: Colors.black,
                        ),
                      ),
                    )),
              ),
            ),

          // --- Control Section (Progress / Seek) ---
          Positioned(
            left: 0,
            right: 0,
            bottom: navInset,
            child: ShortsPageControlSection(
              controller: c,
              durationMs: widget.durationMs,
              onSeek: _seekToFraction,
              onDragStart: () {
                final ctrl = _controller;
                if (ctrl == null) return;
                _wasPlayingBeforeDrag = ctrl.value.isPlaying;
                ctrl.pause();
                setState(() => _isDragging = true);
              },
              onDragEnd: () {
                setState(() => _isDragging = false);
                final ctrl = _controller;
                if (ctrl != null && _wasPlayingBeforeDrag && _active) {
                  ctrl.play();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 현재 재생 위치에 해당하는 Segment 반환
Segment? segmentForPosition(List<Segment> segs, Duration pos) {
  for (final s in segs) {
    final start = Duration(milliseconds: s.startMs);
    final end = Duration(milliseconds: s.endMs);
    if (pos >= start && pos < end) return s;
  }
  return null;
}
