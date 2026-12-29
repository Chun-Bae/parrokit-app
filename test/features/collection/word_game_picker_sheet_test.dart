// 단어 게임 고르기 시트(2026-12-10, 사용자 요청).
//
// 게임을 고르면 그 판의 문제를 만들어 돌려준다. 게임 화면이 아직 없는 줄은
// '준비 중'으로 보이고, 낼 문제가 없으면 무엇이 있어야 하는지 알린다. 두 경우
// 모두 시트는 닫히지 않고 시트 안에 적는다(토스트는 시트 뒤에 깔려 보이지
// 않는다).
//
// 실행: flutter test test/features/collection/word_game_picker_sheet_test.dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, String word, String meaning, {String example = ''}) =>
    MyWord(
        id: id, language: '영어', word: word, meaning: meaning, example: example);

final _words = [
  _word('a', 'nervous', '긴장한', example: 'I was nervous.'),
  _word('b', 'schedule', '일정', example: 'Check the schedule.'),
  _word('c', 'trend', '경향'),
];

// 게임을 할 수 있는 만큼(10개). 시트를 띄우는 테스트는 이것을 쓴다.
final _tenWords = [
  ..._words,
  for (var i = 0; i < 7; i++) _word('w$i', 'word$i', '뜻$i'),
];

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<List<WordGameStart?>> openPicker(
    WidgetTester tester, {
    List<MyWord>? words,
    Map<String, WordReview> reviews = const {},
    VoidCallback? onAddWord,
  }) async {
    final picked = <WordGameStart?>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked.add(await openWordGamePicker(context,
                words: words ?? _tenWords,
                reviews: reviews,
                language: '영어',
                onAddWord: onAddWord)),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    // 적어 둔 조건을 읽어 올 틈을 준다.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    return picked;
  }

  Future<void> tapGame(WidgetTester tester, WordGame game) async {
    await tester.tap(find.byKey(ValueKey('word-game-${game.name}')));
    await tester.pump();
  }

  testWidgets('게임마다 이름과 설명을 한 줄씩 보인다', (tester) async {
    await openPicker(tester);
    expect(find.text('단어 게임'), findsOneWidget);
    for (final game in WordGame.values) {
      expect(find.text(game.title), findsOneWidget);
      expect(find.text(game.description), findsOneWidget);
      expect(find.byKey(ValueKey('word-game-${game.name}')), findsOneWidget);
      expect(find.byKey(ValueKey('word-game-soon-${game.name}')),
          game.isReady ? findsNothing : findsOneWidget);
    }
  });

  // 화면 읽기(12-25). 게임 줄이 글로만 들리고 누를 수 있는 버튼이라는 말이
  // 없었다.
  testWidgets('화면 읽기에는 게임 줄이 버튼으로 들린다', (tester) async {
    final handle = tester.ensureSemantics();
    await openPicker(tester);
    for (final game in WordGame.values) {
      expect(
        tester.getSemantics(find.byKey(ValueKey('word-game-${game.name}'))),
        containsSemantics(
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true),
        reason: game.name,
      );
    }
    handle.dispose();
  });

  testWidgets('준비 중인 게임은 눌러도 닫히지 않고 준비 중이라고 알린다', (tester) async {
    final notReady = WordGame.values.where((g) => !g.isReady).toList();
    if (notReady.isEmpty) return; // 다 만들었으면 볼 것이 없다.

    final picked = await openPicker(tester);
    final game = notReady.first;
    await tapGame(tester, game);
    expect(find.text('단어 게임'), findsOneWidget, reason: '시트가 그대로 떠 있다');
    expect(find.byKey(const ValueKey('word-game-notice')), findsOneWidget);
    expect(find.text(wordGameNotReadyMessage(game)), findsOneWidget);
    expect(wordGameNotReadyMessage(game), contains('준비 중'));
    expect(picked, isEmpty, reason: '고른 것으로 돌려주지 않는다');

    // 잠시 뒤 안내는 스스로 사라진다.
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const ValueKey('word-game-notice')), findsNothing);
  });

  testWidgets('만든 게임을 고르면 닫히고 그 판의 문제를 돌려준다', (tester) async {
    final picked = await openPicker(tester);
    await tapGame(tester, WordGame.meaningChoice);
    await tester.pumpAndSettle();

    expect(find.text('단어 게임'), findsNothing);
    final start = picked.single!;
    expect(start.game, WordGame.meaningChoice);
    expect({for (final q in start.questions) q.wordId},
        {for (final w in _tenWords) w.id});
  });

  testWidgets('낼 문제가 없으면 닫히지 않고 무엇이 있어야 하는지 알린다', (tester) async {
    // 예문이 하나도 없으면 빈칸 채우기는 낼 것이 없다.
    final picked = await openPicker(tester, words: [
      for (var i = 0; i < 10; i++) _word('w$i', 'word$i', '뜻$i'),
    ]);
    await tapGame(tester, WordGame.clozeExample);
    expect(find.text('단어 게임'), findsOneWidget);
    expect(
        find.text(
            wordGameNoQuestionsMessage(WordGame.clozeExample, wordCount: 10)),
        findsOneWidget);
    expect(picked, isEmpty);
    await tester.pump(const Duration(seconds: 5));
  });

  test('낼 문제가 없을 때 하는 말: 단어가 하나뿐이면 단어 수를, 아니면 게임마다', () {
    for (final game in WordGame.values) {
      expect(wordGameNoQuestionsMessage(game, wordCount: 1), contains('2개 이상'));
    }
    expect(wordGameNoQuestionsMessage(WordGame.clozeExample, wordCount: 5),
        contains('예문'));
    expect(wordGameNoQuestionsMessage(WordGame.meaningChoice, wordCount: 5),
        contains('뜻'));
    expect(wordGameNoQuestionsMessage(WordGame.listenChoice, wordCount: 5),
        contains('뜻'));
  });

  test('게임마다 문제 만드는 길이 이어져 있다', () {
    final cloze = buildWordGameQuestions(WordGame.clozeExample,
        words: _words, reviews: const {}, language: '영어');
    expect({for (final q in cloze) q.wordId}, {'a', 'b'});
    expect(cloze.first.prompt, contains('_'));

    final meaning = buildWordGameQuestions(WordGame.meaningChoice,
        words: _words, reviews: const {}, language: '영어');
    expect(meaning, hasLength(3));
    expect(meaning.first.choices, contains(meaning.first.answer));

    final listen = buildWordGameQuestions(WordGame.listenChoice,
        words: _words, reviews: const {}, language: '영어');
    expect(listen, hasLength(3));
    expect(listen.map((q) => q.speak), everyElement(isNotEmpty));

    final ox = buildWordGameQuestions(WordGame.trueFalse,
        words: _words, reviews: const {}, language: '영어');
    expect(ox, hasLength(3));
    expect(ox.map((q) => q.choices), everyElement(['맞아요', '아니에요']));
  });

  // 고르지 않는 게임 셋(사용자 요청 2026-12-10).
  test('게임의 꼴마다 낼 것이 한 가지만 찬다', () {
    WordGameStart start(WordGame game) => buildWordGameStart(game,
        words: _words, reviews: const {}, language: '영어');

    final match = start(WordGame.matchCards);
    expect(match.cards, hasLength(6), reason: '세 단어 = 세 짝');
    expect(match.questions, isEmpty);
    expect(match.typing, isEmpty);

    for (final game in [WordGame.typeMeaning, WordGame.typeSpelling]) {
      final typing = start(game);
      expect(typing.typing, hasLength(3));
      expect(typing.questions, isEmpty);
      expect(typing.cards, isEmpty);
      expect(game.inputHint, isNotEmpty);
    }
    expect(start(WordGame.typeSpelling).typing.first.answer,
        isIn(['nervous', 'schedule', 'trend']));
    expect(start(WordGame.typeMeaning).typing.first.answer,
        isIn(['긴장한', '일정', '경향']));

    final choice = start(WordGame.meaningChoice);
    expect(choice.questions, hasLength(3));
    expect(choice.typing, isEmpty);
    expect(choice.cards, isEmpty);
  });

  test('OX 퀴즈: 낼 단어를 걸러도 틀린 짝의 뜻은 모은 단어 전체에서 뽑는다', () {
    final later = DateTime.now().add(const Duration(days: 30));
    final words = [
      _word('a', 'nervous', '긴장한'), // 복습할 때가 됐다
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
    ];
    final reviews = {
      'b': WordReview(step: 1, dueAt: later),
      'c': WordReview(step: 1, dueAt: later),
    };
    var falses = 0;
    for (var i = 0; i < 40; i++) {
      final start = buildWordGameStart(WordGame.trueFalse,
          words: words,
          reviews: reviews,
          language: '영어',
          filter: const WordGameFilter(dueOnly: true));
      expect(start.questions.single.wordId, 'a');
      if (start.questions.single.answerIndex == 1) falses++;
    }
    expect(falses, greaterThan(0), reason: '혼자 걸러져도 틀린 짝을 낼 수 있다');
  });

  test('낼 단어를 걸러도 쓰기 게임의 다른 정답은 모은 단어 전체에서 찾는다', () {
    final later = DateTime.now().add(const Duration(days: 30));
    final words = [
      _word('fragile', 'fragile', '깨지기 쉬운'), // 복습할 때가 됐다
      _word('brittle', 'brittle', '잘 부러지는, 깨지기 쉬운'),
      _word('bank1', 'bank', '은행'), // 복습할 때가 됐다
      _word('bank2', 'bank', '둑'),
    ];
    final reviews = {
      'brittle': WordReview(step: 1, dueAt: later),
      'bank2': WordReview(step: 1, dueAt: later),
    };
    WordGameStart start(WordGame game) => buildWordGameStart(game,
        words: words,
        reviews: reviews,
        language: '영어',
        filter: const WordGameFilter(dueOnly: true));

    final spelling = start(WordGame.typeSpelling).typing;
    expect({for (final q in spelling) q.wordId}, {'fragile', 'bank1'});
    expect(spelling.firstWhere((q) => q.wordId == 'fragile').accepts('brittle'),
        isTrue);

    final meaning = start(WordGame.typeMeaning).typing;
    expect(meaning.firstWhere((q) => q.wordId == 'bank1').accepts('둑'), isTrue);
  });

  test('문제 수는 고르는·쓰는 게임 모두에 적용된다. 짝 맞추기는 여섯 짝이다', () {
    final words = [
      for (var i = 0; i < 15; i++)
        _word('w$i', 'word$i', '뜻$i', example: 'This is word$i here.'),
    ];
    for (final game in WordGame.values) {
      final start = buildWordGameStart(game,
          words: words,
          reviews: const {},
          language: '영어',
          filter: const WordGameFilter(count: 5));
      if (game == WordGame.matchCards) {
        expect(start.cards, hasLength(12));
      } else {
        expect(start.questions.length + start.typing.length, 5,
            reason: game.title);
      }
    }
  });

  test('만든 게임은 모두 단어가 넉넉하면 낼 것이 있다', () {
    for (final game in WordGame.values.where((g) => g.isReady)) {
      final start = buildWordGameStart(game,
          words: _words, reviews: const {}, language: '영어');
      expect(start.isEmpty, isFalse, reason: game.title);
    }
  });

  // 게임 고르기가 게임마다 넘기는 값(2026-12-12). 값 하나가 빠져도 게임은
  // 멀쩡히 돌아 눈에 안 띈다(복습할 단어를 안 넘기면 그냥 아무 차례로 나온다).
  // 망가뜨려 보니 35곳 가운데 17곳을 테스트가 못 잡았다.
  group('게임마다 넘겨받는 값', () {
    // '지금'을 실제 날짜와 멀리 둔다. 지금을 안 넘기면 복습할 단어가 달라진다.
    final now = DateTime(2031, 6, 1);
    final before = DateTime(2031, 5, 1);
    final after = DateTime(2031, 7, 1);
    const due = {'run', 'nervous', 'schedule'};
    final words = [
      // 예문에 꼴이 바뀌어 들어 있다. 언어를 알아야 빈칸을 만든다.
      _word('run', 'run', '달리다', example: 'She runs fast.'),
      _word('nervous', 'nervous', '긴장한', example: 'I was nervous.'),
      _word('schedule', 'schedule', '일정', example: 'Check the schedule.'),
      for (var i = 0; i < 11; i++)
        _word('w$i', 'word$i', '뜻$i', example: 'This is word$i here.'),
    ];
    final reviews = {
      for (final word in words)
        word.id:
            WordReview(step: 1, dueAt: due.contains(word.id) ? before : after),
    };
    WordGameStart start(WordGame game, int seed,
            {WordGameFilter filter = WordGameFilter.none}) =>
        buildWordGameStart(game,
            words: words,
            reviews: reviews,
            language: '영어',
            filter: filter,
            now: now,
            random: Random(seed));
    List<String> askedIds(WordGameStart start) => [
          for (final q in start.questions) q.wordId,
          for (final q in start.typing) q.wordId,
        ];

    test('모든 게임이 복습할 때가 된 단어를 먼저 낸다', () {
      for (final game in WordGame.values) {
        for (var seed = 0; seed < 10; seed++) {
          final made = start(game, seed);
          if (game == WordGame.matchCards) {
            expect(
                {for (final card in made.cards) card.wordId}, containsAll(due),
                reason: '${game.title}, 씨앗 $seed');
          } else {
            expect(askedIds(made).take(3).toSet(), due,
                reason: '${game.title}, 씨앗 $seed');
          }
        }
      }
    });

    test('모든 게임이 그 게임에서 덜 푼 단어부터 낸다(다른 게임에서 푼 횟수는 안 본다)', () {
      // 복습할 때가 된 단어가 없게 하고, 앞의 여덟은 이 게임에서 한 번씩 풀었다.
      for (final game in WordGame.values) {
        final other =
            WordGame.values[(game.index + 1) % WordGame.values.length];
        final played = {for (final word in words.take(8)) word.id};
        final plays = {
          for (final word in words)
            word.id: WordReview(
              step: 1,
              dueAt: after,
              gamePlays: {
                if (played.contains(word.id)) game.name: 1,
                // 다른 게임에서는 나머지 단어를 많이 풀었다. 이것을 보면 거꾸로 나온다.
                if (!played.contains(word.id)) other.name: 5,
              },
            ),
        };
        for (var seed = 0; seed < 10; seed++) {
          final made = buildWordGameStart(game,
              words: words,
              reviews: plays,
              language: '영어',
              now: now,
              random: Random(seed));
          final asked = game == WordGame.matchCards
              ? {for (final card in made.cards) card.wordId}.toList()
              : askedIds(made);
          expect(asked, isNotEmpty, reason: game.title);
          // 안 푼 단어는 여섯이다. 앞의 여섯(짝 맞추기는 여섯 짝)이 모두 그것이다.
          expect(asked.take(6).toSet().intersection(played), isEmpty,
              reason: '${game.title}, 씨앗 $seed: $asked');
        }
      }
    });

    // 앱이 부르는 길 그대로: 복습 기록을 넘기고, 푼 단어의 횟수를 게임이
    // 적는 것처럼 올린다. 만드는 함수만 따로 재면 '복습할 단어'가 빠진다.
    group('여러 판을 이어 하면', () {
      final many = [
        for (var i = 0; i < 60; i++)
          _word('m$i', 'many$i', '여러$i', example: 'This is many$i here.'),
      ];

      /// [reviews]로 시작해 [rounds]판을 하고, 단어마다 나온 횟수를 돌려준다.
      Map<String, int> play(
          WordGame game, Map<String, WordReview> reviews, int rounds) {
        final records = Map<String, WordReview>.of(reviews);
        final asked = <String, int>{};
        for (var round = 0; round < rounds; round++) {
          final made = buildWordGameStart(game,
              words: many,
              reviews: records,
              language: '영어',
              now: now,
              random: Random(round));
          final ids = game == WordGame.matchCards
              ? {for (final card in made.cards) card.wordId}
              : askedIds(made).toSet();
          for (final id in ids) {
            asked[id] = (asked[id] ?? 0) + 1;
            final record = records[id] ?? const WordReview();
            records[id] = WordReview(
              step: record.step,
              dueAt: record.dueAt,
              lastReviewedAt: record.lastReviewedAt,
              gamePlays: {
                ...record.gamePlays,
                game.name: record.gamePlayCount(game.name) + 1,
              },
            );
          }
        }
        return asked;
      }

      test('복습한 적 없는 단어뿐이어도(게임만 하는 사람) 모든 단어가 고루 나온다', () {
        for (final game in WordGame.values) {
          final perRound = game == WordGame.matchCards ? 6 : 10;
          final asked = play(game, const {}, 60 ~/ perRound);
          expect(asked.keys, hasLength(60), reason: game.title);
          expect(asked.values.toSet(), {1}, reason: game.title);
        }
      });

      // 사용자 결정(2026-12-14): 복습할 단어를 한 바퀴 돌린 뒤에는 다른 단어도
      // 낸다. 전에는 복습할 단어들만 계속 돌았다(두 바퀴 내내 그 서른 개).
      test('복습할 단어가 한 판보다 많으면 그 단어들을 먼저 한 바퀴 돌리고, 그다음 다른 단어를 낸다', () {
        // 서른 개는 기한이 지났고 서른 개는 남았다.
        final reviews = {
          for (final (i, word) in many.indexed)
            word.id: WordReview(step: 1, dueAt: i < 30 ? before : after),
        };
        final dueOnes = {for (final word in many.take(30)) word.id};
        for (final game in WordGame.values) {
          final perRound = game == WordGame.matchCards ? 6 : 10;
          final first = play(game, reviews, 30 ~/ perRound);
          expect(first.keys.toSet(), dueOnes,
              reason: '${game.title}: 첫 바퀴는 복습할 단어');
          final both = play(game, reviews, 2 * 30 ~/ perRound);
          expect(both.keys, hasLength(60),
              reason: '${game.title}: 두 바퀴 만에 모든 단어가 나온다');
          expect(both.values.toSet(), {1}, reason: '${game.title}: 한 번씩만');
        }
      });
    });

    // 앱이 부르는 길 그대로: 흔한 꾸미는 말(큰·긴·노란·힘든)이 정답일 때 틀린
    // 보기도 꾸미는 말이어야 한다. 이름·움직임 말이 섞이면 꼴만 보고 고른다.
    // 고치기 전에는 틀린 보기의 43%만 꾸미는 말이었다(2026-12-12).
    test('뜻이 꾸미는 말인 단어의 틀린 보기는 모두 꾸미는 말이다(흔한 것들)', () {
      const pairs = [
        ('big', '큰'),
        ('long', '긴'),
        ('cheap', '싼'),
        ('yellow', '노란'),
        ('red', '빨간'),
        ('blue', '파란'),
        ('white', '하얀'),
        ('tough', '힘든'),
        ('angry', '화난'),
        ('cool', '멋진'),
        ('far', '먼'),
        ('empty', '빈'),
        ('round', '둥근'),
        ('strange', '낯선'),
        ('closed', '닫힌'),
        ('huge', '커다란'),
        ('time', '시간'),
        ('photo', '사진'),
        ('trend', '경향'),
        ('schedule', '일정'),
        ('suggestion', '제안'),
        ('friend', '친구'),
        ('library', '도서관'),
        ('question', '질문'),
        ('weather', '날씨'),
        ('reason', '이유'),
        ('promise', '약속'),
        ('language', '언어'),
        ('market', '시장'),
        ('gift', '선물'),
        ('eat', '먹다'),
        ('give up', '포기하다'),
        ('postpone', '미루다'),
        ('expect', '기대하다'),
        ('run', '달리다'),
        ('read', '읽다'),
        ('know', '알다'),
        ('feel', '느끼다'),
        ('work', '일하다'),
        ('sleep', '자다'),
      ];
      final collection = [
        for (final (i, pair) in pairs.indexed) _word('k$i', pair.$1, pair.$2),
      ];
      final modifiers = {for (final pair in pairs.take(16)) pair.$2};
      var asked = 0;
      for (var seed = 0; seed < 30; seed++) {
        final made = buildWordGameStart(WordGame.meaningChoice,
            words: collection,
            reviews: const {},
            language: '영어',
            now: now,
            random: Random(seed));
        for (final question in made.questions) {
          final answer = question.choices[question.answerIndex];
          if (!modifiers.contains(answer)) continue;
          asked++;
          expect(question.choices.toSet().difference(modifiers), isEmpty,
              reason: '씨앗 $seed, ${question.prompt}: ${question.choices}');
        }
      }
      expect(asked, greaterThan(50));
    });

    // 앱이 부르는 길 그대로: 같은 뜻을 끝만 달리 적은 두 단어('어려운'과
    // '어렵다')는 서로의 틀린 보기·틀린 짝이 아니고, 짝 맞추기에 같이 놓이지
    // 않는다. 불규칙하게 바뀌는 말은 전에 못 알아봤다(2026-12-12).
    test('뜻을 불규칙하게 바뀌는 꼴로 달리 적은 두 단어를 같은 뜻으로 다룬다', () {
      const twins = [
        ('difficult', '어려운', 'hard', '어렵다'),
        ('easy', '쉬운', 'simple', '쉽다'),
        ('long', '긴', 'lengthy', '길다'),
        ('white', '하얀', 'pale', '하얗다'),
        ('better', '나은', 'superior', '낫다'),
      ];
      final collection = [
        for (final (i, twin) in twins.indexed) ...[
          _word('a$i', twin.$1, twin.$2),
          _word('b$i', twin.$3, twin.$4),
        ],
        for (var i = 0; i < 6; i++) _word('f$i', 'filler$i', '채움$i'),
      ];
      final twinOf = {
        for (final twin in twins) ...{twin.$2: twin.$4, twin.$4: twin.$2},
      };
      for (var seed = 0; seed < 30; seed++) {
        final meaning = buildWordGameStart(WordGame.meaningChoice,
            words: collection,
            reviews: const {},
            language: '영어',
            now: now,
            filter: const WordGameFilter(count: 20),
            random: Random(seed));
        for (final question in meaning.questions) {
          final answer = question.choices[question.answerIndex];
          expect(question.choices, isNot(contains(twinOf[answer])),
              reason: '뜻 고르기, 씨앗 $seed: ${question.choices}');
        }
        final ox = buildWordGameStart(WordGame.trueFalse,
            words: collection,
            reviews: const {},
            language: '영어',
            now: now,
            random: Random(seed));
        for (final question in ox.questions) {
          final lines = question.prompt.split('\n');
          final word = collection.firstWhere((w) => w.word == lines[0]);
          if (lines[1] == twinOf[word.meaning]) {
            expect(question.answerIndex, isNot(1),
                reason: 'OX, 씨앗 $seed: ${lines[0]} / ${lines[1]}을 아니라고 한다');
          }
        }
        final cards = buildWordGameStart(WordGame.matchCards,
                words: collection,
                reviews: const {},
                language: '영어',
                now: now,
                random: Random(seed))
            .cards;
        final onBoard = {
          for (final card in cards)
            if (!card.isWord) card.text,
        };
        for (final text in onBoard) {
          expect(onBoard, isNot(contains(twinOf[text])),
              reason: '짝 맞추기, 씨앗 $seed: $onBoard');
        }
      }
    });

    test('게임별 푼 횟수: 그 게임 것만, 한 번도 안 푼 단어는 빼고', () {
      final reviews = {
        'a': const WordReview(gamePlays: {'meaningChoice': 3, 'matchCards': 1}),
        'b': const WordReview(gamePlays: {'matchCards': 2}),
        'c': const WordReview(step: 4),
      };
      expect(wordGamePlaysOf(WordGame.meaningChoice, reviews), {'a': 3});
      expect(wordGamePlaysOf(WordGame.matchCards, reviews), {'a': 1, 'b': 2});
      expect(wordGamePlaysOf(WordGame.typeSpelling, reviews), isEmpty);
      expect(wordGamePlaysOf(WordGame.meaningChoice, const {}), isEmpty);
    });

    test('고르는 게임의 문제만 만들 때도 그렇다', () {
      for (final game in [
        WordGame.clozeExample,
        WordGame.meaningChoice,
        WordGame.listenChoice,
        WordGame.trueFalse,
      ]) {
        for (var seed = 0; seed < 10; seed++) {
          final questions = buildWordGameQuestions(game,
              words: words,
              reviews: reviews,
              language: '영어',
              now: now,
              random: Random(seed));
          expect({for (final q in questions.take(3)) q.wordId}, due,
              reason: '${game.title}, 씨앗 $seed');
        }
      }
    });

    test('복습할 단어만 고르면 모든 게임이 그 단어만 낸다', () {
      const dueOnly = WordGameFilter(dueOnly: true);
      for (final game in WordGame.values) {
        for (var seed = 0; seed < 5; seed++) {
          final made = start(game, seed, filter: dueOnly);
          if (game == WordGame.matchCards) {
            expect({for (final card in made.cards) card.wordId}, due,
                reason: game.title);
          } else {
            expect(askedIds(made).toSet(), due, reason: game.title);
            expect(askedIds(made), hasLength(3), reason: game.title);
          }
        }
      }
    });

    test('복습할 단어만 골라도 고르는 게임의 틀린 보기는 모은 단어 전체에서 나온다', () {
      const dueOnly = WordGameFilter(dueOnly: true);
      final askedTexts = {'run', 'nervous', 'schedule', '달리다', '긴장한', '일정'};
      for (final game in [
        WordGame.clozeExample,
        WordGame.meaningChoice,
        WordGame.listenChoice,
      ]) {
        final outside = <String>{};
        for (var seed = 0; seed < 10; seed++) {
          for (final q in start(game, seed, filter: dueOnly).questions) {
            outside.addAll(q.choices.where((c) => !askedTexts.contains(c)));
          }
        }
        expect(outside, isNotEmpty, reason: game.title);
      }
    });
  });

  testWidgets('쓰기 게임을 고르면 적을 문제를 돌려준다', (tester) async {
    final picked = await openPicker(tester);
    await tester.ensureVisible(
        find.byKey(ValueKey('word-game-${WordGame.typeSpelling.name}')));
    await tapGame(tester, WordGame.typeSpelling);
    await tester.pumpAndSettle();
    final start = picked.single!;
    expect(start.game, WordGame.typeSpelling);
    expect(start.typing, hasLength(10));
  });

  // ── 단어 10개부터(2026-12-11, 사용자 요청) ────────────────────────────
  group('단어가 모자라면', () {
    final locked = find.byKey(const ValueKey('word-game-locked'));

    testWidgets('10개가 안 되면 몇 개부터인지 적고, 게임을 고를 수 없다', (tester) async {
      final picked = await openPicker(tester, words: _tenWords.sublist(0, 9));
      expect(locked, findsOneWidget);
      expect(find.text(wordGameLockedMessage(9)), findsOneWidget);
      expect(wordGameLockedMessage(9), allOf(contains('10개'), contains('9개')));
      expect(find.byKey(const ValueKey('word-game-settings')), findsNothing);

      await tapGame(tester, WordGame.meaningChoice);
      await tester.pumpAndSettle();
      expect(find.text('단어 게임'), findsOneWidget, reason: '닫히지 않는다');
      expect(picked, isEmpty);
    });

    // 눌리는 줄이 하나도 없는 창이라, 여기서 바로 단어를 넣게 한다(12-29).
    final addWord = find.byKey(const ValueKey('word-game-add-word'));

    testWidgets("'단어 추가'는 창을 닫고 단어 추가를 연다", (tester) async {
      var added = 0;
      final picked = await openPicker(tester,
          words: _tenWords.sublist(0, 9), onAddWord: () => added++);
      await tester.tap(addWord);
      await tester.pumpAndSettle();
      expect(added, 1);
      expect(find.text('단어 게임'), findsNothing);
      expect(picked, [null]);
    });

    testWidgets("'단어 추가'는 10개가 되면 없다", (tester) async {
      await openPicker(tester, onAddWord: () {});
      expect(addWord, findsNothing);
    });

    testWidgets('작은 폰에서 글자를 키워도 안내와 단추가 한 줄에 들어간다', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openPicker(tester,
          words: _tenWords.sublist(0, 9), onAddWord: () {});
      expect(tester.takeException(), isNull);
      expect(tester.getRect(locked).right,
          lessThanOrEqualTo(tester.getRect(addWord).left));
      expect(tester.getSize(addWord).height, greaterThanOrEqualTo(48));
    });

    testWidgets('잠긴 줄은 켜진 줄보다 흐리다', (tester) async {
      Color tileColor() => tester
          .widget<Material>(find
              .ancestor(
                  of: find.byKey(
                      ValueKey('word-game-${WordGame.meaningChoice.name}')),
                  matching: find.byType(Material))
              .first)
          .color!;
      await openPicker(tester, words: _tenWords.sublist(0, 9));
      final lockedAlpha = tileColor().a;
      await tester.pumpWidget(const SizedBox());
      await openPicker(tester);
      expect(lockedAlpha, lessThan(tileColor().a));
    });

    testWidgets('10개면 할 수 있다', (tester) async {
      await openPicker(tester);
      expect(locked, findsNothing);
      expect(find.byKey(const ValueKey('word-game-settings')), findsOneWidget);
    });
  });

  // ── 톱니바퀴: 낼 단어 고르기(2026-12-11, 사용자 요청) ───────────────────
  group('톱니바퀴', () {
    final gear = find.byKey(const ValueKey('word-game-settings'));
    final panel = find.byKey(const ValueKey('word-game-settings-panel'));
    final dueSwitch = find.byKey(const ValueKey('word-game-filter-due'));
    final count = find.byKey(const ValueKey('word-game-filter-count'));
    Finder levelChip(int level) =>
        find.byKey(ValueKey('word-game-filter-level-$level'));

    // a·b만 복습할 때가 됐다(기록이 없다). 나머지는 한참 뒤다. c·w0은 Lv.3이다.
    final later = DateTime.now().add(const Duration(days: 30));
    final reviews = {
      for (final w in _tenWords.skip(2))
        w.id: WordReview(
            step: (w.id == 'c' || w.id == 'w0') ? 2 : 1, dueAt: later),
    };

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }

    testWidgets('누르면 조건 칸이 펼쳐지고 다시 누르면 접힌다', (tester) async {
      await openPicker(tester, reviews: reviews);
      expect(panel, findsNothing);
      expect(count, findsNothing, reason: '조건이 없으면 단어 수를 적지 않는다');

      await tap(tester, gear);
      expect(panel, findsOneWidget);
      expect(dueSwitch, findsOneWidget);
      // 지금 단어에 있는 등급만 칩으로 보인다: 기록 없는 Lv.1, Lv.2, Lv.3.
      expect(levelChip(1), findsOneWidget);
      expect(levelChip(2), findsOneWidget);
      expect(levelChip(3), findsOneWidget);
      expect(levelChip(4), findsNothing);

      await tap(tester, gear);
      expect(panel, findsNothing);
    });

    testWidgets('복습할 단어만: 그 단어만 묻고, 틀린 보기는 전체에서 뽑는다', (tester) async {
      final picked = await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      await tap(tester, dueSwitch);
      expect((tester.widget(count) as Text).data, '2 / 10개');

      await tapGame(tester, WordGame.meaningChoice);
      await tester.pumpAndSettle();
      final start = picked.single!;
      expect({for (final q in start.questions) q.wordId}, {'a', 'b'});
      expect(start.questions.first.choices, hasLength(4));
    });

    testWidgets('등급: 고른 등급의 단어만 낸다. 쓰는 게임에도 적용된다', (tester) async {
      final picked = await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      await tap(tester, levelChip(3));
      expect((tester.widget(count) as Text).data, '2 / 10개');

      await tester.ensureVisible(
          find.byKey(ValueKey('word-game-${WordGame.typeSpelling.name}')));
      await tapGame(tester, WordGame.typeSpelling);
      await tester.pumpAndSettle();
      expect({for (final q in picked.single!.typing) q.wordId}, {'c', 'w0'});
    });

    testWidgets('짝 맞추기에도 적용된다', (tester) async {
      final picked = await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      await tap(tester, dueSwitch);
      await tester.ensureVisible(
          find.byKey(ValueKey('word-game-${WordGame.matchCards.name}')));
      await tapGame(tester, WordGame.matchCards);
      await tester.pumpAndSettle();
      expect({for (final c in picked.single!.cards) c.wordId}, {'a', 'b'});
    });

    testWidgets('조건 때문에 낼 것이 없으면 조건 탓이라고 알린다', (tester) async {
      final picked = await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      await tap(tester, dueSwitch);
      await tap(tester, levelChip(3)); // 복습할 단어 가운데 Lv.3은 없다
      expect((tester.widget(count) as Text).data, '0 / 10개');

      await tapGame(tester, WordGame.meaningChoice);
      expect(find.text(wordGameFilterEmptyMessage), findsOneWidget);
      expect(picked, isEmpty);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('조건과 상관없이 낼 것이 없으면 그 게임에 무엇이 모자란지 알린다', (tester) async {
      // 예문이 하나도 없다.
      final words = [
        for (var i = 0; i < 10; i++) _word('w$i', 'word$i', '뜻$i'),
      ];
      await openPicker(tester, words: words);
      await tap(tester, gear);
      await tap(tester, dueSwitch);
      await tapGame(tester, WordGame.clozeExample);
      expect(find.text(wordGameFilterEmptyMessage), findsNothing);
      expect(
          find.text(
              wordGameNoQuestionsMessage(WordGame.clozeExample, wordCount: 10)),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('고른 조건을 적어 두고, 다음에 열 때 그대로 쓴다', (tester) async {
      await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      await tap(tester, dueSwitch);
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      expect(WordGameFilter.decode(prefs!.getString(WordGameFilterStore.key)),
          const WordGameFilter(dueOnly: true));

      // 시트를 닫고 새로 열면 칸을 펼치지 않아도 조건이 걸려 있다.
      await tester.pumpWidget(const SizedBox());
      final picked = await openPicker(tester, reviews: reviews);
      expect((tester.widget(count) as Text).data, '2 / 10개');
      await tapGame(tester, WordGame.meaningChoice);
      await tester.pumpAndSettle();
      expect({for (final q in picked.single!.questions) q.wordId}, {'a', 'b'});
    });

    // 저번에 조건을 걸어 둔 것을 잊고 다시 연 사람(손님 눈 목록 35 '티2', 12-26).
    testWidgets('칸을 접어 두면 걸린 조건이 칩으로 보이고, ×로 바로 뺀다', (tester) async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key:
            const WordGameFilter(dueOnly: true, levels: {6, 3}, count: 20)
                .encode(),
      });
      final picked = await openPicker(tester, reviews: reviews);
      final row = find.byKey(const ValueKey('word-game-active-conditions'));
      Finder on(String id) => find.byKey(ValueKey('word-game-on-$id'));
      expect(
          tester
              .widgetList<Text>(
                  find.descendant(of: row, matching: find.byType(Text)))
              .map((t) => t.data),
          ['복습할 단어만', 'Lv.3', 'Lv.6']);

      // 칩을 누르면 조건 칸이 펼쳐진다. 같은 것이 칸에 있으니 칩은 접는다.
      await tap(tester, find.text('Lv.6'));
      expect(panel, findsOneWidget);
      expect(row, findsNothing);
      await tap(tester, gear);

      await tapGame(tester, WordGame.meaningChoice);
      expect(find.text(wordGameFilterEmptyMessage), findsOneWidget);
      for (final (id, left) in [('due', '2'), ('level-6', '2')]) {
        await tap(
            tester,
            find.descendant(
                of: on(id), matching: find.byTooltip(RegExp('조건 빼기'))));
        expect(on(id), findsNothing);
        expect((tester.widget(count) as Text).data, '$left / 10개');
      }
      await tap(tester, find.byTooltip('Lv.3 조건 빼기'));
      expect(row, findsNothing);
      expect(count, findsNothing);

      // 문제 수는 조건이 아니라서 그대로 남는다. 뺀 것은 다음에도 빠져 있다.
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      expect(WordGameFilter.decode(prefs!.getString(WordGameFilterStore.key)),
          const WordGameFilter(count: 20));
      await tapGame(tester, WordGame.meaningChoice);
      await tester.pumpAndSettle();
      expect(picked.single!.questions, hasLength(10));
    });

    // ── 갈림길을 망가뜨려 보니 묶이지 않았던 자리들(2026-12-11) ───────────
    testWidgets('거르는 중이면 톱니바퀴가 채워진 그림에 강조색이 된다', (tester) async {
      await openPicker(tester, reviews: reviews);
      Icon gearIcon() => tester
          .widget<Icon>(find.descendant(of: gear, matching: find.byType(Icon)));
      final primary = Theme.of(tester.element(gear)).colorScheme.primary;
      expect(gearIcon().icon, Icons.settings_outlined);
      expect(gearIcon().color, isNull);

      await tap(tester, gear);
      await tap(tester, dueSwitch);
      expect(gearIcon().icon, Icons.settings_rounded);
      expect(gearIcon().color, primary);
    });

    testWidgets('스위치와 등급 칩은 고른 것을 보이고, 다시 누르면 풀린다', (tester) async {
      await openPicker(tester, reviews: reviews);
      await tap(tester, gear);
      bool switchOn() => tester.widget<SwitchListTile>(dueSwitch).value;
      bool chipOn(int level) =>
          tester.widget<FilterChip>(levelChip(level)).selected;
      expect(switchOn(), isFalse);
      expect(chipOn(3), isFalse);

      await tap(tester, dueSwitch);
      await tap(tester, levelChip(3));
      expect(switchOn(), isTrue);
      expect(chipOn(3), isTrue);
      expect(chipOn(2), isFalse);

      await tap(tester, dueSwitch);
      await tap(tester, levelChip(3));
      expect(switchOn(), isFalse);
      expect(chipOn(3), isFalse);
      expect(count, findsNothing, reason: '둘 다 풀면 거르는 것이 없다');
    });

    testWidgets('등급 칩은 낮은 등급부터 놓는다. 적어 둔 등급이 끼어도 같다', (tester) async {
      // 지금 단어에는 Lv.2·Lv.3만 있다(a·b에도 기록을 준다). 적어 둔 것은 Lv.1이다.
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: const WordGameFilter(levels: {1}).encode(),
      });
      final all = {
        ...reviews,
        'a': const WordReview(step: 1),
        'b': const WordReview(step: 1),
      };
      await openPicker(tester, reviews: all);
      await tap(tester, gear);
      double left(int level) => tester.getTopLeft(levelChip(level)).dx;
      expect(left(1), lessThan(left(2)));
      expect(left(2), lessThan(left(3)));
    });

    // 이제 막 담은 단어는 모두 Lv.1이라, 골라도 그대로인 칩이 하나 있었다(12-29).
    testWidgets('등급이 하나뿐이면 등급 칩이 없다', (tester) async {
      await openPicker(tester, reviews: const {});
      await tap(tester, gear);
      expect(dueSwitch, findsOneWidget);
      expect(levelChip(1), findsNothing);
    });

    testWidgets('단어가 모자라 잠긴 동안에는 적어 둔 조건이 있어도 낼 단어 수를 적지 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: const WordGameFilter(dueOnly: true).encode(),
      });
      await openPicker(tester, words: _tenWords.sublist(0, 9));
      expect(find.byKey(const ValueKey('word-game-locked')), findsOneWidget);
      expect(count, findsNothing);
      expect(gear, findsNothing);
    });

    test('조건 탓에 낼 것이 없을 때 하는 말', () {
      expect(wordGameFilterEmptyMessage, '조건에 맞는 단어가 모자라요.');
    });

    // 한 판의 문제 수(2026-12-11).
    Finder countChip(int count) =>
        find.byKey(ValueKey('word-game-count-$count'));
    final fifteen = [
      for (var i = 0; i < 15; i++) _word('w$i', 'word$i', '뜻$i'),
    ];

    testWidgets('문제 수: 기본은 10문제고, 고른 수만큼 낸다', (tester) async {
      final picked = await openPicker(tester, words: fifteen);
      await tap(tester, gear);
      expect(tester.widget<ChoiceChip>(countChip(10)).selected, isTrue);
      expect(tester.widget<ChoiceChip>(countChip(5)).selected, isFalse);

      await tap(tester, countChip(5));
      expect(tester.widget<ChoiceChip>(countChip(5)).selected, isTrue);
      expect(tester.widget<ChoiceChip>(countChip(10)).selected, isFalse);
      expect(count, findsNothing, reason: '문제 수는 거르는 조건이 아니다');

      await tapGame(tester, WordGame.meaningChoice);
      await tester.pumpAndSettle();
      expect(picked.single!.questions, hasLength(5));
    });

    testWidgets('문제 수: 쓰는 게임에도 적용되고, 단어가 모자라면 있는 만큼만 낸다', (tester) async {
      final picked = await openPicker(tester, words: fifteen);
      await tap(tester, gear);
      await tap(tester, countChip(20));
      await tester.ensureVisible(
          find.byKey(ValueKey('word-game-${WordGame.typeSpelling.name}')));
      await tapGame(tester, WordGame.typeSpelling);
      await tester.pumpAndSettle();
      expect(picked.single!.typing, hasLength(15));
    });

    testWidgets('문제 수: 짝 맞추기는 여섯 짝 그대로다', (tester) async {
      final picked = await openPicker(tester, words: fifteen);
      await tap(tester, gear);
      await tap(tester, countChip(5));
      await tester.ensureVisible(
          find.byKey(ValueKey('word-game-${WordGame.matchCards.name}')));
      await tapGame(tester, WordGame.matchCards);
      await tester.pumpAndSettle();
      expect(picked.single!.cards, hasLength(12));
    });

    testWidgets('문제 수: 고른 것을 적어 두고 다음에도 쓴다', (tester) async {
      await openPicker(tester, words: fifteen);
      await tap(tester, gear);
      await tap(tester, countChip(5));
      await tester.pumpWidget(const SizedBox());

      final picked = await openPicker(tester, words: fifteen);
      await tapGame(tester, WordGame.listenChoice);
      await tester.pumpAndSettle();
      expect(picked.single!.questions, hasLength(5));
    });

    testWidgets('지금 단어에 없는 등급이 골라져 있어도 칩으로 보여 끌 수 있다', (tester) async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: const WordGameFilter(levels: {6}).encode(),
      });
      await openPicker(tester, reviews: reviews);
      expect((tester.widget(count) as Text).data, '0 / 10개');
      await tap(tester, gear);
      await tap(tester, levelChip(6));
      expect(count, findsNothing, reason: '조건이 풀렸다');
    });
  });

  // 알림은 목록 맨 아래에 붙어 있었다. 작은 폰에서 조건 칸을 펼치거나 글자를
  // 키우면 목록이 화면보다 길어져, 낼 것이 없는 게임을 눌러도 알림이 화면 밖에
  // 떠서 아무 일도 없는 것처럼 보였다(2026-12-11). 이제 목록 밖 아래에 붙박아
  // 둔다.
  group('낼 것이 없다는 알림은 목록이 길어도 화면 안에 뜬다', () {
    // 예문이 하나도 없어 예문 빈칸 채우기는 낼 것이 없다.
    final noExamples = [
      for (var i = 0; i < 10; i++) _word('w$i', 'word$i', '뜻$i'),
    ];
    final notice = find.byKey(const ValueKey('word-game-notice'));
    final cloze =
        find.byKey(ValueKey('word-game-${WordGame.clozeExample.name}'));

    Future<void> open(WidgetTester tester,
        {required Size size, double textScale = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openPicker(tester, words: noExamples);
    }

    Future<void> expectNoticeOnScreen(WidgetTester tester, Size size) async {
      await tester.ensureVisible(cloze);
      await tester.pumpAndSettle();
      await tester.tap(cloze);
      await tester.pump();
      final rect = tester.getRect(notice);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(size.height),
          reason: '알림 ${rect.top}~${rect.bottom}, 화면 ${size.height}');
      expect(tester.takeException(), isNull);
    }

    testWidgets('작은 폰에서 조건 칸을 펼친 채', (tester) async {
      const size = Size(375, 667);
      await open(tester, size: size);
      await tester.tap(find.byKey(const ValueKey('word-game-settings')));
      await tester.pumpAndSettle();
      await expectNoticeOnScreen(tester, size);
    });

    testWidgets('작은 폰에서 글자를 가장 크게', (tester) async {
      const size = Size(375, 667);
      await open(tester, size: size, textScale: 1.3);
      await expectNoticeOnScreen(tester, size);
    });

    testWidgets('큰 폰에서도 그대로 보인다', (tester) async {
      const size = Size(440, 956);
      await open(tester, size: size);
      await expectNoticeOnScreen(tester, size);
    });
  });
}
