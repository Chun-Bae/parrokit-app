// 화면 읽기(VoiceOver·TalkBack)를 켠 사람이 단어 게임을 할 수 있다(2026-12-11).
//
// 전에는 답의 결과가 화면에 글로만 뜨고(찾아가야 들린다), 어느 보기가 정답인지·
// 어느 카드를 골랐는지·이미 짝지은 카드인지는 색과 그림뿐이었다. 보기 칸과
// 카드는 단추라고 하지도 않았다. 여기서는 화면 읽기가 받는 것을 그대로 본다.
//
// 실행: flutter test test/features/collection/word_game_screen_reader_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _questions = [
  WordGameQuestion(
      wordId: 'a',
      prompt: 'nervous',
      choices: ['긴장한', '일정', '경향'],
      answerIndex: 0),
  WordGameQuestion(
      wordId: 'b',
      prompt: 'schedule',
      choices: ['긴장한', '일정', '경향'],
      answerIndex: 1,
      wrongNote: '뜻은 일정'),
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
  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
  }

  List<String> said(WidgetTester tester) =>
      [for (final a in tester.takeAnnouncements()) a.message];

  group('고르는 게임', () {
    const sheet = WordGamePlaySheet(title: '뜻 고르기', questions: _questions);
    Finder choice(int i) => find.byKey(ValueKey('word-game-choice-$i'));

    testWidgets('보기 칸은 누를 수 있는 단추다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, sheet);
      for (var i = 0; i < 3; i++) {
        expect(
            tester.getSemantics(choice(i)),
            containsSemantics(
                label: _questions[0].choices[i],
                isButton: true,
                isEnabled: true,
                hasTapAction: true));
      }
      handle.dispose();
    });

    testWidgets('답하면 결과를 바로 읽어 준다. 화면에 적는 말과 같다', (tester) async {
      await pump(tester, sheet);
      expect(said(tester), isEmpty, reason: '문제가 뜨기만 해서는 말하지 않는다');

      await tapKey(tester, 'word-game-choice-0');
      expect(said(tester), ['맞았어요!']);

      await tapKey(tester, 'word-game-next');
      expect(said(tester), isEmpty, reason: '넘어가기만 해서는 말하지 않는다');
      await tapKey(tester, 'word-game-choice-0');
      expect(said(tester), ['뜻은 일정'], reason: '틀렸을 때 적어 둔 말이 있으면 그 말이다');

      // 판이 끝나면 결과를 읽어 준다.
      await tapKey(tester, 'word-game-next');
      expect(said(tester), ['2문제 중 1개 맞혔어요']);
    });

    testWidgets('틀리면 정답을 읽어 준다', (tester) async {
      await pump(tester, sheet);
      await tapKey(tester, 'word-game-choice-2');
      expect(said(tester), ['정답은 긴장한']);
    });

    testWidgets('답한 뒤에는 어느 보기가 정답이고 어느 것이 틀린 답인지 말한다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, sheet);
      await tapKey(tester, 'word-game-choice-2'); // 정답은 0
      expect(
          tester.getSemantics(choice(0)),
          containsSemantics(
              label: '긴장한',
              value: wordGameChoiceCorrectSpoken,
              isEnabled: false,
              hasTapAction: false));
      expect(
          tester.getSemantics(choice(2)),
          containsSemantics(
              label: '경향', value: wordGameChoiceWrongSpoken, isEnabled: false));
      expect(tester.getSemantics(choice(1)),
          containsSemantics(label: '일정', value: '', isEnabled: false),
          reason: '고르지도 않았고 정답도 아닌 보기에는 덧붙이는 말이 없다');
      expect(wordGameChoiceCorrectSpoken, '정답');
      expect(wordGameChoiceWrongSpoken, '틀린 답');
      handle.dispose();
    });
  });

  group('쓰는 게임', () {
    const sheet = WordTypingSheet(title: '스펠링 쓰기', questions: [
      WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
      WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
      WordTypingQuestion(wordId: 'c', prompt: '경향', answer: 'trend'),
    ]);
    final input = find.byKey(const ValueKey('word-game-input'));

    testWidgets('매기면 결과를 바로 읽어 준다', (tester) async {
      await pump(tester, sheet);
      await tester.enterText(input, 'nervous');
      await tester.pump();
      expect(said(tester), isEmpty, reason: '적기만 해서는 말하지 않는다');
      await tapKey(tester, 'word-game-next');
      expect(said(tester), ['맞았어요!']);

      await tapKey(tester, 'word-game-next');
      await tester.enterText(input, 'schedul');
      await tester.pump();
      await tapKey(tester, 'word-game-next');
      expect(said(tester), ['거의 맞았어요, 정답은 schedule, 틀린 글자 e'],
          reason: "화면의 가운뎃점은 쉼표로 읽는다. 그대로 두면 '가운뎃점'이라 "
              '읽힌다. 짚은 글자는 굵기로만 보여 말로 덧붙인다');
      // 틀린 글자를 짚느라 글이 조각으로 나뉜다. 이어 읽으면 그대로고,
      // 화면 읽기에 주는 글도 한 줄이다.
      final shown =
          tester.widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
      expect(shown.textSpan!.toPlainText(), '거의 맞았어요 · 정답은 schedule',
          reason: '화면에 적는 글은 그대로다');
      expect(shown.semanticsLabel, '거의 맞았어요 · 정답은 schedule · 틀린 글자 e');

      await tapKey(tester, 'word-game-next');
      expect(said(tester), isEmpty, reason: '다음 문제로 가기만 해서는 말하지 않는다');
      await tapKey(tester, 'word-game-give-up');
      expect(said(tester), ['정답은 trend']);

      // 판이 끝나면 결과를 읽어 준다.
      await tapKey(tester, 'word-game-next');
      expect(said(tester), ['3문제 중 1개 맞혔어요']);
    });

    test('짚은 글자를 읽을 말', () {
      expect(wordGameMissedSpoken('schedule', {7}), '틀린 글자 e');
      expect(wordGameMissedSpoken('brittle', {5, 3}), '틀린 글자 t, l');
      expect(wordGameMissedSpoken('食べる', {1}), '틀린 글자 べ');
      expect(wordGameMissedSpoken('nervous', const {}), '');
      expect(wordGameMissedSpoken('abc', {9}), '');
    });

    testWidgets('첫 글자 힌트는 가린 표를 하나씩 읽지 않고 말로 알린다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, sheet);
      await tapKey(tester, 'word-game-hint-button');
      expect(said(tester), ['첫 글자 n, 모두 7글자']);
      expect(
          tester.getSemantics(
              find.byKey(const ValueKey('word-game-letter-hint'))),
          containsSemantics(label: '첫 글자 n, 모두 7글자'));
      handle.dispose();
    });
  });

  group('카드 짝 맞추기', () {
    const sheet = WordMatchSheet(title: '카드 짝 맞추기', cards: _cards);
    Finder card(int i) => find.byKey(ValueKey('word-match-card-$i'));

    testWidgets('카드는 단추이고, 고른 카드는 골랐다고 한다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, sheet);
      expect(
          tester.getSemantics(card(0)),
          containsSemantics(
              label: 'nervous',
              isButton: true,
              isEnabled: true,
              hasSelectedState: true,
              isSelected: false,
              hasTapAction: true));

      await tapKey(tester, 'word-match-card-0');
      expect(tester.getSemantics(card(0)), containsSemantics(isSelected: true));
      expect(
          tester.getSemantics(card(1)), containsSemantics(isSelected: false));
      expect(said(tester), isEmpty, reason: '한 장 고르기만 해서는 말하지 않는다');
      handle.dispose();
    });

    testWidgets('짝을 지으면 말하고, 지은 카드는 짝지었다고 한다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, sheet);
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-3');
      expect(said(tester), [wordMatchPairedSpoken]);
      for (final i in [0, 3]) {
        expect(
            tester.getSemantics(card(i)),
            containsSemantics(
                value: wordMatchDoneSpoken,
                isEnabled: false,
                isSelected: false,
                hasTapAction: false));
      }
      expect(tester.getSemantics(card(1)),
          containsSemantics(value: '', isEnabled: true, hasTapAction: true));
      expect(wordMatchPairedSpoken, '짝을 지었어요');
      expect(wordMatchDoneSpoken, '짝지음');
      handle.dispose();
    });

    testWidgets('마지막 짝을 지으면 결과를 읽어 준다', (tester) async {
      final start = DateTime(2026, 12, 11, 9);
      var clock = start;
      Future<void> play({int? best, bool review = false}) async {
        clock = start;
        await tester.pumpWidget(const SizedBox());
        await pump(
            tester,
            WordMatchSheet(
                title: '카드 짝 맞추기',
                cards: _cards,
                now: () => clock,
                bestSeconds: best,
                onWrongAnswer: review ? (_) {} : null));
        tester.takeAnnouncements();
      }

      await play();
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-3');
      expect(said(tester), [wordMatchPairedSpoken]);
      clock = clock.add(const Duration(seconds: 12));
      await tapKey(tester, 'word-match-card-2');
      await tapKey(tester, 'word-match-card-1');
      expect(said(tester), ['2쌍을 모두 맞췄어요. 실수 없이 12초'],
          reason: '마지막에는 짝을 지었다는 말 대신 결과다');

      // 지난 기록과 견준 말도 읽는다. 가운뎃점은 쉼표로.
      await play(best: 30);
      clock = clock.add(const Duration(seconds: 12));
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-3');
      await tapKey(tester, 'word-match-card-2');
      await tapKey(tester, 'word-match-card-1');
      expect(said(tester).last, '2쌍을 모두 맞췄어요. 실수 없이 12초, 최고 기록');

      // 두 줄로 적는 말은 이어서 읽는다.
      await play(review: true);
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-1'); // 실수
      await tester.pump(wordMatchWrongFlash);
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-3');
      await tapKey(tester, 'word-match-card-2');
      await tapKey(tester, 'word-match-card-1');
      expect(said(tester).last,
          '2쌍을 모두 맞췄어요. 실수 1번(+1초), 1초 헷갈린 단어는 오늘 복습에 올려 두었어요.');
    });

    testWidgets('짝이 아니면 아니라고 말한다', (tester) async {
      await pump(tester, sheet);
      await tapKey(tester, 'word-match-card-0');
      await tapKey(tester, 'word-match-card-1');
      expect(said(tester), [wordMatchWrongSpoken]);
      expect(wordMatchWrongSpoken, '짝이 아니에요');
      await tester.pump(wordMatchWrongFlash);
    });
  });

  group('진행', () {
    test("'3 / 10'은 '10 중 3'으로 읽는다. 그 꼴이 아니면 그대로 둔다", () {
      expect(wordGameProgressSpoken('3 / 10'), '10 중 3');
      expect(wordGameProgressSpoken('0 / 6'), '6 중 0');
      expect(wordGameProgressSpoken('끝'), isNull);
      expect(wordGameProgressSpoken('1 / 2 / 3'), isNull);
    });

    testWidgets('진행 글은 읽을 말로 읽히고, 막대는 따로 읽히지 않는다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
          tester,
          const WordGameHeader(
              title: '뜻 고르기', progressText: '3 / 10', progress: 0.2));
      expect(
          tester.getSemantics(find.byKey(const ValueKey('word-game-progress'))),
          containsSemantics(label: '10 중 3'));
      expect(find.bySemanticsLabel('10 중 3'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(ExcludeSemantics),
              matching: find.byType(LinearProgressIndicator)),
          findsOneWidget);
      handle.dispose();
    });
  });

  // 빈칸 문제의 밑줄 다섯(_____)을 그대로 넘기면 화면 읽기가 '밑줄'을 다섯 번
  // 읽거나 건너뛴다(2026-12-13). '빈칸'으로 읽게 한다.
  group('빈칸 문제', () {
    const cloze = [
      WordGameQuestion(
          wordId: 'a',
          prompt: 'I $wordGameBlank my sister.',
          choices: ['look after', 'trend', 'huge'],
          answerIndex: 0,
          reveal: 'I look after my sister.'),
    ];

    test('빈칸 표를 빈칸이라고 읽는다', () {
      expect(wordGameBlankSpoken('I $wordGameBlank my sister.'),
          'I 빈칸 my sister.');
      expect(wordGameBlankSpoken('$wordGameBlank下雨，$wordGameBlank我没去。'),
          '빈칸 下雨， 빈칸 我没去。');
      expect(wordGameBlankSpoken('nervous'), 'nervous');
    });

    testWidgets('문제 글을 빈칸이라고 읽고, 답한 뒤에는 채운 글을 읽는다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester,
          const WordGamePlaySheet(title: '예문 빈칸 채우기', questions: cloze));
      final prompt = find.byKey(const ValueKey('word-game-prompt'));
      expect(tester.getSemantics(prompt).label, 'I 빈칸 my sister.');
      await tapKey(tester, 'word-game-choice-${cloze.single.answerIndex}');
      expect(tester.getSemantics(prompt).label, 'I look after my sister.');
      handle.dispose();
    });
  });

  // OX 퀴즈에서 틀린 짝을 '아니에요'로 맞히면 화면에는 제 뜻이 뜨는데, 화면
  // 읽기는 '맞았어요!'만 했다(2026-12-13). 제 뜻을 말로 덧붙인다.
  group('OX 퀴즈', () {
    const ox = [
      WordGameQuestion(
          wordId: 'a',
          prompt: 'nervous\n일정',
          choices: wordGameTrueFalseChoices,
          answerIndex: 1,
          choicesKeepOrder: true,
          reveal: 'nervous\n긴장한',
          wrongNote: '뜻은 긴장한',
          rightNote: '뜻은 긴장한'),
      WordGameQuestion(
          wordId: 'b',
          prompt: 'schedule\n일정',
          choices: wordGameTrueFalseChoices,
          answerIndex: 0,
          choicesKeepOrder: true,
          wrongNote: '맞는 짝이에요'),
    ];

    testWidgets('틀린 짝을 맞히면 제 뜻도 읽고, 맞는 짝은 맞았다고만 한다', (tester) async {
      await pump(
          tester, const WordGamePlaySheet(title: 'OX 퀴즈', questions: ox));
      await tapKey(tester, 'word-game-choice-1');
      expect(said(tester), ['맞았어요!, 뜻은 긴장한']);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('word-game-feedback')))
              .data,
          '맞았어요!',
          reason: '화면의 글은 그대로다(제 뜻은 문제 자리에 보인다)');
      await tapKey(tester, 'word-game-next');
      await tapKey(tester, 'word-game-choice-0');
      expect(said(tester), ['맞았어요!']);
    });

    testWidgets('틀리면 전처럼 제 뜻을 알린다', (tester) async {
      await pump(
          tester, const WordGamePlaySheet(title: 'OX 퀴즈', questions: ox));
      await tapKey(tester, 'word-game-choice-0');
      expect(said(tester), ['뜻은 긴장한']);
    });
  });
}
