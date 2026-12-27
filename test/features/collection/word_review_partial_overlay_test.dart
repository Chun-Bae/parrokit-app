// 단어 복습을 끝내지 않고 닫으면 푼 문제 수를 크래커 덮개와 같은 꼴로
// 띄운다(사용자 요청 2026-12-08). 전에는 토스트 한 줄이었다.
//
// 실행: flutter test test/features/collection/word_review_partial_overlay_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, String word) =>
    MyWord(id: id, language: '영어', word: word, meaning: '뜻 $word');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, List<MyWord> words) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordReview(context,
                accountId: 'guest',
                due: DueWords(words: words, reviews: const {})),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> answerKnown(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
  }

  String? celebrationText(WidgetTester tester) {
    final amount = find.byKey(const ValueKey('reward-celebration-amount'));
    if (amount.evaluate().isEmpty) return null;
    return tester.widget<Text>(amount).data;
  }

  testWidgets('하나 풀고 닫으면 푼 수를 덮개로 띄우고 3초 뒤 닫힌다', (tester) async {
    await open(tester, [_word('a', 'subtle'), _word('b', 'vivid')]);
    await answerKnown(tester);
    await tester.tap(find.byKey(const ValueKey('close-word-review')));
    await tester.pumpAndSettle();

    expect(celebrationText(tester), '1문제 풀었어요');
    expect(
        tester
            .widget<Text>(
                find.byKey(const ValueKey('reward-celebration-title')))
            .data,
        '수고했어요!');

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reward-celebration')), findsNothing);
  });

  testWidgets('하나도 안 풀고 닫으면 띄우지 않는다', (tester) async {
    await open(tester, [_word('a', 'subtle'), _word('b', 'vivid')]);
    await tester.tap(find.byKey(const ValueKey('close-word-review')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reward-celebration')), findsNothing);
  });

  testWidgets('다 풀고 닫으면 마친 화면이 셈을 보여 줬으니 띄우지 않는다', (tester) async {
    await open(tester, [_word('a', 'subtle')]);
    await answerKnown(tester);
    await tester.tap(find.byKey(const ValueKey('close-word-review')));
    await tester.pumpAndSettle();

    expect(celebrationText(tester), isNull);
  });

  // 크래커 덮개는 오늘 볼 단어를 다 마쳤을 때만, 받아 온 크래커가 다 들어온
  // 뒤에 한 번 띄운다(사용자 요청 2026-12-08).
  group('크래커 덮개', () {
    Future<void> openWith(WidgetTester tester, List<MyWord> words,
        Future<RewardGrant> Function(BuildContext, String) grant) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                builder: (_) => WordReviewSheet(
                    accountId: 'guest', words: words, grantReward: grant),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    Future<void> answer(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(const ValueKey('reveal-word')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    testWidgets("'다시'를 남긴 바퀴 끝엔 안 띄우고, 다 마치면 모은 크래커를 띄운다", (tester) async {
      await openWith(tester, [_word('a', 'subtle'), _word('b', 'vivid')],
          (_, __) async => const RewardGrant(crackers: 5));

      await answer(tester, 'review-again');
      await answer(tester, 'review-known');
      expect(celebrationText(tester), isNull, reason: "'다시' 하나가 남았다");

      await tester.tap(find.byKey(const ValueKey('review-again-round')));
      await tester.pumpAndSettle();
      await answer(tester, 'review-known');

      expect(celebrationText(tester), practiceRewardEarned(15));
    });

    // 사용자 요청(12-28): "복습할때도 알아요 눌러도 경험치 안오르는 거 같음".
    testWidgets("'알아요'·'쉬워요'에는 경험치도 주고 '다시'에는 주지 않는다", (tester) async {
      await openWith(
          tester,
          [_word('a', 'subtle'), _word('b', 'vivid'), _word('c', 'brittle')],
          (_, __) async => const RewardGrant(crackers: 1));

      await answer(tester, 'review-again');
      await answer(tester, 'review-known');
      await answer(tester, 'review-easy');

      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('review-earned-xp')))
              .data,
          xpEarnedText(2 * wordReviewAnswerXp));
      // 오늘 첫 묶음을 끝낸 몫(하루 한 번)도 같이 들어온다.
      expect(
          await loadParrotXp('guest'), 2 * wordReviewAnswerXp + firstWordsXp);
    });

    // 전에는 인터넷이 끊긴 채 마치면 크래커 줄이 그냥 안 보였다(손님 눈 목록
    // 21 '라2', 12-25).
    testWidgets('인터넷이 끊겨 못 받았으면 마친 화면에서 말한다', (tester) async {
      await openWith(tester, [_word('a', 'subtle')],
          (_, __) async => const RewardGrant(crackers: 0, failed: true));
      await answer(tester, 'review-known');

      expect(
          find.text(practiceRewardMissedMessage(some: false)), findsOneWidget);
      expect(celebrationText(tester), isNull);
    });

    testWidgets('일부만 못 받았으면 받은 것과 함께 적는다', (tester) async {
      var calls = 0;
      await openWith(
          tester,
          [_word('a', 'subtle'), _word('b', 'vivid')],
          (_, __) async => calls++ == 0
              ? const RewardGrant(crackers: 5)
              : const RewardGrant(crackers: 0, failed: true));
      await answer(tester, 'review-known');
      await answer(tester, 'review-known');

      expect(
          find.text(practiceRewardMissedMessage(some: true)), findsOneWidget);
      expect(
          find.byKey(const ValueKey('review-earned-crackers')), findsOneWidget);
    });

    testWidgets('오늘 받을 것을 다 받았으면 못 받았다고 하지 않는다', (tester) async {
      var calls = 0;
      await openWith(
          tester,
          [_word('a', 'subtle'), _word('b', 'vivid')],
          (_, __) async => calls++ == 0
              ? const RewardGrant(crackers: 0, cap: RewardCap.day)
              : const RewardGrant(crackers: 0, failed: true));
      await answer(tester, 'review-known');
      await answer(tester, 'review-known');

      expect(
          find.byKey(const ValueKey('review-reward-capped')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-reward-missed')), findsNothing);
    });

    testWidgets('앞 답의 크래커가 늦게 와도 다 들어온 뒤 합해서 띄운다', (tester) async {
      final slow = Completer<RewardGrant>();
      var calls = 0;
      await openWith(
          tester,
          [_word('a', 'subtle'), _word('b', 'vivid')],
          (_, __) => ++calls == 1
              ? slow.future
              : Future.value(const RewardGrant(crackers: 3)));

      await answer(tester, 'review-known');
      await answer(tester, 'review-known');
      expect(celebrationText(tester), isNull, reason: '앞 답을 기다린다');

      slow.complete(const RewardGrant(crackers: 4));
      await tester.pumpAndSettle();
      expect(celebrationText(tester), practiceRewardEarned(7));
    });

    testWidgets('받은 크래커가 없으면 띄우지 않는다', (tester) async {
      await openWith(tester, [_word('a', 'subtle')],
          (_, __) async => const RewardGrant(crackers: 0));
      await answer(tester, 'review-known');
      expect(celebrationText(tester), isNull);
    });
  });
}
