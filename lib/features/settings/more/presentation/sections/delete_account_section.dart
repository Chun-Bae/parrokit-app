import 'package:parrokit/core/content/forget_account_prefs.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_state.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_actions.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 회원탈퇴 섹션.
class DeleteAccountSection extends StatelessWidget {
  const DeleteAccountSection({super.key});

  Future<void> _confirm(BuildContext context) async {
    final clips = context.read<ClipProvider>().migrationService;
    var count = (device: 0, server: 0);
    try {
      count = await clips.countClipsBeforeLeaving();
    } catch (e) {
      // 못 세면 그 줄만 빠진다. 탈퇴를 막을 일은 아니다.
      AppLogger.w('[탈퇴] 클립을 못 셈: $e');
    }
    if (!context.mounted) return;
    final user = context.read<UserProvider>();
    await showDialog<void>(
      context: context,
      builder: (_) => _DeleteAccountDialog(
        deviceClips: count.device,
        serverClips: count.server,
        delete: () async {
          final uid = user.currentUser?.id;
          await user.deleteAccount();
          if (uid == null) return;
          // 계정은 이미 지워졌다. 여기서 막혀도 탈퇴는 끝난 것이다.
          try {
            await clips.forgetAccountClips(uid);
            await forgetAccountPrefs(uid);
            await forgetLastSignInWay();
          } catch (e, st) {
            AppLogger.e('탈퇴한 계정의 것을 이 폰에서 다 못 지움', error: e, stackTrace: st);
          }
        },
      ),
    );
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

/// 무엇이 지워지고 무엇이 남는지 알리고, 지우는 동안 기다리게 한다.
///
/// 전에는 '탈퇴'를 누르면 창이 바로 닫히고 서버가 끝낼 때까지(길면 1분) 화면에
/// 아무 일도 없어 또 누르게 됐다. 남은 패롯이 사라진다는 말도, 구독자가 해지하러
/// 갈 길도 없었다(손님 눈 목록 34 '비2', 12-26).
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog(
      {required this.deviceClips,
      required this.serverClips,
      required this.delete});

  final int deviceClips;
  final int serverClips;
  final Future<void> Function() delete;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _deleting = false;

  Future<void> _delete() async {
    setState(() => _deleting = true);
    String said;
    try {
      await widget.delete();
      // 앱은 벌써 로그인 화면으로 갔다. 거기서도 보이게 창이 없어졌어도 알린다.
      said = '탈퇴했어요.';
    } catch (e, st) {
      AppLogger.e('탈퇴 실패', error: e, stackTrace: st);
      said = userErrorMessage(e, fallback: '탈퇴하지 못했어요. 다시 시도해 주세요.');
    }
    if (mounted) Navigator.of(context).pop();
    showToast(said);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider>().currentUser;
    final subscription = context.watch<SubscriptionProvider>().state;
    final count = NumberFormat.decimalPattern('ko');
    final parrots = user?.spendableParrots ?? 0;
    final crackers = user?.crackers ?? 0;
    final left = [
      if (parrots > 0) '패롯 ${count.format(parrots)}개',
      if (crackers > 0) '크래커 ${count.format(crackers)}개',
    ].join(', ');

    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        title: const Text('회원탈퇴'),
        content: _deleting
            ? const Row(
                children: [
                  SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  SizedBox(width: 14),
                  Expanded(child: Text('탈퇴하는 중이에요…')),
                ],
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    // 한글은 글자마다 꺾여 '없어\n요.'처럼 끊긴다. 줄을 직접 나눈다.
                    const Text('문장·단어·학습 기록과\n'
                        '커뮤니티 글·댓글이 지워지고\n'
                        '되돌릴 수 없어요.'),
                    if (widget.serverClips > 0)
                      Text('백업한 클립 ${count.format(widget.serverClips)}개도\n'
                          '서버에서 지워져요.'),
                    if (left.isNotEmpty) Text('남은 $left도\n사라져요.'),
                    if (widget.deviceClips > 0)
                      Text('이 기기에만 있는 클립 '
                          '${count.format(widget.deviceClips)}개는\n폰에 남아요.'),
                    ..._subscriptionLines(context, subscription),
                    const Text('정말 탈퇴할까요?'),
                  ],
                ),
              ),
        actions: _deleting
            ? null
            : [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('취소'),
                ),
                TextButton(
                  onPressed: _delete,
                  child: Text(
                    '탈퇴',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
      ),
    );
  }

  /// 탈퇴해도 스토어 구독은 끝나지 않는다. 애플은 이걸 알리라고 한다.
  ///
  /// 탈퇴한 뒤에는 앱에서 구독 관리로 갈 수 없으므로 여기서 갈 수 있게 한다.
  /// 이미 해지한 사람에게는 할 말이 없다.
  List<Widget> _subscriptionLines(
      BuildContext context, SubscriptionState subscription) {
    if (!subscription.isActive) {
      return const [Text('구독 중이면 스토어에서 따로\n해지해야 해요.')];
    }
    if (subscription.status == SubscriptionStatus.canceled) return const [];
    return [
      const Text('구독은 탈퇴해도 계속 결제돼요.\n먼저 해지해 주세요.'),
      OutlinedButton(
        key: const ValueKey('delete-account-manage-subscription'),
        onPressed: () => openStoreSubscriptions(context),
        child: const Text(subscriptionManageLabel),
      ),
    ];
  }
}
