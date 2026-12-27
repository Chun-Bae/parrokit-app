// 단어 게임에서 틀린 단어는 오늘 복습에 올라간다(2026-12-10, 사용자 결정).
//
// 들머리(`openWordGames`)부터 저장된 복습 기록까지 한 번에 본다. 기한만
// 당겨지고 등급은 그대로다. 맞힌 단어의 기한은 바뀌지 않는다. 푼 단어는
// 그 게임의 푼 횟수가 오른다.
//
// 실행: flutter test test/features/collection/word_game_review_link_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, String word, String meaning) =>
    MyWord(id: id, language: '영어', word: word, meaning: meaning);

final _words = [
  _word('a', 'nervous', '긴장한'),
  _word('b', 'schedule', '일정'),
  _word('c', 'trend', '경향'),
  // 게임은 단어 10개부터 할 수 있다.
  for (var i = 0; i < 7; i++) _word('w$i', 'word$i', '뜻$i'),
];

void main() {
  testWidgets('틀린 단어만 기한이 오늘로 당겨지고 등급은 그대로다', (tester) async {
    final later = DateTime.now().add(const Duration(days: 20));
    final stored = {
      for (final w in _words)
        w.id: {'step': 4, 'dueAt': later.millisecondsSinceEpoch},
    };
    SharedPreferences.setMockInitialValues({
      WordReviewStore.book.keyFor('me'): jsonEncode(stored),
    });
    final reviews = await tester.runAsync(() => WordReviewStore.loadAll('me'));

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordGames(context,
                accountId: 'me',
                words: _words,
                reviews: reviews!,
                language: '영어'),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(ValueKey('word-game-${WordGame.meaningChoice.name}')));
    await tester.pumpAndSettle();

    String promptWord() =>
        (find.byKey(const ValueKey('word-game-prompt')).evaluate().single.widget
                as Text)
            .data!;
    MyWord asked() => _words.firstWhere((w) => w.word == promptWord());

    // 화면에 뜬 보기의 글.
    String choiceText(int i) => tester
        .widget<Text>(find
            .descendant(
                of: find.byKey(ValueKey('word-game-choice-$i')),
                matching: find.byType(Text))
            .first)
        .data!;

    // 첫 문제는 틀리게, 둘째 문제는 맞게 고른다.
    final wrongWord = asked();
    final wrongChoice = [for (var i = 0; i < 4; i++) choiceText(i)]
        .firstWhere((text) => text != wrongWord.meaning);
    await tester.tap(find.text(wrongChoice));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pump();

    final rightWord = asked();
    await tester.tap(find.text(rightWord.meaning));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));

    final after = (await tester.runAsync(() => WordReviewStore.loadAll('me')))!;
    final now = DateTime.now();
    expect(after[wrongWord.id]!.dueAt!.isAfter(now), isFalse,
        reason: '틀린 단어는 오늘 볼 것이 된다');
    expect(after[wrongWord.id]!.step, 4, reason: '등급은 그대로다');
    expect(after[rightWord.id]!.dueAt, later.copyWith(microsecond: 0),
        reason: '맞힌 단어의 기한은 그대로다');

    // 푼 단어는 그 게임의 횟수가 하나씩 오른다(2026-12-10, 사용자 요청).
    final game = WordGame.meaningChoice.name;
    expect(after[wrongWord.id]!.gamePlays, {game: 1, 'missed': 1});
    expect(after[rightWord.id]!.gamePlays, {game: 1});
    final untouched =
        _words.firstWhere((w) => w.id != wrongWord.id && w.id != rightWord.id);
    expect(after[untouched.id]!.gamePlays, isEmpty, reason: '안 푼 단어는 그대로다');
  });
}
