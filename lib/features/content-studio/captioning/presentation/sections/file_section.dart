// ============================================================================
// lib/features/content-studio/captioning/presentation/sections/file_section.dart
// ============================================================================
//
// [역할]
// 파일 선택 섹션 위젯.
// 영상 파일 선택, 제거, 인라인 재생, 오디오 파형 추출 UI.
//
// [레이어]
// Presentation Layer > Sections
// ============================================================================

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/player/preview_video_controller.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'dart:async';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';

import 'package:video_player/video_player.dart';

import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import '../widgets/file_hero_card.dart';
import '../widgets/stt_confirm_dialog.dart';
import '../providers/captioning_provider.dart';
import 'segments_section.dart';

/// 파일 선택 섹션.
class FileSection extends StatefulWidget {
  const FileSection({super.key, required this.vm});

  final CaptioningProvider vm;

  @override
  State<FileSection> createState() => _FileSectionState();
}

class _FileSectionState extends State<FileSection> {
  VideoPlayerController? _vp;
  bool _vpReady = false;
  String? _lastInitializedPath;

  @override
  void initState() {
    super.initState();
    widget.vm.addListener(_onVmChanged);
    _onVmChanged();
  }

  @override
  void didUpdateWidget(FileSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vm != widget.vm) {
      oldWidget.vm.removeListener(_onVmChanged);
      widget.vm.addListener(_onVmChanged);
    }
  }

  @override
  void dispose() {
    widget.vm.removeListener(_onVmChanged);
    _vp?.dispose();
    super.dispose();
  }

  void _onVmChanged() {
    final path = widget.vm.picked?.path;
    if (path == null) {
      // 준비 중이던 것이 끝나도 쓰지 않게 한다. 전에는 준비 중에 파일을 지우면
      // 지운 파일의 플레이어와 길이가 되살아났다(안드로이드 점검 검토).
      _initGeneration++;
      if (_lastInitializedPath != null) {
        _vp?.dispose();
        _vp = null;
        _vpReady = false;
        _lastInitializedPath = null;
        if (mounted) setState(() {});
      }
      return;
    }
    if (path != _lastInitializedPath) {
      _lastInitializedPath = path;
      _initPlayer(path);
    }
  }

  /// 몇 번째 준비인지. 준비를 기다리는 사이 새 파일을 고르면 늘어난다.
  int _initGeneration = 0;

  Future<void> _initPlayer(String path) async {
    final generation = ++_initGeneration;
    // 이전 것은 화면에서 먼저 떼고 해제한다. 해제한 컨트롤러를 그대로 들고
    // 있으면 그사이 다시 그릴 때 해제된 것을 썼다(안드로이드 점검, adb 끊긴 동안).
    final old = _vp;
    if (old != null) {
      _vp = null;
      _vpReady = false;
      if (mounted) setState(() {});
      await old.dispose();
    }
    final c = PreviewVideoController.file(File(path));
    try {
      await c.initialize();
      await c.seekTo(Duration.zero);
      // 기다리는 사이 화면을 떠났거나 다른 파일을 골랐으면 이건 쓰지 않고
      // 해제한다. 전에는 넣지도 해제하지도 않아 디코더를 붙잡은 채 남았다.
      // 이 아래로는 기다리는 곳이 없어 그대로 넣는다.
      if (!mounted || generation != _initGeneration) {
        await c.dispose();
        return;
      }
      widget.vm.durationCtl.text = c.value.duration.inMilliseconds.toString();

      c.addListener(() {
        if (!mounted) return;
        final v = c.value;
        final done =
            v.isInitialized && !v.isPlaying && v.position >= v.duration;
        if (done) setState(() {});
      });

      setState(() {
        _vp = c;
        _vpReady = false;
      });
    } catch (e) {
      AppLogger.e('[Captioning][Player] 백그라운드 재생 초기화 실패', error: e);
      try {
        await c.dispose();
      } catch (_) {}
      // 깨졌거나 이 폰이 못 여는 영상이다. 전에는 말없이 빈 화면만 남았다.
      if (mounted && generation == _initGeneration) {
        showToast('이 파일은 재생할 수 없어요. 다른 파일을 골라 주세요.');
      }
    }
  }

  /// 자동 자막이 도는 동안에는 영상을 바꾸거나 지우지 않는다. 진행 창은 닫아 둘
  /// 수 있어서, 그 사이 영상을 바꾸면 앞 영상의 자막이 새 영상에 들어갔다(손님 눈
  /// 목록 36 '피2', 12-26).
  VoidCallback _unlessCaptioning(VoidCallback change) => () {
        if (widget.vm.isSttProcessing) {
          showToast('자막을 만드는 중이에요. 끝나면 영상을 바꿀 수 있어요.');
          return;
        }
        change();
      };

  /// 적어 둔 구간은 새 부분의 시각으로 따라 옮겨진다(`moveLinesToPart`).
  void _pickPart() {
    unawaited(_vp?.pause());
    unawaited(widget.vm.pickPart());
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FileHeroCard(
          picked: vm.picked,
          onPick: _unlessCaptioning(vm.pickFromSandbox),
          onRemove: _unlessCaptioning(() {
            _stopInline();
            vm.removePicked();
          }),
          onAddToSandbox: () async {
            final result = await FilePicker.platform.pickFiles(
              type: FileType.video,
              allowMultiple: false,
            );
            if (result != null && result.files.isNotEmpty) {
              vm.pickFromSandbox();
            }
          },
          onPickFromPhotos: _unlessCaptioning(vm.pickFromPhotos),
          thumb: vm.thumb,
          isPlayingInline: _vpReady,
          playerController: _vp,
          onPlayInline: _playInline,
          onToggleInline: _toggleInline,
          onStopInline: _stopInline,
          onReopenLast: () {},
          onReopenFile: _unlessCaptioning(vm.pickFromSandbox),
          onReopenPhotos: _unlessCaptioning(vm.pickFromPhotos),
          onSttRequest: () => showSttConfirmDialog(context, vm: vm),
          onPickPart: vm.canChoosePart ? _unlessCaptioning(_pickPart) : null,
          usedPart: switch (vm.usedPart) {
            final part? => segmentRangeLabel(part.startMs, part.endMs),
            null => null,
          },
          lastSourceLabel: '파일',
          waveformData: vm.waveformData,
          waveformLoading: vm.waveformLoading,
          isVideoLoading: vm.isVideoLoading,
          segmentsWidget: SegmentsSection(
            vm: vm,
            playerController: _vp,
          ),
          segmentToShow: vm.segmentToShow,
          keptLines: vm.writtenSegments,
          segmentForms: vm.segmentForms,
          onOverlayRangeChanged: (range) {
            vm.updateSegmentRange(
              range.segmentIndex,
              startMs: range.startMs,
              endMs: range.endMs,
            );
            vm.validateSegmentAt(range.segmentIndex);
          },
          onOverlayStartAdjusted: vm.adjustSegmentStartConstrained,
          onOverlayEndAdjusted: vm.adjustSegmentEndConstrained,
        ),
      ],
    );
  }

  Future<void> _playInline() async {
    if (_vp == null) {
      showToast('재생할 파일이 아직 없어요.');
      return;
    }
    // 이어 듣던 소리를 먼저 멈춘다. 이 미리보기만 빠져 있어서, 백그라운드
    // 재생 위에 영상 소리가 겹쳐 울렸다(5차).
    await AudioFocus.instance.claim();
    // 기다리는 사이 파일을 지우거나 바꾸면 `_vp`가 비거나 바뀐다.
    final vp = _vp;
    if (!mounted || vp == null) return;
    setState(() => _vpReady = true);
    await vp.play();
  }

  void _toggleInline() {
    if (_vp == null) return;
    final willPlay = !_vp!.value.isPlaying;
    setState(() {
      _vpReady = true;
      willPlay ? _vp!.play() : _vp!.pause();
    });
    if (willPlay) unawaited(AudioFocus.instance.claim());
  }

  Future<void> _stopInline() async {
    await _vp?.pause();
    if (!mounted) return;
    setState(() {
      _vpReady = false;
    });
  }
}
