// 단어 탭에서 게임을 여러 판 이어 하면 모든 단어가 고루 나온다(2026-12-12).
//
// 게임은 그 게임에서 덜 푼 단어부터 낸다. 그러려면 여러 곳이 이어져야 한다:
// 답할 때 푼 횟수를 적고 → 판을 닫을 때 알리고 → 다음 판을 열 때 지금 적혀
// 있는 기록을 읽어 → 그 게임의 횟수를 문제 만드는 쪽에 넘긴다. 한 곳이 끊겨도
// 게임은 멀쩡히 돌고, 나오는 단어만 또 나온다. 단어 탭에서부터 끝까지 본다.
//
// 실행: flutter test test/features/collection/word_game_rotation_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _wordCount = 30;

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

  Future<void> tap(WidgetTester tester, String k) async {
    await tester.ensureVisible(key(k));
    await tester.tap(key(k));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  /// 단어 서른 개(복습한 적 없음)를 넣고 단어 탭을 띄운다.
  Future<void> pumpTab(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var i = 0; i < _wordCount; i++) {
      await MyWordStore.add('guest',
          language: '영어', word: 'word$i', meaning: '뜻$i');
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
  }

  /// [game]을 열어 한 판을 끝까지 하고 닫는다. 나온 단어의 id를 돌려준다.
  /// [wrong]이면 문제마다 틀린다.
  Future<List<String>> playOnce(WidgetTester tester, WordGame game,
      {bool wrong = false}) async {
    await tap(tester, 'word-game-picker');
    await tap(tester, 'word-game-${game.name}');
    final asked = <String>[];
    if (game == WordGame.matchCards) {
      final cards =
          tester.widget<WordMatchSheet>(find.byType(WordMatchSheet)).cards;
      for (var i = 0; i < cards.length; i++) {
        if (!cards[i].isWord) continue;
        asked.add(cards[i].wordId);
        final pair = cards.indexWhere(
            (card) => !card.isWord && card.wordId == cards[i].wordId);
        await tester.tap(key('word-match-card-$i'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(key('word-match-card-$pair'));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
      }
    } else if (game == WordGame.typeSpelling || game == WordGame.typeMeaning) {
      final questions = tester
          .widget<WordTypingSheet>(find.byType(WordTypingSheet))
          .questions;
      for (final question in questions) {
        asked.add(question.wordId);
        await tester.enterText(
            key('word-game-input'), wrong ? 'zzzz' : question.answer);
        await tester.pump();
        await tap(tester, 'word-game-next'); // 확인
        await tap(tester, 'word-game-next'); // 다음
      }
    } else {
      final questions = tester
          .widget<WordGamePlaySheet>(find.byType(WordGamePlaySheet))
          .questions;
      for (final question in questions) {
        asked.add(question.wordId);
        final right = question.answerIndex;
        await tap(
            tester, 'word-game-choice-${wrong ? (right == 0 ? 1 : 0) : right}');
        await tap(tester, 'word-game-next');
      }
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tap(tester, 'word-game-done');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    return asked;
  }

  for (final (game, wrong, perRound) in [
    (WordGame.meaningChoice, false, 10),
    (WordGame.meaningChoice, true, 10),
    (WordGame.trueFalse, false, 10),
    (WordGame.typeSpelling, true, 10),
    (WordGame.typeMeaning, false, 10),
    (WordGame.matchCards, false, 6),
  ]) {
    testWidgets(
        '${game.title}${wrong ? '(다 틀려도)' : ''}: '
        '서른 개가 한 번씩 다 나온 뒤에야 같은 단어가 다시 나온다', (tester) async {
      await pumpTab(tester);
      final asked = <String>[];
      for (var round = 0; round < _wordCount ~/ perRound; round++) {
        final once = await playOnce(tester, game, wrong: wrong);
        expect(once, hasLength(perRound), reason: '${round + 1}번째 판');
        asked.addAll(once);
      }
      expect(asked.toSet(), hasLength(_wordCount),
          reason: '한 바퀴 동안 두 번 나온 단어가 없다: $asked');

      // 다음 판부터 둘째 바퀴다: 이미 한 번씩 나온 단어가 다시 나온다.
      final again = await playOnce(tester, game, wrong: wrong);
      expect(again, hasLength(perRound));
      expect(again.toSet().difference(asked.toSet()), isEmpty);
    });
  }

  // 다시 풀 때마다 푼 횟수를 올리면 틀렸던 단어가 '많이 푼 단어'가 되어 뒤로
  // 밀린다. 맞힌 단어는 넷째에서 여섯째 판에 다시 나오는데 틀렸던 단어는
  // 일곱째 판 뒤에야 나왔다(2026-12-12).
  testWidgets('틀렸다가 다시 풀어 맞힌 단어도 맞힌 단어와 같은 바퀴에 돈다', (tester) async {
    await pumpTab(tester);

    // 첫 판: 앞의 세 문제를 틀리고, 틀린 문제를 다시 풀어 맞힌다.
    await tap(tester, 'word-game-picker');
    await tap(tester, 'word-game-${WordGame.meaningChoice.name}');
    final questions = tester
        .widget<WordGamePlaySheet>(find.byType(WordGamePlaySheet))
        .questions;
    for (final (i, question) in questions.indexed) {
      final right = question.answerIndex;
      await tap(
          tester, 'word-game-choice-${i < 3 ? (right == 0 ? 1 : 0) : right}');
      await tap(tester, 'word-game-next');
    }
    await tap(tester, 'word-game-retry-wrong');
    for (final question in questions.take(3)) {
      await tap(tester, 'word-game-choice-${question.answerIndex}');
      await tap(tester, 'word-game-next');
    }
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await tap(tester, 'word-game-done');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final missed = {for (final question in questions.take(3)) question.wordId};

    // 둘째·셋째 판에 나머지 스무 개가 돈다. 넷째에서 여섯째 판이 둘째 바퀴다.
    await playOnce(tester, WordGame.meaningChoice);
    await playOnce(tester, WordGame.meaningChoice);
    final second = <String>[];
    for (var round = 0; round < 3; round++) {
      second.addAll(await playOnce(tester, WordGame.meaningChoice));
    }
    expect(second.toSet(), hasLength(_wordCount),
        reason: '둘째 바퀴에도 서른 개가 한 번씩 나온다');
    expect(second.toSet(), containsAll(missed));
  });

  testWidgets('게임마다 따로 돈다: 뜻 고르기에서 푼 단어도 스펠링 쓰기에서는 처음이다', (tester) async {
    await pumpTab(tester);
    final first = await playOnce(tester, WordGame.meaningChoice);
    final second = await playOnce(tester, WordGame.meaningChoice);
    expect(first.toSet().intersection(second.toSet()), isEmpty);
    // 스펠링 쓰기는 아직 한 판도 안 했다. 뜻 고르기에서 푼 스무 개를 피하지 않는다.
    final spelling = <String>{};
    for (var round = 0; round < 3; round++) {
      spelling.addAll(await playOnce(tester, WordGame.typeSpelling));
    }
    expect(spelling, hasLength(_wordCount));
  });
}
