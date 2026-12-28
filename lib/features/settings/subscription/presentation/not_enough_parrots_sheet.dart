// 패롯이 모자랄 때 뜨는 안내(5차 4단계).
//
// 전에는 토스트 한 줄('패롯이 부족합니다. (필요 5 / 보유 4)')뿐이라 무엇을
// 할 수 있는지 알 수 없었다. 할 수 있는 일을 버튼으로 둔다.
//
// 충전은 한동안 빠져 있었다. 그때는 스토어 상품이 없었기 때문인데,
// parrokit_coins 상품과 그 화면이 생긴 뒤에도 이 시트만 그대로여서,
// 패롯이 모자라다고 알리면서 정작 사는 길은 안 알려 줬다. 광고로 받는
// 3개로는 모자란 경우(6개 필요)가 흔한데도 그랬다(5차 512).

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/ad_reward_button.dart';
import 'package:parrokit/features/settings/more/presentation/sections/store_paywall.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/paywall_presenter.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';

/// 제목과 본문. 무엇에 얼마가 필요한지 그대로 적는다.
const String notEnoughParrotsTitle = '패롯이 모자라요';

/// 충전 단추에 적을 말.
const String notEnoughParrotsTopupLabel = '패롯 충전하기';

String notEnoughParrotsBody({required int needed, required int have}) =>
    '이번 작업에 $needed개가 필요한데 $have개가 있어요.';

/// 화면을 들고 있지 않은 곳(Provider)에서 부른다. 띄울 화면이 없으면
/// 예전처럼 토스트 한 줄로 알린다.
Future<void> showNotEnoughParrots({required int needed, required int have}) {
  final context = rootNavigatorKey.currentContext;
  if (context == null) {
    showToast('$notEnoughParrotsTitle ${notEnoughParrotsBody(
      needed: needed,
      have: have,
    )}');
    return Future<void>.value();
  }
  return showNotEnoughParrotsSheet(context, needed: needed, have: have);
}

Future<void> showNotEnoughParrotsSheet(
  BuildContext context, {
  required int needed,
  required int have,
  PaywallPresenter? presenter,
  Future<void> Function(BuildContext context)? onTopup,
}) {
  return showAppSheet<void>(
    context: context,
    scrolls: true,
    builder: (_) => NotEnoughParrotsSheet(
      needed: needed,
      have: have,
      presenter: presenter,
      onTopup: onTopup,
    ),
  );
}

class NotEnoughParrotsSheet extends StatefulWidget {
  const NotEnoughParrotsSheet({
    super.key,
    required this.needed,
    required this.have,
    this.presenter,
    this.onTopup,
  });

  final int needed;
  final int have;

  /// 테스트에서 가짜를 넣기 위한 자리.
  final PaywallPresenter? presenter;

  /// 충전 화면을 여는 방법. 테스트에서 바꿔 끼운다.
  final Future<void> Function(BuildContext context)? onTopup;

  @override
  State<NotEnoughParrotsSheet> createState() => _NotEnoughParrotsSheetState();
}

class _NotEnoughParrotsSheetState extends State<NotEnoughParrotsSheet> {
  /// 마지막으로 모자랐던 수. 다 모인 순간에는 '5개가 필요한데 6개가 있어요'처럼
  /// 어긋난 말이 되므로 바꾸지 않고 창을 닫는다.
  late int _have = widget.have;

  /// 광고를 보거나 충전해 패롯이 오르면 적힌 수를 따라 올리고, 다 모였으면 닫는다.
  ///
  /// 전에는 여는 순간의 수가 그대로 남았다. 광고를 보고 '패롯 +3'을 받고 돌아와도
  /// 창은 여전히 모자라다고 했고, 직접 닫아야 했다(12-29).
  void _follow(BuildContext context) {
    final now = context.watch<UserProvider?>()?.currentUser?.spendableParrots;
    if (now == null) return;
    if (now < widget.needed) {
      _have = now;
      return;
    }
    // 처음부터 넉넉했다면 닫지 않는다. 열리자마자 사라지면 아무 말도 못 읽는다.
    if (widget.have >= widget.needed) return;
    // '받는 중'과 '짜잔' 덮개가 위에 떠 있으면 그것이 걷힌 뒤에 닫는다.
    if (ModalRoute.isCurrentOf(context) != true) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.of(this.context)?.isCurrent == true) {
        Navigator.of(this.context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _follow(context);
    final cs = Theme.of(context).colorScheme;
    final tier = context.watch<SubscriptionProvider>().tier;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(notEnoughParrotsTitle, style: context.texts.titleLarge),
            const SizedBox(height: 6),
            Text(
              notEnoughParrotsBody(needed: widget.needed, have: _have),
              key: const ValueKey('not-enough-body'),
              style: context.texts.bodyReading
                  .copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            GetParrotsButtons(onTopup: widget.onTopup),
            if (tier == SubscriptionTier.free) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                key: const ValueKey('not-enough-subscribe'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                onPressed: () {
                  Navigator.of(context).pop();
                  (widget.presenter ?? resolvePaywallPresenter()).show(context);
                },
                child: const Text(subscriptionOpenButtonLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 패롯을 얻는 두 길, 광고와 충전. 패롯이 모자라 막힌 창 안에 둔다.
///
/// 안 됐을 때의 말은 단추 아래에 적는다. 아래에 뜨는 알림은 이 창 뒤에 깔려
/// 안 보인다(12-29).
class GetParrotsButtons extends StatefulWidget {
  const GetParrotsButtons({super.key, this.onTopup});

  /// 충전 화면을 여는 방법. 테스트에서 바꿔 끼운다.
  final Future<void> Function(BuildContext context)? onTopup;

  @override
  State<GetParrotsButtons> createState() => _GetParrotsButtonsState();
}

class _GetParrotsButtonsState extends State<GetParrotsButtons> {
  String? _note;
  bool _opening = false;
  int? _parrots;

  void _say(String message) {
    if (mounted) {
      setState(() => _note = message);
    } else {
      showToast(message);
    }
  }

  /// 창을 열어 둔 채 충전 화면을 띄운다. 전에는 창을 먼저 닫아서, 값만 보고
  /// 돌아오면 광고로 받는 길까지 사라져 처음부터 다시 눌러야 했다.
  Future<void> _topup() async {
    setState(() {
      _opening = true;
      _note = null;
    });
    try {
      final open = widget.onTopup;
      await (open == null
          ? showParrotStorePaywall(context, say: _say)
          : open(context));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 패롯이 들어왔으면 앞서 안 됐다던 말과 '곧 받아요'는 지난 말이다.
    final parrots =
        context.watch<UserProvider?>()?.currentUser?.spendableParrots;
    if (parrots != _parrots) {
      _parrots = parrots;
      _note = null;
    }
    final note = _note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AdRewardButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          say: _say,
        ),
        const SizedBox(height: 10),
        // 광고로 받는 3개로 모자랄 때 바로 살 수 있는 길. 단계와
        // 상관없이 보여 준다. 구독자도 패롯은 떨어진다.
        OutlinedButton(
          key: const ValueKey('not-enough-topup'),
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _opening ? null : _topup,
          child: const Text(notEnoughParrotsTopupLabel),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                note,
                key: const ValueKey('get-parrots-note'),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    .copyWith(color: Theme.of(context).colorScheme.onSurface),
              ),
            ),
          ),
      ],
    );
  }
}
