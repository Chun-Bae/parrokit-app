import 'dart:async';

import '../../data/services/subtitle_file_reader.dart';
import '../../domain/utils/subtitle_file.dart';
import '../../domain/utils/timecode_service.dart';
import '../providers/mixins/edit_segment_mixin.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:video_player/video_player.dart';

import '../models/edit_state.dart';
import '../screens/subtitle_sync_screen.dart';
import '../widgets/segment_card.dart';
import '../widgets/stt_confirm_dialog.dart';

import '../providers/captioning_provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 자막 세그먼트 섹션.
class SegmentsSection extends StatefulWidget {
  const SegmentsSection({super.key, required this.vm, this.playerController});

  final CaptioningProvider vm;
  final VideoPlayerController? playerController;

  @override
  State<SegmentsSection> createState() => _SegmentsSectionState();
}

class _SegmentsSectionState extends State<SegmentsSection> {
  final ScrollController _scrollCtrl = ScrollController();
  int _currentPage = 0;

  /// 영상이 아직 준비되지 않아 그 줄로 못 옮겼는지.
  bool _seekLater = false;

  @override
  void initState() {
    super.initState();
    widget.vm.segmentToShow.addListener(_onAskedToShow);
    final asked = _takeAsked();
    if (asked == null) return;
    _currentPage = asked;
    _scrollToSelectedSegment(asked);
    _seekTo(asked);
  }

  @override
  void didUpdateWidget(SegmentsSection old) {
    super.didUpdateWidget(old);
    if (old.vm != widget.vm) {
      old.vm.segmentToShow.removeListener(_onAskedToShow);
      widget.vm.segmentToShow.addListener(_onAskedToShow);
    }
    if (_seekLater) _seekTo(_currentPage);
  }

  /// 보여 달라고 한 구간. 받았으면 비워서 다음에 같은 것을 또 청할 수 있게 한다.
  int? _takeAsked() {
    final asked = widget.vm.segmentToShow.value;
    if (asked == null) return null;
    widget.vm.segmentToShow.value = null;
    return asked >= 0 && asked < widget.vm.segmentForms.length ? asked : null;
  }

  void _onAskedToShow() {
    final asked = _takeAsked();
    if (asked == null || !mounted) return;
    _handleSelectSegment(asked);
    _seekTo(asked);
    unawaited(Scrollable.ensureVisible(context,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic));
  }

  /// 미리보기도 그 줄의 처음으로 옮긴다. 재생을 누르면 고칠 줄이 바로 들린다.
  ///
  /// 칩을 손으로 누를 때는 옮기지 않는다. 멈춘 자리를 그 구간의 A·B로 넣으려고
  /// 누르는 때라, 옮기면 그 자리를 잃는다.
  void _seekTo(int index) {
    final player = widget.playerController;
    _seekLater = player == null || !player.value.isInitialized;
    if (_seekLater || index >= widget.vm.segmentForms.length) return;
    final startMs = TimecodeService.tryParseToMs(
        widget.vm.segmentForms[index].startCtl.text);
    if (startMs == null) return;
    unawaited(player!.seekTo(Duration(milliseconds: startMs)));
  }

  @override
  void dispose() {
    widget.vm.segmentToShow.removeListener(_onAskedToShow);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _addAndJump() {
    final newIndex = widget.vm.segmentForms.length;
    widget.vm.addSegment();

    // 페이지 번호를 즉시 업데이트하여 UI 반응성 개선
    setState(() => _currentPage = newIndex);
    _scrollToEnd();
  }

  /// 가지고 있던 자막 파일로 구간을 채운다.
  Future<void> _importSubtitle() async {
    final vm = widget.vm;
    String message;
    try {
      final text = await pickSubtitleText();
      if (text == null || !mounted || vm.isSttProcessing) return;
      final where = vm.askWhere(text);
      int? toClipMs;
      if (where != null && _playerReady) {
        toClipMs = await _sync(where);
        if (toClipMs == null || !mounted) return;
      }
      message = vm.placeSubtitle(text, toClipMs: toClipMs);
    } catch (_) {
      message = subtitleUnreadableMessage;
    }
    if (mounted) showToast(message);
  }

  bool get _playerReady =>
      widget.playerController?.value.isInitialized ?? false;

  Future<int?> _sync(List<SubtitleLine> lines) => openSubtitleSync(
        context,
        player: widget.playerController!,
        lines: lines,
        toClipMs: widget.vm.fileToClipMs,
        lengthMs: widget.vm.clipLengthMs,
      );

  /// 적어 둔 구간을 통째로 민다.
  Future<void> _syncWritten() async {
    final vm = widget.vm;
    final toClipMs = await _sync(vm.linesInFile);
    if (toClipMs == null || !mounted || vm.isSttProcessing) return;
    final said = vm.shiftLines(toClipMs);
    if (said != null) showToast(said);
  }

  void _deleteCurrentAndAdjust() {
    final total = widget.vm.segmentForms.length;
    if (total <= 1) {
      showToast(lastSegmentDeleteBlockedMessage);
      return;
    }

    final deletedIndex = _currentPage;
    // 삭제된 인덱스의 이전(max 0)으로 타겟 설정
    final targetPage = (deletedIndex - 1).clamp(0, total - 2);

    widget.vm.removeSegment(deletedIndex);

    // 즉시 업데이트하여 "구간 X / Y" 텍스트 동기화
    setState(() => _currentPage = targetPage);
  }

  void _undo() {
    final at = widget.vm.undoSegments();
    if (at != null) _handleSelectSegment(at);
  }

  /// 시각을 다 넣은 구간을 앞뒤와 맞춘다. 새 구간이면 제 차례로 옮긴다.
  ///
  /// 자리 번호가 아니라 구간으로 받는다. 시각을 치다가 다른 구간을 누르면
  /// 이미 다른 구간을 보고 있을 때 불린다.
  void _commitTime(SegmentFormData form) {
    final vm = widget.vm;
    final index = vm.segmentForms.indexOf(form);
    if (!mounted || index < 0) return;
    vm.fillNewSegmentStart(index);
    final under = vm.segmentUnderNew(index);
    if (under != null) {
      showToast('구간 #${under + 1} 시각과 겹쳐요. 그 구간을 나누거나 줄여 주세요.');
      return;
    }
    final shown = vm.segmentForms[_currentPage];
    final at = vm.placeNewSegment(index);
    if (at != index) {
      _handleSelectSegment(vm.segmentForms.indexOf(shown));
      showToast('시각 차례에 맞춰 구간 #${at + 1} 자리로 옮겼어요.');
    }
    vm.validateSegmentAt(at);
  }

  void _handleSelectSegment(int index) {
    setState(() => _currentPage = index);
    _scrollToSelectedSegment(index);
  }

  void _scrollToSelectedSegment(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;

      final position = _scrollCtrl.position;
      final target = ((index * _SegmentSwitchBarLayout.segmentWidth) +
              (_SegmentSwitchBarLayout.segmentWidth / 2) -
              (position.viewportDimension / 2))
          .clamp(0.0, position.maxScrollExtent);

      _scrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;

      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final total = vm.segmentForms.length;
    final cs = Theme.of(context).colorScheme;
    // 자동 자막이 구간 수를 줄이면 보던 구간이 사라질 수 있다. 전에는 카드가
    // 아예 안 떠서 칩을 눌러야 돌아왔다(정리 잡 반복 379에서 찾음). 남은 마지막
    // 구간을 보여 준다.
    if (total > 0 && _currentPage >= total) _currentPage = total - 1;
    final form = total > 0 ? vm.segmentForms[_currentPage] : null;
    final page = _currentPage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (form != null) ...[
          // 자막을 채우는 길 둘. 자동 자막이 도는 동안에도 눌리게 둔다 - 닫아 둔
          // 진행 창이 다시 열린다. 해석 파일은 원문이 들어간 뒤에 고른다.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: _FillButton(
                    icon: Icons.auto_awesome_rounded,
                    label: '자동 자막',
                    onTap: () => showSttConfirmDialog(context, vm: vm),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FillButton(
                    icon: Icons.subtitles_outlined,
                    label: '자막 파일',
                    onTap: vm.isSttProcessing ? null : _importSubtitle,
                  ),
                ),
              ],
            ),
          ),
          _SegmentSwitchBar(
            total: total,
            currentPage: _currentPage,
            isProcessing: vm.isSttProcessing,
            onSelect: _handleSelectSegment,
            onAdd: vm.isSttProcessing ? null : _addAndJump,
            colorScheme: cs,
            scrollController: _scrollCtrl,
          ),
          SegmentCard(
            playerController: widget.playerController,
            startCtl: form.startCtl,
            endCtl: form.endCtl,
            originalCtl: form.originalCtl,
            pronCtl: form.pronCtl,
            koCtl: form.koCtl,
            onStartCommitted: () => _commitTime(form),
            onEndCommitted: () => _commitTime(form),
            onRangeUpdated: () => _commitTime(form),
            enabled: !vm.isSttProcessing,
            onDelete: vm.isSttProcessing ? null : _deleteCurrentAndAdjust,
            onSplit: vm.isSttProcessing || !form.placed
                ? null
                : (ms) => vm.splitSegment(page, ms),
            onMergeNext: vm.isSttProcessing || page + 1 >= total
                ? null
                : () => vm.mergeWithNext(page),
            onSync: vm.isSttProcessing || !_playerReady || !vm.canShiftLines
                ? null
                : _syncWritten,
            canUndo: () => vm.canUndoSegments,
            onUndo: vm.isSttProcessing ? null : _undo,
          ),
        ],
      ],
    );
  }
}

class _SegmentSwitchBar extends StatelessWidget {
  const _SegmentSwitchBar({
    required this.total,
    required this.currentPage,
    required this.isProcessing,
    required this.onSelect,
    required this.onAdd,
    required this.colorScheme,
    required this.scrollController,
  });

  final int total;
  final int currentPage;
  final bool isProcessing;
  final ValueChanged<int> onSelect;
  final VoidCallback? onAdd;
  final ColorScheme colorScheme;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final selectedIndex = currentPage.clamp(0, total - 1).toInt();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final segmentBg = context.tokens.surfaceContainer;
    final addBg = context.tokens.surfaceContainerHigh;
    final baseBg =
        isDark ? context.tokens.surfaceContainerHigh : context.tokens.surface;
    final contentWidth = (total * _SegmentSwitchBarLayout.segmentWidth) +
        _SegmentSwitchBarLayout.addWidth;

    return SingleChildScrollView(
      controller: scrollController,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        height: 34,
        width: contentWidth,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: baseBg,
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              left: selectedIndex * _SegmentSwitchBarLayout.segmentWidth,
              top: 0,
              bottom: 0,
              child: SizedBox(
                width: _SegmentSwitchBarLayout.segmentWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: colorScheme.primary),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < total; i++)
                  SizedBox(
                    width: _SegmentSwitchBarLayout.segmentWidth,
                    child: _SegmentSquareButton(
                      label: '구간 #${i + 1}',
                      isSelected: currentPage == i,
                      onTap: () => onSelect(i),
                      textColor: currentPage == i
                          ? colorScheme.onPrimary
                          : colorScheme.onSurfaceVariant,
                      backgroundColor:
                          currentPage == i ? Colors.transparent : segmentBg,
                    ),
                  ),
                SizedBox(
                  width: _SegmentSwitchBarLayout.addWidth,
                  child: _AddSegmentButton(
                    label: '+ 추가',
                    onTap: onAdd,
                    isEnabled: !isProcessing,
                    textColor: context.tokens.primary,
                    backgroundColor: addBg,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentSquareButton extends StatelessWidget {
  const _SegmentSquareButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.textColor,
    required this.backgroundColor,
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onTap;
  final Color textColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: backgroundColor,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: context.texts.bodySmall.copyWith(color: textColor),
                child:
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddSegmentButton extends StatelessWidget {
  const _AddSegmentButton({
    required this.label,
    required this.onTap,
    required this.isEnabled,
    required this.textColor,
    required this.backgroundColor,
  });

  final String label;
  final VoidCallback? onTap;
  final bool isEnabled;
  final Color textColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final effectiveTextColor = isEnabled
        ? textColor
        : Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.5);

    return Semantics(
      button: true,
      child: Material(
        color: backgroundColor,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style:
                    context.texts.bodySmall.copyWith(color: effectiveTextColor),
                child:
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FillButton extends StatelessWidget {
  const _FillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
}

abstract final class _SegmentSwitchBarLayout {
  static const double segmentWidth = 90.0;
  static const double addWidth = 78.0;
}
