// 게임에서 틀린 단어만 다시 푸는 판(2026-12-11).
//
// 따로 만든 것이 아니라 이미 있는 것 둘이 이어진 것이다: 틀린 단어는 기한이
// 오늘로 당겨지고(사용자 결정), 톱니바퀴의 '복습할 단어만'은 기한이 된 단어만
// 낸다. 둘은 저마다 테스트로 묶여 있지만, 단어 탭이 그 사이에서 복습 기록을 다시
// 읽지 않으면 이어지지 않는다. 여기서는 단어 탭에서부터 한 번에 본다.
//
// 실행: flutter test test/features/collection/word_game_mistakes_round_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  testWidgets("게임에서 틀린 단어는 '복습할 단어만' 판에 나온다", (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // 단어 열 개. 모두 방금 복습해 기한이 한참 남았다 - 오늘 복습할 것이 없다.
    final now = DateTime.now();
    for (var i = 0; i < 10; i++) {
      await MyWordStore.add('guest',
          language: '영어', word: 'word$i', meaning: '뜻$i');
    }
    final words = await MyWordStore.load('guest');
    for (final word in words) {
      await WordReviewStore.record('guest', word.id,
          rating: ReviewRating.easy, now: now);
      await WordReviewStore.record('guest', word.id,
          rating: ReviewRating.easy, now: now);
    }

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();

    String textOf(String key) =>
        tester.widget<Text>(find.byKey(ValueKey(key))).data!;
    Future<void> tapKey(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> openMeaningGame() async {
      await tapKey('word-game-picker');
      await tapKey('word-game-${WordGame.meaningChoice.name}');
    }

    String choiceText(int i) => tester
        .widget<Text>(find
            .descendant(
                of: find.byKey(ValueKey('word-game-choice-$i')),
                matching: find.byType(Text))
            .first)
        .data!;

    // 첫 문제를 틀리고 그만둔다.
    await openMeaningGame();
    expect(textOf('word-game-progress'), '1 / 10');
    final missed =
        words.firstWhere((w) => w.word == textOf('word-game-prompt'));
    final wrongChoice =
        [0, 1, 2, 3].firstWhere((i) => choiceText(i) != missed.meaning);
    await tapKey('word-game-choice-$wrongChoice');
    await tapKey('close-word-game');
    await tapKey('word-game-leave-confirm');

    // 단어 탭이 복습 기록을 다시 읽어, 틀린 단어만 오늘 볼 것이 됐다.
    expect(textOf('word-due-${missed.id}'), 'D-day');
    final other = words.firstWhere((w) => w.id != missed.id);
    expect(textOf('word-due-${other.id}'), isNot('D-day'));

    // '복습할 단어만'을 켜면 그 단어 하나만 낸다.
    await tapKey('word-game-picker');
    await tapKey('word-game-settings');
    await tapKey('word-game-filter-due');
    expect(textOf('word-game-filter-count'), '1 / ${words.length}개');
    await tapKey('word-game-${WordGame.meaningChoice.name}');
    expect(textOf('word-game-progress'), '1 / 1');
    expect(textOf('word-game-prompt'), missed.word);

    // 등급은 그대로다. 기한만 당겨졌다.
    final review = (await WordReviewStore.loadAll('guest'))[missed.id]!;
    final untouched = (await WordReviewStore.loadAll('guest'))[other.id]!;
    expect(review.step, untouched.step);
  });
}
