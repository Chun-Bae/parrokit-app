import 'package:flutter/material.dart';
import 'package:parrokit/core/content/example_credits.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/assist_usage_section.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/not_enough_parrots_sheet.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';
import 'package:provider/provider.dart';

const String moreAssistLabel = '패롯으로 더 받기';
const String moreAssistParrotsLabel = '패롯 받기';

/// '오늘 횟수를 다 썼어요' 아래에 두는, 지금 더 쓸 수 있는 길(손님 눈 목록 41
/// '너3', 12-27).
///
/// 전에는 문장 추가에만 구독 길이 있었고, 단어 추가·단어 고치기·문장 고치기는
/// '내일 다시'라는 말로 끝났다. 패롯 3개로 다섯 번을 더 받는 길은 더보기에만
/// 있어, 막힌 자리에서는 있는 줄도 몰랐다.
class MoreAssistButtons extends StatelessWidget {
  const MoreAssistButtons({
    super.key,
    required this.assist,
    required this.onClosed,
  });

  /// 막힌 화면이 쓰는 것. 창에서 받은 몫이 이 화면에도 바로 보인다.
  final SentenceAssist assist;

  /// 창을 닫은 뒤 막힌 화면이 횟수를 다시 그리게 한다.
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    final tier = context.watch<SubscriptionProvider?>()?.tier;
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            key: const ValueKey('assist-more-parrots'),
            onPressed: () async {
              await showAppSheet<void>(
                context: context,
                scrolls: true,
                builder: (_) => _MoreAssistSheet(assist: assist),
              );
              if (context.mounted) onClosed();
            },
            child: const Text(moreAssistLabel),
          ),
          if (tier == SubscriptionTier.free)
            TextButton(
              key: const ValueKey('assist-quota-subscribe'),
              onPressed: () => resolvePaywallPresenter().show(context),
              child: const Text(subscriptionOpenButtonLabel),
            ),
        ],
      ),
    );
  }
}

class _MoreAssistSheet extends StatelessWidget {
  const _MoreAssistSheet({required this.assist});

  final SentenceAssist assist;

  @override
  Widget build(BuildContext context) {
    final parrots = context.watch<UserProvider>().currentUser?.spendableParrots;
    final short =
        parrots != null && exampleCreditBlocked(parrots: parrots) != null;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AssistUsageSection(assist: assist),
            if (short) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                key: const ValueKey('more-assist-get-parrots'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                onPressed: () => showNotEnoughParrotsSheet(context,
                    needed: exampleCreditCost(1), have: parrots),
                child: const Text(moreAssistParrotsLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
