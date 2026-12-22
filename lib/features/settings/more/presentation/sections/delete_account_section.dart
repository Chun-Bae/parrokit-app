import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 회원탈퇴 섹션.
class DeleteAccountSection extends StatelessWidget {
  const DeleteAccountSection({super.key});

  Future<void> _confirm(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('회원탈퇴'),
        // 탈퇴해도 스토어 구독은 끝나지 않는다. 애플은 이걸 알리라고 한다.
        // 한글은 글자마다 꺾여 '없어\n요.'처럼 끊긴다. 줄을 직접 나눈다.
        content: const Text('탈퇴하면 모든 데이터가 지워지고\n'
            '되돌릴 수 없어요.\n'
            '구독은 스토어에서 따로 해지해야 해요.\n'
            '정말 탈퇴할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              '탈퇴',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<UserProvider>().deleteAccount();
      if (context.mounted) showToast('탈퇴했어요.');
    } catch (e, st) {
      AppLogger.e('탈퇴 실패', error: e, stackTrace: st);
      if (context.mounted) {
        showToast(userErrorMessage(e, fallback: '탈퇴하지 못했어요. 다시 시도해 주세요.'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => _confirm(context),
      child: Text(
        '회원탈퇴',
        style: context.texts.labelMedium.copyWith(
            color: Theme.of(context).colorScheme.error.withValues(alpha: 0.6)),
      ),
    );
  }
}
