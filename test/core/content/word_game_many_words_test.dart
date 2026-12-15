import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

/// 뜻을 몇 번 읽었는지 세는 단어.
class _CountingWord extends MyWord {
  _CountingWord(
    this.reads, {
    required super.id,
    required super.word,
    required super.meaning,
    super.example,
  }) : super(language: '영어');

  /// 한 칸짜리 셈(단어들이 같이 쓴다).
  final List<int> reads;

  @override
  String get meaning {
    reads[0]++;
    return super.meaning;
  }
}

const _texts = [
  'run', 'Run', 'running', 'bank', 'bank', 'shore', 'give up', 'brittle',
  'fragile', ' huge ', 'big', 'large', '', ' ', '走る', '银行', //
];
const _meanings = [
  '달리다', '달리다, 뛰다', '뛰다', '은행', '둑', '둑, 제방', '깨지기 쉬운',
  '잘 부러지는, 깨지기 쉬운', '깨지기쉬운', '큰', '큰, 거대한', '큰 / 거대한',
  '큰; 넓은', 'Fragile', 'fragile · weak', '달리다、뛰다', '은행；둑', '',
  '  ', '!!', ', ', '긴장한', '긴장', //
];

void main() {
  group('스펠링 쓰기: 단어가 많을 때', () {
    // 문제마다 모은 단어 전체의 뜻을 다시 나누면, 단어 2000개에서 게임을
    // 누르고 0.5초 넘게 멈춘다(2026-12-11에 잼). 시간은 기계마다 달라서,
    // 뜻을 읽는 횟수로 묶는다.
    int readsFor(int count) {
      final reads = [0];
      final words = [
        for (var i = 0; i < 300; i++)
          _CountingWord(reads,
              id: 'w$i', word: 'word$i', meaning: '뜻 $i, 같은 뜻 ${i % 20}'),
      ];
      final questions =
          buildSpellingQuestions(words: words, random: Random(1), count: count);
      expect(questions, hasLength(count));
      // 같이 받는 답이 실제로 나오는 묶음이어야 잰 것에 뜻이 있다.
      expect(questions.every((q) => q.alsoAccepted.length == 14), isTrue);
      return reads[0];
    }

    test('문제를 스무 개 더 내도, 뜻을 읽는 횟수가 단어 수만큼도 늘지 않는다', () {
      expect(readsFor(25) - readsFor(5), lessThan(300));
    });

    test('낼 문제가 없으면 모은 단어의 뜻을 나누지 않는다', () {
      final reads = [0];
      final pool = [
        for (var i = 0; i < 50; i++)
          _CountingWord(reads, id: 'p$i', word: 'word$i', meaning: '뜻 $i'),
      ];
      expect(buildSpellingQuestions(words: const [], pool: pool), isEmpty);
      expect(reads[0], 0);
    });
  });

  group('예문 빈칸 채우기: 단어가 많을 때', () {
    // 틀린 보기에서 뜻이 겹치는 단어를 빼려고 모은 단어의 뜻을 본다. 문제마다
    // 다시 나누면 스펠링 쓰기 때처럼 느려진다.
    int readsFor(int count) {
      final reads = [0];
      final words = [
        for (var i = 0; i < 300; i++)
          _CountingWord(reads,
              id: 'w$i',
              word: 'word$i',
              meaning: '뜻 $i, 같은 뜻 ${i % 20}',
              example: 'I like word$i here.'),
      ];
      final questions = buildClozeQuestions(
          words: words, language: '영어', random: Random(1), count: count);
      expect(questions, hasLength(count));
      return reads[0];
    }

    test('문제를 스무 개 더 내도, 뜻을 읽는 횟수가 단어 수만큼도 늘지 않는다', () {
      expect(readsFor(25) - readsFor(5), lessThan(300));
    });

    test('낼 문제가 없으면 모은 단어의 뜻을 나누지 않는다', () {
      final reads = [0];
      final words = [
        for (var i = 0; i < 50; i++)
          _CountingWord(reads,
              id: 'p$i', word: 'word$i', meaning: '뜻 $i', example: '예문 없음'),
      ];
      expect(
          buildClozeQuestions(words: words, language: '영어', random: Random(1)),
          isEmpty);
      expect(reads[0], 0);
    });
  });

  test('스펠링 쓰기: 같이 받는 답은 뜻이 겹치는 다른 단어 전부다 — 차례도, 겹친 글도 그대로', () {
    for (var seed = 0; seed < 400; seed++) {
      final rng = Random(seed);
      final words = [
        for (var i = 0; i < 2 + rng.nextInt(30); i++)
          MyWord(
              id: 'w$i',
              language: '영어',
              word: _texts[rng.nextInt(_texts.length)],
              meaning: _meanings[rng.nextInt(_meanings.length)]),
      ];
      final pool = rng.nextBool()
          ? null
          : [
              ...words,
              for (var i = 0; i < rng.nextInt(5); i++)
                MyWord(
                    id: 'x$i',
                    language: '영어',
                    word: 'extra$i',
                    meaning: _meanings[rng.nextInt(_meanings.length)]),
            ];
      for (final q in buildSpellingQuestions(
          words: words, pool: pool, random: Random(seed), count: 30)) {
        final word = words.firstWhere((w) => w.id == q.wordId);
        expect(
          q.alsoAccepted,
          [
            for (final other in pool ?? words)
              if (other.id != word.id &&
                  other.word.trim().isNotEmpty &&
                  meaningsOverlap(word.meaning, other.meaning))
                other.word.trim(),
          ],
          reason: '씨앗 $seed, ${word.word}(${word.meaning})',
        );
      }
    }
  });

  // 보기에는 단어를 뺀 뜻을 보인다(wordGameShownMeaning). 보기를 고를 때 모은
  // 단어 전체의 그 뜻을 보는데, 문제마다 단어마다 무늬를 만들어 찾아 단어
  // 8000개에서 뜻 고르기 한 판이 1분 걸렸다(2026-12-13에 쟀다).
  group('뜻 고르기·듣고 고르기: 단어가 많을 때', () {
    int readsFor(int count, {bool listen = false}) {
      final reads = [0];
      final words = [
        for (var i = 0; i < 1000; i++)
          _CountingWord(reads,
              id: 'w$i', word: 'word$i', meaning: '뜻 $i (thing $i)'),
      ];
      final questions = listen
          ? buildListenQuestions(words: words, random: Random(1), count: count)
          : buildMeaningQuestions(
              words: words, random: Random(1), count: count);
      expect(questions, hasLength(count));
      return reads[0];
    }

    // 문제마다 보기 몇 개의 뜻은 읽는다(스무 문제에 400쯤). 문제마다 모은 단어
    // 전체의 뜻을 다시 보면 2만이다.
    test('문제를 스무 개 더 내도, 뜻을 읽는 횟수가 단어 수만큼도 늘지 않는다', () {
      expect(readsFor(25) - readsFor(5), lessThan(1000));
      expect(readsFor(25, listen: true) - readsFor(5, listen: true),
          lessThan(1000));
    });

    test('단어 8000개로 한 판을 만드는 데 오래 걸리지 않는다', () {
      // 기계마다 달라 넉넉히 잡는다(2026-12-13 개발 맥에서 0.15초, 고치기 전
      // 57초).
      for (final meaning in ['뜻이에요', '뜻 (thing)']) {
        final words = [
          for (var i = 0; i < 8000; i++)
            MyWord(
                id: 'w$i',
                language: '영어',
                word: 'word$i',
                meaning: '$meaning$i'),
        ];
        final watch = Stopwatch()..start();
        expect(buildMeaningQuestions(words: words, random: Random(1)),
            hasLength(wordGameQuestionCount));
        expect(watch.elapsed, lessThan(const Duration(seconds: 3)),
            reason: meaning);
      }
    });
  });

  // OX 퀴즈는 틀린 짝에 붙일 뜻을 고를 때 모은 단어 전체를 차례 매긴다(한 판에
  // 쓴 뜻을 피하려고, 2026-12-13). 보이는 뜻을 단어마다 한 번만 만들어야 한다 -
  // 문제마다 다시 만들면 8000개에서 세 배에서 다섯 배 느리다.
  test('OX 퀴즈: 문제를 더 내도 뜻을 읽는 횟수가 단어 수만큼도 늘지 않는다', () {
    int readsFor(int count) {
      final reads = [0];
      final words = [
        for (var i = 0; i < 1000; i++)
          _CountingWord(reads,
              id: 'w$i', word: 'word$i', meaning: '뜻 $i (thing $i)'),
      ];
      // 틀린 짝이 늘 나오게 여러 씨앗을 더한다.
      for (var seed = 0; seed < 3; seed++) {
        expect(
            buildTrueFalseQuestions(
                words: words, random: Random(seed), count: count),
            hasLength(count));
      }
      return reads[0];
    }

    expect(readsFor(25) - readsFor(5), lessThan(3000));
  });

  // OX 퀴즈는 틀린 짝에 붙일 뜻을 찾을 때까지 모은 단어를 하나씩 본다. 뜻이
  // 겹치는 단어가 많으면 수천 개를 보는데, 그때마다 '뜻에 서로를 적었는지'를
  // 무늬로 찾아 단어 8000개에서 한 판이 5초 걸렸다(2026-12-13에 쟀다).
  test('OX 퀴즈: 뜻이 겹치는 단어가 많아도 오래 걸리지 않는다', () {
    final pool = [
      for (var i = 0; i < 8000; i++)
        MyWord(
            id: 'w$i',
            language: '영어',
            word: 'word$i',
            meaning: '뜻이에요${'가나다'[i % 3]}'),
    ];
    final watch = Stopwatch()..start();
    final questions = buildTrueFalseQuestions(
        words: pool.take(20).toList(), pool: pool, random: Random(1));
    expect(questions, hasLength(wordGameQuestionCount));
    // 기계마다 달라 넉넉히 잡는다(개발 맥에서 고치기 전 5초).
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
