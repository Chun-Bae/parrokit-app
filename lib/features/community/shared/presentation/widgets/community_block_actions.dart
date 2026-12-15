import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// 글·댓글·공유 문장 옵션의 '차단'.
///
/// 차단하면 보통은 커뮤니티 첫 화면으로 돌아간다(차단한 사람의 글 화면에 남지
/// 않게). [onBlocked]를 주면 그 대신 그것을 부른다 - 둘러보기 문장 상세처럼
/// 시트 안에서 차단할 때는 시트만 닫으면 된다(2026-12-15). [notify]는 실패를
/// 알리는 자리다. 시트 안에서는 토스트가 시트 뒤에 가려서 시트 안에 띄운다.
CommunityOptionAction buildCommunityBlockAction({
  required BuildContext context,
  required String targetUid,
  required String? targetDisplayName,
  Future<void> Function()? onBlocked,
  void Function(String message)? notify,
}) {
  return CommunityOptionAction(
    label: '차단',
    isDestructive: true,
    onTap: () async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final displayName = (targetDisplayName ?? '').trim();
          return AlertDialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg)),
            title: const Text('사용자 차단'),
            content: Text(
              displayName.isEmpty
                  ? '이 사람을 차단할까요?\n차단하면 그 사람의 글과 댓글이 더 보이지 않아요.'
                  : '$displayName 님을 차단할까요?\n차단하면 그 사람의 글과 댓글이 더 보이지 않아요.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(
                  '차단',
                  style: TextStyle(
                      color: context.tokens.danger,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      );

      if (confirmed != true || !context.mounted) return;

      final currentUser = context.read<UserProvider>().currentUser;
      if (currentUser == null) return;

      final success =
          await context.read<BlockProvider>().blockUserByUid(targetUid);
      if (!context.mounted) return;

      if (!success) {
        (notify ?? showToast)(
            context.read<BlockProvider>().errorMessage ?? blockFailedMessage);
        return;
      }

      if (onBlocked != null) {
        await onBlocked();
        return;
      }
      showToast(blockedMessage);
      context.go(AppRoutes.communityPath);
    },
  );
}
