import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import '../../domain/validators/clip_validator.dart';
import 'video_picker_sheet.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.onPick,
    required this.onPickFromPhotos,
    this.isLoading = false,
    this.keptLines = 0,
  });

  final VoidCallback onPick;
  final VoidCallback onPickFromPhotos;
  final bool isLoading;

  /// 영상 없이 남아 있는 자막 줄 수. 영상을 다시 골라도 사라지지 않는다고 알린다.
  final int keptLines;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Semantics(
          button: !isLoading,
          child: GestureDetector(
            onTap: isLoading
                ? null
                : () {
                    showVideoPickerSheet(
                      context: context,
                      title: '영상 추가',
                      onPickFile: onPick,
                      onPickPhotos: onPickFromPhotos,
                    );
                  },
            behavior: HitTestBehavior.opaque,
            child: Container(
              margin: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.5),
                  width: 2,
                ),
              ),
              child: Center(
                child: isLoading
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            strokeWidth: 3,
                            color: cs.primary,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            '영상을 불러오는 중...',
                            style: context.texts.bodyMedium
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.add_photo_alternate_rounded,
                              size: 36,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            '여기를 눌러 영상 고르기',
                            style: context.texts.titleMedium
                                .copyWith(color: cs.onSurface),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            keptLines > 0
                                ? '적어 둔 자막 $keptLines줄은 그대로예요'
                                : '자막을 붙일 영상이나 음성 · 클립 하나에 '
                                    '${ClipValidator.maxDurationMs ~/ 60000}분까지',
                            style: context.texts.labelMedium
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
              ),
            ),
          )),
    );
  }
}
