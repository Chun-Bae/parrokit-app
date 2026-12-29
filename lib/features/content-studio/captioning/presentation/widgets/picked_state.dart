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
    this.onPickPart,
    this.usedPart,
    this.waveformData,
    this.waveformLoading = false,
    this.segmentsWidget,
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

  /// 고른 영상에서 쓸 부분을 다시 고른다. 고를 수 없는 영상이면 null.
  final VoidCallback? onPickPart;

  /// 지금 쓰는 부분('12:30 – 17:30'). 통째로 쓰면 null.
  final String? usedPart;

  /// 실제 오디오 파형 데이터 (null이면 로딩 or 미추출)
  final List<double>? waveformData;
  final bool waveformLoading;
  final Widget? segmentsWidget;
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
  double _skipSeconds = 3.0;
  bool _isVideoCollapsed = false;
  int? _selectedOverlaySegmentIndex;
  final ChangeNotifier _overlayFallbackListenable = ChangeNotifier();

  /// 화면을 돌려 놓는 자리가 바뀌어도 고르던 구간과 치던 칸이 그대로 남게 한다.
  final _segmentsKey = GlobalKey();

  /// 파형이 그려진 폭.
  double _waveWidth = 0;

  @override
  void dispose() {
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

  /// 조작 줄의 '설정'. 전에는 이 단추가 아래의 자막 칸까지 통째로 접었고, 그
  /// 안에 '구간 목록'·'파일 정보'·'영상 설정'이 또 접고 펴는 단추였다. 뒤의 둘은
  /// 눌러도 화면 밖 아래에 열려 아무 일도 없어 보였다(12-29 아이폰).
  Future<void> _openSettings() async {
    final player = widget.playerController;
    player?.pause();
    final value = player?.value;
    final open = await showAppSheet<VoidCallback>(
      context: context,
      scrolls: true,
      builder: (context) => _VideoSettingsSheet(
        file: [
          widget.picked.name,
          if (value != null && value.isInitialized) _length(value.duration),
        ].join(' · '),
        rows: [
          // 플레이어·TTS와 같은 말로(5차). 예전 '배속'.
          (
            Icons.speed_rounded,
            '속도',
            speedLabel(value?.playbackSpeed ?? 1.0),
            _pickSpeed,
          ),
          // 위 조작 줄이 '3초 전/후'라 부른다(5차).
          (
            Icons.skip_next_rounded,
            '건너뛰기',
            skipSecondsText(_skipSeconds),
            _pickSkip,
          ),
          if (widget.onPickPart case final pickPart?)
            (
              Icons.content_cut_rounded,
              '쓸 부분 고르기',
              widget.usedPart,
              pickPart,
            ),
          (
            Icons.swap_horiz_rounded,
            replaceVideoTitle,
            null,
            () => showVideoPickerSheet(
                  context: this.context,
                  title: replaceVideoTitle,
                  onPickFile: widget.onReplace,
                  onPickPhotos: widget.onPickFromPhotos,
                ),
          ),
        ],
        onRemove: _confirmRemove,
      ),
    );
    if (mounted) open?.call();
  }

  static String _length(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final rest = '${two(d.inMinutes.remainder(60))}:'
        '${two(d.inSeconds.remainder(60))}';
    return d.inHours > 0 ? '${d.inHours}:$rest' : rest;
  }

  void _pickSkip() {
    // 0.5부터 10.0까지 0.5단위 (20개)
    final skips = List.generate(20, (index) => 0.5 + (index * 0.5));
    int initialIndex =
        skips.indexWhere((s) => (s - _skipSeconds).abs() < 0.005);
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
                  onSelectedItemChanged: (index) =>
                      setState(() => _skipSeconds = skips[index]),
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

  void _pickSpeed() {
    // 0.3배부터 2배까지 0.05씩. 0.01씩일 때는 0.75배로 늦추려면 25칸을 돌려야 했다.
    final speeds = List.generate(35, (index) => (30 + index * 5) / 100);
    final currentSpeed = widget.playerController?.value.playbackSpeed ?? 1.0;

    int initialIndex =
        speeds.indexWhere((s) => (s - currentSpeed).abs() < 0.005);
    if (initialIndex == -1) initialIndex = 14; // 1.00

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
                    widget.playerController?.setPlaybackSpeed(speeds[index]);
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

  void _confirmRemove() {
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

    final bool showPlayer = widget.isPlayingInline &&
        widget.playerController != null &&
        widget.playerController!.value.isInitialized;
    // 소리만 있는 파일은 그릴 그림이 없다(크기 0).
    final bool showVideo =
        showPlayer && !widget.playerController!.value.size.isEmpty;
    final overlayRebuildListenable = _overlayRebuildListenable();
    final waveformListenable =
        overlayRebuildListenable ?? _overlayFallbackListenable;

    // 눕힌 화면은 영상 옆에 자막 칸을 둔다. 전에는 영상이 폭을 다 채워,
    // 아이패드를 눕히면 재생 단추도 자막 칸도 화면 밖이었다(12-29 아이패드).
    final screen = MediaQuery.sizeOf(context);
    final sideBySide = widget.segmentsWidget != null &&
        screen.width > screen.height &&
        screen.width >= 700;
    // 눕힌 폰(높이 500 아래)은 아래 재생 단추까지 보이게 조금 더 낮춘다.
    final videoHeight = math.min(
        (sideBySide ? screen.width / 2 : screen.width) * 9 / 16,
        screen.height * (screen.height < 500 ? 0.35 : 0.45));

    final player = Column(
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
              : SizedBox(
                  width: double.infinity,
                  height: videoHeight,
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
              skipSeconds: _skipSeconds,
              onSettings: _openSettings,
            ),
          ],
        ),
      ],
    );

    final line = BorderSide(color: cs.outlineVariant.withValues(alpha: 0.3));
    final segments = widget.segmentsWidget == null
        ? null
        : Container(
            key: _segmentsKey,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? cs.surfaceContainerHigh
                  : cs.surface,
              border: sideBySide ? Border(left: line) : Border(top: line),
            ),
            child: widget.segmentsWidget,
          );

    if (sideBySide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: player), Expanded(child: segments!)],
      );
    }
    return Column(children: [player, if (segments != null) segments]);
  }

  Widget _buildWaveform(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final overlayRanges = _buildOverlayRanges(cs);

    return LayoutBuilder(builder: (context, box) {
      _waveWidth = box.maxWidth;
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
    });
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

    final startText = TimecodeService().msToMMSSmmm(startMs);
    final endText = TimecodeService().msToMMSSmmm(endMs);

    void adjustStart(double dx) {
      final deltaMs = (dx * _msPerPixel()).round();
      if (deltaMs == 0) return;
      widget.onOverlayStartAdjusted?.call(index, deltaMs);
    }

    void adjustEnd(double dx) {
      final deltaMs = (dx * _msPerPixel()).round();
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

  double _msPerPixel() {
    final c = widget.playerController;
    if (c == null || !c.value.isInitialized) return 1.0;
    final durationMs = c.value.duration.inMilliseconds;
    if (durationMs <= 0) return 1.0;
    // 파형과 같은 창 길이로 센다(반복 306에서 모은 함수). 이 자리만 식을
    // 따로 적고 있었다(정리 잡 반복 468).
    final windowDurMs = waveformWindowMs(durationMs, _zoomFactor);
    final actualWindowDurMs = math.min(windowDurMs, durationMs);
    if (_waveWidth <= 0) return 1.0;
    return actualWindowDurMs / _waveWidth;
  }

  // 바꾸는 일은 TimecodeService.tryParseToMs 한 곳에 있다(반복 116).
  int? _parseMs(String value) => TimecodeService.tryParseToMs(value);
}

/// 단추 이름과 눌러서 열리는 창의 제목을 같게 둔다(5차).
const String replaceVideoTitle = '영상 다시 고르기';

typedef _SettingRow = (
  IconData icon,
  String title,
  String? value,
  VoidCallback open
);

/// 영상에 딸린 설정. 고르면 닫으면서 할 일을 돌려준다.
class _VideoSettingsSheet extends StatelessWidget {
  const _VideoSettingsSheet({
    required this.file,
    required this.rows,
    required this.onRemove,
  });

  /// 고른 파일의 이름과 길이.
  final String file;
  final List<_SettingRow> rows;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('영상 설정', style: context.texts.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    file,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            for (final (icon, title, value, open) in rows)
              ListTile(
                leading: Icon(icon),
                title: Text(title),
                trailing: value == null
                    ? null
                    : Text(value,
                        style: context.texts.bodyMedium
                            .copyWith(color: cs.onSurfaceVariant)),
                onTap: () => Navigator.pop(context, open),
              ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: cs.error),
              title: Text('영상 지우기', style: TextStyle(color: cs.error)),
              onTap: () => Navigator.pop(context, onRemove),
            ),
          ],
        ),
      ),
    );
  }
}
