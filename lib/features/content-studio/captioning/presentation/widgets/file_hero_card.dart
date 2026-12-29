import 'package:flutter/material.dart';
import 'empty_state.dart';
import 'audio_waveform_bar.dart';
import 'picked_state.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

import '../models/edit_state.dart';

class FileHeroCard extends StatelessWidget {
  const FileHeroCard({
    super.key,
    required this.picked,
    required this.onPick,
    required this.onRemove,
    required this.onPickFromPhotos,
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
    this.isVideoLoading = false,
    this.isReplacing = false,
    this.segmentsWidget,
    this.keptLines = 0,
    this.segmentForms = const [],
    this.onOverlayRangeChanged,
    this.onOverlayStartAdjusted,
    this.onOverlayEndAdjusted,
  });

  final PlatformFile? picked;
  final VoidCallback onPick;
  final VoidCallback onRemove;
  final VoidCallback onPickFromPhotos;
  final bool isPlayingInline;
  final VideoPlayerController? playerController;
  final VoidCallback onPlayInline;
  final VoidCallback onToggleInline;
  final VoidCallback onStopInline;
  final VoidCallback? onPickPart;
  final String? usedPart;
  final Uint8List? thumb;

  final List<double>? waveformData;
  final bool waveformLoading;
  final bool isVideoLoading;

  /// 쓰던 영상을 둔 채 새 영상을 기다리는 중인지.
  final bool isReplacing;
  final Widget? segmentsWidget;
  final int keptLines;
  final List<SegmentFormData> segmentForms;
  final ValueChanged<WaveformOverlayRange>? onOverlayRangeChanged;
  final void Function(int index, int deltaMs)? onOverlayStartAdjusted;
  final void Function(int index, int deltaMs)? onOverlayEndAdjusted;

  @override
  Widget build(BuildContext context) {
    final bool showLoading = isVideoLoading || waveformLoading;
    final bool showEmpty = picked == null || showLoading;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) =>
          FadeTransition(opacity: anim, child: child),
      child: showEmpty
          ? EmptyState(
              key: const ValueKey('empty'),
              onPick: onPick,
              onPickFromPhotos: onPickFromPhotos,
              isLoading: showLoading,
              keptLines: keptLines,
            )
          : Stack(
              key: const ValueKey('picked'),
              children: [
                PickedState(
                  picked: picked!,
                  onReplace: onPick,
                  onPickFromPhotos: onPickFromPhotos,
                  onRemove: onRemove,
                  thumb: thumb,
                  isPlayingInline: isPlayingInline,
                  playerController: playerController,
                  onPlayInline: onPlayInline,
                  onToggleInline: onToggleInline,
                  onStopInline: onStopInline,
                  onPickPart: onPickPart,
                  usedPart: usedPart,
                  waveformData: waveformData,
                  waveformLoading: waveformLoading,
                  segmentsWidget: segmentsWidget,
                  segmentForms: segmentForms,
                  onOverlayRangeChanged: onOverlayRangeChanged,
                  onOverlayStartAdjusted: onOverlayStartAdjusted,
                  onOverlayEndAdjusted: onOverlayEndAdjusted,
                ),
                if (isReplacing)
                  const Positioned(
                    top: 12,
                    left: 16,
                    right: 16,
                    child: IgnorePointer(child: Center(child: _Replacing())),
                  ),
              ],
            ),
    );
  }
}

/// 새 영상을 기다리는 동안 쓰던 영상 위에 뜨는 말.
class _Replacing extends StatelessWidget {
  const _Replacing();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: cs.surface,
        elevation: 3,
        shape: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: cs.primary),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '새 영상을 불러오는 중...',
                  style:
                      context.texts.labelMedium.copyWith(color: cs.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
