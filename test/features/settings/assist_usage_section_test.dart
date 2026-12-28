// 더보기 지갑 아래의 '오늘 쓴 자동 채우기'(사용자 요청).
//
// 패롯·크래커는 잔액을 볼 수 있는데 하루 한도는 볼 곳이 없었다. 단어나
// 문장 창을 열어야만 '오늘 2/3회 사용'이 보였고, 다 쓴 뒤에야 알게 됐다.
//
// 뜻·발음과 예문은 서로 다른 축이라 나눠 적는다.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/example_credits.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:parrokit/features/settings/more/presentation/sections/assist_usage_section.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_quota.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/subscription/presentation/providers/subscription_provider.dart';
import 'package:parrokit/features/settings/subscription/presentation/subscription_texts.dart';

class _FakeAssist implements SentenceAssist {
  _FakeAssist({
    this.remainingToday,
    this.dailyLimit,
    this.examplesRemainingToday,
    this.exampleDailyLimit,
  });

  @override
  int? remainingToday;
  @override
  int? dailyLimit;
  @override
  int? examplesRemainingToday;
  @override
  int? exampleDailyLimit;
  @override
  int? get maxExamplesPerWord => 3;

  @override
  int? exampleCredits;

  @override
  int? assistCredits;

  int refreshCalls = 0;

  @override
  Future<void> refreshUsage() async {
    refreshCalls++;
  }

  @override
  Future<SentenceSuggestion> suggest(
          {required String language, required String text}) async =>
      const SentenceSuggestion();
  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async =>
      const SentenceComplete();

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async =>
      const WordSuggestion();
}

class _FakeSubscription extends ChangeNotifier implements SubscriptionProvider {
  _FakeSubscription(this._tier);
  final SubscriptionTier _tier;

  @override
  SubscriptionTier get tier => _tier;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUser extends ChangeNotifier implements UserProvider {
  _FakeUser(this.parrots);
  final int parrots;

  @override
  AppUser? get currentUser => AppUser(id: 'uid-1', parrots: parrots);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 첫 호출은 늦게 간 척(타임아웃), 두 번째는 받아들인 척 한다.
class _FakeCredits implements ExampleCreditsService {
  _FakeCredits({this.failFirst = false});

  final bool failFirst;
  final seenIds = <String>[];

  @override
  Future<ExampleCreditsResult> buy({
    int packs = 1,
    String? requestId,
    bool assist = false,
  }) async {
    seenIds.add(requestId ?? '(없음)');
    if (failFirst && seenIds.length == 1) {
      throw const ExampleCreditsFailed(exampleCreditSlowMessage);
    }
    return const ExampleCreditsResult(credits: 10, bought: 10, spent: 3);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 끝나지 않는 구매. 사는 동안의 화면을 본다.
class _SlowCredits implements ExampleCreditsService {
  final gate = Completer<void>();
  final seen = <bool>[];

  @override
  Future<ExampleCreditsResult> buy({
    int packs = 1,
    String? requestId,
    bool assist = false,
  }) async {
    seen.add(assist);
    await gate.future;
    throw const ExampleCreditsFailed('그만');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  SentenceAssist assist, {
  SubscriptionTier tier = SubscriptionTier.free,
  int parrots = 10,
  ExampleCreditsService? credits,
}) async {
  final cs = ColorScheme.fromSeed(seedColor: Colors.blue);
  await tester.pumpWidget(MaterialApp(
    theme:
        ThemeData(colorScheme: cs, textTheme: appTextTheme(cs, isDark: false)),
    home: MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionProvider>.value(
            value: _FakeSubscription(tier)),
        ChangeNotifierProvider<UserProvider>.value(value: _FakeUser(parrots)),
      ],
      child:
          Scaffold(body: AssistUsageSection(assist: assist, credits: credits)),
    ),
  ));
  await tester.pumpAndSettle();
}

Color? _rowColor(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Text),
    ))
    .last
    .style
    ?.color;

String _rowValue(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Text),
    ))
    .last
    .data!;

void main() {
  group('숫자 적기', () {
    test('서버 값이 없으면 쓴 수를 모른다고 적는다', () {
      expect(assistUsageCount(null, 3, '번'), '— / 3번');
    });

    test('서버 값이 있으면 쓴 수와 한도를 적는다', () {
      expect(assistUsageCount(2, 3, '번'), '2 / 3번');
      expect(assistUsageCount(0, 500, '개'), '0 / 500개');
    });

    test('사 둔 몫은 같은 줄에 붙인다', () {
      expect(assistUsageCount(2, 3, '번', 10), '2 / 3번 +10');
      expect(assistUsageCount(null, 10, '개', 20), '— / 10개 +20');
      expect(assistUsageCount(2, 3, '번', 0), '2 / 3번');
    });
  });

  group('화면', () {
    testWidgets('두 한도를 따로 적는다', (tester) async {
      final assist = _FakeAssist(
        dailyLimit: 3,
        remainingToday: 1,
        exampleDailyLimit: 5,
        examplesRemainingToday: 5,
      );
      await _pump(tester, assist);

      expect(assist.refreshCalls, 1, reason: '열 때 한 번 물어본다');
      expect(find.text(assistUsageBasicsLabel), findsOneWidget);
      expect(find.text(assistUsageExamplesLabel), findsOneWidget);
      expect(_rowValue(tester, 'assist-usage-basics'), '2 / 3번');
      // 단위는 '번'으로 맞췄다(5차 562, 사용자 요청).
      expect(_rowValue(tester, 'assist-usage-examples'), '0 / 5번');
    });

    // 밤에 다 쓰고 더보기를 켜 둔 사람은 한국 자정이 지나도 '3 / 3번'을 봤다
    // (손님 눈 목록 31 '르2', 12-26).
    testWidgets('켜 둔 채 한국 자정이 지나면 횟수를 다시 묻는다', (tester) async {
      var now = DateTime.utc(2026, 12, 26, 14, 58); // 한국 23시 58분
      newDayClock = () => now;
      addTearDown(() => newDayClock = DateTime.now);
      final assist = _FakeAssist(dailyLimit: 3, remainingToday: 0);
      await _pump(tester, assist);
      expect(_rowValue(tester, 'assist-usage-basics'), '3 / 3번');

      assist.remainingToday = 3;
      now = now.add(const Duration(minutes: 3));
      await tester.pump(const Duration(minutes: 3));
      await tester.pumpAndSettle();
      expect(assist.refreshCalls, 2);
      expect(_rowValue(tester, 'assist-usage-basics'), '0 / 3번');
    });

    testWidgets('하루치를 다 써도 사 둔 몫이 남았으면 빨갛게 적지 않는다', (tester) async {
      // 사 둔 몫은 하루 한도가 바닥난 뒤부터 깎인다. 그대로 쓸 수 있는데
      // 숫자가 빨가면 다 쓴 줄 안다 - 바로 아래 '+5' 단추로 방금 산 몫이다.
      final assist = _FakeAssist(
        dailyLimit: 3,
        remainingToday: 5, // 하루치 0 + 사 둔 몫 5
        exampleDailyLimit: 10,
        examplesRemainingToday: 20,
      )
        ..assistCredits = 5
        ..exampleCredits = 20;
      await _pump(tester, assist);

      expect(_rowValue(tester, 'assist-usage-basics'), '3 / 3번 +5');
      expect(_rowValue(tester, 'assist-usage-examples'), '10 / 10번 +20');

      final cs = ColorScheme.fromSeed(seedColor: Colors.blue);
      expect(_rowColor(tester, 'assist-usage-basics'), isNot(cs.error));
      expect(_rowColor(tester, 'assist-usage-examples'), isNot(cs.error));
    });

    testWidgets('사 둔 몫도 없이 다 쓰면 빨갛게 적는다', (tester) async {
      final assist = _FakeAssist(
        dailyLimit: 3,
        remainingToday: 0,
        exampleDailyLimit: 10,
        examplesRemainingToday: 0,
      );
      await _pump(tester, assist);

      final cs = ColorScheme.fromSeed(seedColor: Colors.blue);
      expect(_rowValue(tester, 'assist-usage-basics'), '3 / 3번');
      expect(_rowColor(tester, 'assist-usage-basics'), cs.error);
      expect(_rowColor(tester, 'assist-usage-examples'), cs.error);
    });

    testWidgets('서버가 한도를 안 주면 단계 기본값으로 적는다', (tester) async {
      await _pump(tester, _FakeAssist(), tier: SubscriptionTier.pro);

      // 프로는 뜻·발음 60번, 예문 200개.
      expect(_rowValue(tester, 'assist-usage-basics'),
          '— / ${dailyAssistFor(SubscriptionTier.pro)}번');
      expect(_rowValue(tester, 'assist-usage-examples'),
          '— / ${dailyExamplesFor(SubscriptionTier.pro)}번');
    });

    testWidgets('못 읽으면 다시 물어볼 수 있게 한다', (tester) async {
      final assist = _FakeAssist();
      await _pump(tester, assist);

      expect(find.text(assistUsageUnknownLabel), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('assist-usage-retry')));
      await tester.pumpAndSettle();
      expect(assist.refreshCalls, 2);
    });

    testWidgets('읽었으면 안내만 적고 다시 묻기는 숨긴다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 15,
          remainingToday: 15,
          exampleDailyLimit: 30,
          examplesRemainingToday: 30,
        ),
        tier: SubscriptionTier.light,
      );

      expect(find.byKey(const ValueKey('assist-usage-retry')), findsNothing);
      // 구독 중이면 권유가 없다. 돌아오는 때는 한국 밖에서만 적으므로, 한국에서는
      // 줄이 통째로 없다(군더더기 덜기, 12-28).
      expect(
          find.byKey(const ValueKey('assist-usage-hint')),
          assistUsageHintLine(DateTime.now().timeZoneOffset, free: false)
                  .isEmpty
              ? findsNothing
              : findsOneWidget);
    });

    // 다시 묻기는 둘 다 못 읽었을 때만 둔다. 한쪽이라도 읽었으면 그 숫자가
    // 보이니 고장으로 보이지 않는다. `basicsUsed == null && examplesUsed ==
    // null`의 뒤 `&&`를 `||`로 바꿔도 통과했다(정리 잡 반복 679) - 그러면 예문만
    // 모를 때도 '못 불러왔어요'가 붙는다.
    testWidgets('한쪽만 읽었으면 다시 묻기를 두지 않는다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(dailyLimit: 15, remainingToday: 10),
        tier: SubscriptionTier.light,
      );

      expect(find.byKey(const ValueKey('assist-usage-retry')), findsNothing);
    });

    testWidgets('무료 단계에는 구독 권유를 덧붙인다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 0,
          exampleDailyLimit: 5,
          examplesRemainingToday: 0,
        ),
      );

      final hint = tester
          .widget<Text>(find.byKey(const ValueKey('assist-usage-hint')))
          .data!;
      // 테스트를 돌리는 컴퓨터의 시간대에 맞는 말이 나온다(한국이면 없다).
      expect(hint,
          contains(assistUsageResetHintFor(DateTime.now().timeZoneOffset)));
      expect(hint, contains('구독하면'));
      expect(hint, hint.trim(), reason: '앞뒤에 빈칸이 남지 않는다');
    });
  });

  // 한도는 한국 자정에 돌아오는데 앱에 그 말이 없었다. 다른 나라에서는 밤 12시가
  // 지나도 그대로라 까닭을 알 길이 없었다(손님 눈 목록 9 '추', 12-24).
  group('한도가 돌아오는 때', () {
    // 전에는 '한도는 날마다 새로 채워져요.'라고 적었다. 칸 이름이 '오늘 쓴 자동
    // 채우기'라 이미 읽히는 말이어서 뺐다(군더더기 덜기, 12-28).
    test('한국에서는 적지 않는다', () {
      expect(assistUsageResetHintFor(const Duration(hours: 9)), isEmpty);
      expect(assistUsageResetHintFor(const Duration(hours: 9), use24: true),
          isEmpty);
    });

    test('한 줄은 돌아오는 때와 구독 권유 가운데 있는 것만 잇는다', () {
      const korea = Duration(hours: 9);
      const london = Duration.zero;
      expect(assistUsageHintLine(korea, free: false), isEmpty);
      expect(assistUsageHintLine(korea, free: true), assistQuotaUpsellText);
      expect(
          assistUsageHintLine(london, free: false), '한도는 매일 오후 3시에 새로 채워져요.');
      expect(assistUsageHintLine(london, free: true),
          '한도는 매일 오후 3시에 새로 채워져요. $assistQuotaUpsellText');
    });

    test('다른 나라에서는 그곳 시각으로 언제인지 적는다', () {
      expect(assistUsageResetHintFor(const Duration(hours: -8)),
          '한도는 매일 오전 7시에 새로 채워져요.'); // 로스앤젤레스(겨울)
      expect(assistUsageResetHintFor(Duration.zero),
          '한도는 매일 오후 3시에 새로 채워져요.'); // 런던(겨울)
      expect(assistUsageResetHintFor(const Duration(hours: 5, minutes: 30)),
          '한도는 매일 오후 8시 30분에 새로 채워져요.'); // 인도
      expect(assistUsageResetHintFor(const Duration(hours: 13)),
          '한도는 매일 오전 4시에 새로 채워져요.'); // 뉴질랜드(여름)
      expect(assistUsageResetHintFor(const Duration(hours: -3)),
          '한도는 매일 정오에 새로 채워져요.'); // 상파울루
      expect(assistUsageResetHintFor(const Duration(hours: 9, minutes: 30)),
          '한도는 매일 오전 12시 30분에 새로 채워져요.'); // 애들레이드
    });

    // 폰을 24시간제로 쓰면 오전·오후 없이 적는다(손님 눈 목록 10 '느', 12-24).
    test('24시간제 폰에서는 오전·오후 없이 적는다', () {
      String at(Duration offset) =>
          assistUsageResetHintFor(offset, use24: true);
      expect(at(const Duration(hours: -8)), '한도는 매일 7시에 새로 채워져요.');
      expect(at(Duration.zero), '한도는 매일 15시에 새로 채워져요.');
      expect(at(const Duration(hours: 5, minutes: 30)),
          '한도는 매일 20시 30분에 새로 채워져요.');
      expect(at(const Duration(hours: -3)), '한도는 매일 12시에 새로 채워져요.');
      expect(
          at(const Duration(hours: 9, minutes: 30)), '한도는 매일 0시 30분에 새로 채워져요.');
      // 한국에서는 적지 않는다.
      expect(at(const Duration(hours: 9)), isEmpty);
    });
  });

  // 사 둔 몫을 줄 하나로 따로 뒀더니 같은 한도가 두 줄로 쪼개져 읽기
  // 어려웠다(사용자 지적). 같은 줄에 '+K'로 붙인다(5차 535).
  group('사 둔 몫', () {
    testWidgets('있으면 같은 줄에 덧붙인다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 13,
          exampleDailyLimit: 10,
          examplesRemainingToday: 25,
        )
          ..exampleCredits = 20
          ..assistCredits = 10,
      );

      // 하루 3번 중 0번 썼고 사 둔 10번이 더 있다.
      expect(_rowValue(tester, 'assist-usage-basics'), '0 / 3번 +10');
      // 하루 10개 중 5개 썼고 사 둔 20개가 더 있다.
      expect(_rowValue(tester, 'assist-usage-examples'), '5 / 10번 +20');
      expect(find.byKey(const ValueKey('assist-usage-credits')), findsNothing);
    });

    testWidgets('없으면 덧붙이지 않는다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        )
          ..exampleCredits = 0
          ..assistCredits = 0,
      );

      expect(_rowValue(tester, 'assist-usage-examples'), '0 / 10번');
    });

    // 남은 수에 사 둔 몫이 더해져 오는데 그대로 빼서 '-5 / 10개'가 떴다.
    testWidgets('쓴 수가 음수로 내려가지 않는다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 15,
        )..exampleCredits = 10,
      );

      expect(_rowValue(tester, 'assist-usage-examples'), '5 / 10번 +10');
    });
  });

  group('사기 단추', () {
    testWidgets('패롯이 넉넉하면 눌린다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        ),
        parrots: 10,
      );

      final button = tester
          .widget<FilledButton>(find.byKey(const ValueKey('assist-usage-buy')));
      expect(button.onPressed, isNotNull);
      expect(
          find.byKey(const ValueKey('assist-usage-buy-blocked')), findsNothing);
    });

    testWidgets('패롯이 모자라면 막고 까닭을 단추 아래에 적는다', (tester) async {
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        ),
        parrots: 1,
      );

      final button = tester
          .widget<FilledButton>(find.byKey(const ValueKey('assist-usage-buy')));
      expect(button.onPressed, isNull);
      final why = tester
          .widget<Text>(find.byKey(const ValueKey('assist-usage-buy-blocked')))
          .data!;
      expect(why, contains('2개 모자라요'));
    });
  });

  // 응답이 늦어 타임아웃이 나도 서버는 끝냈을 수 있다. 기기에서 그랬다 -
  // 패롯 3개가 깎였는데 화면은 '사지 못했어요'였다(5차 534). 다시 누를 때
  // 새 id를 만들면 두 번 깎인다.
  group('늦게 간 구매', () {
    testWidgets('다시 눌러도 같은 요청 id를 쓴다', (tester) async {
      final credits = _FakeCredits(failFirst: true);
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        ),
        credits: credits,
      );

      await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
      await tester.pumpAndSettle();

      expect(credits.seenIds.length, 2);
      expect(credits.seenIds.first, credits.seenIds.last,
          reason: '두 번째 시도가 새 id를 만들면 두 번 깎인다');
    });

    testWidgets('받아들여지면 그 id는 버린다', (tester) async {
      final credits = _FakeCredits();
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        ),
        credits: credits,
      );

      await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
      await tester.pumpAndSettle();

      expect(credits.seenIds.length, 2);
      expect(credits.seenIds.first == credits.seenIds.last, isFalse,
          reason: '끝난 구매와 새 구매가 같은 id를 쓰면 두 번째가 무시된다');
    });

    testWidgets('늦게 끝나도 남은 수를 다시 읽는다', (tester) async {
      final assist = _FakeAssist(
        dailyLimit: 3,
        remainingToday: 3,
        exampleDailyLimit: 10,
        examplesRemainingToday: 10,
      );
      await _pump(tester, assist, credits: _FakeCredits(failFirst: true));
      final before = assist.refreshCalls;

      await tester.tap(find.byKey(const ValueKey('assist-usage-buy')));
      await tester.pumpAndSettle();

      expect(assist.refreshCalls, before + 1, reason: '안 읽으면 들어온 몫이 화면에 안 보인다');
    });
  });

  // '+5'만 적힌 단추를 누르면 묻지 않고 패롯 3개가 나갔다. 값은 아래 줄에
  // 따로 있었다(12-29). 좁은 폰에서 글씨를 키워도 단추 안에 다 들어와야 한다.
  testWidgets('사기 단추 안에 드는 패롯 수가 적혀 있다', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
        tester,
        _FakeAssist(
            dailyLimit: 3,
            remainingToday: 3,
            exampleDailyLimit: 10,
            examplesRemainingToday: 10),
        parrots: 10);
    for (final (key, cost) in [
      ('assist-usage-buy-assist', assistCreditCost(1)),
      ('assist-usage-buy', exampleCreditCost(1)),
    ]) {
      final button = find.byKey(ValueKey(key));
      final price =
          find.descendant(of: button, matching: find.byType(CurrencyAmount));
      expect(tester.widget<CurrencyAmount>(price).currency, Currency.parrot);
      expect(tester.widget<CurrencyAmount>(price).amount, cost);
      expect(tester.getRect(button).contains(tester.getRect(price).topRight),
          isTrue);
    }
    expect(tester.takeException(), isNull);
  });

  // 한쪽만 눌렀는데 두 단추가 함께 돌았다(5차). 둘 다 빙글빙글 도니 두
  // 묶음(패롯 6개)이 나간 것처럼 보인다. 무엇을 얼마 받았는지 말해 주는
  // 카드라 사는 동안에도 틀린 말을 하면 안 된다.
  group('사는 동안', () {
    Future<_SlowCredits> start(WidgetTester tester, String key) async {
      final credits = _SlowCredits();
      await _pump(
        tester,
        _FakeAssist(
          dailyLimit: 3,
          remainingToday: 3,
          exampleDailyLimit: 10,
          examplesRemainingToday: 10,
        ),
        parrots: 10,
        credits: credits,
      );
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
      return credits;
    }

    Finder spinnerIn(String key) => find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(CircularProgressIndicator),
        );

    testWidgets('예문을 누르면 예문 단추만 돈다', (tester) async {
      final credits = await start(tester, 'assist-usage-buy');

      expect(credits.seen, [false], reason: '예문 쪽으로 간다');
      expect(spinnerIn('assist-usage-buy'), findsOneWidget);
      expect(spinnerIn('assist-usage-buy-assist'), findsNothing);
      // 그래도 둘 다 눌리지는 않는다. 한 번에 하나만 산다.
      expect(
          tester
              .widget<FilledButton>(
                  find.byKey(const ValueKey('assist-usage-buy-assist')))
              .onPressed,
          isNull);

      credits.gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('뜻·발음을 누르면 뜻·발음 단추만 돈다', (tester) async {
      final credits = await start(tester, 'assist-usage-buy-assist');

      expect(credits.seen, [true], reason: '뜻·발음 쪽으로 간다');
      expect(spinnerIn('assist-usage-buy-assist'), findsOneWidget);
      expect(spinnerIn('assist-usage-buy'), findsNothing);

      credits.gate.complete();
      await tester.pumpAndSettle();
    });
  });
}
