// 더보기의 지갑 카드. 패롯·크래커 잔액과 광고 보상·환전 버튼을 한 카드에 둔다.
//
// 전에는 계정 카드의 잔액 배지, "패롯 받기" 섹션(설명 두 줄 + 버튼),
// "환전소" 섹션(설명 한 줄 + 버튼)이 따로 있었다. 하는 일은 같고 글만 줄였다.
// 두 재화 설명은 ? 버튼 하나로 모았다.

import 'package:parrokit/features/settings/more/presentation/sections/store_paywall.dart';
import 'package:parrokit/features/settings/shared/store_badges.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/app/navigation/push_screen.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import '../exchange_screen.dart';
import 'ad_reward_button.dart';

final _count = NumberFormat.decimalPattern('ko');

class WalletSection extends StatelessWidget {
  const WalletSection({super.key});

  void _showCurrencyInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('패롯과 크래커'),
        content: Text(
          '패롯은 자막·음성·영상을 만들 때 써요. 광고를 보거나 충전해서 받아요.\n\n'
          '크래커는 커뮤니티에서 써요. 질문에 보상으로 걸고, 내 답변이 채택되면 받아요.\n\n'
          '1 패롯은 ${_count.format(exchangeRate)} 크래커로 바꿀 수 있어요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('확인'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = context.tokens;
    final user = context.watch<UserProvider>().currentUser;

    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      disabledBackgroundColor: cs.surface.withValues(alpha: 0.6),
      disabledForegroundColor: cs.onSurfaceVariant,
      elevation: 0,
      minimumSize: const Size.fromHeight(44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      textStyle: context.texts.labelLarge.copyWith(fontWeight: FontWeight.w700),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      decoration: BoxDecoration(
        color: tokens.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _Balance(
                  currency: Currency.parrot,
                  label: '패롯',
                  // 구독으로 받은 패롯까지 합쳐서 보여 준다. 쓸 때 서버가
                  // 그쪽부터 깎으므로, 지금 쓸 수 있는 양이 이 값이다(5차).
                  value: _count.format(user?.spendableParrots ?? 0),
                  caption: (user?.subParrots ?? 0) > 0
                      ? '구독 패롯 ${_count.format(user!.subParrots)}개 포함'
                      : null,
                ),
              ),
              Expanded(
                child: _Balance(
                  currency: Currency.cracker,
                  label: '크래커',
                  value: _count.format(user?.crackers ?? 0),
                ),
              ),
              IconButton(
                tooltip: '패롯과 크래커',
                onPressed: () => _showCurrencyInfo(context),
                icon: Icon(Icons.help_outline_rounded,
                    size: 20, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            // 광고 단추가 두 줄로 커져도(큰 글자) 세 단추 높이를 맞춘다.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                      child:
                          AdRewardButton(style: buttonStyle, twoLines: true)),
                  const SizedBox(width: 8),
                  // 바로 위 설명이 '광고를 보거나 충전해서 받아요'라고 하면서
                  // 충전할 길은 주지 않았다(5차 464). 광고 제거와 같은 결함이다.
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('parrot-topup'),
                      style: buttonStyle,
                      onPressed: () => showParrotStorePaywall(context),
                      // 아이콘은 상품 그림 목록에서 꺼내 쓴다(5차 465).
                      icon: Icon(parrotTopupBadge.icon, size: 18),
                      // 큰 글자 + 디스플레이 가장 크게에서 '충/전'으로 한 글자씩
                      // 줄이 갈렸다(안드로이드 점검 69번). 한 줄로 두고 줄인다.
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('충전', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: buttonStyle,
                      // 루트로 띄운다(5차 566, 사용자 지적). 탭 안쪽으로
                      // 밀면 셸이 그리는 네이티브 탭 바가 환전소 위에
                      // 그대로 남아, 돈을 다루는 화면에서 다른 탭이 눌렸다.
                      onPressed: () => pushAppScreen(
                        context,
                        const ExchangeScreen(),
                      ),
                      icon:
                          const Icon(Icons.currency_exchange_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('환전', maxLines: 1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({
    required this.currency,
    required this.label,
    required this.value,
    this.caption,
  });

  final Currency currency;
  final String label;
  final String value;

  /// 숫자 아래 작은 글씨. 지금은 구독 패롯이 얼마나 섞여 있는지 알린다.
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CurrencyIcon(currency, size: 16),
            const SizedBox(width: 4),
            Text(label,
                style: context.texts.labelMedium
                    .copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: context.texts.headlineSmall
                .copyWith(fontWeight: FontWeight.w800, color: cs.onSurface),
          ),
        ),
        if (caption case final text?)
          Text(text,
              key: const ValueKey('wallet-sub-parrots'),
              style: context.texts.labelSmall
                  .copyWith(color: cs.onSurfaceVariant)),
      ],
    );
  }
}
