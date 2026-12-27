import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/speed_label.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import 'package:parrokit/core/shared/widgets/paused_video.dart';

import 'audio_waveform_bar.dart';
import 'video_controls_bar.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import '../../../../../core/shared/utils/show_toast.dart';
import '../../domain/utils/timecode_service.dart';
import '../models/edit_state.dart';
import 'video_picker_sheet.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

class PickedState extends StatefulWidget {
  const PickedState({
    super.key,
    required this.picked,
    required this.onReplace,
    required this.onPickFromPhotos,
    required this.onRemove,
    this.thumb,
    required this.isPlayingInline,
    required this.playerController,
    required this.onPlayInline,
    required this.onToggleInline,
    required this.onStopInline,
    this.onSttRequest,
    this.onPickPart,
    this.usedPart,
    this.waveformData,
    this.waveformLoading = false,
    this.segmentsWidget,
    this.segmentToShow,
    this.segmentForms = const [],
    this.onOverlayRangeChanged,
    this.onOverlayStartAdjusted,
    this.onOverlayEndAdjusted,
  });

  final PlatformFile picked;
  final VoidCallback onReplace;
  final VoidCallback onPickFromPhotos;
  final VoidCallback onRemove;
  // 확장자·크기 정보: UI 미표시이나 필드는 유지
  final Uint8List? thumb;
  final bool isPlayingInline;
  final VideoPlayerController? playerController;
  final VoidCallback onPlayInline;
  final VoidCallback onToggleInline;
  final VoidCallback onStopInline;
  final VoidCallback? onSttRequest;

  /// 고른 영상에서 쓸 부분을 다시 고른다. 고를 수 없는 영상이면 null.
  final VoidCallback? onPickPart;

  /// 지금 쓰는 부분('12:30 – 17:30'). 통째로 쓰면 null.
  final String? usedPart;

  /// 실제 오디오 파형 데이터 (null이면 로딩 or 미추출)
  final List<double>? waveformData;
  final bool waveformLoading;
  final Widget? segmentsWidget;

  /// 보여 달라고 한 구간. 값이 오면 접어 둔 구간 목록을 편다.
  final ValueListenable<int?>? segmentToShow;
  final List<SegmentFormData> segmentForms;
  final ValueChanged<WaveformOverlayRange>? onOverlayRangeChanged;
  final void Function(int index, int deltaMs)? onOverlayStartAdjusted;
  final void Function(int index, int deltaMs)? onOverlayEndAdjusted;

  @override
  State<PickedState> createState() => _PickedStateState();
}

class _PickedStateState extends State<PickedState> {
  // 줌 배율: 1.0(기본, 전체 표시) -> 배율이 커질수록 줌 인.
  double _zoomFactor = 1.0;
  bool _isSettingsExpanded = true;
  double _skipSeconds = 3.0;
  bool _isVideoCollapsed = false;
  int? _selectedOverlaySegmentIndex;
  final ChangeNotifier _overlayFallbackListenable = ChangeNotifier();

  @override
  void initState() {
    super.initState();
    widget.segmentToShow?.addListener(_openSettings);
  }

  void _openSettings() {
    if (widget.segmentToShow?.value == null || _isSettingsExpanded) return;
    setState(() => _isSettingsExpanded = true);
  }

  @override
  void dispose() {
    widget.segmentToShow?.removeListener(_openSettings);
    _overlayFallbackListenable.dispose();
    super.dispose();
  }

  void _zoomIn() {
    final c = widget.playerController;
    if (c == null || !c.value.isInitialized) return;

    final durMs = c.value.duration.inMilliseconds.toDouble();
    if (durMs <= minWaveformWindowMs) {
      showToast('이 영상은 3초 미만이라 더 이상 확대할 수 없어요.');
      return;
    }

    final maxZoom = durMs / minWaveformWindowMs;
    if (_zoomFactor >= maxZoom) {
      showToast('더 이상 확대할 수 없어요.');
      return;
    }

    setState(() {
      _zoomFactor = (_zoomFactor * 1.25).clamp(1.0, maxZoom);
    });
  }

  void _zoomOut() {
    if (_zoomFactor <= 1.0) {
      showToast('더 이상 축소할 수 없어요.');
      return;
    }
    setState(() {
      _zoomFactor = (_zoomFactor / 1.25).clamp(1.0, double.infinity);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final bool showPlayer = widget.isPlayingInline &&
        widget.playerController != null &&
        widget.playerController!.value.isInitialized;
    // 소리만 있는 파일은 그릴 그림이 없다(크기 0).
    final bool showVideo =
        showPlayer && !widget.playerController!.value.size.isEmpty;
    final overlayRebuildListenable = _overlayRebuildListenable();
    final waveformListenable =
        overlayRebuildListenable ?? _overlayFallbackListenable;

    return Column(
      children: [
        // ── 1. 비디오 플레이어 ──────────────────────────────────────────────
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic,
          child: _isVideoCollapsed
              ? const SizedBox.shrink()
              // 칸 높이는 늘 16:9로 둔다. 전에는 재생을 누르면 영상 비율로 바뀌어,
              // 세로 영상(쇼츠·릴스)이 화면을 다 차지하고 일시 정지와 A·B 단추를
              // 화면 밖으로 밀어냈다(손님 눈 목록 26 허2, 12-25).
              : AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: (details) {
                            if (details.primaryDelta! < -3 &&
                                !_isVideoCollapsed) {
                              setState(() => _isVideoCollapsed = true);
                            }
                          },
                          child: ClipRRect(
                            borderRadius: BorderRadius.zero,
                            child: showVideo
                                ? ColoredBox(
                                    color: Colors.black,
                                    child: Center(
                                      child: AspectRatio(
                                        aspectRatio: widget.playerController!
                                            .value.aspectRatio,
                                        child: PausedVideo(
                                            widget.playerController!),
                                      ),
                                    ),
                                  )
                                : widget.thumb == null
                                    ? Container(
                                        color: cs.onSurface
                                            .withValues(alpha: 0.05),
                                        child: Center(
                                          child: Icon(
                                            Icons.video_file_rounded,
                                            size: 56,
                                            color: cs.onSurface
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                      )
                                    : ColoredBox(
                                        color: Colors.black,
                                        child: Image.memory(widget.thumb!,
                                            fit: BoxFit.contain),
                                      ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),

        // 하단 컨트롤 영역 (파형, 버튼, 탭)
        Column(
          children: [
            // 드래그 핸들 (Pill) - 이 부분만 제스처 인식하여 스크롤 충돌 방지
            // 눌러도 접고 편다. 전에는 끌어서만 됐다(손님 눈 목록 32 '으2', 12-26).
            // 누르기 쉽게 위아래 빈자리까지 단추로 쓴다(그림 자리는 그대로).
            Semantics(
              container: true,
              button: true,
              label: _isVideoCollapsed ? '영상 펴기' : '영상 접기',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    setState(() => _isVideoCollapsed = !_isVideoCollapsed),
                onVerticalDragUpdate: (details) {
                  if (details.primaryDelta! < -3 && !_isVideoCollapsed) {
                    setState(() => _isVideoCollapsed = true);
                  } else if (details.primaryDelta! > 3 && _isVideoCollapsed) {
                    setState(() => _isVideoCollapsed = false);
                  }
                },
                child: Container(
                  width: 120, // 터치 영역 확보를 위해 넓게
                  padding: const EdgeInsets.fromLTRB(0, 20, 0, 16),
                  color: Colors.transparent, // 터치 영역
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(AppRadius.track),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── 2. 음성 파형 그래프 ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: AnimatedBuilder(
                animation: waveformListenable,
                builder: (context, _) => _buildWaveform(context),
              ),
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _selectedOverlaySegmentIndex == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: AnimatedBuilder(
                        animation: waveformListenable,
                        builder: (context, _) =>
                            _buildOverlayAdjustmentBar(context),
                      ),
                    ),
            ),

            // ── 3. 컨트롤러 ───────────────────────────────────────────────────
            const SizedBox(height: 4),
            VideoControlsBar(
              controller: widget.playerController,
              onPlayInline: widget.onPlayInline,
              onToggleInline: widget.onToggleInline,
              onStopInline: widget.onStopInline,
              onZoomIn: _zoomIn,
              onZoomOut: _zoomOut,
              isSettingsExpanded: _isSettingsExpanded,
              skipSeconds: _skipSeconds,
              onToggleSettings: () {
                setState(() {
                  _isSettingsExpanded = !_isSettingsExpanded;
                });
              },
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: _isSettingsExpanded
                  ? _VideoSettingsBar(
                      onSttRequest: widget.onSttRequest,
                      controller: widget.playerController,
                      picked: widget.picked,
                      onReplace: widget.onReplace,
                      onPickFromPhotos: widget.onPickFromPhotos,
                      onRemove: widget.onRemove,
                      onPickPart: widget.onPickPart,
                      usedPart: widget.usedPart,
                      segmentsWidget: widget.segmentsWidget,
                      segmentToShow: widget.segmentToShow,
                      skipSeconds: _skipSeconds,
                      onSkipSecondsChanged: (val) {
                        setState(() {
                          _skipSeconds = val;
                        });
                      },
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWaveform(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final overlayRanges = _buildOverlayRanges(cs);

    return AudioWaveformBar(
      videoController: widget.playerController,
      waveformData: widget.waveformData,
      overlayRanges: overlayRanges,
      onOverlaySelectionChanged: _handleOverlaySelectionChanged,
      showOverlayHandles: false,
      isLoading: widget.waveformLoading,
      zoomFactor: _zoomFactor,
      height: 44,
    );
  }

  Listenable? _overlayRebuildListenable() {
    final listenables = <Listenable>[];
    for (final form in widget.segmentForms) {
      listenables.add(form.startCtl);
      listenables.add(form.endCtl);
    }
    if (listenables.isEmpty) return null;
    return Listenable.merge(listenables);
  }

  List<WaveformOverlayRange> _buildOverlayRanges(ColorScheme cs) {
    final ranges = <WaveformOverlayRange>[];
    for (var i = 0; i < widget.segmentForms.length; i++) {
      final form = widget.segmentForms[i];
      final startMs = _parseMs(form.startCtl.text);
      final endMs = _parseMs(form.endCtl.text);
      if (startMs == null || endMs == null) continue;
      if (startMs < 0 || endMs <= 0) continue;
      if (endMs <= startMs) continue;

      ranges.add(
        WaveformOverlayRange(
          segmentIndex: i,
          startMs: startMs,
          endMs: endMs,
          color: cs.primary,
        ),
      );
    }
    return ranges;
  }

  void _handleOverlaySelectionChanged(int? segmentIndex) {
    if (_selectedOverlaySegmentIndex == segmentIndex) return;
    setState(() {
      _selectedOverlaySegmentIndex = segmentIndex;
    });
  }

  Widget _buildOverlayAdjustmentBar(BuildContext context) {
    final index = _selectedOverlaySegmentIndex;
    if (index == null || index < 0 || index >= widget.segmentForms.length) {
      return const SizedBox.shrink();
    }

    final cs = Theme.of(context).colorScheme;
    final form = widget.segmentForms[index];
    final startMs = _parseMs(form.startCtl.text);
    final endMs = _parseMs(form.endCtl.text);
    if (startMs == null || endMs == null || startMs < 0 || endMs <= 0) {
      return const SizedBox.shrink();
    }

    final msPerPixel = _msPerPixel(context);
    final startText = TimecodeService().msToMMSSmmm(startMs);
    final endText = TimecodeService().msToMMSSmmm(endMs);

    void adjustStart(double dx) {
      final deltaMs = (dx * msPerPixel).round();
      if (deltaMs == 0) return;
      widget.onOverlayStartAdjusted?.call(index, deltaMs);
    }

    void adjustEnd(double dx) {
      final deltaMs = (dx * msPerPixel).round();
      if (deltaMs == 0) return;
      widget.onOverlayEndAdjusted?.call(index, deltaMs);
    }

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '구간 #${index + 1}',
                  style:
                      context.texts.labelMedium.copyWith(color: cs.onSurface),
                ),
              ),
              Text(
                '$startText  -  $endText',
                style: context.texts.labelSmall
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) =>
                      adjustStart(details.delta.dx),
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: const BorderRadius.horizontal(
                        left: Radius.circular(AppRadius.md),
                      ),
                    ),
                    child: Text(
                      'A',
                      style: TextStyle(
                        color: context.tokens.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 1),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) =>
                      adjustEnd(details.delta.dx),
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(AppRadius.md),
                      ),
                    ),
                    child: Text(
                      'B',
                      style: TextStyle(
                        color: context.tokens.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  double _msPerPixel(BuildContext context) {
    final c = widget.playerController;
    if (c == null || !c.value.isInitialized) return 1.0;
    final durationMs = c.value.duration.inMilliseconds;
    if (durationMs <= 0) return 1.0;
    // 파형과 같은 창 길이로 센다(반복 306에서 모은 함수). 이 자리만 식을
    // 따로 적고 있었다(정리 잡 반복 468).
    final windowDurMs = waveformWindowMs(durationMs, _zoomFactor);
    final actualWindowDurMs = math.min(windowDurMs, durationMs);
    final width = MediaQuery.sizeOf(context).width - 32;
    if (width <= 0) return 1.0;
    return actualWindowDurMs / width;
  }

  // 바꾸는 일은 TimecodeService.tryParseToMs 한 곳에 있다(반복 116).
  int? _parseMs(String value) => TimecodeService.tryParseToMs(value);
}

class _VideoSettingsBar extends StatefulWidget {
  const _VideoSettingsBar({
    this.onSttRequest,
    required this.controller,
    required this.picked,
    required this.onReplace,
    required this.onPickFromPhotos,
    required this.onRemove,
    this.onPickPart,
    this.usedPart,
    this.segmentsWidget,
    this.segmentToShow,
    required this.skipSeconds,
    this.onSkipSecondsChanged,
  });

  final VideoPlayerController? controller;
  final PlatformFile picked;
  final VoidCallback onReplace;
  final VoidCallback onPickFromPhotos;
  final VoidCallback onRemove;
  final VoidCallback? onPickPart;
  final String? usedPart;
  final Widget? segmentsWidget;
  final ValueListenable<int?>? segmentToShow;
  final double skipSeconds;
  final ValueChanged<double>? onSkipSecondsChanged;
  final VoidCallback? onSttRequest;

  @override
  State<_VideoSettingsBar> createState() => _VideoSettingsBarState();
}

class _VideoSettingsBarState extends State<_VideoSettingsBar> {
  final List<bool> _isExpanded = [false, true, false]; // A-B 리스트 탭 열어두기

  String _formatDuration(Duration? d) {
    if (d == null) return '알 수 없음';
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(d.inMinutes.remainder(60));
    final seconds = twoDigits(d.inSeconds.remainder(60));
    if (d.inHours > 0) {
      return '${d.inHours}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onUpdate);
    widget.segmentToShow?.addListener(_openSegments);
  }

  /// '구간 4: …'를 눌렀는데 구간 목록이 접혀 있으면 아무 일도 없어 보였다.
  void _openSegments() {
    if (widget.segmentToShow?.value == null || _isExpanded[1]) return;
    setState(() => _isExpanded[1] = true);
  }

  @override
  void didUpdateWidget(_VideoSettingsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onUpdate);
      widget.controller?.addListener(_onUpdate);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onUpdate);
    widget.segmentToShow?.removeListener(_openSegments);
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  void _showSkipPickerBottomSheet(BuildContext context) {
    widget.controller?.pause();
    // 0.5부터 10.0까지 0.5단위 (20개)
    final skips = List.generate(20, (index) => 0.5 + (index * 0.5));
    final currentSkip = widget.skipSeconds;

    int initialIndex = skips.indexWhere((s) => (s - currentSkip).abs() < 0.005);
    if (initialIndex == -1) initialIndex = 5; // 3.0s

    final scrollController =
        FixedExtentScrollController(initialItem: initialIndex);

    showAppSheet(
      context: context,
      scrolls: true,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 24),
              Text(
                '몇 초씩 건너뛸까요?',
                style: context.texts.titleMedium.copyWith(color: cs.onSurface),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: CupertinoPicker(
                  scrollController: scrollController,
                  itemExtent: 32.0,
                  magnification: 1.2,
                  squeeze: 1.1,
                  useMagnifier: true,
                  onSelectedItemChanged: (index) {
                    if (widget.onSkipSecondsChanged != null) {
                      widget.onSkipSecondsChanged!(skips[index]);
                    }
                  },
                  children: skips.map((skip) {
                    return Center(
                      child: Text(
                        skipSecondsText(skip),
                        style: context.texts.titleLarge
                            .copyWith(color: cs.onSurface),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showSpeedPickerBottomSheet(BuildContext context) {
    widget.controller?.pause();
    final speeds = List.generate(171, (index) => 0.30 + (index * 0.01));
    final currentSpeed = widget.controller?.value.playbackSpeed ?? 1.0;

    int initialIndex =
        speeds.indexWhere((s) => (s - currentSpeed).abs() < 0.005);
    if (initialIndex == -1) initialIndex = 70; // 1.00

    final scrollController =
        FixedExtentScrollController(initialItem: initialIndex);

    showAppSheet(
      context: context,
      scrolls: true,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 24),
              Text(
                '재생 속도',
                style: context.texts.titleMedium.copyWith(color: cs.onSurface),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 200,
                child: CupertinoPicker(
                  scrollController: scrollController,
                  itemExtent: 32.0,
                  magnification: 1.2,
                  squeeze: 1.1,
                  useMagnifier: true,
                  onSelectedItemChanged: (index) {
                    final speed = speeds[index];
                    widget.controller?.setPlaybackSpeed(speed);
                    setState(() {});
                  },
                  children: speeds.map((speed) {
                    return Center(
                      child: Text(
                        speedLabel(speed),
                        style: context.texts.titleLarge
                            .copyWith(color: cs.onSurface),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  void _showDeleteConfirmDialog(BuildContext context) {
    widget.controller?.pause();
    showDialog(
      context: context,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return AlertDialog(
          title: const Text('영상 지우기',
              style: TextStyle(fontWeight: FontWeight.w700)),
          content: const Text('지금 고른 영상을 지울까요?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('취소', style: TextStyle(color: cs.onSurface)),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                widget.onRemove();
              },
              style: FilledButton.styleFrom(
                  backgroundColor: cs.error, foregroundColor: cs.onError),
              child: const Text('지우기'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? cs.surfaceContainerHigh : cs.surface;

    final currentSpeed = widget.controller?.value.playbackSpeed ?? 1.0;
    final ext = (widget.picked.extension ?? 'file').toUpperCase();

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 탭 버튼 영역. 좁은 화면에선 '영상 설정'이 잘렸다(안드로이드 점검
          // 68번) — 넘칠 때만 줄 전체를 줄인다.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _TabButton(
                  icon: Icons.auto_awesome_rounded,
                  // 가격표·안내와 같은 띄어쓰기로(5차).
                  label: '자동 자막',
                  isActive: false,
                  isGradient: true,
                  onTap: widget.onSttRequest ?? () {},
                ),
                const SizedBox(width: 8),
                _TabButton(
                  icon: Icons.list_alt_rounded,
                  // 'A-B 리스트'는 반은 영어, 반은 외래어였다(5차).
                  label: '구간 목록',
                  isActive: _isExpanded[1],
                  onTap: () => setState(() => _isExpanded[1] = !_isExpanded[1]),
                ),
                const SizedBox(width: 8),
                Container(
                  height: 32,
                  width: 1,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.1),
                ),
                const SizedBox(width: 8),
                _TabButton(
                  icon: Icons.info_outline_rounded,
                  // '메타데이터'는 개발 용어다. 이 칸이 여는 것은 고른 영상
                  // 파일의 이름·길이·형식이다. 폴더·제목·태그는 접어도 늘
                  // 보이므로 '클립 정보'보다 '파일 정보'가 맞다(5차).
                  label: '파일 정보',
                  isActive: _isExpanded[0],
                  onTap: () => setState(() => _isExpanded[0] = !_isExpanded[0]),
                ),
                const SizedBox(width: 8),
                _TabButton(
                  icon: Icons.settings_rounded,
                  label: '영상 설정',
                  isActive: _isExpanded[2],
                  onTap: () => setState(() => _isExpanded[2] = !_isExpanded[2]),
                ),
              ],
            ),
          ),

          // 콘텐츠 영역 (열려있는 탭 내용 표시)
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_isExpanded.any((e) => e)) ...[
                  const SizedBox(height: 8),
                  Divider(
                      height: 1, color: cs.onSurface.withValues(alpha: 0.1)),
                ],
                if (_isExpanded[1]) ...[
                  // 1. 구간 목록
                  if (widget.segmentsWidget != null) ...[
                    widget.segmentsWidget!,
                  ],
                ],
                if (_isExpanded[0]) ...[
                  // 2. 파일 정보
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: 70,
                              child: Text('파일 이름',
                                  style: context.texts.bodySmall
                                      .copyWith(color: cs.onSurfaceVariant)),
                            ),
                            Expanded(
                              child: Text(
                                widget.picked.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.bodyMedium
                                    .copyWith(color: cs.onSurface),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 70,
                              child: Text('영상 길이',
                                  style: context.texts.bodySmall
                                      .copyWith(color: cs.onSurfaceVariant)),
                            ),
                            Text(
                              _formatDuration(
                                  widget.controller?.value.duration),
                              style: context.texts.labelMedium
                                  .copyWith(color: cs.onSurface),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            SizedBox(
                              width: 70,
                              // '확장자'는 개발 용어다. 무엇으로 저장된
                              // 영상인지 말한다(5차).
                              child: Text('영상 형식',
                                  style: context.texts.bodySmall
                                      .copyWith(color: cs.onSurfaceVariant)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.xs),
                              ),
                              child: Text(
                                ext,
                                style: context.texts.labelSmall
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (_isExpanded[2]) ...[
                  // 3. 영상 설정
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _OptionCard(
                                icon: Icons.speed_rounded,
                                // 플레이어·TTS와 같은 말로(5차). 예전 '배속'.
                                title: '속도',
                                value: speedLabel(currentSpeed),
                                onTap: () =>
                                    _showSpeedPickerBottomSheet(context),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _OptionCard(
                                icon: Icons.skip_next_rounded,
                                // 위 조작 줄이 '3초 전/후'라 부른다(5차).
                                title: '건너뛰기',
                                value: skipSecondsText(widget.skipSeconds),
                                onTap: () =>
                                    _showSkipPickerBottomSheet(context),
                              ),
                            ),
                          ],
                        ),
                        if (widget.onPickPart != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          _OptionCard(
                            icon: Icons.content_cut_rounded,
                            title: '쓸 부분 고르기',
                            value: widget.usedPart,
                            onTap: widget.onPickPart,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _OptionCard(
                                icon: Icons.swap_horiz_rounded,
                                // 눌러서 열리는 창 제목과 같은 말로(5차).
                                title: '영상 다시 고르기',
                                onTap: () {
                                  widget.controller?.pause();
                                  showVideoPickerSheet(
                                    context: context,
                                    title: '영상 다시 고르기',
                                    onPickFile: widget.onReplace,
                                    onPickPhotos: widget.onPickFromPhotos,
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _OptionCard(
                                icon: Icons.delete_outline_rounded,
                                // 무엇을 지우는지 밝힌다. 확인 창도 '영상
                                // 지우기'다(5차).
                                title: '영상 지우기',
                                accentColor: cs.error,
                                onTap: () => _showDeleteConfirmDialog(context),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.isGradient = false,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final bool isGradient;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = isGradient
        ? Colors.white
        : (isActive ? context.tokens.primary : cs.onSurfaceVariant);

    Widget child = Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Icon(icon, size: 28, color: color),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: context.texts.labelSmall.copyWith(
              fontWeight:
                  isActive || isGradient ? FontWeight.w800 : FontWeight.w600,
              color: color),
        ),
      ],
    );

    if (isGradient) {
      child = ShaderMask(
        shaderCallback: (bounds) => const LinearGradient(
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bounds),
        child: child,
      );
    }

    // 아이폰의 화면 읽기는 단추라고 적어 줘야 단추로 읽는다. 그림이 칠해진 것이
    // 켜 둔 칸이라 그것도 함께 알린다(손님 눈 목록 43 '처3', 12-27).
    return Semantics(
      button: true,
      selected: isGradient ? null : isActive,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: child,
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.icon,
    required this.title,
    this.value,
    this.accentColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? value;
  final Color? accentColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = accentColor ?? theme.colorScheme.primary;

    return Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            height: 48,
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: isDark
                  ? context.tokens.surfaceContainerHigh
                  : context.tokens.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: primaryColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    value!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 16),
                ],
              ],
            ),
          ),
        ));
  }
}
