import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/data/models/clip_item.dart';

import 'clip_backup_action.dart';

/// 클립을 지울지 묻는다. 하나든 여럿이든 같은 말을 한다. 되돌릴 수 없어서 무엇이
/// 함께 사라지는지 적는다(12-26).
///
/// [foldersGone]은 지우면 비어서 함께 사라지는 폴더의 이름들이다.
Future<bool> confirmDeleteClips(
  BuildContext context,
  List<ClipItem> items, {
  List<String> foldersGone = const [],
}) async {
  final backedUp = items.any((item) => isBackedUp(item.clip.storageMode));
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final body = Theme.of(dialogContext)
          .textTheme
          .bodyMedium
          ?.copyWith(color: dialogContext.tokens.textPrimary);
      return AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: Text(
          items.length == 1 ? '클립을 지울까요?' : '클립 ${items.length}개를 지울까요?',
          style: Theme.of(dialogContext)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (items.length == 1) ...[
                Text(
                  items.single.clip.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: body?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Text(
                [
                  backedUp
                      ? '서버에 백업한 것까지 영상과 자막이 모두 사라져요.'
                      : '영상과 자막이 함께 사라져요.',
                  if (foldersGone.length == 1)
                    "'${foldersGone.single}' 폴더도 비어서 함께 사라져요."
                  else if (foldersGone.isNotEmpty)
                    '빈 폴더 ${foldersGone.length}개도 함께 사라져요.',
                  cannotUndoMessage,
                ].join('\n'),
                style: body,
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            style: TextButton.styleFrom(
              foregroundColor: dialogContext.tokens.textSecondary,
              textStyle: const TextStyle(fontWeight: FontWeight.w600),
            ),
            child: const Text('취소'),
          ),
          FilledButton(
            key: const ValueKey('clip-delete-ok'),
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: dialogContext.tokens.danger,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: AppSpacing.md),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            child: const Text('지우기'),
          ),
        ],
      );
    },
  );
  return ok == true;
}
