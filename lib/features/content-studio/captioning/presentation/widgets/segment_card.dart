import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:video_player/video_player.dart';

import '../../domain/utils/timecode_service.dart';
import '../screens/subtitle_sync_screen.dart' show subtitleSyncTitle;
import 'labeled_text_field.dart';
import 'time_triplet_field.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

class SegmentCard extends StatelessWidget {
  const SegmentCard({
    super.key,
    required this.playerController,
    required this.startCtl,
    required this.endCtl,
    required this.originalCtl,
    required this.pronCtl,
    required this.koCtl,
    this.onStartCommitted,
    this.onEndCommitted,
    this.onRangeUpdated,
    this.enabled = true,
    this.onDelete,
    this.onSplit,
    this.onMergeNext,
    this.onSync,
    this.canUndo,
    this.onUndo,
  });

  final VideoPlayerController? playerController;
  final TextEditingController startCtl;
  final TextEditingController endCtl;
  final TextEditingController originalCtl;
  final TextEditingController pronCtl;
  final TextEditingController koCtl;
  final VoidCallback? onStartCommitted;
  final VoidCallback? onEndCommitted;
  final VoidCallback? onRangeUpdated;
  final bool enabled;
  final VoidCallback? onDelete;

  /// 지금 보고 있는 자리에서 둘로 나눈다.
  final ValueChanged<int>? onSplit;
  final VoidCallback? onMergeNext;

  /// 모든 구간의 시각을 통째로 민다.
  final VoidCallback? onSync;

  /// 되돌릴 것이 있는지. 글을 고칠 때마다 다시 묻는다.
  final bool Function()? canUndo;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _SegmentTimeButton(
                          label: 'A',
                          caption: '시작',
                          hint: '지금 보고 있는 자리를 시작으로',
                          onPressed: _registerA,
                          color: context.tokens.primary,
                          isDark: isDark,
                        ),
                        const SizedBox(width: 4),
                        TimeTripletField(
                          label: '시작',
                          target: startCtl,
                          showGuide: false,
                          compact: true,
                          onCommitted: onStartCommitted,
                        ),
                        const SizedBox(width: 8),
                        _SegmentTimeButton(
                          label: 'B',
                          caption: '끝',
                          hint: '지금 보고 있는 자리를 끝으로',
                          onPressed: _registerB,
                          color: context.tokens.primary,
                          isDark: isDark,
                        ),
                        const SizedBox(width: 4),
                        TimeTripletField(
                          label: '끝',
                          target: endCtl,
                          showGuide: false,
                          compact: true,
                          onCommitted: onEndCommitted,
                        ),
                        const SizedBox(width: 8),
                        if (onDelete != null)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Material(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.1),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                clipBehavior: Clip.antiAlias,
                                // 이름이 아래 글자에만 있어 화면 읽기가
                                // 아이콘을 이름 없이 읽었다(안드로이드 점검 67번).
                                child: InkWell(
                                  onTap: onDelete,
                                  child: Semantics(
                                    label: '구간 지우기',
                                    button: true,
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.8),
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              ExcludeSemantics(
                                child: Text(
                                  '지우기',
                                  style: context.texts.labelSmall.copyWith(
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5)),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  _buildLineActions(),
                  const SizedBox(height: AppSpacing.md),
                  LabeledTextField(
                    label: '원문 *',
                    hint: '원문 적기',
                    controller: originalCtl,
                    clearable: true,
                    horizontal: true,
                    hasNext: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LabeledTextField(
                    label: '해석 *',
                    hint: '해석 적기',
                    controller: koCtl,
                    clearable: true,
                    horizontal: true,
                    hasNext: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LabeledTextField(
                    label: '발음',
                    hint: '발음 적기',
                    controller: pronCtl,
                    clearable: true,
                    horizontal: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLineActions() => ListenableBuilder(
        listenable:
            Listenable.merge([startCtl, endCtl, originalCtl, pronCtl, koCtl]),
        builder: (context, _) {
          final undo = onUndo != null && (canUndo?.call() ?? false);
          final toEnd = (_parseMs(endCtl.text) ?? 0) == 0 &&
              (_parseMs(startCtl.text) ?? 0) < (_videoMs ?? 0);
          if (onSplit == null &&
              onMergeNext == null &&
              onSync == null &&
              !undo &&
              !toEnd) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                if (toEnd)
                  _LineAction(
                    icon: Icons.last_page_rounded,
                    label: '영상 끝까지',
                    onPressed: _fillToEnd,
                  ),
                if (onSplit != null)
                  _LineAction(
                    icon: Icons.call_split_rounded,
                    label: '나누기',
                    onPressed: _split,
                  ),
                if (onMergeNext != null)
                  _LineAction(
                    icon: Icons.call_merge_rounded,
                    label: '다음과 합치기',
                    onPressed: onMergeNext!,
                  ),
                if (onSync != null)
                  _LineAction(
                    icon: Icons.av_timer_rounded,
                    label: subtitleSyncTitle,
                    onPressed: onSync!,
                  ),
                if (undo)
                  _LineAction(
                    icon: Icons.undo_rounded,
                    label: '되돌리기',
                    onPressed: onUndo!,
                  ),
              ],
            ),
          );
        },
      );

  void _split() {
    final ms = _currentPositionMs();
    if (ms != null) onSplit?.call(ms);
  }

  /// 영상 길이. 아직 모르면 null.
  int? get _videoMs {
    final value = playerController?.value;
    if (value == null || !value.isInitialized) return null;
    final ms = value.duration.inMilliseconds;
    return ms > 0 ? ms : null;
  }

  /// 짧은 영상은 한 줄이면 된다. 끝까지 들어 보지 않아도 B를 넣는다.
  void _fillToEnd() {
    final ms = _videoMs;
    if (ms == null) return;
    endCtl.text = TimecodeService().msToMMSSmmm(ms);
    onRangeUpdated?.call();
  }

  void _registerA() {
    final ms = _currentPositionMs();
    if (ms == null) return;

    final next = TimecodeService().msToMMSSmmm(ms);
    final currentB = _parseMs(endCtl.text);
    // B가 0이면 아직 안 넣은 것이다. 시작과 같게 채우면 넣은 것처럼 보인다.
    if (currentB != null && currentB > 0 && ms > currentB) {
      endCtl.text = next;
    }
    startCtl.text = next;
    onRangeUpdated?.call();
  }

  void _registerB() {
    final ms = _currentPositionMs();
    if (ms == null) return;

    final next = TimecodeService().msToMMSSmmm(ms);
    final currentA = _parseMs(startCtl.text);
    if (currentA != null && ms < currentA) {
      startCtl.text = next;
    }
    endCtl.text = next;
    onRangeUpdated?.call();
  }

  int? _currentPositionMs() {
    final c = playerController;
    if (c == null || !c.value.isInitialized) {
      showToast('재생 위치를 확인하지 못했어요.');
      return null;
    }
    return c.value.position.inMilliseconds;
  }

  // 바꾸는 일은 TimecodeService.tryParseToMs 한 곳에 있다(반복 116).
  int? _parseMs(String value) => TimecodeService.tryParseToMs(value);
}

class _LineAction extends StatelessWidget {
  const _LineAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: TextButton.styleFrom(
          // 아래 '원문' 줄과 왼쪽을 맞춘다.
          padding: const EdgeInsets.only(right: AppSpacing.sm),
          textStyle: context.texts.bodySmall,
        ),
      );
}

class _SegmentTimeButton extends StatelessWidget {
  const _SegmentTimeButton({
    required this.label,
    required this.caption,
    required this.hint,
    required this.onPressed,
    required this.color,
    required this.isDark,
  });

  final String label;

  /// 단추 아래 글. 무엇의 시각인지.
  final String caption;

  /// 길게 눌렀을 때와 화면 읽기에 들려줄 말.
  final String hint;
  final VoidCallback? onPressed;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final symbol = label.isNotEmpty ? label.substring(0, 1) : '';

    // 이 단추는 구간을 더하는 것이 아니라 **지금 보고 있는 자리**를 시작·끝에
    // 넣는다. 아래 글이 '추가'라서 옆의 '+ 추가'(구간 더하기)와 같은 일로
    // 읽혔다(5차). 그 뒤의 '지금'은 옆 숫자가 시작인지 끝인지 말하지 않았다(12-26).
    return Semantics(
      button: true,
      label: '$symbol, $hint',
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: hint,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  child: Text(
                    symbol,
                    style: context.texts.bodyMedium.copyWith(color: color),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              style: context.texts.labelSmall.copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.5)),
            ),
          ],
        ),
      ),
    );
  }
}
