// 단어 탭에서부터 게임을 아무렇게나 눌러 본다(2026-12-11).
//
// `word_game_monkey_test.dart`는 게임 화면 하나씩을 본다. 여기서는 단어 탭 →
// 게임 목록(톱니바퀴의 조건 포함) → 일곱 게임 → 복습 기록 저장까지 이어서
// 본다. 무엇을 어떤 차례로 누르든:
// - 터지지 않는다
// - **게임은 등급을 바꾸지 않는다**(사용자 결정): 단계·간격·쉬움 계수·복습에서
//   고른 답의 횟수·마지막 복습 시각은 그대로다. 기한은 당겨질 수만 있고,
//   게임별 푼 횟수는 늘 수만 있다.
//
// 실행: flutter test test/features/collection/word_game_monkey_flow_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _seeds = 10;
const _steps = 260;

void main() {
  const tts = MethodChannel('flutter_tts');
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tts, (call) async {
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(tts, null));

  Finder key(String k) => find.byKey(ValueKey(k));

  // 누를 수 있는 것들. 게임 밖의 것(단어 지우기, 단어 추가)은 넣지 않는다.
  final keys = [
    'word-game-picker',
    'word-game-settings',
    'word-game-filter-due',
    for (var level = 1; level <= 7; level++) 'word-game-filter-level-$level',
    'word-game-count-5',
    'word-game-count-10',
    'word-game-count-20',
    // 게임을 고르는 줄은 자주 눌리게 두 번씩 넣는다.
    for (final game in WordGame.values) ...[
      'word-game-${game.name}',
      'word-game-${game.name}',
    ],
    for (var i = 0; i < 4; i++) 'word-game-choice-$i',
    for (var i = 0; i < 12; i++) 'word-match-card-$i',
    'word-game-next',
    'word-game-next',
    'word-game-give-up',
    'word-game-hint-button',
    'word-game-say',
    'word-game-retry-wrong',
    'word-game-done',
    'close-word-game',
    'word-game-leave-stay',
    'word-game-leave-confirm',
  ];

  for (var seed = 0; seed < _seeds; seed++) {
    testWidgets('단어 탭에서 게임을 아무렇게나 눌러도 터지지 않고 등급이 그대로다 (씨앗 $seed)',
        (tester) async {
      tester.view.physicalSize = const Size(440, 956);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final rng = Random(seed);
      final now = DateTime.now();

      // 단어 열둘. 예문이 있는 것과 없는 것, 복습한 적이 없는 것, 기한이 남은
      // 것, 기한이 지난 것이 섞여 있다.
      for (var i = 0; i < 12; i++) {
        await MyWordStore.add('guest',
            language: '영어',
            word: 'word$i',
            meaning: i == 5 ? '뜻하나, 뜻둘' : '뜻$i',
            example: i.isEven ? 'This is word$i here.' : '',
            exampleTranslation: i.isEven ? '이것은 $i번이에요.' : '');
      }
      final words = await MyWordStore.load('guest');
      for (final (i, word) in words.indexed) {
        if (i % 4 == 0) continue; // 복습한 적 없음
        final at = i % 4 == 1 ? now.subtract(const Duration(days: 60)) : now;
        for (var n = 0; n < 1 + i % 3; n++) {
          await WordReviewStore.record('guest', word.id,
              rating: n.isEven ? ReviewRating.known : ReviewRating.easy,
              now: at);
        }
      }
      final before = await WordReviewStore.loadAll('guest');

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: WordCollectionPreview()),
      ));
      await tester.pumpAndSettle();

      void checkRecords(Map<String, WordReview> after, String at) {
        for (final word in words) {
          final a = before[word.id], b = after[word.id];
          final why = '씨앗 $seed, $at, ${word.word}';
          expect(b?.step ?? 0, a?.step ?? 0, reason: '$why: 단계');
          expect(b?.ease, a?.ease, reason: '$why: 쉬움 계수');
          expect(b?.intervalDays, a?.intervalDays, reason: '$why: 간격');
          expect(b?.againCount ?? 0, a?.againCount ?? 0, reason: '$why: 다시');
          expect(b?.knownCount ?? 0, a?.knownCount ?? 0, reason: '$why: 알아요');
          expect(b?.easyCount ?? 0, a?.easyCount ?? 0, reason: '$why: 쉬워요');
          expect(b?.lastReviewedAt, a?.lastReviewedAt, reason: '$why: 마지막 복습');
          // 기한은 당겨질 수만 있다. 없던 기한이 생기지도 않는다.
          final dueBefore = a?.dueAt, dueAfter = b?.dueAt;
          if (dueBefore == null) {
            expect(dueAfter, isNull, reason: '$why: 없던 기한이 생겼다');
          } else {
            expect(dueAfter, isNotNull, reason: '$why: 기한이 사라졌다');
            expect(dueAfter!.isAfter(dueBefore), isFalse,
                reason: '$why: 기한이 미뤄졌다');
          }
        }
      }

      for (var step = 0; step < _steps; step++) {
        final input = key('word-game-input');
        if (rng.nextInt(5) == 0 && input.evaluate().isNotEmpty) {
          await tester.enterText(
              input,
              [
                '',
                'word${rng.nextInt(12)}',
                '뜻${rng.nextInt(12)}',
                'zzz'
              ][rng.nextInt(4)]);
          await tester.pump();
        } else {
          final present = [
            for (final k in keys)
              if (key(k).evaluate().isNotEmpty) k,
          ];
          if (present.isEmpty) {
            await tester.pump(const Duration(milliseconds: 300));
          } else {
            await tester.tap(key(present[rng.nextInt(present.length)]).last,
                warnIfMissed: false);
            switch (rng.nextInt(6)) {
              case 0:
                break; // 다시 그리지 않는다
              case 1:
                await tester.pump(const Duration(seconds: 1));
              case 2:
                await tester.pumpAndSettle();
              default:
                await tester.pump();
            }
          }
        }
        expect(tester.takeException(), isNull, reason: '씨앗 $seed, $step번째');
        if (step % 40 == 39) {
          await tester.pumpAndSettle();
          checkRecords(await WordReviewStore.loadAll('guest'), '$step번째');
        }
      }

      await tester.pumpAndSettle();
      final after = await WordReviewStore.loadAll('guest');
      checkRecords(after, '끝');
      // 헛돌지 않았는지: 게임을 실제로 풀었다(푼 횟수가 적혔다).
      final plays = [
        for (final review in after.values) ...review.gamePlays.values,
      ].fold<int>(0, (a, b) => a + b);
      expect(plays, greaterThan(0), reason: '씨앗 $seed: 한 문제도 풀지 않았다');

      // 남은 타이머(알림, 빨간 표시)를 보낸다.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
    });
  }
}
