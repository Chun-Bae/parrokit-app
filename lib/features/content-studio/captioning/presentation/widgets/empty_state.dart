import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import '../../domain/validators/clip_validator.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 영상이 아직 없을 때의 카드. 사진에서 고를지 파일에서 고를지 바로 누른다.
///
/// 전에는 카드를 누르면 창이 떠서 거기서 또 골랐다. 할 일이 하나뿐인 화면이라
/// 두 길을 카드에 바로 둔다(12-29).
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
    final card = Container(
      margin: const EdgeInsets.all(AppSpacing.md),
      padding: isLoading
          ? null
          : const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.5),
          width: 2,
        ),
      ),
      child: isLoading ? _loading(context, cs) : _choices(context, cs),
    );
    return isLoading ? AspectRatio(aspectRatio: 16 / 9, child: card) : card;
  }

  Widget _loading(BuildContext context, ColorScheme cs) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 3, color: cs.primary),
            const SizedBox(height: AppSpacing.md),
            Text(
              '영상을 불러오는 중...',
              style:
                  context.texts.bodyMedium.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      );

  Widget _choices(BuildContext context, ColorScheme cs) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '영상 고르기',
            textAlign: TextAlign.center,
            style: context.texts.titleMedium.copyWith(color: cs.onSurface),
          ),
          const SizedBox(height: 4),
          Text(
            keptLines > 0
                ? '적어 둔 자막 $keptLines줄은 그대로예요'
                : '자막을 붙일 영상이나 음성 · 클립 하나에 '
                    '${ClipValidator.maxDurationMs ~/ 60000}분까지',
            textAlign: TextAlign.center,
            style:
                context.texts.labelMedium.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.icon(
            onPressed: onPickFromPhotos,
            icon: const Icon(Icons.photo_library_rounded, size: 20),
            label: const Text('사진에서 고르기'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.file_open_rounded, size: 20),
            label: const Text('파일에서 고르기'),
          ),
        ],
      );
}
