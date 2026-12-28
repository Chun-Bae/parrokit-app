// 더보기의 '오늘 쓴 자동 채우기'. 지갑 카드 바로 아래에 둔다(사용자 요청).
//
// 패롯·크래커는 지갑 카드에서 잔액을 볼 수 있는데, 하루 한도는 볼 곳이
// 없었다. 단어나 문장 창을 열어야만 '오늘 2/3회 사용'이 보였고, 다 쓴 뒤에야
// 알게 됐다.
//
// 두 한도는 **서로 다른 축**이다. 뜻·발음 채우기와 예문 생성은 각자 세고
// 서로 깎지 않는다. 한 줄로 뭉뚱그리면 또 헷갈리므로 나눠 적는다(5차 531).

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/example_credits.dart';
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/reward_celebration.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_quota.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';

const String assistUsageSectionTitle = '오늘 쓴 자동 채우기';
const String assistUsageBasicsLabel = fillBasicsLabel;
const String assistUsageExamplesLabel = '예문 생성';

/// 'N / M번'처럼. 사 둔 몫이 있으면 같은 줄에 '+K'로 붙인다(5차 535).
///
/// 전에는 사 둔 몫을 줄 하나로 따로 뒀는데, 같은 한도를 두 줄로 쪼개 놓으니
/// 읽기 어려웠다(사용자 지적). 하루 한도는 날마다 리셋되고 사 둔 몫은 안
/// 사라지므로 수는 합치지 않고 괄호로 덧붙인다.
String assistUsageCount(int? used, int limit, String unit, [int credits = 0]) {
  final head = used == null ? '— / $limit$unit' : '$used / $limit$unit';
  return credits > 0 ? '$head +$credits' : head;
}

/// 한도 아래 한 줄. 돌아오는 때(한국 밖에서만)와 구독 권유(무료 단계에서만)를
/// 잇는다. 둘 다 없으면 빈 글이고, 그때는 줄을 두지 않는다.
String assistUsageHintLine(Duration localOffset,
        {required bool free, bool use24 = false}) =>
    [
      assistUsageResetHintFor(localOffset, use24: use24),
      if (free) assistQuotaUpsellText,
    ].where((part) => part.isNotEmpty).join(' ');

/// 폰의 시간대([localOffset], UTC와의 차이)에 맞춘 안내.
///
/// 한도는 한국 자정에 돌아온다(서버가 한국 날짜로 센다). 한국에 있으면 그냥
/// '날마다'지만, 다른 나라에서는 자정이 아닌 때에 바뀐다 - 로스앤젤레스면 아침
/// 7시다. 앱 어디에도 그 말이 없어 밤 12시가 지나도 그대로인 까닭을 알 길이
/// 없었다(손님 눈 목록 9 '추', 12-24). 그곳 시각으로 언제인지 적는다.
///
/// 한국에서는 빈 글이다.
String assistUsageResetHintFor(Duration localOffset, {bool use24 = false}) {
  final minutes = kstMidnightAsLocalMinutes(localOffset);
  // 한국에서는 적지 않는다. 칸 이름이 '오늘 쓴 자동 채우기'라 날마다
  // 돌아오는 것은 이미 읽힌다(군더더기 덜기, 12-28).
  if (minutes == 0) return '';
  final hour = minutes ~/ 60;
  final minute = minutes % 60;
  final String when;
  if (use24) {
    // 폰을 24시간제로 쓰면 오전·오후 없이 적는다('15시', '20시 30분').
    when = '$hour시${minute > 0 ? ' $minute분' : ''}';
  } else if (hour == 12 && minute == 0) {
    when = '정오';
  } else {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    when = '${hour < 12 ? '오전' : '오후'} $h12시${minute > 0 ? ' $minute분' : ''}';
  }
  return '한도는 매일 $when에 새로 채워져요.';
}

class AssistUsageSection extends StatefulWidget {
  const AssistUsageSection({super.key, this.assist, this.credits});

  /// 테스트에서 끼워 넣는다. 비우면 서버를 부른다.
  final SentenceAssist? assist;

  /// 패롯으로 예문 몫을 사는 길. 테스트에서 끼워 넣는다.
  final ExampleCreditsService? credits;

  @override
  State<AssistUsageSection> createState() => _AssistUsageSectionState();
}

class _AssistUsageSectionState extends State<AssistUsageSection>
    with NewDayOnResume {
  late final SentenceAssist _assist = widget.assist ??
      // 앱에 하나 있는 것을 받는다(5차 564). 없는 곳(테스트)에서는 새로 만든다.
      context.read<CloudSentenceAssist?>() ??
      CloudSentenceAssist();
  late final ExampleCreditsService _credits =
      widget.credits ?? ExampleCreditsService();
  bool _loading = true;

  /// 지금 사는 중인 쪽. null이면 아무것도 안 산다. true는 뜻·발음, false는
  /// 예문으로, _buy의 `assist`와 같은 값이다.
  ///
  /// 전에는 그냥 bool이라 **두 단추가 함께 돌았다**(5차). 한쪽만 눌렀는데
  /// 둘 다 빙글빙글 도니 두 묶음(패롯 6개)이 나간 것처럼 보였다. 이 카드는
  /// 무엇을 얼마 받았는지 말해 주는 자리라 그 사이에 틀린 말을 하면 안 된다.
  bool? _buyingKind;

  bool get _buying => _buyingKind != null;

  /// 아직 끝나지 않은 구매의 요청 id(5차 534). 예문·뜻발음 따로 센다.
  ///
  /// 응답이 늦어 타임아웃이 나도 **서버는 끝냈을 수 있다**. 기기에서 실제로
  /// 그랬다 - 패롯 3개가 깎였는데 화면은 '사지 못했어요'였다. 다시 누를 때
  /// 새 id를 만들면 두 번 깎인다. 성공할 때까지 같은 id를 들고 있는다.
  final Map<bool, String> _pendingBuyIds = {};

  /// 패롯으로 한 묶음 산다. 끝나면 성공이든 아니든 남은 수를 다시 읽는다.
  Future<void> _buy({bool assist = false}) async {
    if (_buying) return;
    setState(() => _buyingKind = assist);
    final requestId =
        _pendingBuyIds[assist] ??= ExampleCreditsService.newRequestId();
    try {
      final result = await _credits.buy(requestId: requestId, assist: assist);
      // 서버가 받아들였다. 같은 id를 다시 쓸 일은 없다.
      _pendingBuyIds.remove(assist);
      if (!mounted) return;
      // bought가 0이면 아까 타임아웃 난 그 요청이 이미 반영된 것이다.
      if (result.bought <= 0) {
        showToast(exampleCreditAlreadyMessage);
      } else {
        // 산 몫도 광고 패롯·복습 크래커와 같은 덮개로 띄운다(5차, 사용자
        // 요청). 글 한 줄은 패롯을 내고 받은 것치고 눈에 안 띄었다.
        await showAssistCelebration(
          context,
          amount: result.bought,
          kind: assist ? AssistKind.meaning : AssistKind.example,
        );
      }
    } on ExampleCreditsFailed catch (e) {
      if (mounted) showToast(e.message);
    } finally {
      // 갔는지 모르는 채로 끝났어도 서버 값을 다시 읽어 화면을 맞춘다.
      // 전에는 실패 경로에서 안 읽어서, 몫은 들어왔는데 화면에 안 보였다.
      //
      // 몫을 사는 것은 다른 함수라 받아 둔 숫자가 그대로다. 버리고 물어야
      // 새 몫이 보인다(5차 564).
      final assist = _assist;
      if (assist is CloudSentenceAssist) assist.invalidateUsage();
      await _load();
      if (mounted) setState(() => _buyingKind = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 횟수는 한국 자정에 돌아온다. 켜 둔 채 그때가 지나면 새 횟수를 묻는다.
  @override
  Duration get dayOffset => kstOffset;

  @override
  void onNewDay(DateTime before) => _load();

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    await _assist.refreshUsage();
    if (mounted) setState(() => _loading = false);
  }

  /// 오늘 쓴 수. 서버가 한도와 남은 수를 둘 다 줬을 때만 셀 수 있다.
  ///
  /// 남은 수에는 사 둔 몫이 더해져 온다. 그대로 빼면 음수가 나온다 -
  /// 기기에서 '예문 생성 -5 / 10개'가 떴다(5차 535). 사 둔 몫을 먼저 뺀다.
  int? _used(int? limit, int? remaining, int credits) => assistUsedToday(
        limit: limit,
        remaining: remaining,
        credits: credits,
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tier = context.watch<SubscriptionProvider>().tier;

    // 서버가 준 한도를 먼저 쓴다. 없으면 이 단계의 기본값을 적는다 —
    // 숫자가 아예 없는 것보다 낫고, 서버가 설정으로 바꿨으면 그 값이 이긴다.
    final basicsLimit = _assist.dailyLimit ?? dailyAssistFor(tier);
    final examplesLimit = _assist.exampleDailyLimit ?? dailyExamplesFor(tier);
    final basicsUsed = _used(
        _assist.dailyLimit, _assist.remainingToday, _assist.assistCredits ?? 0);
    final examplesUsed = _used(_assist.exampleDailyLimit,
        _assist.examplesRemainingToday, _assist.exampleCredits ?? 0);
    final unknown = !_loading && basicsUsed == null && examplesUsed == null;
    final credits = _assist.exampleCredits ?? 0;
    final assistCredits = _assist.assistCredits ?? 0;
    final parrots = context.watch<UserProvider>().currentUser?.spendableParrots;
    final cantBuy = exampleCreditBlocked(parrots: parrots);
    final cantBuyAssist = assistCreditBlocked(parrots: parrots);

    return Container(
      key: const ValueKey('assist-usage-section'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        // 카드 표준 라운딩(AppRadius.card)에 맞춘다. lg(16)는 지갑 카드처럼
        // 큰 덩이에 쓰고, 그 아래 딸린 이 카드는 한 단계 작게 둔다(5차 533).
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                // labelLarge는 버튼 글자용이라 색이 onPrimary(흰색)다
                // (app_texts_theme.dart:110). 그대로 쓰면 밝은 바탕에서
                // 글자가 사라진다 - 기기에서 제목이 안 보였다(5차 533).
                // 캘린더의 _MeterRow가 같은 데 걸려 색을 적어 두고 있다.
                child: Text(assistUsageSectionTitle,
                    style: context.texts.labelLarge.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    )),
              ),
              if (_loading)
                SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: cs.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _UsageRow(
            kind: AssistKind.meaning,
            label: assistUsageBasicsLabel,
            value:
                assistUsageCount(basicsUsed, basicsLimit, '번', assistCredits),
            // 사 둔 몫이 남아 있으면 다 쓴 것이 아니다(5차). 그냥
            // used >= limit으로 보면 '3 / 3번 +5'가 빨갛게 떠서, 바로 아래
            // 단추로 산 몫 5번이 못 쓰는 것처럼 보였다. 문장 추가·단어 쪽은
            // 처음부터 assistExhausted를 썼으므로 같은 상태를 두 화면이
            // 다르게 말했다.
            exhausted: assistExhausted(
                used: basicsUsed, limit: basicsLimit, credits: assistCredits),
            rowKey: const ValueKey('assist-usage-basics'),
          ),
          const SizedBox(height: 6),
          _UsageRow(
            kind: AssistKind.example,
            label: assistUsageExamplesLabel,
            // 단위는 '번'으로 맞춘다(5차 562, 사용자 요청).
            value: assistUsageCount(examplesUsed, examplesLimit, '번', credits),
            exhausted: assistExhausted(
                used: examplesUsed, limit: examplesLimit, credits: credits),
            rowKey: const ValueKey('assist-usage-examples'),
          ),
          const SizedBox(height: 10),
          if (unknown)
            // 못 읽었을 때 숫자만 '—'로 남겨 두면 고장으로 보인다.
            // 문장 추가 화면과 같은 말로, 눌러서 다시 물어볼 수 있게 한다.
            Semantics(
                button: true,
                child: InkWell(
                  key: const ValueKey('assist-usage-retry'),
                  onTap: _load,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(assistUsageUnknownLabel,
                        style: context.texts.bodySmall
                            .copyWith(color: cs.onSurfaceVariant)),
                  ),
                ))
          else ...[
            // 적을 것이 없으면(한국에서 구독 중) 줄을 두지 않는다.
            if (assistUsageHintLine(DateTime.now().timeZoneOffset,
                    free: tier == SubscriptionTier.free,
                    use24: MediaQuery.alwaysUse24HourFormatOf(context))
                .isNotEmpty)
              Text(
                assistUsageHintLine(DateTime.now().timeZoneOffset,
                    free: tier == SubscriptionTier.free,
                    use24: MediaQuery.alwaysUse24HourFormatOf(context)),
                key: const ValueKey('assist-usage-hint'),
                style: context.texts.bodySmall
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            // 두 단추를 가로로 나란히 둔다(사용자 요청, 5차 536). 값은 패롯
            // 그림과 수로 단추 안에 둔다. 아래 줄에 따로 적었을 때는 '+5'만 보고
            // 누르면 묻지도 않고 패롯이 나갔다(12-29).
            // 살 수 없으면 까닭을 단추 아래에 적는다. 눌리는데 아무 일도
            // 없는 단추를 오늘만 세 번 고쳤다(519·525·526).
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('assist-usage-buy-assist'),
                    style: _buyButtonStyle(context, cs),
                    onPressed: _buying || cantBuyAssist != null
                        ? null
                        : () => _buy(assist: true),
                    child: _buyingKind == true
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : _buyLabel(AssistKind.meaning, assistCreditBuyLabel(1),
                            cost: assistCreditCost(1),
                            semantics: assistCreditBuySemantics(1)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('assist-usage-buy'),
                    style: _buyButtonStyle(context, cs),
                    onPressed: _buying || cantBuy != null ? null : () => _buy(),
                    child: _buyingKind == false
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : _buyLabel(
                            AssistKind.example, exampleCreditBuyLabel(1),
                            cost: exampleCreditCost(1),
                            semantics: exampleCreditBuySemantics(1)),
                  ),
                ),
              ],
            ),
            if (cantBuy != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(cantBuy,
                    key: const ValueKey('assist-usage-buy-blocked'),
                    style: context.texts.bodySmall
                        .copyWith(color: cs.onSurfaceVariant)),
              ),
          ],
        ],
      ),
    );
  }
}

/// 사기 단추 모양. 기본 단추는 AppRadius.button(= full)이라 알약 모양이다.
/// 흰 바탕에 각을 줄여 둔다(사용자 요청). 지갑 카드의 단추와 같은 결이되
/// 라운딩만 한 단계 작다.
ButtonStyle _buyButtonStyle(BuildContext context, ColorScheme cs) =>
    FilledButton.styleFrom(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      disabledBackgroundColor: cs.surface.withValues(alpha: 0.6),
      disabledForegroundColor: cs.onSurfaceVariant,
      elevation: 0,
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      textStyle: context.texts.labelLarge.copyWith(fontWeight: FontWeight.w700),
    );

/// 사기 단추 속: 무엇이 몇 번 느는지, 패롯이 몇 개 드는지.
Widget _buyLabel(AssistKind kind, String text,
        {required int cost, required String semantics}) =>
    Semantics(
      label: semantics,
      // 글은 '+5'뿐이라 눈으로는 옆 그림이 무엇인지 말해 주지만,
      // 읽어 주는 쪽에는 그 그림이 없다(5차 567).
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AssistIcon(kind, size: 16),
            const SizedBox(width: 6),
            Text(text),
            const SizedBox(width: 16),
            CurrencyAmount(Currency.parrot, cost, iconSize: 16),
          ],
        ),
      ),
    );

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.kind,
    required this.label,
    required this.value,
    required this.exhausted,
    required this.rowKey,
  });

  final AssistKind kind;
  final String label;
  final String value;
  final bool exhausted;
  final Key rowKey;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      key: rowKey,
      children: [
        // 패롯·크래커 줄과 같은 결로, 무엇의 한도인지 그림으로 먼저 보인다.
        AssistIcon(kind, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label,
              style: context.texts.bodyMedium
                  .copyWith(color: cs.onSurfaceVariant)),
        ),
        Text(
          value,
          style: context.texts.bodyMedium.copyWith(
            fontWeight: FontWeight.w700,
            // 다 쓴 줄만 빨갛게. 문장 추가 화면과 같은 규칙이다(5차 475).
            color: exhausted ? cs.error : cs.onSurface,
          ),
        ),
      ],
    );
  }
}
