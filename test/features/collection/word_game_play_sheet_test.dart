// 단어 게임 한 판(2026-12-10, 사용자 요청).
//
// 보기를 고르면 맞았는지 알리고, 끝나면 몇 개 맞혔는지와 틀린 문제를 보여 준다.
// 틀린 문제만 모아 한 판 더 할 수 있다.
//
// 실행: flutter test test/features/collection/word_game_play_sheet_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';

const _questions = [
  WordGameQuestion(
    wordId: 'a',
    prompt: 'I was $wordGameBlank.',
    hint: '긴장했어요.',
    reveal: 'I was nervous.',
    choices: ['schedule', 'nervous', 'trend', 'huge'],
    answerIndex: 1,
  ),
  WordGameQuestion(
    wordId: 'b',
    prompt: 'schedule',
    choices: ['일정', '경향', '거대한', '긴장한'],
    answerIndex: 0,
  ),
];

void main() {
  Future<void> pumpGame(
    WidgetTester tester, {
    void Function(String wordId)? onWrongAnswer,
    void Function(String wordId)? onPlayed,
  }) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WordGamePlaySheet(
            title: '예문 빈칸 채우기',
            questions: _questions,
            onPlayed: onPlayed,
            onWrongAnswer: onWrongAnswer,
          ),
        ),
      ));

  Finder choice(int i) => find.byKey(ValueKey('word-game-choice-$i'));
  final next = find.byKey(const ValueKey('word-game-next'));
  String textOf(String key) =>
      (find.byKey(ValueKey(key)).evaluate().single.widget as Text).data!;
  bool nextEnabled(WidgetTester tester) =>
      tester.widget<FilledButton>(next).onPressed != null;

  testWidgets('문제와 보기를 보이고, 고르기 전에는 넘어갈 수 없다', (tester) async {
    await pumpGame(tester);
    expect(textOf('word-game-title'), '예문 빈칸 채우기');
    expect(textOf('word-game-progress'), '1 / 2');
    expect(textOf('word-game-prompt'), 'I was $wordGameBlank.');
    expect(textOf('word-game-hint'), '긴장했어요.');
    for (final text in _questions.first.choices) {
      expect(find.text(text), findsOneWidget);
    }
    expect(nextEnabled(tester), isFalse);
  });

  testWidgets('맞히면 맞았다고 알리고 빈칸을 채워 보인다. 한 번 고르면 못 바꾼다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1));
    await tester.pump();
    expect(textOf('word-game-feedback'), '맞았어요!');
    expect(textOf('word-game-prompt'), 'I was nervous.');
    expect(nextEnabled(tester), isTrue);

    // 답한 뒤 다른 보기를 눌러도 바뀌지 않는다.
    await tester.tap(choice(0));
    await tester.pump();
    expect(textOf('word-game-feedback'), '맞았어요!');
  });

  testWidgets('틀리면 정답을 알리고, 끝에 맞힌 수와 틀린 문제를 보인다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1)); // 첫 문제: 맞음
    await tester.pump();
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-progress'), '2 / 2');
    expect(find.text('결과 보기'), findsOneWidget);
    await tester.tap(choice(2)); // 둘째 문제: 틀림
    await tester.pump();
    expect(textOf('word-game-feedback'), '정답은 일정');
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-result-title'), '2문제 중 1개 맞혔어요');
    expect(find.byKey(const ValueKey('word-game-wrong-list')), findsOneWidget);
    expect(find.text('schedule'), findsOneWidget);
    expect(find.text('일정'), findsOneWidget);
  });

  // 게임은 덜 푼 단어부터 낸다. 다시 풀 때마다 세면 틀렸던 단어가 맞힌 단어보다
  // 많이 푼 것이 되어 뒤로 밀린다(2026-12-12).
  testWidgets('틀린 문제를 다시 풀 때는 풀었다고 또 알리지 않는다. 또 틀리면 틀렸다고는 알린다', (tester) async {
    final played = <String>[];
    final wrong = <String>[];
    await pumpGame(tester, onPlayed: played.add, onWrongAnswer: wrong.add);
    await tester.tap(choice(0)); // 첫 문제(a): 틀림
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0)); // 둘째 문제(b): 맞음
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(played, ['a', 'b']);
    expect(wrong, ['a']);

    // 다시 푼다: 또 틀린다. 다시 풀 때는 보기의 자리가 섞이니 글로 찾아 누른다.
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    await tester.tap(find.text('trend'));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(played, ['a', 'b'], reason: '다시 푼 것은 세지 않는다');
    expect(wrong, ['a', 'a'], reason: '틀린 것은 틀릴 때마다 알린다');

    // 한 번 더 다시 푼다: 맞힌다.
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();
    await tester.tap(find.text('nervous'));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(played, ['a', 'b']);
    expect(wrong, ['a', 'a']);
  });

  testWidgets('틀린 문제만 모아 한 판 더 한다. 다 맞히면 다시 하기가 없다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(0)); // 첫 문제: 틀림
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0)); // 둘째 문제: 맞음
    await tester.pump();
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-result-title'), '2문제 중 1개 맞혔어요');
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pump();

    expect(textOf('word-game-progress'), '1 / 1');
    expect(textOf('word-game-prompt'), 'I was $wordGameBlank.');
    await tester.tap(find.text('nervous'));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-result-title'), '1문제 중 1개 맞혔어요');
    expect(find.text('모두 맞혔어요!'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-game-retry-wrong')), findsNothing);
    expect(find.byKey(const ValueKey('word-game-wrong-list')), findsNothing);
  });

  // 틀린 단어는 여는 쪽이 오늘 복습에 올린다(2026-12-10, 사용자 결정).
  testWidgets('틀린 답을 고른 문제만 한 번씩 알리고, 결과에 복습에 올렸다고 적는다', (tester) async {
    final wrongIds = <String>[];
    await pumpGame(tester, onWrongAnswer: wrongIds.add);

    await tester.tap(choice(1)); // 첫 문제: 맞음
    await tester.pump();
    expect(wrongIds, isEmpty);
    await tester.tap(next);
    await tester.pump();

    await tester.tap(choice(3)); // 둘째 문제: 틀림
    await tester.pump();
    await tester.tap(choice(2)); // 답한 뒤 또 눌러도 다시 알리지 않는다
    await tester.pump();
    expect(wrongIds, ['b']);

    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-result-note'), '틀린 단어는 오늘 복습에 올려 두었어요.');
  });

  // 게임별 푼 횟수(2026-12-10, 사용자 요청): 답할 때마다 한 번씩 알린다.
  testWidgets('맞든 틀리든 답한 문제마다 한 번씩 풀었다고 알린다', (tester) async {
    final played = <String>[];
    await pumpGame(tester, onPlayed: played.add);
    expect(played, isEmpty, reason: '답하기 전에는 세지 않는다');

    await tester.tap(choice(0)); // 첫 문제: 틀림
    await tester.pump();
    await tester.tap(choice(1)); // 답한 뒤 또 눌러도 다시 세지 않는다
    await tester.pump();
    expect(played, ['a']);

    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0)); // 둘째 문제: 맞음
    await tester.pump();
    expect(played, ['a', 'b']);
  });

  testWidgets('올리는 길이 없으면 결과에 그렇게 적지 않는다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(0)); // 첫 문제: 틀림
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0)); // 둘째 문제: 맞음
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-result-note'), '틀린 문제를 한 번 더 볼 수 있어요.');
  });

  // ── 갈림길을 망가뜨려 보니 묶이지 않았던 자리들(2026-12-11) ─────────────
  group('보기의 생김새', () {
    Finder iconIn(int i, IconData icon) =>
        find.descendant(of: choice(i), matching: find.byIcon(icon));

    testWidgets('답하기 전에는 아무 표시도 없다', (tester) async {
      await pumpGame(tester);
      for (var i = 0; i < 4; i++) {
        expect(iconIn(i, Icons.check_circle_rounded), findsNothing);
        expect(iconIn(i, Icons.cancel_rounded), findsNothing);
      }
    });

    testWidgets('틀리게 고르면 고른 보기에 X, 정답 보기에 체크가 뜬다', (tester) async {
      await pumpGame(tester);
      await tester.tap(choice(0)); // 정답은 1번
      await tester.pump();
      expect(iconIn(0, Icons.cancel_rounded), findsOneWidget);
      expect(iconIn(1, Icons.check_circle_rounded), findsOneWidget);
      expect(iconIn(0, Icons.check_circle_rounded), findsNothing);
      expect(iconIn(1, Icons.cancel_rounded), findsNothing);
      for (final i in [2, 3]) {
        expect(iconIn(i, Icons.check_circle_rounded), findsNothing);
        expect(iconIn(i, Icons.cancel_rounded), findsNothing);
      }
    });

    testWidgets('맞게 고르면 그 보기에만 체크가 뜬다', (tester) async {
      await pumpGame(tester);
      await tester.tap(choice(1));
      await tester.pump();
      expect(iconIn(1, Icons.check_circle_rounded), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(iconIn(i, Icons.cancel_rounded), findsNothing);
      }
    });
  });

  // 해석에 그 단어가 그대로 들면 답이 보여서 비워 둔다. 답한 뒤에는 예문의
  // 빈칸이 채워지는데 해석만 빈칸으로 남았다(손님 눈 목록 10 '투', 12-24).
  testWidgets('해석에서 비운 단어는 답한 뒤에 채워 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: WordGamePlaySheet(
          title: '예문 빈칸 채우기',
          questions: [
            WordGameQuestion(
              wordId: 'a',
              prompt: 'I bought an $wordGameBlank.',
              hint: '$wordGameBlank을 샀다.',
              hintReveal: 'iPhone을 샀다.',
              reveal: 'I bought an iPhone.',
              choices: ['iPhone', 'email', 'app', 'TV'],
              answerIndex: 0,
            ),
          ],
        ),
      ),
    ));
    expect(textOf('word-game-hint'), '$wordGameBlank을 샀다.');

    // 틀리게 골라도 채워 보인다.
    await tester.tap(choice(1));
    await tester.pump();
    expect(textOf('word-game-prompt'), 'I bought an iPhone.');
    expect(textOf('word-game-hint'), 'iPhone을 샀다.');
  });

  testWidgets('비운 것이 없는 해석은 답한 뒤에도 그대로다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1));
    await tester.pump();
    expect(textOf('word-game-hint'), '긴장했어요.');
  });

  testWidgets('해석이 없는 문제에는 해석 줄을 두지 않는다', (tester) async {
    await pumpGame(tester);
    expect(find.byKey(const ValueKey('word-game-hint')), findsOneWidget);
    await tester.tap(choice(1));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-prompt'), 'schedule');
    expect(find.byKey(const ValueKey('word-game-hint')), findsNothing);
  });

  testWidgets('끝나면 진행 글은 문제 수와 같고, 틀린 줄에는 채운 예문을 적는다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(0)); // 첫 문제(빈칸 예문): 틀림
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0)); // 둘째 문제: 맞음
    await tester.pump();
    await tester.tap(next);
    await tester.pump();

    expect(textOf('word-game-progress'), '2 / 2');
    final row = find.descendant(
        of: find.byKey(const ValueKey('word-game-wrong-list')),
        matching: find.byType(Text));
    expect([
      for (final e in row.evaluate()) (e.widget as Text).data
    ], [
      'I was nervous.',
      'nervous'
    ], reason: '빈칸이 든 글이 아니라 채운 예문을 적는다');
  });

  testWidgets('다 맞히면 다시 하기 단추가 없다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(0));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(textOf('word-game-result-note'), '모두 맞혔어요!');
    expect(find.byKey(const ValueKey('word-game-retry-wrong')), findsNothing);
    expect(find.byKey(const ValueKey('word-game-done')), findsOneWidget);
  });

  testWidgets('문제가 없어도 화면이 깨지지 않는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: WordGamePlaySheet(title: '뜻 고르기', questions: []),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(textOf('word-game-progress'), '0 / 0');
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0);
  });

  // 결과 화면 맨 위의 큰 그림(2026-12-11): 다 맞히면 트로피, 몇 개 맞히면 체크,
  // 하나도 못 맞히면 없다.
  group('결과 화면의 그림', () {
    final icon = find.byKey(const ValueKey('word-game-result-icon'));
    // 정답 자리: 첫 문제 1번, 둘째 문제 0번.
    Future<void> play(WidgetTester tester, int first, int second) async {
      await pumpGame(tester);
      await tester.tap(choice(first));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      await tester.tap(choice(second));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
    }

    testWidgets('다 맞히면 트로피', (tester) async {
      await play(tester, 1, 0);
      expect(tester.widget<Icon>(icon).icon, Icons.emoji_events_rounded);
    });

    testWidgets('몇 개만 맞히면 체크', (tester) async {
      await play(tester, 1, 1);
      expect(tester.widget<Icon>(icon).icon, Icons.check_circle_rounded);
    });

    testWidgets('하나도 못 맞히면 그림이 없다', (tester) async {
      await play(tester, 0, 1);
      expect(textOf('word-game-result-title'), '2문제 중 0개 맞혔어요');
      expect(icon, findsNothing);
    });
  });

  // OX 퀴즈(2026-12-11): 보기가 '맞아요/아니에요'라 '정답은 아니에요'라고 하지
  // 않고 문제에 적어 둔 말을 한다. 결과에는 단어와 제 뜻을 적는다.
  group('틀렸을 때 하는 말과 결과 줄을 문제가 정한다', () {
    const ox = [
      WordGameQuestion(
        wordId: 'a',
        prompt: 'nervous\n일정',
        choices: wordGameTrueFalseChoices,
        answerIndex: 1,
        reveal: 'nervous\n긴장한',
        wrongNote: '뜻은 긴장한',
        recap: ('nervous', '긴장한'),
      ),
    ];
    Future<void> pumpOx(WidgetTester tester) => tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: WordGamePlaySheet(title: 'OX 퀴즈', questions: ox),
          ),
        ));

    testWidgets('틀리면 적어 둔 말을 하고, 답한 뒤에 제 뜻을 보여 준다', (tester) async {
      await pumpOx(tester);
      expect(textOf('word-game-prompt'), 'nervous\n일정');
      await tester.tap(choice(0)); // '맞아요' - 틀렸다
      await tester.pump();
      expect(textOf('word-game-feedback'), '뜻은 긴장한');
      expect(textOf('word-game-prompt'), 'nervous\n긴장한');

      await tester.tap(next);
      await tester.pump();
      final row = find.descendant(
          of: find.byKey(const ValueKey('word-game-wrong-list')),
          matching: find.byType(Text));
      expect([for (final e in row.evaluate()) (e.widget as Text).data],
          ['nervous', '긴장한']);
    });

    testWidgets('맞히면 다른 게임처럼 맞았다고 한다', (tester) async {
      await pumpOx(tester);
      await tester.tap(choice(1)); // '아니에요'
      await tester.pump();
      expect(textOf('word-game-feedback'), '맞았어요!');
    });

    testWidgets('적어 둔 말이 없으면 정답을 알려 준다', (tester) async {
      await pumpGame(tester);
      await tester.tap(choice(0)); // 정답은 1번 보기
      await tester.pump();
      expect(textOf('word-game-feedback'), '정답은 nervous');
    });
  });

  // 듣고 고르기(2026-12-10): 단어를 스스로 읽어 주고 글은 답한 뒤에 보여 준다.
  group('듣는 문제', () {
    const channel = MethodChannel('flutter_tts');
    late List<String> spoken;

    setUp(() {
      spoken = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isLanguageAvailable') return true;
        if (call.method == 'speak') spoken.add('${call.arguments}');
        return 1;
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    const listen = [
      WordGameQuestion(
        wordId: 'a',
        prompt: '',
        speak: 'nervous',
        reveal: 'nervous',
        choices: ['긴장한', '일정'],
        answerIndex: 0,
      ),
      WordGameQuestion(
        wordId: 'b',
        prompt: '',
        speak: 'schedule',
        reveal: 'schedule',
        choices: ['긴장한', '일정'],
        answerIndex: 1,
      ),
    ];

    testWidgets('문제마다 스스로 읽어 주고, 단어 글은 답한 뒤에 보인다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: WordGamePlaySheet(
              title: '듣고 고르기', questions: listen, language: '영어'),
        ),
      ));
      await tester.pumpAndSettle();

      expect(spoken, ['nervous']);
      expect(find.byKey(const ValueKey('word-game-speak')), findsOneWidget);
      expect(find.text('nervous'), findsNothing, reason: '답하기 전에는 글을 감춘다');
      expect(textOf('word-game-prompt'), '소리를 듣고 골라요');

      await tester.tap(choice(0));
      await tester.pump();
      expect(textOf('word-game-prompt'), 'nervous');

      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(spoken, ['nervous', 'schedule'], reason: '다음 문제도 스스로 읽는다');
      expect(find.text('schedule'), findsNothing);
    });

    testWidgets('글로 내는 문제에는 듣기 단추가 없다', (tester) async {
      await pumpGame(tester);
      expect(find.byKey(const ValueKey('word-game-speak')), findsNothing);
      expect(spoken, isEmpty);
    });
  });

  // 결과 글과 듣기 단추는 보기들 아래에 있다. 작은 폰에서 글자를 키우고 예문이
  // 길면 그 줄이 단추 뒤로 잘렸다(2026-12-11). 답하면 그 줄이 보이게 밀고, 다음
  // 문제는 맨 위부터 보인다.
  testWidgets('작은 폰에서 글자를 키워도 답한 결과가 보이고, 다음 문제는 위부터 보인다', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const long = WordGameQuestion(
        wordId: 'a',
        prompt:
            'The glass was so _____ that it broke when I touched it gently.',
        hint: '그 유리는 너무 약해서 살짝 건드리기만 해도 깨졌어요.',
        choices: ['brittle', 'schedule', 'suggestion', 'nervous'],
        answerIndex: 0,
        reveal:
            'The glass was so brittle that it broke when I touched it gently.');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: WordGamePlaySheet(title: '예문 빈칸 채우기', questions: [long, long]),
      ),
    ));
    await tester.pumpAndSettle();
    Rect viewport() => tester.getRect(find.byType(SingleChildScrollView));
    Rect rectOf(String key) => tester.getRect(find.byKey(ValueKey(key)));

    final wrongChoice = find.byKey(const ValueKey('word-game-choice-1'));
    await tester.ensureVisible(wrongChoice);
    await tester.pumpAndSettle();
    await tester.tap(wrongChoice);
    await tester.pumpAndSettle();
    final feedback = rectOf('word-game-feedback');
    expect(feedback.bottom, lessThanOrEqualTo(viewport().bottom),
        reason: '결과 글 ${feedback.top}~${feedback.bottom}, 보이는 곳 ${viewport()}');

    await tester.tap(find.byKey(const ValueKey('word-game-next')));
    await tester.pumpAndSettle();
    final prompt = rectOf('word-game-prompt');
    expect(prompt.top, greaterThanOrEqualTo(viewport().top),
        reason: '문제 글 ${prompt.top}~${prompt.bottom}, 보이는 곳 ${viewport()}');

    // 끝까지 풀고 틀린 것만 다시 해도 맨 위부터 보인다. 앞 판에서 밀어 둔 자리를
    // 물려받지 않는다.
    await tester.ensureVisible(wrongChoice);
    await tester.pumpAndSettle();
    await tester.tap(wrongChoice);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-game-next'))); // 결과 보기
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
    await tester.pumpAndSettle();
    final again = rectOf('word-game-prompt');
    expect(again.top, greaterThanOrEqualTo(viewport().top),
        reason:
            '다시 하기: 문제 글 ${again.top}~${again.bottom}, 보이는 곳 ${viewport()}');
    expect(tester.takeException(), isNull);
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
    await tester.tap(choice(1));
    await tester.pump();
    expect(barValue(tester), 0, reason: '답했어도 넘기기 전에는 그대로다');
    await tester.tap(next);
    await tester.pump();
    expect(barValue(tester), 0.5);
    await tester.tap(choice(0));
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(barValue(tester), 1);
  });

  testWidgets('알림 줄은 맞으면 성공 색, 틀리면 위험 색이다', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1)); // 맞는 답
    await tester.pump();
    expect(feedbackColor(tester), tokensOf(tester).success);
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(1)); // 틀린 답
    await tester.pump();
    expect(feedbackColor(tester), tokensOf(tester).danger);
  });

  testWidgets('다시 단추에는 틀린 문제 수를 적는다(전체 문제 수가 아니다)', (tester) async {
    await pumpGame(tester);
    await tester.tap(choice(1)); // 맞는 답
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await tester.tap(choice(1)); // 틀린 답
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    expect(find.text('틀린 1문제 다시'), findsOneWidget);
  });

  // 틀린 문제를 다시 풀 때 보기가 같은 자리에 있으면, 방금 초록으로 표시된
  // 정답의 자리를 기억해서 고른다(2026-12-13). 다시 풀 때는 자리를 섞는다.
  group('틀린 문제를 다시 풀 때 보기의 자리', () {
    Future<void> pumpWith(WidgetTester tester, List<WordGameQuestion> questions,
            {required int seed}) =>
        tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: WordGamePlaySheet(
              title: '뜻 고르기',
              questions: questions,
              random: Random(seed),
            ),
          ),
        ));
    List<String> shownChoices(WidgetTester tester, int count) => [
          for (var i = 0; i < count; i++)
            tester
                .widget<Text>(find
                    .descendant(of: choice(i), matching: find.byType(Text))
                    .first)
                .data!,
        ];
    // 첫 문제를 틀리고 '틀린 문제 다시'를 누른다.
    Future<void> missAndRetry(WidgetTester tester, String wrongText) async {
      await tester.tap(find.text(wrongText));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
    }

    const one = WordGameQuestion(
      wordId: 'b',
      prompt: 'schedule',
      choices: ['일정', '경향', '거대한', '긴장한'],
      answerIndex: 0,
    );

    testWidgets('보기는 그대로이고 자리만 바뀐다', (tester) async {
      final orders = <String>{};
      for (var seed = 0; seed < 12; seed++) {
        await pumpWith(tester, const [one], seed: seed);
        expect(shownChoices(tester, 4), one.choices, reason: '첫 판은 넘겨받은 그대로');
        await missAndRetry(tester, '경향');
        final again = shownChoices(tester, 4);
        expect(again.toSet(), one.choices.toSet(), reason: '씨앗 $seed');
        orders.add(again.join('|'));
        // 판을 새로 띄우려고 비운다.
        await tester.pumpWidget(const SizedBox());
      }
      expect(orders.length, greaterThan(5), reason: '씨앗마다 차례가 다르다');
      expect(orders, isNot({one.choices.join('|')}));
    });

    testWidgets('넘겨받은 난수로 섞는다: 씨앗이 같으면 차례도 같다', (tester) async {
      Future<List<String>> orderWith(int seed) async {
        await pumpWith(tester, const [one], seed: seed);
        await missAndRetry(tester, '경향');
        final order = shownChoices(tester, 4);
        await tester.pumpWidget(const SizedBox());
        return order;
      }

      for (final seed in [2, 7, 11]) {
        expect(await orderWith(seed), await orderWith(seed),
            reason: '씨앗 $seed');
      }
    });

    testWidgets('자리가 바뀌어도 맞는 보기를 맞다고 한다', (tester) async {
      for (var seed = 0; seed < 8; seed++) {
        await pumpWith(tester, const [one], seed: seed);
        await missAndRetry(tester, '경향');
        // 전에 정답이 있던 자리가 아니라 정답 글을 누른다.
        await tester.tap(find.text('일정'));
        await tester.pump();
        expect(textOf('word-game-feedback'), '맞았어요!', reason: '씨앗 $seed');
        await tester.tap(next);
        await tester.pump();
        expect(textOf('word-game-result-title'), '1문제 중 1개 맞혔어요');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('섞인 자리의 틀린 보기는 틀렸다고 한다', (tester) async {
      await pumpWith(tester, const [one], seed: 3);
      await missAndRetry(tester, '경향');
      await tester.tap(find.text('거대한'));
      await tester.pump();
      expect(textOf('word-game-feedback'), isNot('맞았어요!'));
      await tester.tap(next);
      await tester.pump();
      expect(textOf('word-game-result-title'), '1문제 중 0개 맞혔어요');
    });

    testWidgets("'맞아요 / 아니에요'는 자리를 바꾸지 않는다", (tester) async {
      const ox = WordGameQuestion(
        wordId: 'a',
        prompt: 'nervous\n일정',
        choices: wordGameTrueFalseChoices,
        choicesKeepOrder: true,
        answerIndex: 1,
        wrongNote: '뜻은 긴장한',
      );
      for (var seed = 0; seed < 12; seed++) {
        await pumpWith(tester, const [ox], seed: seed);
        await missAndRetry(tester, '맞아요');
        expect(shownChoices(tester, 2), wordGameTrueFalseChoices,
            reason: '씨앗 $seed');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('틀린 문제가 여럿이면 모두, 틀린 차례대로 다시 낸다', (tester) async {
      const two = WordGameQuestion(
        wordId: 'c',
        prompt: 'trend',
        choices: ['유행', '약속', '기분', '날씨'],
        answerIndex: 0,
      );
      const three = WordGameQuestion(
        wordId: 'd',
        prompt: 'huge',
        choices: ['작은', '거대한', '빠른', '조용한'],
        answerIndex: 1,
      );
      await pumpWith(tester, const [one, two, three], seed: 4);
      // 첫째와 셋째를 틀리고 둘째는 맞힌다.
      await tester.tap(find.text('경향'));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      await tester.tap(find.text('유행'));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      await tester.tap(find.text('작은'));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(textOf('word-game-result-title'), '3문제 중 1개 맞혔어요');

      await tester.tap(find.byKey(const ValueKey('word-game-retry-wrong')));
      await tester.pump();
      expect(textOf('word-game-progress'), '1 / 2');
      expect(textOf('word-game-prompt'), 'schedule');
      expect(shownChoices(tester, 4).toSet(), one.choices.toSet());
      await tester.tap(find.text('일정'));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(textOf('word-game-progress'), '2 / 2');
      expect(textOf('word-game-prompt'), 'huge');
      expect(shownChoices(tester, 4).toSet(), three.choices.toSet());
      await tester.tap(find.text('거대한'));
      await tester.pump();
      await tester.tap(next);
      await tester.pump();
      expect(textOf('word-game-result-title'), '2문제 중 2개 맞혔어요');
    });

    testWidgets('다시 푼 것을 또 틀려 한 번 더 풀 때도 섞는다', (tester) async {
      final orders = <String>{};
      await pumpWith(tester, const [one], seed: 1);
      for (var round = 0; round < 6; round++) {
        await missAndRetry(tester, '경향');
        orders.add(shownChoices(tester, 4).join('|'));
      }
      expect(orders.length, greaterThan(2));
    });
  });
}
