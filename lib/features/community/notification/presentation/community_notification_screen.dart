import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/notification/presentation/sections/community_notification_list_section.dart';
import 'package:parrokit/features/community/notification/presentation/utils/notification_text.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

class CommunityNotificationScreen extends StatefulWidget {
  const CommunityNotificationScreen({super.key});

  @override
  State<CommunityNotificationScreen> createState() =>
      _CommunityNotificationScreenState();
}

class _CommunityNotificationScreenState
    extends State<CommunityNotificationScreen> {
  CommunityNotificationProvider? _provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextProvider = context.read<CommunityNotificationProvider>();
    if (_provider == nextProvider) {
      return;
    }

    _provider = nextProvider;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _provider?.activate();
    });
  }

  @override
  void dispose() {
    _provider?.deactivate();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CommunityNotificationProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          backgroundColor: context.tokens.surface,
          appBar: AppBar(
            backgroundColor: context.tokens.surface,
            elevation: 0,
            centerTitle: true,
            leading: IconButton(
              tooltip: '뒤로',
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 24,
                color: context.tokens.textPrimary,
              ),
            ),
            title: Text(
              '알림',
              style: context.texts.headlineMedium
                  .copyWith(color: context.tokens.textPrimary),
            ),
            actions: [
              // 알림 설정으로 바로 간다(5차). 메뉴(≡)에도 같은 줄이 있다.
              IconButton(
                key: const ValueKey('open-notification-settings'),
                tooltip: '알림 설정',
                onPressed: () =>
                    context.push(AppRoutes.communityNotificationSettingsPath),
                icon: Icon(Icons.settings_outlined,
                    size: 24, color: context.tokens.textPrimary),
              ),
              // 전에는 '알림 메뉴'(모두 읽음·모두 지우기·새로 고침)를 거쳤다.
              // 모두 읽음은 읽지 않은 수 옆으로 옮겼고, 목록은 새 알림이 오면
              // 저절로 바뀌어 새로 고침은 뺐다(12-29). 당겨도 새로 읽는다.
              if (provider.hasNotifications)
                IconButton(
                  key: const ValueKey('delete-all-notifications'),
                  tooltip: '알림 모두 지우기',
                  onPressed: () => _confirmDeleteAll(context, provider),
                  icon: Icon(Icons.delete_sweep_outlined,
                      size: 24, color: context.tokens.textPrimary),
                ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: context.tokens.disabled),
            ),
          ),
          body: Column(
            children: [
              // 못 불러왔으면 같은 말을 하는 빨간 띠를 두지 않는다. 다 읽었으면
              // '읽지 않은 알림 0개 · 전체 7개'를 적지 않는다(12-29).
              if (!provider.loadFailed && provider.unreadCount > 0)
                _UnreadBar(provider: provider),
              if (provider.errorMessage != null && !provider.loadFailed)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: context.tokens.danger.withValues(alpha: 0.08),
                  child: Text(
                    provider.errorMessage!,
                    style: context.texts.bodyMedium
                        .copyWith(color: context.tokens.danger),
                  ),
                ),
              Expanded(
                child: CommunityNotificationListSection(
                  provider: provider,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 알림을 모두 지우기 전에 한 번 묻는다.
  ///
  /// 전에는 '모두 지우기'를 누르는 순간 전부 사라졌다. 되돌릴 수 없는데 확인이
  /// 없었다. 글·댓글 지우기와 같은 말과 모양으로 묻는다(5차).
  Future<void> _confirmDeleteAll(
    BuildContext context,
    CommunityNotificationProvider provider,
  ) async {
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: const Text('알림 모두 지우기',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('알림을 모두 지울까요?\n지우면 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('취소',
                style: TextStyle(color: colorScheme.onSurfaceVariant)),
          ),
          TextButton(
            key: const ValueKey('confirm-delete-all-notifications'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('모두 지우기',
                style: TextStyle(
                    color: context.tokens.danger, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // 지운 결과를 돌려받아 쓴다. 전에는 errorMessage가 비었는지로 짐작해서,
    // 앞서 다른 일로 난 오류가 남아 있으면 지웠는데도 말하지 않았다(5차 397).
    final deleted = await provider.deleteAllNotifications();
    if (!context.mounted || !deleted) return;
    showToast('알림을 모두 지웠어요.');
  }
}

/// 읽지 않은 알림이 있을 때만 나오는 줄. 여기서 한 번에 읽음으로 바꾼다.
class _UnreadBar extends StatelessWidget {
  const _UnreadBar({required this.provider});

  final CommunityNotificationProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.tokens.disabled)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              unreadNotificationsLabel(provider.unreadCount),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: provider.markAllAsRead,
            child: const Text('모두 읽음'),
          ),
        ],
      ),
    );
  }
}
