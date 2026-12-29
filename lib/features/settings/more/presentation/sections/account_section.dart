// ============================================================================
// lib/features/more/presentation/sections/account_section.dart
// ============================================================================
//
// [역할]
// 더보기 맨 위 프로필 한 줄과 이메일 인증 안내.
// ============================================================================

import 'dart:async';

import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'email_verification_section.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// 계정 섹션.
class AccountSection extends StatefulWidget {
  const AccountSection({super.key, this.emailVerified, this.socialName});

  /// 이메일 인증을 마쳤는지 읽는 길. 비우면 Firebase에서 읽는다(지금 동작).
  ///
  /// 전에는 build가 `FirebaseAuth.instance`를 바로 읽어서 이 칸을 테스트로
  /// 띄울 수 없었다(Firebase가 없으면 터진다). 테스트가 바꿔 끼운다
  /// (정리 잡 반복 414).
  final bool Function()? emailVerified;

  /// [socialAccountName]을 읽는 길. 비우면 Firebase에서 읽는다.
  final String? Function()? socialName;

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection>
    with WidgetsBindingObserver {
  static bool _firebaseEmailVerified() =>
      FirebaseAuth.instance.currentUser?.emailVerified ?? false;

  /// 이메일로 가입했는데 아직 인증 전인지. 카카오·네이버로 가입한 사람은 인증할
  /// 것이 없는데도 빨간 '이메일 미인증'이 떴다(12-26).
  bool _needsVerification(UserProvider users) =>
      users.currentUser?.email != null &&
      (widget.socialName ?? currentSocialName)() == null &&
      !(widget.emailVerified ?? _firebaseEmailVerified)();

  bool _shown = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// 이 탭이 보일 때마다 살핀다. 컴퓨터에서 인증한 사람은 앱을 떠난 적이 없어
  /// 돌아올 일도 없다.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.of(context);
    if (shown && !_shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookAgain());
    }
    _shown = shown;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 메일 앱에서 인증하고 돌아오면 단추를 누르지 않아도 바뀌게 한다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _lookAgain();
  }

  void _lookAgain() {
    if (!mounted) return;
    final users = context.read<UserProvider>();
    if (_needsVerification(users)) unawaited(users.refreshEmailVerified());
  }

  Future<void> _resendVerificationEmail(BuildContext context) async {
    final userProvider = context.read<UserProvider>();
    setState(() => _sending = true);
    try {
      // 그 사이 인증했으면 메일을 또 보내지 않는다.
      await userProvider.refreshEmailVerified();
      if (!context.mounted) return;
      if (!_needsVerification(userProvider)) {
        return showToast('이메일 인증을 마쳤어요.');
      }
      await userProvider.sendEmailVerification();
      if (!context.mounted) return;
      showToast('인증 메일을 보냈어요. 안 보이면 스팸함도 봐 주세요.');
    } catch (e, st) {
      AppLogger.e('인증 메일 재전송 실패', error: e, stackTrace: st);
      if (!context.mounted) return;
      showToast(userErrorMessage(e, fallback: '인증 메일을 보내지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.currentUser;
    final needsVerification = _needsVerification(userProvider);
    final socialName = (widget.socialName ?? currentSocialName)();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 프로필 한 줄. 전에는 가운데 정렬 큰 카드에 사진·이름·인증·잔액
        // 배지가 세로로 쌓여 있었다. 잔액은 바로 아래 지갑 카드로 옮겼다.
        Material(
          color: Colors.transparent,
          child: Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: () => context.pushNamed(AppRoutes.profileEdit),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.surfaceContainerHighest,
                        ),
                        child: ClipOval(
                          child: user?.photoUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: user!.photoUrl!,
                                  fit: BoxFit.cover,
                                  placeholder: (context, url) =>
                                      Shimmer.fromColors(
                                    baseColor: context.tokens.skeleton,
                                    highlightColor:
                                        context.tokens.skeletonHighlight,
                                    child: Container(color: Colors.white),
                                  ),
                                  errorWidget: (context, url, error) =>
                                      const Icon(Icons.person, size: 28),
                                )
                              : const Icon(Icons.person, size: 28),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shownName(user?.displayName,
                                  shownName(user?.email, '-')),
                              style: context.texts.titleLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            if (user?.email != null)
                              _StatusBadge(
                                icon: needsVerification
                                    ? Icons.error_outline_rounded
                                    : Icons.verified_rounded,
                                label: needsVerification
                                    ? '이메일 미인증'
                                    : socialName == null
                                        ? '이메일 인증됨'
                                        : '$socialName 계정',
                                color: needsVerification
                                    ? cs.error
                                    : context.tokens.primary,
                                backgroundColor: (needsVerification
                                        ? cs.error
                                        : context.tokens.primary)
                                    .withValues(alpha: 0.1),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        '프로필 편집',
                        style: context.texts.labelMedium
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: cs.onSurfaceVariant),
                    ],
                  ),
                ),
              )),
        ),

        // ── 이메일 미인증 경고
        if (needsVerification) ...[
          const SizedBox(height: 12),
          EmailVerificationSection(
            email: user!.email!,
            isLoading: userProvider.isLoading || _sending,
            onResendEmail: () => _resendVerificationEmail(context),
          ),
        ],
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color backgroundColor;

  const _StatusBadge({
    required this.icon,
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}
