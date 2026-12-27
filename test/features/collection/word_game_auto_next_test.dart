// 맞히면 저절로 다음 문제로 넘어간다(군더더기 덜기, 2026-12-28).
//
// 전에는 맞혀도 '다음'을 눌러야 해서 10문제에 스무 번 눌렀다. 이제 맞히면 잠깐
// 뒤 저절로 넘어간다. 틀렸을 때, 답한 뒤에 새로 읽을 것이 있을 때(채워진 예문·
// 들은 단어의 글자·덧붙인 말), 화면 읽기를 쓸 때, '듣기'에 손이 닿았을 때,
// 그만할지 묻는 창이 떠 있을 때는 넘기지 않고 '다음'을 기다린다.
//
// 실행: flutter test test/features/collection/word_game_auto_next_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

WordGameQuestion _plain(String id, String prompt, {String say = ''}) =>
    WordGameQuestion(
      wordId: id,
      prompt: prompt,
      choices: const ['맞는 뜻', '다른 뜻 하나', '다른 뜻 둘', '다른 뜻 셋'],
      answerIndex: 0,
      say: say,
    );

void main() {
  Finder choice(int i) => find.byKey(ValueKey('word-game-choice-$i'));
  final next = find.byKey(const ValueKey('word-game-next'));
  String progress(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('word-game-progress')))
      .data!;

  Future<void> pumpGame(WidgetTester tester, List<WordGameQuestion> questions,
      {bool screenReader = false}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(accessibleNavigation: screenReader),
        child: child!,
      ),
      home: Scaffold(
        body: WordGamePlaySheet(title: '뜻 고르기', questions: questions),
      ),
    ));
  }

  /// 저절로 넘어갈 틈을 넉넉히 넘긴다.
  Future<void> wait(WidgetTester tester) async {
    await tester
        .pump(wordGameAutoNextDelay + const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  final three = [_plain('a', 'apple'), _plain('b', 'book'), _plain('c', 'cup')];

  testWidgets('맞히면 다음을 누르지 않아도 다음 문제로 넘어간다', (tester) async {
    await pumpGame(tester, three);
    expect(progress(tester), '1 / 3');

    await tester.tap(choice(0));
    await tester.pump();
    // 바로 넘기지는 않는다. 초록 표시와 '맞았어요!'를 볼 틈을 둔다.
    expect(progress(tester), '1 / 3');
    expect(find.text('맞았어요!'), findsOneWidget);
    await tester
        .pump(wordGameAutoNextDelay - const Duration(milliseconds: 100));
    expect(progress(tester), '1 / 3');

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(progress(tester), '2 / 3');
    expect(tester.widget<FilledButton>(next).onPressed, isNull,
        reason: '새 문제는 아직 답하지 않았다');
  });

  testWidgets('마지막 문제를 맞히면 결과로 넘어간다', (tester) async {
    await pumpGame(tester, [_plain('a', 'apple')]);
    await tester.tap(choice(0));
    await tester.pump();
    await wait(tester);
    expect(find.text('1문제 중 1개 맞혔어요'), findsOneWidget);
  });

  testWidgets('틀리면 정답을 보게 기다린다', (tester) async {
    await pumpGame(tester, three);
    await tester.tap(choice(2));
    await tester.pump();
    await wait(tester);
    expect(progress(tester), '1 / 3');

    await tester.tap(next);
    await tester.pump();
    expect(progress(tester), '2 / 3');
  });

  testWidgets('기다리지 않고 다음을 눌러도 한 문제만 넘어간다', (tester) async {
    await pumpGame(tester, three);
    await tester.tap(choice(0));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(progress(tester), '2 / 3');

    // 걸어 둔 것이 뒤늦게 한 번 더 넘기지 않는다.
    await wait(tester);
    expect(progress(tester), '2 / 3');
  });

  group('답한 뒤에 새로 읽을 것이 있으면 넘기지 않는다', () {
    Future<void> staysOn(WidgetTester tester, WordGameQuestion first) async {
      await pumpGame(tester, [first, _plain('b', 'book')]);
      await tester.tap(choice(0));
      await tester.pump();
      await wait(tester);
      expect(progress(tester), '1 / 2');
    }

    testWidgets('채워진 예문', (tester) async {
      await staysOn(
          tester,
          const WordGameQuestion(
            wordId: 'a',
            prompt: 'I was $wordGameBlank.',
            reveal: 'I was nervous.',
            choices: ['nervous', 'huge', 'trend', 'schedule'],
            answerIndex: 0,
          ));
    });

    testWidgets('채워진 해석', (tester) async {
      await staysOn(
          tester,
          const WordGameQuestion(
            wordId: 'a',
            prompt: 'apple',
            hint: '빈 해석',
            hintReveal: '채운 해석',
            choices: ['맞는 뜻', '다른 뜻 하나', '다른 뜻 둘', '다른 뜻 셋'],
            answerIndex: 0,
          ));
    });

    testWidgets('덧붙인 말', (tester) async {
      await staysOn(
          tester,
          const WordGameQuestion(
            wordId: 'a',
            prompt: 'apple',
            rightNote: '뜻은 사과',
            choices: ['맞는 뜻', '다른 뜻 하나', '다른 뜻 둘', '다른 뜻 셋'],
            answerIndex: 0,
          ));
    });
  });

  // 화면 읽기는 '맞았어요'를 읽는 도중에 화면이 바뀌면 끊긴다.
  testWidgets('화면 읽기를 쓰면 넘기지 않는다', (tester) async {
    await pumpGame(tester, three, screenReader: true);
    await tester.tap(choice(0));
    await tester.pump();
    await wait(tester);
    expect(progress(tester), '1 / 3');
  });

  testWidgets('듣기에 손이 닿으면 넘기지 않고 기다린다', (tester) async {
    await pumpGame(tester, [_plain('a', 'apple', say: 'apple'), three[1]]);
    await tester.tap(choice(0));
    await tester.pump();
    // 듣기 단추에 손을 댔다 뗀다(소리를 내는 쪽은 이 테스트가 보는 것이 아니다).
    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(WordGameSayButton)));
    await gesture.cancel();
    await tester.pump();
    await wait(tester);
    expect(progress(tester), '1 / 2');
  });

  testWidgets('그만할지 묻는 창이 떠 있으면 그 뒤에서 넘기지 않는다', (tester) async {
    await pumpGame(tester, three);
    await tester.tap(choice(0));
    await tester.pump();
    showDialog<void>(
      context: tester.element(find.byType(WordGamePlaySheet)),
      builder: (_) => const AlertDialog(title: Text('게임을 그만할까요?')),
    );
    await tester.pump();
    await wait(tester);
    expect(progress(tester), '1 / 3');
  });

  // 적는 게임 둘(뜻 그대로 쓰기·스펠링 쓰기)도 같다.
  group('적는 게임', () {
    const questions = [
      WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
      WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
    ];
    final input = find.byKey(const ValueKey('word-game-input'));

    Future<void> pumpTyping(WidgetTester tester) =>
        tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: WordTypingSheet(
              title: '스펠링 쓰기',
              questions: questions,
              inputHint: '단어를 적어요',
              spelling: true,
            ),
          ),
        ));

    Future<void> answer(WidgetTester tester, String text) async {
      await tester.enterText(input, text);
      await tester.pump();
      await tester.tap(next); // 확인
      await tester.pump();
    }

    testWidgets('맞게 적으면 저절로 다음 문제로 넘어가고 칸이 비워진다', (tester) async {
      await pumpTyping(tester);
      await answer(tester, 'nervous');
      expect(progress(tester), '1 / 2');
      expect(find.text('맞았어요!'), findsOneWidget);

      await wait(tester);
      expect(progress(tester), '2 / 2');
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    });

    testWidgets('틀리게 적으면 정답을 보게 기다린다', (tester) async {
      await pumpTyping(tester);
      await answer(tester, 'wrong');
      await wait(tester);
      expect(progress(tester), '1 / 2');
      expect(find.textContaining('정답은 nervous'), findsOneWidget);
    });

    testWidgets('기다리지 않고 다음을 눌러도 한 문제만 넘어간다', (tester) async {
      await pumpTyping(tester);
      await answer(tester, 'nervous');
      // 방금 누른 '확인' 자리에 '다음'이 들어선다. 잇달아 눌린 것은 막으므로
      // 그 틈을 넘긴 뒤 누른다.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(next);
      await tester.pump();
      expect(progress(tester), '2 / 2');
      await wait(tester);
      expect(progress(tester), '2 / 2');
    });
  });
}
