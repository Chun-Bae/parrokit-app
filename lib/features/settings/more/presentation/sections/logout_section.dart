import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 로그아웃 섹션.
class LogoutSection extends StatelessWidget {
  const LogoutSection({super.key, this.socialName});

  /// [currentSocialName]을 바꿔 끼우는 길. 비우면 Firebase에서 읽는다.
  final String? Function()? socialName;

  /// 다시 들어올 때 같은 길로 들어오게 로그인 화면에 알려 줄 이름.
  String? _way() {
    try {
      return (socialName ?? currentSocialName)() ?? '이메일';
    } catch (e) {
      AppLogger.w('[로그아웃] 들어온 길을 못 읽음: $e');
      return null;
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('로그아웃'),
        content: const Text('로그아웃할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              '로그아웃',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final userProvider = context.read<UserProvider>();
    final communityProvider = context.read<CommunityProvider>();
    final clipProvider = context.read<ClipProvider>();

    try {
      // 1. 커뮤니티 전역 상태(글 목록, 스크랩, 조회수 등) 초기화
      communityProvider.clear();

      // 2. 계정 소유 원격 클립 로컬 캐시 정리 (signOut 전에 uid가 필요)
      await clipProvider.migrationService.clearCachedFilesForCurrentAccount();

      // 3. 방금 한 연습은 몇 초 모았다가 올린다. 로그아웃하면 못 올리므로 먼저
      // 올린다. 인터넷이 없으면 이 폰에 남아 다음에 들어올 때 올라간다.
      await ProgressCloudSync.instance
          .flush()
          .timeout(const Duration(seconds: 3), onTimeout: () {});

      // 4. 실제 인증 로그아웃 처리. 들어온 길은 나가면 못 읽는다.
      final way = _way();
      await userProvider.signOut();
      if (way != null) await saveLastSignInWay(way);

      // 5. 이전 계정 기준으로 남아있는 저장공간 사용량 숫자 갱신
      // (refreshStorageUsage는 자체적으로 notifyListeners를 호출하지 않으므로
      // resetTransientUiState보다 먼저 실행해 한 번의 갱신으로 반영합니다)
      await clipProvider.refreshStorageUsage();

      // 6. 이전 계정 세션에서 멈춰있을 수 있는 선택/진행 상태 초기화
      clipProvider.resetTransientUiState();

      if (context.mounted) {
        showToast('로그아웃했어요.');
        context.go(AppRoutes.signInFullPath);
      }
    } catch (e, st) {
      AppLogger.e('로그아웃 실패', error: e, stackTrace: st);
      if (context.mounted) {
        showToast(userErrorMessage(e, fallback: '로그아웃하지 못했어요. 다시 시도해 주세요.'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => _confirmLogout(context),
      child: Text(
        '로그아웃',
        style: context.texts.labelMedium.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
      ),
    );
  }
}
