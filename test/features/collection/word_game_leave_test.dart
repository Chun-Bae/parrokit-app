// 단어 게임을 하다가 닫으면 한 번 묻는다(2026-12-11).
//
// 한 문제라도 풀었고 아직 결과 화면이 아닐 때만 묻는다. 시작하자마자 닫거나
// 결과를 본 뒤 닫을 때는 묻지 않는다. 게임 시트는 아래로 끌어 닫히지 않는다 -
// 끌어 닫기는 이 확인을 거치지 않기 때문이다.
//
// 실행: flutter test test/features/collection/word_game_leave_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _questions = [
  WordGameQuestion(
    wordId: 'a',
    prompt: 'nervous',
    choices: ['긴장한', '일정', '경향', '거대한'],
    answerIndex: 0,
  ),
  WordGameQuestion(
    wordId: 'b',
    prompt: 'schedule',
    choices: ['일정', '경향', '거대한', '긴장한'],
    answerIndex: 0,
  ),
];

const _typing = [
  WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous'),
  WordTypingQuestion(wordId: 'b', prompt: '일정', answer: 'schedule'),
];

// 자리: 0 nervous, 1 일정, 2 schedule, 3 긴장한
const _cards = [
  WordMatchCard(wordId: 'a', text: 'nervous', isWord: true),
  WordMatchCard(wordId: 'b', text: '일정', isWord: false),
  WordMatchCard(wordId: 'b', text: 'schedule', isWord: true),
  WordMatchCard(wordId: 'a', text: '긴장한', isWord: false),
];

void main() {
  final title = find.byKey(const ValueKey('word-game-title'));
  final close = find.byKey(const ValueKey('close-word-game'));
  final stay = find.byKey(const ValueKey('word-game-leave-stay'));
  final leave = find.byKey(const ValueKey('word-game-leave-confirm'));
  final next = find.byKey(const ValueKey('word-game-next'));

  /// 게임 화면을 앱이 띄우는 것처럼 시트로 띄운다.
  Future<void> openSheet(WidgetTester tester, Widget sheet) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppSheet<void>(
                context: context, dismissible: false, builder: (_) => sheet),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(title, findsOneWidget);
  }

  Future<void> tapClose(WidgetTester tester) async {
    await tester.tap(close);
    await tester.pumpAndSettle();
  }

  group('고르는 게임', () {
    const sheet = WordGamePlaySheet(title: '뜻 고르기', questions: _questions);

    testWidgets('아직 한 문제도 안 풀었으면 묻지 않고 닫는다', (tester) async {
      await openSheet(tester, sheet);
      await tapClose(tester);
      expect(leave, findsNothing);
      expect(title, findsNothing);
    });

    testWidgets('한 문제 푼 뒤에 닫으면 묻고, 계속하면 하던 자리 그대로다', (tester) async {
      await openSheet(tester, sheet);
      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await tester.pump();

      await tapClose(tester);
      expect(find.text('게임을 그만할까요?'), findsOneWidget);
      await tester.tap(stay);
      await tester.pumpAndSettle();
      expect(title, findsOneWidget, reason: '계속하기를 누르면 닫히지 않는다');
      expect(find.byKey(const ValueKey('word-game-feedback')), findsOneWidget,
          reason: '방금 푼 문제가 그대로 보인다');

      // 다음 문제로 넘어가 아직 안 골랐어도 판은 한창이다.
      await tester.tap(next);
      await tester.pump();
      await tapClose(tester);
      expect(leave, findsOneWidget);
      await tester.tap(leave);
      await tester.pumpAndSettle();
      expect(title, findsNothing, reason: '그만하기를 누르면 닫힌다');
    });

    testWidgets('결과 화면에서는 묻지 않고 닫는다', (tester) async {
      await openSheet(tester, sheet);
      for (var i = 0; i < _questions.length; i++) {
        await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
        await tester.pump();
        await tester.tap(next);
        await tester.pump();
      }
      expect(
          find.byKey(const ValueKey('word-game-result-title')), findsOneWidget);
      await tapClose(tester);
      expect(leave, findsNothing);
      expect(title, findsNothing);
    });
  });

  testWidgets('쓰는 게임: 한 문제 답한 뒤에 닫으면 묻는다', (tester) async {
    await openSheet(
        tester,
        const WordTypingSheet(
            title: '스펠링 쓰기',
            questions: _typing,
            inputHint: '단어를 적어요',
            spelling: true));
    await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
    await tester.pump();
    await tapClose(tester);
    expect(leave, findsOneWidget);
    await tester.tap(leave);
    await tester.pumpAndSettle();
    expect(title, findsNothing);
  });

  testWidgets('쓰는 게임: 적기만 하고 확인하지 않았으면 묻지 않는다', (tester) async {
    await openSheet(
        tester,
        const WordTypingSheet(
            title: '스펠링 쓰기',
            questions: _typing,
            inputHint: '단어를 적어요',
            spelling: true));
    await tester.enterText(
        find.byKey(const ValueKey('word-game-input')), 'nerv');
    await tester.pump();
    await tapClose(tester);
    expect(leave, findsNothing);
    expect(title, findsNothing);
  });

  group('카드 짝 맞추기', () {
    const sheet = WordMatchSheet(title: '카드 짝 맞추기', cards: _cards);

    testWidgets('카드를 고르기만 했으면 묻지 않고 닫는다', (tester) async {
      await openSheet(tester, sheet);
      await tester.tap(find.text('nervous'));
      await tester.pump();
      await tapClose(tester);
      expect(leave, findsNothing);
      expect(title, findsNothing);
    });

    testWidgets('한 쌍을 지은 뒤에 닫으면 묻는다', (tester) async {
      await openSheet(tester, sheet);
      await tester.tap(find.text('nervous'));
      await tester.pump();
      await tester.tap(find.text('긴장한'));
      await tester.pump();
      await tapClose(tester);
      expect(leave, findsOneWidget);
    });

    testWidgets('짝을 틀리기만 했어도 닫으면 묻는다', (tester) async {
      await openSheet(tester, sheet);
      await tester.tap(find.text('nervous'));
      await tester.pump();
      await tester.tap(find.text('일정'));
      await tester.pump();
      // 빨갛게 보이는 시간이 지나야 남은 타이머가 없다.
      await tester.pump(wordMatchWrongFlash);
      await tapClose(tester);
      expect(leave, findsOneWidget);
    });
  });

  testWidgets('들머리로 연 게임 시트는 아래로 끌어도 닫히지 않는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final words = [
      MyWord(id: 'a', language: '영어', word: 'nervous', meaning: '긴장한'),
      MyWord(id: 'b', language: '영어', word: 'schedule', meaning: '일정'),
      MyWord(id: 'c', language: '영어', word: 'trend', meaning: '경향'),
      // 게임은 단어 10개부터 할 수 있다.
      for (var i = 0; i < 7; i++)
        MyWord(id: 'w$i', language: '영어', word: 'word$i', meaning: '뜻$i'),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordGames(context,
                accountId: 'me',
                words: words,
                reviews: const {},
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
    expect(title, findsOneWidget);

    await tester.drag(title, const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(title, findsOneWidget, reason: '끌어 닫으면 묻지 않고 판이 사라진다');
  });
}
