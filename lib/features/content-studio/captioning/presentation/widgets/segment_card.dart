import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:video_player/video_player.dart';

import '../../domain/utils/timecode_service.dart';
import 'labeled_text_field.dart';
import 'time_triplet_field.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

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
                          hint: '지금 보고 있는 자리를 시작으로',
                          onPressed: _registerA,
                          color: theme.colorScheme.primary,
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
                          hint: '지금 보고 있는 자리를 끝으로',
                          onPressed: _registerB,
                          color: theme.colorScheme.primary,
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
                  const SizedBox(height: AppSpacing.md),
                  LabeledTextField(
                    label: '원문',
                    hint: '원문 적기',
                    controller: originalCtl,
                    clearable: true,
                    horizontal: true,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  LabeledTextField(
                    label: '해석',
                    hint: '해석 적기',
                    controller: koCtl,
                    clearable: true,
                    horizontal: true,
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

  void _registerA() {
    final ms = _currentPositionMs();
    if (ms == null) return;

    final next = TimecodeService().msToMMSSmmm(ms);
    final currentB = _parseMs(endCtl.text);
    if (currentB != null && ms > currentB) {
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

class _SegmentTimeButton extends StatelessWidget {
  const _SegmentTimeButton({
    required this.label,
    required this.hint,
    required this.onPressed,
    required this.color,
    required this.isDark,
  });

  final String label;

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
    // 읽혔다(5차).
    return Semantics(
      button: true,
      label: '$symbol, $hint',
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
              '지금',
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
