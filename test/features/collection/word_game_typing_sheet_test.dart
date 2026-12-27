// 답을 글로 적는 단어 게임 한 판(2026-12-10, 사용자 요청: 뜻 그대로 쓰기·
// 스펠링 쓰기).
//
// 적고 확인하면 맞았는지 알리고, 틀리면 정답을 보여 준다. 모르면 '모르겠어요'로
// 넘어간다(틀린 것으로 센다). 끝나면 맞힌 수와 틀린 문제를 보이고, 틀린 것만
// 한 판 더 할 수 있다.
//
// 실행: flutter test test/features/collection/word_game_typing_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

const _questions = [
  WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
  WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
];

void main() {
  Future<void> pumpGame(
    WidgetTester tester, {
    void Function(String wordId)? onWrongAnswer,
    void Function(String wordId)? onPlayed,
    bool spelling = true,
    List<WordTypingQuestion> questions = _questions,
  }) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordTypingSheet(
            title: '스펠링 쓰기',
            questions: questions,
            inputHint: '단어를 적어요',
            spelling: spelling,
            onPlayed: onPlayed,
            onWrongAnswer: onWrongAnswer,
          ),
        ),
      ));

  final input = find.byKey(const ValueKey('word-game-input'));
  final next = find.byKey(const ValueKey('word-game-next'));
  final giveUp = find.byKey(const ValueKey('word-game-give-up'));
  String textOf(String key) =>
      (find.byKey(ValueKey(key)).evaluate().single.widget as Text).data!;
  bool nextEnabled(WidgetTester tester) =>
      tester.widget<FilledButton>(next).onPressed != null;

  Future<void> answer(WidgetTester tester, String text) async {
    await tester.enterText(input, text);
    await tester.pump();
    await tester.tap(next); // 확인
    await tester.pump();
  }

  // 일본어·중국어 자판이 없는 폰은 '모르겠어요'밖에 못 눌렀다(손님 눈 목록 45
  // '구3', 12-27).
  group('글자 고르기', () {
    const pick = ValueKey('word-game-pick-letters');
    const japanese = [
      WordTypingQuestion(
          wordId: 'a',
          prompt: '먹다',
          answer: '食べる',
          alike: ['飲む'],
          letters: ['べ', '駅', '食', '飲', 'む', 'る', 'か', 'し']),
      WordTypingQuestion(
          wordId: 'b', prompt: '역', answer: '駅', letters: ['食', '駅']),
    ];
    Future<void> press(WidgetTester tester, List<String> letters) async {
      for (final letter in letters) {
        await tester.tap(find.byKey(ValueKey('word-game-letter-$letter')));
        await tester.pump();
      }
    }

    String typed(WidgetTester tester) =>
        tester.widget<TextField>(input).controller!.text;
    bool focused(WidgetTester tester) =>
        tester.widget<TextField>(input).focusNode!.hasFocus;

    testWidgets('글자를 눌러 적고, 지우고, 맞힌다', (tester) async {
      await pumpGame(tester, questions: japanese);
      expect(find.byKey(const ValueKey('word-game-letter-食')), findsNothing);
      expect(focused(tester), isTrue);
      await tester.tap(find.byKey(pick));
      await tester.pump();
      expect(focused(tester), isFalse, reason: '자판이 글자판을 가린다');

      await press(tester, ['食', '駅']);
      await tester.tap(find.byKey(const ValueKey('word-game-letter-back')));
      await tester.pump();
      await press(tester, ['べ', 'る']);
      expect(typed(tester), '食べる');
      await tester.tap(next);
      await tester.pump();
      expect(find.text('맞았어요!'), findsOneWidget);
      expect(find.byKey(pick), findsNothing);

      // 다음 문제도 글자판으로 이어진다.
      await tester.tap(next);
      await tester.pump();
      expect(focused(tester), isFalse);
      await press(tester, ['駅']);
      await tester.tap(next);
      await tester.pump();
      expect(find.text('맞았어요!'), findsOneWidget);
    });

    // 눕힌 폰과 화면 읽기(목록 46 '주3', 12-27).
    testWidgets('누를 때마다 지금까지 적은 글을 말로 알린다', (tester) async {
      await pumpGame(tester, questions: japanese);
      await tester.tap(find.byKey(pick));
      await tester.pump();
      tester.takeAnnouncements();
      Future<void> back() async {
        await tester.tap(find.byKey(const ValueKey('word-game-letter-back')));
        await tester.pump();
      }

      await press(tester, ['食', 'べ']);
      await back();
      await back();
      expect([for (final a in tester.takeAnnouncements()) a.message],
          ['食', '食べ', '食', '모두 지웠어요']);
    });

    testWidgets('낮은 눕힌 폰에서도 글자와 확인 단추가 다 보인다', (tester) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpGame(tester, questions: japanese);
      await tester.tap(find.byKey(pick));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(next.hitTestable(), findsOneWidget);
      for (final letter in japanese.first.letters) {
        expect(find.byKey(ValueKey('word-game-letter-$letter')).hitTestable(),
            findsOneWidget,
            reason: letter);
      }
      // 자판으로 돌아가도 초점이 칸에 있다.
      await tester.tap(find.byKey(pick));
      await tester.pump();
      expect(focused(tester), isTrue);
    });

    testWidgets('뜻이 비슷한 다른 단어를 적었으면 새로 누른 글자로 바뀐다', (tester) async {
      await pumpGame(tester, questions: japanese);
      await tester.tap(find.byKey(pick));
      await tester.pump();
      await press(tester, ['飲', 'む']);
      await tester.tap(next);
      await tester.pump();
      expect(find.text('뜻이 비슷한 다른 단어예요'), findsOneWidget);
      await press(tester, ['食', 'べ']);
      expect(typed(tester), '食べ');
    });

    testWidgets('끄면 자판이 돌아오고, 영어 답에는 없다', (tester) async {
      await pumpGame(tester, questions: japanese);
      await tester.tap(find.byKey(pick));
      await tester.pump();
      await tester.tap(find.byKey(pick));
      await tester.pump();
      expect(focused(tester), isTrue);
      expect(find.byKey(const ValueKey('word-game-letter-食')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpGame(tester);
      expect(find.byKey(pick), findsNothing);
    });
  });

  // 게임은 덜 푼 단어부터 낸다. 다시 풀 때마다 세면 틀렸던 단어가 맞힌 단어보다
  // 많이 푼 것이 되어 뒤로 밀린다(2026-12-12).
  testWidgets('틀린 문제를 다시 풀 때는 풀었다고 또 알리지 않는다. 또 틀리면 틀렸다고는 알린다', (tester) async {
    final played = <String>[];
    final wrong = <String>[];
    await pumpGame(tester, onPlayed: played.add, onWrongAnswer: wrong.add);
    await answer(tester, 'happy'); // a: 틀림
    await tester.tap(next);
    await tester.pump();
    await answer(tester, 'schedule'); // b: 맞음
    await tester.tap(next);
    await tester.pump();
    expect(played, ['a', 'b']);
    expect(wrong, ['a']);

    // 다시 푼다: 또 틀린다.
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    await tester.pump();
    await answer(tester, 'sad');
    await tester.tap(next);
    await tester.pump();
    expect(played, ['a', 'b'], reason: '다시 푼 것은 세지 않는다');
    expect(wrong, ['a', 'a'], reason: '틀린 것은 틀릴 때마다 알린다');

    // 한 번 더: '모르겠어요'로 넘겨도 세지 않는다.
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    await tester.pump();
    await tester.tap(giveUp);
    await tester.pump();
    expect(played, ['a', 'b']);
    expect(wrong, ['a', 'a', 'a']);
  });

  testWidgets('문제를 보이고, 적기 전에는 확인할 수 없다', (tester) async {
    await pumpGame(tester);
    expect(textOf('word-game-title'), '스펠링 쓰기');
    expect(textOf('word-game-progress'), '1 / 2');
    expect(textOf('word-game-prompt'), '긴장한');
    expect(find.text('단어를 적어요'), findsOneWidget);
    expect(find.text('확인'), findsOneWidget);
    expect(nextEnabled(tester), isFalse);

    await tester.enterText(input, '   ');
    await tester.pump();
    expect(nextEnabled(tester), isFalse, reason: '빈칸만으로는 확인할 수 없다');

    await tester.enterText(input, 'n');
    await tester.pump();
    expect(nextEnabled(tester), isTrue);
  });

  testWidgets('철자 게임은 기기가 답을 고쳐 주지 않게 한다', (tester) async {
    await pumpGame(tester);
    var field = tester.widget<TextField>(input);
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);

    await pumpGame(tester, spelling: false);
    field = tester.widget<TextField>(input);
    expect(field.autocorrect, isTrue);
    expect(field.enableSuggestions, isTrue);
  });

  // 안드로이드는 '추천 끔'을 받으면 영문 전용 자판을 띄운다(비밀번호 칸
  // 방식). 일본어·중국어 답을 아예 못 적는다(2026-12-12).
  testWidgets('철자 게임이라도 영문 자판으로 못 적는 답이 있으면 추천을 끄지 않는다', (tester) async {
    await pumpGame(tester, questions: const [
      WordTypingQuestion(wordId: 'a', prompt: '먹다', answer: '食べる'),
      WordTypingQuestion(wordId: 'b', prompt: '커피', answer: 'コーヒー'),
    ]);
    var field = tester.widget<TextField>(input);
    expect(field.enableSuggestions, isTrue);
    expect(field.autocorrect, isFalse, reason: '고쳐 주는 것은 여전히 끈다');

    // 하나만 섞여 있어도 그렇다. 문제마다 바꾸면 자판이 붙어 있는 동안에는
    // 바뀐 것이 넘어가지 않는다.
    await pumpGame(tester, questions: const [
      WordTypingQuestion(wordId: 'a', prompt: '좋아', answer: 'OK'),
      WordTypingQuestion(wordId: 'b', prompt: '안녕', answer: '你好'),
    ]);
    field = tester.widget<TextField>(input);
    expect(field.enableSuggestions, isTrue);

    // 뜻을 적는 게임은 원래 끄지 않는다.
    await pumpGame(tester, spelling: false, questions: const [
      WordTypingQuestion(wordId: 'a', prompt: '食べる', answer: '먹다'),
    ]);
    field = tester.widget<TextField>(input);
    expect(field.enableSuggestions, isTrue);
    expect(field.autocorrect, isTrue);
  });

  testWidgets('여러 뜻 가운데 하나만 적어 맞으면 적어 둔 뜻을 다 보여 준다', (tester) async {
    const question = WordTypingQuestion(
        wordId: 'a',
        prompt: 'leave',
        answer: '가다, 떠나다 / (시간이) 지나다',
        anyMeaningPart: true);
    await pumpGame(tester, spelling: false, questions: const [question]);
    await answer(tester, '떠나다');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('word-game-feedback')))
            .data!
            .replaceAll('\n', ' '),
        '맞았어요! · 가다, 떠나다 / (시간이) 지나다');

    // 다 적었으면 되풀이하지 않는다(덧말은 안 적어도 된다).
    expect(question.leavesOutMeaning('지나다, 가다, 떠나다'), isFalse);
    expect(question.leavesOutMeaning('가다'), isTrue);
    expect(question.leavesOutMeaning('오다'), isFalse, reason: '틀린 답');
  });

  testWidgets('맞게 적으면 맞았다고 알리고 다음으로 넘어간다', (tester) async {
    await pumpGame(tester);
    await answer(tester, ' Nervous ');
    expect(textOf('word-game-feedback'), '맞았어요!');
    expect(find.text('다음'), findsOneWidget);
    expect(giveUp, findsNothing, reason: '확인한 뒤에는 모르겠어요가 없다');

    // 확인한 뒤에는 적은 글을 바꿀 수 없다.
    await tester.enterText(input, 'changed');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, ' Nervous ');
    expect(textOf('word-game-feedback'), '맞았어요!');

    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-progress'), '2 / 2');
    expect(textOf('word-game-prompt'), '일정');
    expect(tester.widget<TextField>(input).controller!.text, isEmpty,
        reason: '입력 칸을 비운다');
  });

  // ── 갈림길을 망가뜨려 보니 묶이지 않았던 자리들(2026-12-11) ─────────────
  group('입력 칸', () {
    IconData? fieldIcon(WidgetTester tester) {
      final icon = find.descendant(of: input, matching: find.byType(Icon));
      return icon.evaluate().isEmpty ? null : tester.widget<Icon>(icon).icon;
    }

    bool hasFocus(WidgetTester tester) => tester
        .widget<EditableText>(
            find.descendant(of: input, matching: find.byType(EditableText)))
        .focusNode
        .hasFocus;

    testWidgets('매기기 전에는 힌트 전구가 있고, 맞으면 체크, 틀리면 X가 뜬다', (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'nervous');
      await tester.pump();
      expect(fieldIcon(tester), Icons.lightbulb_outline_rounded);
      await tester.tap(next);
      await tester.pump();
      expect(fieldIcon(tester), Icons.check_circle_rounded);

      await tester.tap(next); // 다음
      await tester.pump();
      expect(fieldIcon(tester), Icons.lightbulb_outline_rounded);
      await tester.tap(giveUp);
      await tester.pump();
      expect(fieldIcon(tester), Icons.cancel_rounded);
    });

    testWidgets('빈 답은 자판의 완료로도 매기지 않는다', (tester) async {
      final played = <String>[];
      await pumpGame(tester, onPlayed: played.add);
      await tester.showKeyboard(input);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(played, isEmpty);
      expect(find.text('확인'), findsOneWidget);

      await tester.enterText(input, '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(played, isEmpty, reason: '띄어쓰기만 적은 것도 빈 답이다');
    });

    testWidgets('다음 문제로 넘어가도, 틀린 것만 다시 해도 입력 칸에 커서가 있다', (tester) async {
      await pumpGame(tester);
      await tester.pump();
      expect(hasFocus(tester), isTrue);
      await answer(tester, 'happy'); // 틀림
      await tester.tap(next); // 다음
      await tester.pump();
      expect(hasFocus(tester), isTrue);

      await answer(tester, 'schedule');
      await tester.tap(next); // 결과 보기
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
      await tester.pump();
      expect(textOf('word-game-prompt'), '긴장한');
      expect(hasFocus(tester), isTrue);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    });
  });

  // 모르겠다고 넘기기 전에 첫 글자를 한 번 볼 수 있다(2026-12-11).
  group('첫 글자 힌트', () {
    final hintButton = find.byKey(const ValueKey('word-game-hint-button'));
    final letterHint = find.byKey(const ValueKey('word-game-letter-hint'));
    bool hintEnabled(WidgetTester tester) =>
        tester.widget<IconButton>(hintButton).onPressed != null;

    testWidgets('전구를 누르면 첫 글자만 보이고 나머지는 가린다', (tester) async {
      await pumpGame(tester);
      expect(letterHint, findsNothing, reason: '누르기 전에는 안 보인다');
      expect(hintEnabled(tester), isTrue);

      await tester.tap(hintButton);
      await tester.pump();
      expect(textOf('word-game-letter-hint'), 'n······');
      expect(hintEnabled(tester), isFalse, reason: '한 문제에 한 번이다');
      expect(
          tester
              .widget<Icon>(
                  find.descendant(of: hintButton, matching: find.byType(Icon)))
              .icon,
          Icons.lightbulb_rounded);
    });

    testWidgets('힌트를 봐도 적은 글과 커서는 그대로다', (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'ner');
      await tester.pump();
      await tester.tap(hintButton);
      await tester.pump();
      final field = tester.widget<EditableText>(
          find.descendant(of: input, matching: find.byType(EditableText)));
      expect(field.controller.text, 'ner');
      expect(field.focusNode.hasFocus, isTrue);
    });

    testWidgets('힌트를 보고 맞혀도 맞은 것으로 센다', (tester) async {
      final wrongIds = <String>[];
      await pumpGame(tester, onWrongAnswer: wrongIds.add);
      await tester.tap(hintButton);
      await tester.pump();
      await answer(tester, 'nervous');
      expect(textOf('word-game-feedback'), '맞았어요!');
      expect(wrongIds, isEmpty);
      expect(letterHint, findsOneWidget, reason: '매긴 뒤에도 본 힌트는 남는다');
    });

    testWidgets('다음 문제로 가면 다시 가린다. 틀린 것만 다시 해도 같다', (tester) async {
      await pumpGame(tester);
      await tester.tap(hintButton);
      await tester.pump();
      await tester.tap(giveUp);
      await tester.pump();
      await tester.tap(next); // 다음
      await tester.pump();
      expect(letterHint, findsNothing);
      expect(hintEnabled(tester), isTrue);

      await tester.tap(hintButton);
      await tester.pump();
      expect(textOf('word-game-letter-hint'), 's·······');
      await tester.tap(giveUp);
      await tester.pump();
      await tester.tap(next); // 결과 보기
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
      expect(letterHint, findsNothing);
      expect(hintEnabled(tester), isTrue);
    });

    testWidgets('글자가 하나뿐인 정답에는 전구가 없다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: WordTypingSheet(
            title: '스펠링 쓰기',
            questions: [
              WordTypingQuestion(wordId: 'a', prompt: '나무', answer: '木'),
            ],
          ),
        ),
      ));
      expect(hintButton, findsNothing);
    });
  });

  testWidgets('자판을 내려 둔 채 넘어가도 다음 문제에서는 입력 칸에 커서가 돌아온다', (tester) async {
    bool hasFocus() => tester
        .widget<EditableText>(
            find.descendant(of: input, matching: find.byType(EditableText)))
        .focusNode
        .hasFocus;
    await pumpGame(tester);
    await answer(tester, 'happy');
    FocusManager.instance.primaryFocus?.unfocus(); // 자판을 내린다
    await tester.pump();
    expect(hasFocus(), isFalse);

    await tester.tap(next); // 다음
    await tester.pump();
    expect(textOf('word-game-prompt'), '일정');
    expect(hasFocus(), isTrue);
  });

  testWidgets('뜻 그대로 쓰기는 발음을 작게 보여 주고, 없으면 그 줄을 두지 않는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: WordTypingSheet(
          title: '뜻 그대로 쓰기',
          inputHint: '뜻을 적어요',
          questions: [
            WordTypingQuestion(
                wordId: 'a', prompt: 'nervous', answer: '긴장한', hint: '너버스'),
            WordTypingQuestion(wordId: 'b', prompt: 'schedule', answer: '일정'),
          ],
        ),
      ),
    ));
    expect(textOf('word-game-hint'), '너버스');
    await tester.tap(giveUp);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(find.byKey(const ValueKey('word-game-hint')), findsNothing);
  });

  group('끝난 뒤', () {
    testWidgets('진행 글은 문제 수와 같고, 틀린 줄은 문제와 정답 차례다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'happy'); // 틀림
      await tester.tap(next);
      await tester.pump();
      await answer(tester, 'schedule'); // 맞음
      await tester.tap(next);
      await tester.pump();

      expect(textOf('word-game-progress'), '2 / 2');
      final row = find.descendant(
          of: find.byKey(const ValueKey('word-game-wrong-list')),
          matching: find.byType(Text));
      expect([for (final e in row.evaluate()) (e.widget as Text).data],
          ['긴장한', 'nervous']);
      expect(
          tester
              .widget<Icon>(find.byKey(const ValueKey('word-game-result-icon')))
              .icon,
          Icons.check_circle_rounded,
          reason: '틀린 것이 있으면 트로피가 아니다');
    });

    testWidgets('다 맞히면 트로피가 뜨고 다시 하기 단추가 없다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'nervous');
      await tester.tap(next);
      await tester.pump();
      await answer(tester, 'schedule');
      await tester.tap(next);
      await tester.pump();
      expect(textOf('word-game-result-note'), '모두 맞혔어요!');
      expect(
          tester
              .widget<Icon>(find.byKey(const ValueKey('word-game-result-icon')))
              .icon,
          Icons.emoji_events_rounded);
      expect(find.byKey(const ValueKey('word-game-retry-wrong')), findsNothing);
    });
  });

  testWidgets('문제가 없어도 화면이 깨지지 않는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: WordTypingSheet(
            title: '스펠링 쓰기', inputHint: '단어를 적어요', questions: []),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(textOf('word-game-progress'), '0 / 0');
    expect(
        tester
            .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator))
            .value,
        0);
  });

  testWidgets('자판이 올라오면 단추가 자판 위에 있다', (tester) async {
    const screen = Size(375, 667);
    const keyboard = 300.0;
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        // 앱처럼 시트로 띄운다. 시트는 자판만큼 저절로 올라가지 않는다.
        resizeToAvoidBottomInset: false,
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: context,
              dismissible: false,
              builder: (_) => const WordTypingSheet(
                  title: '스펠링 쓰기', inputHint: '단어를 적어요', questions: _questions),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(next).dy,
        lessThanOrEqualTo(screen.height - keyboard));
  });

  // 결과 글은 입력 칸 아래에 있다. 작은 폰에서 자판이 올라와 있으면 보이는 곳이
  // 좁아, 문제가 길거나 첫 글자 힌트를 띄우면 결과 글이 단추 뒤로 잘렸다
  // (2026-12-11). 답을 매기면 결과 글이 보이게 밀고, 다음 문제는 맨 위부터 보인다.
  testWidgets('자판이 올라온 작은 폰에서도 매긴 결과가 보이고, 다음 문제는 위부터 보인다', (tester) async {
    const screen = Size(375, 667);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: context,
              dismissible: false,
              builder: (_) => const WordTypingSheet(
                  title: '스펠링 쓰기',
                  inputHint: '단어를 적어요',
                  questions: [
                    WordTypingQuestion(
                        wordId: 'a',
                        prompt: '잘 부러지는, 깨지기 쉬운 것을 가리키는 말',
                        answer: 'brittle',
                        // 앱은 늘 들려줄 글을 싣는다. 듣기 단추만큼 줄이 높다.
                        say: 'brittle'),
                    // 둘째 문제는 힌트 없이도 보이는 곳보다 길다.
                    WordTypingQuestion(
                        wordId: 'b',
                        prompt: '미리 정해 둔 시간의 차례를 가리키는 말. 언제 무엇을 '
                            '할지 적어 둔 것으로, 일이 많을 때 이것을 먼저 '
                            '확인하고 움직인다고들 한다.',
                        answer: 'schedule',
                        say: 'schedule'),
                  ]),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    Rect viewport() => tester.getRect(find.byType(SingleChildScrollView));
    Rect rectOf(String key) => tester.getRect(find.byKey(ValueKey(key)));

    await tester.tap(find.byKey(const ValueKey('word-game-hint-button')));
    await tester.pumpAndSettle();
    await tester.enterText(input, 'wrong');
    await tester.pump();
    await tester.tap(next); // 확인
    await tester.pumpAndSettle();
    final feedback = rectOf('word-game-feedback');
    expect(feedback.top, greaterThanOrEqualTo(viewport().top));
    expect(feedback.bottom, lessThanOrEqualTo(viewport().bottom),
        reason: '결과 글 ${feedback.top}~${feedback.bottom}, 보이는 곳 ${viewport()}');

    await tester.tap(next); // 다음
    await tester.pumpAndSettle();
    final prompt = rectOf('word-game-prompt');
    expect(prompt.top, greaterThanOrEqualTo(viewport().top),
        reason: '문제 글 ${prompt.top}~${prompt.bottom}, 보이는 곳 ${viewport()}');
  });

  // 틀린 답에 정답을 보일 때, 빠뜨렸거나 다르게 적은 글자를 짚는다(굵게, 뒤에
  // 옅은 바탕 - 2026-12-11). 정답만 보여서는 어디서 틀렸는지 눈으로 다시
  // 견줘야 한다.
  group('틀린 글자 짚기', () {
    final input = find.byKey(const ValueKey('word-game-input'));
    final next = find.byKey(const ValueKey('word-game-next'));
    final giveUp = find.byKey(const ValueKey('word-game-give-up'));
    Text feedbackText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('word-game-feedback')));

    /// 짚은(뒤에 바탕이 깔린) 조각들의 글.
    List<String> marked(WidgetTester tester) => [
          for (final span
              in (feedbackText(tester).textSpan as TextSpan?)?.children ??
                  const <InlineSpan>[])
            if (span is TextSpan && span.style?.backgroundColor != null)
              span.text!,
        ];

    Future<void> answer(WidgetTester tester, String text) async {
      await tester.enterText(input, text);
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
    }

    // 뜻 그대로 쓰기는 낱뜻 하나만 적어도 맞다(2026-12-14). 하나를 거의 맞게
    // 적으면 그 낱뜻 안의 글자를 짚는다.
    testWidgets('뜻 그대로 쓰기: 낱뜻 하나를 거의 맞게 적으면 그 안의 글자를 짚는다', (tester) async {
      await pumpGame(tester, spelling: false, questions: const [
        WordTypingQuestion(
            wordId: 'a',
            prompt: 'postpone',
            answer: '미루다, 연기하다',
            anyMeaningPart: true),
      ]);
      await answer(tester, '연기하디');
      expect(feedbackText(tester).textSpan!.toPlainText(),
          '거의 맞았어요 · 정답은 미루다, 연기하다');
      expect(marked(tester), ['다']);
    });

    testWidgets('빠뜨린 글자만 짚고, 한 줄로 읽으면 전과 같다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'nervos');
      expect(marked(tester), ['u']);
      final text = feedbackText(tester);
      expect(text.textSpan!.toPlainText(), '거의 맞았어요 · 정답은 nervous');
      expect(text.semanticsLabel, '거의 맞았어요 · 정답은 nervous · 틀린 글자 u',
          reason: '화면 읽기는 조각이 아니라 한 줄로 읽고, 짚은 글자를 말로 듣는다');
      // 바탕은 글 색을 옅게 한 것이다.
      final span = (text.textSpan! as TextSpan)
          .children!
          .whereType<TextSpan>()
          .firstWhere((s) => s.style?.backgroundColor != null);
      expect(span.style!.backgroundColor,
          text.style!.color!.withValues(alpha: wordGameMissedLetterTint));
      expect(span.style!.fontWeight, wordGameMissedLetterStyle.fontWeight);
      expect(span.style!.color, isNot(text.style!.color),
          reason: '짚은 글자는 본문 색이다(옅은 빨강 위의 빨강은 흐리다)');
    });

    testWidgets('떨어진 글자 여럿이면 조각도 여럿이다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'nrvus');
      expect(marked(tester), ['e', 'o']);
      expect(feedbackText(tester).textSpan!.toPlainText(), '정답은 nervous');
    });

    testWidgets('다른 말을 적었으면 짚지 않는다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'happy');
      expect(feedbackText(tester).data, '정답은 nervous');
      expect(marked(tester), isEmpty);
    });

    testWidgets('맞았으면 짚지 않는다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'nervous');
      expect(feedbackText(tester).data, '맞았어요!');
      expect(marked(tester), isEmpty);
    });

    testWidgets("적다 말고 '모르겠어요'를 누르면 짚지 않는다", (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'nervos');
      await tester.pump();
      await tester.tap(giveUp);
      await tester.pump();
      expect(feedbackText(tester).data, '정답은 nervous');
      expect(marked(tester), isEmpty);
    });

    testWidgets('앞 문제에서 짚은 것이 다음 문제로 넘어가지 않는다', (tester) async {
      await pumpGame(tester);
      await answer(tester, 'nervos');
      expect(marked(tester), ['u']);
      await tester.tap(next); // 다음
      await tester.pump();
      expect(marked(tester), isEmpty, reason: '아직 매기지 않았다');
      await tester.tap(giveUp);
      await tester.pump();
      expect(feedbackText(tester).data, '정답은 schedule');
      expect(marked(tester), isEmpty);
    });
  });

  // 오타쯤으로 틀리면 '거의 맞았어요'를 붙인다(2026-12-11). 틀린 것으로 센다.
  group('거의 맞았을 때', () {
    final input = find.byKey(const ValueKey('word-game-input'));
    final next = find.byKey(const ValueKey('word-game-next'));
    // 틀린 글자를 짚으면 글이 조각으로 나뉜다. 어느 쪽이든 한 줄로 읽는다.
    String feedback(WidgetTester tester) {
      final text =
          tester.widget<Text>(find.byKey(const ValueKey('word-game-feedback')));
      return text.data ?? text.textSpan!.toPlainText();
    }

    testWidgets('글자 하나 차이로 틀리면 거의 맞았다고 하고 정답을 알린다', (tester) async {
      final wrong = <String>[];
      await pumpGame(tester, onWrongAnswer: wrong.add);
      await tester.enterText(input, 'nervos');
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(feedback(tester), '거의 맞았어요 · 정답은 nervous');
      expect(wrong, ['a'], reason: '틀린 것으로 센다');
    });

    testWidgets('많이 다르면 정답만 알린다', (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'happy');
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(feedback(tester), '정답은 nervous');
    });

    testWidgets("거의 맞게 적어 놓고 '모르겠어요'를 누르면 정답만 알린다", (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'nervos');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
      await tester.pump();
      expect(feedback(tester), '정답은 nervous');
    });

    testWidgets('다음 문제로 넘어가면 앞 문제의 것이 남지 않는다', (tester) async {
      await pumpGame(tester);
      await tester.enterText(input, 'nervos');
      await tester.pump();
      await tester.tap(next); // 확인
      await tester.pump();
      await tester.tap(next); // 다음
      await tester.pump();
      await tester.enterText(input, 'happy');
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(feedback(tester), '정답은 schedule');
    });
  });

  testWidgets('하나도 못 맞히면 결과 화면에 큰 그림이 없다', (tester) async {
    await pumpGame(tester);
    for (var i = 0; i < _questions.length; i++) {
      await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-next')));
      await tester.pump();
    }
    expect(
        find.byKey(const ValueKey('word-game-result-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-game-result-icon')), findsNothing);
  });

  testWidgets('다른 정답을 적어도 맞았다고 한다', (tester) async {
    final wrong = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: WordTypingSheet(
          title: '스펠링 쓰기',
          inputHint: '단어를 적어요',
          spelling: true,
          onWrongAnswer: wrong.add,
          questions: const [
            WordTypingQuestion(
                wordId: 'fragile',
                prompt: '깨지기 쉬운',
                answer: 'fragile',
                alsoAccepted: ['brittle']),
          ],
        ),
      ),
    ));
    await tester.enterText(
        find.byKey(const ValueKey('word-game-input')), 'Brittle');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pump();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('word-game-feedback')))
            .data,
        '맞았어요!');
    expect(wrong, isEmpty);
  });

  testWidgets('틀리게 적으면 정답을 알리고, 끝에 맞힌 수와 틀린 문제를 보인다', (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);
    // 글자 하나 차이면 '거의 맞았어요'가 붙는다. 여기서는 아주 다른 답을 적는다.
    await answer(tester, 'happy');
    expect(textOf('word-game-feedback'), '정답은 nervous');
    expect(wrongIds, ['a']);
    await tester.tap(next);
    await tester.pump();

    await answer(tester, 'schedule');
    expect(find.text('결과 보기'), findsOneWidget);
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-result-title'), '2문제 중 1개 맞혔어요');
    expect(textOf('word-game-result-note'), '틀린 단어는 오늘 복습에 올려 두었어요.');
    expect(find.text('긴장한'), findsOneWidget);
    expect(find.text('nervous'), findsOneWidget);
    expect(wrongIds, ['a'], reason: '맞힌 단어는 알리지 않는다');
  });

  testWidgets("'모르겠어요'는 정답을 보여 주고 틀린 것으로 센다", (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);
    await tester.tap(giveUp);
    await tester.pump();
    expect(textOf('word-game-feedback'), '정답은 nervous');
    expect(wrongIds, ['a']);
    expect(find.text('다음'), findsOneWidget);
  });

  // 게임별 푼 횟수(2026-12-10, 사용자 요청).
  testWidgets("확인하거나 '모르겠어요'를 누를 때마다 한 번씩 풀었다고 알린다", (tester) async {
    final played = <String>[];
    await pumpGame(tester, onPlayed: played.add);
    await tester.enterText(input, 'ner');
    await tester.pump();
    expect(played, isEmpty, reason: '적는 동안에는 세지 않는다');

    await tester.tap(next); // 확인(틀림)
    await tester.pump();
    expect(played, ['a']);
    await tester.tap(next); // 다음
    await tester.pump();
    expect(played, ['a'], reason: '넘어가는 것은 세지 않는다');

    await tester.tap(giveUp);
    await tester.pump();
    expect(played, ['a', 'b']);
  });

  testWidgets('자판의 완료로도 확인하고 넘어간다', (tester) async {
    await pumpGame(tester);
    await tester.enterText(input, 'nervous');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(textOf('word-game-feedback'), '맞았어요!');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(textOf('word-game-progress'), '2 / 2');
  });

  testWidgets('틀린 문제만 모아 한 판 더 한다', (tester) async {
    await pumpGame(tester);
    await answer(tester, 'x'); // 첫 문제: 틀림
    await tester.tap(next);
    await tester.pump();
    await answer(tester, 'schedule'); // 둘째 문제: 맞음
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-result-note'), '틀린 문제를 한 번 더 볼 수 있어요.');
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    expect(textOf('word-game-progress'), '1 / 1');
    expect(textOf('word-game-prompt'), '긴장한');

    await answer(tester, 'nervous');
    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-result-title'), '1문제 중 1개 맞혔어요');
    expect(textOf('word-game-result-note'), '모두 맞혔어요!');
    expect(find.byKey(const ValueKey('word-game-retry-wrong')), findsNothing);
  });

  // 화면이 틀에 넘기는 값(2026-12-12). 값을 바꿔 망가뜨려 보니 진행 막대의
  // 찬 정도, 알림 줄의 색, 다시 단추에 적는 수를 테스트가 못 잡았다.
  double barValue(WidgetTester tester) => tester
      .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
      .value!;
  Color feedbackColor(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('word-game-feedback')))
      .style!
      .color!;
  AppTokens tokensOf(WidgetTester tester) => AppTokens.of(
      tester.element(find.byKey(const ValueKey('word-game-feedback'))));

  testWidgets('진행 막대는 끝낸 문제만큼 찬다', (tester) async {
    await pumpGame(tester);
    expect(barValue(tester), 0);
    await answer(tester, 'nervous');
    expect(barValue(tester), 0, reason: '매겼어도 넘기기 전에는 그대로다');
    await tester.tap(next);
    await tester.pump();
    expect(barValue(tester), 0.5);
    await answer(tester, 'schedule');
    await tester.tap(next);
    await tester.pump();
    expect(barValue(tester), 1);
  });

  testWidgets('알림 줄은 맞으면 성공 색, 틀리면 위험 색이다', (tester) async {
    await pumpGame(tester);
    await answer(tester, 'nervous');
    expect(feedbackColor(tester), tokensOf(tester).success);
    await tester.tap(next);
    await tester.pump();
    await tester.tap(giveUp);
    await tester.pump();
    expect(feedbackColor(tester), tokensOf(tester).danger);
  });

  testWidgets('다시 단추에는 틀린 문제 수를 적는다(전체 문제 수가 아니다)', (tester) async {
    await pumpGame(tester);
    await answer(tester, 'nervous');
    await tester.tap(next);
    await tester.pump();
    await tester.tap(giveUp);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(find.text('틀린 1문제 다시'), findsOneWidget);
  });
}
