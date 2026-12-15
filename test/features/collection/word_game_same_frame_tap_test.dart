// 화면이 다시 그려지기 전에 두 번 눌려도 한 문제를 두 번 매기지 않는다
// (2026-12-11).
//
// 답한 뒤에는 보기 칸·단추가 꺼지지만, 꺼지는 것은 화면이 다시 그려진 뒤다. 그
// 사이(두 손가락으로 한꺼번에 누르거나, 화면이 버벅일 때 연달아 누르면)에 두 번째
// 누름이 들어오면 한 문제가 두 번 세어지고, 한 문제를 건너뛰고, 이미 짝지은 카드가
// 골라졌다. 여기서는 그 사이를 그대로 만든다 - 두 번 누르고 나서야 화면을 그린다.
//
// 실행: flutter test test/features/collection/word_game_same_frame_tap_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _questions = [
  WordGameQuestion(
      wordId: 'a', prompt: 'nervous', choices: ['긴장한', '일정'], answerIndex: 0),
  WordGameQuestion(
      wordId: 'b', prompt: 'schedule', choices: ['긴장한', '일정'], answerIndex: 1),
  WordGameQuestion(
      wordId: 'c', prompt: 'trend', choices: ['경향', '일정'], answerIndex: 0),
];

const _typing = [
  WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
  WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
  WordTypingQuestion(wordId: 'c', prompt: '경향', answer: 'trend'),
];

// 자리: 0 nervous, 1 일정, 2 schedule, 3 긴장한
const _cards = [
  WordMatchCard(wordId: 'a', text: 'nervous', isWord: true),
  WordMatchCard(wordId: 'b', text: '일정', isWord: false),
  WordMatchCard(wordId: 'b', text: 'schedule', isWord: true),
  WordMatchCard(wordId: 'a', text: '긴장한', isWord: false),
];

void main() {
  Future<void> pump(WidgetTester tester, Widget sheet) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: sheet)));
  Finder key(String k) => find.byKey(ValueKey(k));
  String textOf(WidgetTester tester, String k) =>
      tester.widget<Text>(key(k)).data!;

  group('고르는 게임', () {
    testWidgets('보기 둘이 한꺼번에 눌려도 먼저 누른 것 하나만 답이다', (tester) async {
      final played = <String>[], wrong = <String>[];
      await pump(
          tester,
          WordGamePlaySheet(
              title: '뜻 고르기',
              questions: _questions,
              onPlayed: played.add,
              onWrongAnswer: wrong.add));
      await tester.tap(key('word-game-choice-0')); // 정답
      await tester.tap(key('word-game-choice-1')); // 화면이 그려지기 전에 또
      await tester.pump();
      expect(played, ['a']);
      expect(wrong, isEmpty, reason: '먼저 누른 것이 정답이다');
      expect(textOf(tester, 'word-game-feedback'), '맞았어요!');
    });

    testWidgets("'다음'이 두 번 눌려도 한 문제만 넘어간다", (tester) async {
      await pump(tester,
          const WordGamePlaySheet(title: '뜻 고르기', questions: _questions));
      await tester.tap(key('word-game-choice-0'));
      await tester.pump();
      await tester.tap(key('word-game-next'));
      await tester.tap(key('word-game-next'), warnIfMissed: false);
      await tester.pump();
      expect(textOf(tester, 'word-game-progress'), '2 / 3');
      expect(textOf(tester, 'word-game-prompt'), 'schedule');
    });

    // 아무렇게나 눌러 보는 테스트가 찾았다(2026-12-11): 다시 단추가 두 번 눌리면
    // 둘째 누름이 방금 비운 틀린 목록으로 판을 다시 차려, 풀 문제가 없는
    // '0문제 중 0개 맞혔어요'가 떴다.
    testWidgets("'틀린 것만 다시'가 두 번 눌려도 틀린 문제들로 한 판을 차린다", (tester) async {
      await pump(tester,
          const WordGamePlaySheet(title: '뜻 고르기', questions: _questions));
      for (var i = 0; i < _questions.length; i++) {
        // 셋 다 틀린다(정답은 0·1·0번).
        await tester.tap(key('word-game-choice-${i == 1 ? 0 : 1}'));
        await tester.pump();
        await tester.tap(key('word-game-next'));
        await tester.pump();
      }
      expect(textOf(tester, 'word-game-result-title'), '3문제 중 0개 맞혔어요');
      await tester.tap(key('word-game-retry-wrong'));
      await tester.tap(key('word-game-retry-wrong'), warnIfMissed: false);
      await tester.pump();
      expect(textOf(tester, 'word-game-progress'), '1 / 3');
      expect(textOf(tester, 'word-game-prompt'), 'nervous');
    });
  });

  group('쓰는 게임', () {
    final input = find.byKey(const ValueKey('word-game-input'));

    testWidgets("'확인'과 '모르겠어요'가 한꺼번에 눌려도 한 번만 매긴다", (tester) async {
      final played = <String>[], wrong = <String>[];
      await pump(
          tester,
          WordTypingSheet(
              title: '스펠링 쓰기',
              questions: _typing,
              onPlayed: played.add,
              onWrongAnswer: wrong.add));
      await tester.enterText(input, 'nervous');
      await tester.pump();
      await tester.tap(key('word-game-next')); // 확인: 맞았다
      await tester.tap(key('word-game-give-up'), warnIfMissed: false);
      await tester.pump();
      expect(played, ['a']);
      expect(wrong, isEmpty, reason: '먼저 누른 확인이 답이다');
      expect(textOf(tester, 'word-game-feedback'), '맞았어요!');
    });

    testWidgets("'모르겠어요'를 누른 뒤 '확인'이 눌려도 다시 매기지 않는다", (tester) async {
      final played = <String>[], wrong = <String>[];
      await pump(
          tester,
          WordTypingSheet(
              title: '스펠링 쓰기',
              questions: _typing,
              onPlayed: played.add,
              onWrongAnswer: wrong.add));
      await tester.enterText(input, 'nervous'); // 맞는 답을 적어 놓고
      await tester.pump();
      await tester.tap(key('word-game-give-up')); // 모르겠다고 한다
      await tester.tap(key('word-game-next'), warnIfMissed: false); // 확인도 눌린다
      await tester.pump();
      expect(played, ['a']);
      expect(wrong, ['a'], reason: '먼저 누른 모르겠어요가 답이다');
      expect(textOf(tester, 'word-game-feedback'), '정답은 nervous');
    });

    testWidgets("'틀린 것만 다시'가 두 번 눌려도 틀린 문제들로 한 판을 차린다", (tester) async {
      await pump(
          tester, const WordTypingSheet(title: '스펠링 쓰기', questions: _typing));
      for (var i = 0; i < _typing.length; i++) {
        await tester.tap(key('word-game-give-up'));
        await tester.pump();
        await tester.tap(key('word-game-next'));
        await tester.pump();
      }
      expect(textOf(tester, 'word-game-result-title'), '3문제 중 0개 맞혔어요');
      await tester.tap(key('word-game-retry-wrong'));
      await tester.tap(key('word-game-retry-wrong'), warnIfMissed: false);
      await tester.pump();
      expect(textOf(tester, 'word-game-progress'), '1 / 3');
      expect(textOf(tester, 'word-game-prompt'), '긴장한');
    });

    testWidgets("'다음'이 두 번 눌려도 한 문제만 넘어간다", (tester) async {
      await pump(
          tester, const WordTypingSheet(title: '스펠링 쓰기', questions: _typing));
      await tester.tap(key('word-game-give-up'));
      await tester.pump();
      await tester.tap(key('word-game-next'));
      await tester.tap(key('word-game-next'), warnIfMissed: false);
      await tester.pump();
      expect(textOf(tester, 'word-game-progress'), '2 / 3');
      expect(textOf(tester, 'word-game-prompt'), '일정');
    });
  });

  group('카드 짝 맞추기', () {
    testWidgets('방금 짝지은 카드가 또 눌려도 골라지지 않고, 실수로 세지 않는다', (tester) async {
      final wrong = <String>[];
      await pump(
          tester,
          WordMatchSheet(
              title: '카드 짝 맞추기', cards: _cards, onWrongAnswer: wrong.add));
      await tester.tap(key('word-match-card-0'));
      await tester.pump();
      await tester.tap(key('word-match-card-3')); // 짝이 됐다
      await tester.tap(key('word-match-card-0'),
          warnIfMissed: false); // 그려지기 전에 또
      await tester.pump();
      // 짝지은 카드가 골라져 있었다면, 다른 쪽 카드를 누르는 순간 틀린 짝이 된다.
      await tester.tap(key('word-match-card-1'));
      await tester.pump();
      expect(wrong, isEmpty);
      await tester.tap(key('word-match-card-2'));
      await tester.pump();
      expect(textOf(tester, 'word-game-result-note'), startsWith('실수 없이'));
    });
  });

  // 게임을 고르면 목록이 닫힌다. 닫히기 전에 다른 줄이 또 눌리면 닫기가 두 번
  // 불려 목록 아래의 화면까지 닫힐까 봐 재 봤다(2026-12-11). 그렇지 않았다 -
  // 화면이 닫히기 시작하면 그 틀이 끝날 때까지 누름을 받지 않는다(Navigator가
  // 막아 준다). 따로 막는 줄을 두지 않았으므로, 그 믿음을 여기 묶어 둔다.
  group('게임 목록', () {
    testWidgets('게임 두 줄이 한꺼번에 눌려도 목록만 닫히고, 먼저 누른 게임 하나만 돌려준다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final words = [
        for (var i = 0; i < 10; i++)
          MyWord(id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
      ];
      final picked = <WordGameStart?>[];
      // 목록 아래에 화면이 하나 더 있다. 닫기가 두 번 불렸다면 이것까지 닫힌다.
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async => picked.add(await openWordGamePicker(
                        context,
                        words: words,
                        reviews: const {},
                        language: '영어')),
                    child: const Text('단어 탭'),
                  ),
                ),
              ),
            )),
            child: const Text('바닥'),
          ),
        ),
      ));
      await tester.tap(find.text('바닥'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('단어 탭'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();

      await tester.tap(key('word-game-${WordGame.meaningChoice.name}'));
      await tester.tap(key('word-game-${WordGame.typeSpelling.name}'),
          warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('단어 탭'), findsOneWidget, reason: '목록 아래의 화면은 그대로다');
      expect(picked, hasLength(1));
      expect(picked.single?.game, WordGame.meaningChoice);
    });
  });
}
