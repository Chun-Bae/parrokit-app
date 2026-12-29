// 게임을 여는 쪽이 게임 화면에 넘기는 값(2026-12-12).
//
// 틀린 단어를 오늘 복습에 올리기(사용자 결정), 푼 횟수 세기, 읽어 줄 언어, 철자
// 게임인지, 입력 칸의 말, 짝 맞추기 기록의 시간. 값 하나가 빠져도 게임은 멀쩡히
// 돌아 눈에 안 띈다 - 망가뜨려 보니 33곳 가운데 13곳을 테스트가 못 잡았다
// (고르는 게임만 들머리부터 묶여 있었다).
//
// 들머리(`openWordGames`)나 단어 탭에서부터 저장된 기록까지 한 번에 본다.
//
// 실행: flutter test test/features/collection/word_game_opener_values_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
// 저장소를 못 읽는 상황을 만들려고 저장소 자리를 바꿔 끼운다.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/types.dart';

/// 읽기부터 터지는 저장소(저장소를 아예 열 수 없을 때).
class _ReadsFail extends SharedPreferencesStorePlatform {
  _ReadsFail(this.inner);
  final SharedPreferencesStorePlatform inner;

  @override
  Future<bool> clear() => inner.clear();

  @override
  Future<Map<String, Object>> getAll() async =>
      throw PlatformException(code: 'unavailable');

  @override
  Future<Map<String, Object>> getAllWithParameters(
          GetAllParameters parameters) async =>
      throw PlatformException(code: 'unavailable');

  @override
  Future<bool> remove(String key) => inner.remove(key);

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      inner.setValue(valueType, key, value);
}

MyWord _word(String id, String word, String meaning, {String example = ''}) =>
    MyWord(
        id: id, language: '영어', word: word, meaning: meaning, example: example);

// 게임은 단어 10개부터 할 수 있다.
final _words = [
  _word('a', 'nervous', '긴장한'),
  _word('b', 'schedule', '일정'),
  _word('c', 'trend', '경향'),
  for (var i = 0; i < 7; i++) _word('w$i', 'word$i', '뜻$i'),
];

void main() {
  final later = DateTime.now().add(const Duration(days: 20));

  /// 모든 단어를 4단계, 기한은 스무 날 뒤로 적어 두고 들머리 단추를 띄운다.
  Future<void> pumpOpener(WidgetTester tester,
      {List<MyWord>? words, String language = '영어'}) async {
    final all = words ?? _words;
    SharedPreferences.setMockInitialValues({
      WordReviewStore.book.keyFor('me'): jsonEncode({
        for (final w in all)
          w.id: {'step': 4, 'dueAt': later.millisecondsSinceEpoch},
      }),
    });
    final reviews = await tester.runAsync(() => WordReviewStore.loadAll('me'));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordGames(context,
                accountId: 'me',
                words: all,
                reviews: reviews!,
                language: language),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> pickGame(WidgetTester tester, WordGame game) async {
    final row = find.byKey(ValueKey('word-game-${game.name}'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  Future<void> settleStore(WidgetTester tester) =>
      tester.runAsync(() => Future<void>.delayed(Duration.zero));

  Future<Map<String, WordReview>> stored(WidgetTester tester) async =>
      (await tester.runAsync(() => WordReviewStore.loadAll('me')))!;

  String textOf(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey(key))).data!;

  // 답한 뒤에 뜨는 듣기 단추가 읽을 언어.
  String sayLanguage(WidgetTester tester) =>
      tester.widget<WordGameSayButton>(find.byType(WordGameSayButton)).language;

  final input = find.byKey(const ValueKey('word-game-input'));
  final next = find.byKey(const ValueKey('word-game-next'));

  testWidgets('스펠링 쓰기: 틀린 단어만 오늘 복습에 올리고, 푼 횟수를 세고, 철자 게임으로 연다',
      (tester) async {
    await pumpOpener(tester);
    await pickGame(tester, WordGame.typeSpelling);

    final field = tester.widget<TextField>(input);
    expect(field.enableSuggestions, isFalse, reason: '철자 게임이다');
    expect(field.autocorrect, isFalse);
    expect(field.decoration!.hintText, WordGame.typeSpelling.inputHint);

    // 첫 문제는 모른다고 넘기고(틀린 것), 둘째 문제는 맞게 적는다.
    final wrongWord = _words
        .firstWhere((w) => w.meaning == textOf(tester, 'word-game-prompt'));
    await tester.tap(find.byKey(const ValueKey('word-game-give-up')));
    await tester.pump();
    await settleStore(tester);
    expect(sayLanguage(tester), '영어', reason: '답한 뒤의 듣기 단추가 그 언어로 읽는다');
    await tester.tap(next);
    await tester.pump();

    final rightWord = _words
        .firstWhere((w) => w.meaning == textOf(tester, 'word-game-prompt'));
    await tester.enterText(input, rightWord.word);
    await tester.pump();
    await tester.tap(next);
    await tester.pump();
    await settleStore(tester);

    final after = await stored(tester);
    expect(after[wrongWord.id]!.dueAt!.isAfter(DateTime.now()), isFalse,
        reason: '틀린 단어는 오늘 볼 것이 된다');
    expect(after[wrongWord.id]!.step, 4, reason: '등급은 그대로다');
    expect(after[rightWord.id]!.dueAt, later.copyWith(microsecond: 0),
        reason: '맞힌 단어의 기한은 그대로다');
    final game = WordGame.typeSpelling.name;
    expect(after[wrongWord.id]!.gamePlays, {game: 1, 'missed': 1});
    expect(after[wrongWord.id]!.isMissed, isTrue);
    expect(after[rightWord.id]!.gamePlays, {game: 1});
  });

  testWidgets('뜻 그대로 쓰기: 철자 게임이 아니고, 입력 칸의 말이 그 게임의 것이다', (tester) async {
    await pumpOpener(tester);
    await pickGame(tester, WordGame.typeMeaning);
    final field = tester.widget<TextField>(input);
    expect(field.autocorrect, isTrue);
    expect(field.enableSuggestions, isTrue);
    expect(field.decoration!.hintText, WordGame.typeMeaning.inputHint);
    expect(
        WordGame.typeMeaning.inputHint, isNot(WordGame.typeSpelling.inputHint));
  });

  testWidgets('카드 짝 맞추기: 잘못 짝지은 두 단어를 오늘 복습에 올리고, 짝지은 단어의 푼 횟수를 세고, 걸린 시간을 적는다',
      (tester) async {
    // 카드 열두 장이 한 화면에 다 놓이게 한다.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpOpener(tester);
    await pickGame(tester, WordGame.matchCards);

    final onBoard = [
      for (final word in _words)
        if (find.text(word.word).evaluate().isNotEmpty) word,
    ];
    expect(onBoard, hasLength(wordMatchPairCount));

    // 첫 단어 카드에 둘째 단어의 뜻 카드를 짝짓는다(틀린 짝).
    await tester.tap(find.text(onBoard[0].word));
    await tester.pump();
    await tester.tap(find.text(onBoard[1].meaning));
    await tester.pump();
    await tester.pump(wordMatchWrongFlash + const Duration(milliseconds: 100));
    // 걸린 시간이 0초가 아니게 실제로 조금 기다린다.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)));

    for (final word in onBoard) {
      await tester.tap(find.text(word.word));
      await tester.pump();
      await tester.tap(find.text(word.meaning));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await settleStore(tester);

    final after = await stored(tester);
    final now = DateTime.now();
    for (final wrong in onBoard.take(2)) {
      expect(after[wrong.id]!.dueAt!.isAfter(now), isFalse,
          reason: '${wrong.word}: 잘못 짝지은 단어는 오늘 볼 것이 된다');
      expect(after[wrong.id]!.step, 4, reason: '등급은 그대로다');
    }
    expect(after[onBoard[2].id]!.dueAt, later.copyWith(microsecond: 0),
        reason: '한 번에 짝지은 단어의 기한은 그대로다');
    final game = WordGame.matchCards.name;
    for (final word in onBoard) {
      expect(after[word.id]!.gamePlayCount(game), 1, reason: word.word);
    }
    for (final wrong in onBoard.take(2)) {
      expect(after[wrong.id]!.gameMissCount, 1, reason: wrong.word);
      expect(after[wrong.id]!.rightsSinceMiss, 0,
          reason: '틀린 판에서 지은 짝은 맞힌 것으로 안 센다');
    }
    expect(after[onBoard[2].id]!.gameMissCount, 0);

    final prefs = await SharedPreferences.getInstance();
    final seconds = prefs.getInt(WordMatchRecordStore.keyOf(
        accountId: 'me', language: '영어', pairs: wordMatchPairCount));
    expect(seconds, greaterThanOrEqualTo(1), reason: '걸린 시간을 적는다');
  });

  testWidgets('고르는 게임: 답한 뒤의 듣기 단추가 그 언어로 읽는다', (tester) async {
    await pumpOpener(tester);
    await pickGame(tester, WordGame.meaningChoice);
    await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
    await tester.pump();
    await settleStore(tester);
    expect(sayLanguage(tester), '영어');
  });

  testWidgets('고르기 시트가 언어를 받는다: 예문에 꼴이 바뀌어 든 단어로도 빈칸 문제가 난다', (tester) async {
    // 예문이 있는 단어는 run 하나뿐이고, 예문에는 runs로 들어 있다. 영어라는
    // 것을 알아야 그 자리를 비운다.
    await pumpOpener(tester, words: [
      _word('run', 'run', '달리다', example: 'She runs fast.'),
      for (var i = 0; i < 9; i++) _word('w$i', 'word$i', '뜻$i'),
    ]);
    await pickGame(tester, WordGame.clozeExample);
    expect(textOf(tester, 'word-game-prompt'), 'She $wordGameBlank fast.');
  });

  testWidgets('단어 탭: 지금 보는 언어의 단어만으로 게임을 열고, 그 언어로 읽는다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
    for (var i = 0; i < 10; i++) {
      await MyWordStore.add('guest',
          language: '영어', word: 'word$i', meaning: '뜻$i');
      await MyWordStore.add('guest',
          language: '일본어', word: 'ことば$i', meaning: '말$i');
    }
    final words = await MyWordStore.load('guest');

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-game-picker')));
    await tester.pumpAndSettle();
    await pickGame(tester, WordGame.meaningChoice);

    // 첫 문제의 단어로 지금 보는 언어를 안다. 열 문제 모두 그 언어의 것이어야 한다.
    final language = words
        .firstWhere((w) => w.word == textOf(tester, 'word-game-prompt'))
        .language;
    final ours = words.where((w) => w.language == language).toList();
    for (var i = 0; i < 10; i++) {
      expect(
          ours.map((w) => w.word), contains(textOf(tester, 'word-game-prompt')),
          reason: '${i + 1}번째 문제');
      for (var c = 0; c < wordGameChoiceCount; c++) {
        final choice = tester
            .widget<Text>(find
                .descendant(
                    of: find.byKey(ValueKey('word-game-choice-$c')),
                    matching: find.byType(Text))
                .first)
            .data!;
        expect(ours.map((w) => w.meaning), contains(choice),
            reason: '${i + 1}번째 문제의 보기');
      }
      await tester.tap(find.byKey(const ValueKey('word-game-choice-0')));
      await tester.pump();
      if (i == 0) {
        expect(sayLanguage(tester), language);
      }
      await tester.tap(next);
      await tester.pump();
    }
  });
  // 단어 탭이 넘겨주는 복습 기록은 탭이 마지막으로 읽은 것이다. 앞 판을 닫고
  // 탭이 다시 읽기를 마치기 전에 게임을 또 열면 앞 판에서 적은 것이 빠져 있다
  // (2026-12-12). 들머리는 넘겨받은 것이 아니라 지금 적혀 있는 것으로 본다.
  // 새로 온 사람은 단어가 몇 개뿐이라 게임 창에 눌리는 줄이 없다. 창을 닫고 '+'를
  // 찾지 않고 거기서 바로 단어를 넣는다(12-29).
  testWidgets("단어 탭: 단어가 모자라면 게임 창의 '단어 추가'가 단어 추가 창을 연다", (tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
    await MyWordStore.add('guest',
        language: '영어', word: 'apple', meaning: '사과');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-game-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('word-game-add-word')));
    await tester.pumpAndSettle();
    expect(find.text('단어 게임'), findsNothing);
    expect(find.byKey(const ValueKey('add-word-language')), findsOneWidget);
  });

  group('들머리는 지금 적혀 있는 복습 기록으로 본다', () {
    final many = [for (var i = 0; i < 30; i++) _word('m$i', 'many$i', '여러$i')];
    final past = DateTime.now().subtract(const Duration(days: 3));

    /// [stored]를 적어 두고, 들머리에는 [passed]를 넘겨 연다.
    Future<void> open(
      WidgetTester tester, {
      required Map<String, Map<String, Object>> stored,
      required Map<String, WordReview> passed,
      void Function()? beforeOpen,
    }) async {
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('me'): jsonEncode(stored),
      });
      beforeOpen?.call();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openWordGames(context,
                  accountId: 'me',
                  words: many,
                  reviews: passed,
                  language: '영어'),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    List<String> askedIds(WidgetTester tester) => [
          for (final q in tester
              .widget<WordGamePlaySheet>(find.byType(WordGamePlaySheet))
              .questions)
            q.wordId,
        ];

    // 탭이 알고 있는 것: 모두 기한이 남았고 게임은 한 적이 없다.
    final stale = {
      for (final w in many) w.id: WordReview(step: 4, dueAt: later),
    };

    testWidgets('앞 판에서 푼 횟수가 넘겨받은 기록에 없어도, 덜 푼 단어부터 낸다', (tester) async {
      // 적혀 있는 것: 앞의 스무 개는 방금 뜻 고르기에서 한 번씩 풀었다.
      await open(tester, passed: stale, stored: {
        for (final (i, w) in many.indexed)
          w.id: {
            'step': 4,
            'dueAt': later.millisecondsSinceEpoch,
            if (i < 20) 'games': {'meaningChoice': 1},
          },
      });
      await pickGame(tester, WordGame.meaningChoice);
      final asked = askedIds(tester);
      expect(asked, hasLength(10));
      expect(asked.toSet(), {for (var i = 20; i < 30; i++) 'm$i'},
          reason: '안 푼 열 개가 나온다');
    });

    testWidgets('앞 판에서 틀려 당긴 기한이 넘겨받은 기록에 없어도, 그 단어를 먼저 낸다', (tester) async {
      await open(tester, passed: stale, stored: {
        for (final w in many)
          w.id: {
            'step': 4,
            'dueAt': (w.id == 'm7' || w.id == 'm21' ? past : later)
                .millisecondsSinceEpoch,
          },
      });
      await pickGame(tester, WordGame.meaningChoice);
      expect(askedIds(tester).take(2).toSet(), {'m7', 'm21'});
    });

    testWidgets('기록을 읽지 못하면 넘겨받은 것으로 연다', (tester) async {
      // 넘겨받은 것: m3만 기한이 지났다. 저장소는 읽기부터 터진다.
      await open(
        tester,
        stored: const {},
        passed: {
          for (final w in many)
            w.id: WordReview(step: 4, dueAt: w.id == 'm3' ? past : later),
        },
        beforeOpen: () => SharedPreferencesStorePlatform.instance =
            _ReadsFail(SharedPreferencesStorePlatform.instance),
      );
      expect(tester.takeException(), isNull);
      await pickGame(tester, WordGame.meaningChoice);
      expect(askedIds(tester).first, 'm3');
    });
  });
}
