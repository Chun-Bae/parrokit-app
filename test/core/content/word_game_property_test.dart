// 아무 단어 묶음으로 문제를 만들어도 지켜져야 하는 것들(2026-12-11).
//
// 문제를 만드는 코드의 테스트는 내가 떠올린 단어 묶음만 본다. 여기서는 일부러
// 겹치게 만든 작은 낱말·뜻 주머니에서 단어 묶음을 수백 가지 뽑아, 어떤 묶음에서도
// 문제가 말이 되는지 본다: 정답이 보기에 한 번만 있고, 보기끼리 겹치지 않고,
// **틀린 보기가 사실은 맞는 답이 아니다**.
//
// 실행: flutter test test/core/content/word_game_property_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

// 일부러 겹친다: 대소문자만 다른 글, 같은 글을 두 번, 낱뜻이 겹치는 뜻, 빈 뜻.
const _texts = [
  'run',
  'Run',
  'running',
  'go',
  'went',
  'buy',
  'bank',
  'bank',
  'shore',
  'give up',
  'trend',
  'nervous',
  'schedule',
  'brittle',
  'fragile',
  ' huge ',
  'big',
  'large',
  'word',
  'does',
];
const _meanings = [
  '달리다',
  '달리다, 뛰다',
  '뛰다',
  '가다',
  '사다',
  '은행',
  '둑',
  '둑, 제방',
  '포기하다',
  '경향',
  '긴장한',
  '일정',
  '깨지기 쉬운',
  '잘 부러지는, 깨지기 쉬운',
  '거대한',
  '큰',
  '큰, 거대한',
  '단어',
  '하다',
  // 끝만 다른 뜻: 틀린 보기·틀린 짝·한 판의 카드로 같이 나오면 안 된다.
  '크다',
  // 덧말·틀 표시만 다른 뜻도 그렇다.
  '(크기가) 큰',
  '~을 달리다',
  '달리다 (run)',
  '달리는',
  '거대하다',
  '',
  '  ',
  '!!',
];

List<MyWord> _randomWords(Random rng) {
  final n = 2 + rng.nextInt(14);
  return [
    for (var i = 0; i < n; i++)
      () {
        final text = _texts[rng.nextInt(_texts.length)];
        final other = _texts[rng.nextInt(_texts.length)].trim();
        return MyWord(
          id: 'w$i',
          language: '영어',
          word: text,
          meaning: _meanings[rng.nextInt(_meanings.length)],
          example: switch (rng.nextInt(4)) {
            0 => '',
            1 => 'I like the ${text.trim()} here.',
            2 => 'We ${text.trim()} and then $other again.',
            _ => 'Nothing to see.',
          },
        );
      }(),
  ];
}

String _norm(String s) => s.trim().toLowerCase();

void main() {
  const runs = 400;

  /// [word]와 글이 같은 단어들(자기 포함)의 뜻. 같은 글을 뜻만 달리 여러 번
  /// 모았으면 그 뜻들은 모두 그 글의 맞는 뜻이다.
  List<String> meaningsOfSameText(List<MyWord> words, MyWord word) => [
        for (final w in words)
          if (_norm(w.word) == _norm(word.word)) w.meaning,
      ];

  void checkChoices(WordGameQuestion q, String why) {
    expect(q.choices.length, inInclusiveRange(2, wordGameChoiceCount),
        reason: why);
    expect(q.answerIndex, inInclusiveRange(0, q.choices.length - 1),
        reason: why);
    final lowered = [for (final c in q.choices) _norm(c)];
    expect(lowered.toSet().length, lowered.length, reason: '$why: 보기가 겹친다');
    for (final c in q.choices) {
      expect(c.trim(), isNotEmpty, reason: '$why: 빈 보기');
    }
  }

  test('뜻 고르기·듣고 고르기: 틀린 보기가 그 단어의 맞는 뜻이 아니다', () {
    for (var seed = 0; seed < runs; seed++) {
      final words = _randomWords(Random(seed));
      for (final build in [buildMeaningQuestions, buildListenQuestions]) {
        final questions = build(words: words, random: Random(seed));
        expect({for (final q in questions) q.wordId}.length, questions.length,
            reason: '씨앗 $seed: 한 단어를 두 번 냈다');
        for (final q in questions) {
          final word = words.firstWhere((w) => w.id == q.wordId);
          final why = '씨앗 $seed, ${word.word}(${word.meaning}) → ${q.choices}';
          checkChoices(q, why);
          // 보기에는 단어를 뺀 뜻을 보인다(2026-12-13).
          expect(q.answer, wordGameShownMeaning(word), reason: why);
          for (final choice in q.choices) {
            for (final w
                in words.where((w) => wordGameShownMeaning(w) == choice)) {
              if (wordGameShownMeaning(w) == w.meaning.trim()) continue;
              expect(blankOutWord(choice, w.word, language: '영어'), isNull,
                  reason: "$why: 보기 '$choice'에 그 단어 '${w.word}'가 보인다");
            }
          }
          final right = meaningsOfSameText(words, word);
          for (final (i, choice) in q.choices.indexed) {
            if (i == q.answerIndex) continue;
            for (final m in right) {
              expect(meaningsNearlyOverlap(m, choice), isFalse,
                  reason: "$why: 틀린 보기 '$choice'가 맞는 뜻 '$m'과 겹친다");
            }
          }
          // 틀린 보기끼리도 겹치지 않는다(둘 다 지워 버릴 수 있는 보기가 된다).
          final wrong = [
            for (final (i, choice) in q.choices.indexed)
              if (i != q.answerIndex) choice,
          ];
          for (var a = 0; a < wrong.length; a++) {
            for (var b = a + 1; b < wrong.length; b++) {
              expect(meaningsNearlyOverlap(wrong[a], wrong[b]), isFalse,
                  reason: "$why: 틀린 보기 '${wrong[a]}'와 '${wrong[b]}'가 겹친다");
            }
          }
        }
      }
    }
  });

  test('예문 빈칸 채우기: 틀린 보기는 그 빈칸에 들어맞지 않는다', () {
    for (var seed = 0; seed < runs; seed++) {
      final words = _randomWords(Random(seed));
      final questions = buildClozeQuestions(
          words: words, language: '영어', random: Random(seed));
      for (final q in questions) {
        final word = words.firstWhere((w) => w.id == q.wordId);
        final why = '씨앗 $seed, ${word.word} / ${q.reveal} → ${q.choices}';
        checkChoices(q, why);
        // 보기의 첫 글자는 빈칸 자리의 대소문자를 따를 수 있다(Run으로 모았는데
        // 예문에 run도 있으면 run으로 보인다).
        expect(q.answer.toLowerCase(), word.word.trim().toLowerCase(),
            reason: why);
        expect(q.prompt, contains(wordGameBlank), reason: why);
        // 예문에서 그 단어를 찾을 수 있고, 문제 글에는 남은 꼴이 없다(한
        // 예문에 꼴만 달리 두 번 든 것도 모두 비운다 - 2026-12-13).
        expect(blankOutWord(q.reveal, word.word, language: '영어'), isNotNull,
            reason: why);
        expect(blankOutWord(q.prompt, word.word, language: '영어'), isNull,
            reason: why);
        expect(q.prompt, isNot(contains('$wordGameBlank $wordGameBlank')),
            reason: why);
        for (final (i, choice) in q.choices.indexed) {
          if (i == q.answerIndex) continue;
          expect(blankOutWord(q.reveal, choice, language: '영어'), isNull,
              reason: "$why: 틀린 보기 '$choice'도 이 예문에 들어 있다");
          // 그 글로 모은 단어 가운데 정답과 뜻이 겹치는 것이 없어야 한다
          // (뜻이 같으면 그 빈칸에 들어가도 말이 된다).
          for (final other
              in words.where((w) => _norm(w.word) == _norm(choice))) {
            for (final m in meaningsOfSameText(words, word)) {
              expect(meaningsNearlyOverlap(m, other.meaning), isFalse,
                  reason: "$why: 틀린 보기 '$choice'(${other.meaning})가 "
                      "정답의 뜻 '$m'과 겹친다");
            }
          }
        }
      }
    }
  });

  test('OX 퀴즈: 틀린 짝으로 보인 뜻이 그 단어의 맞는 뜻이 아니다', () {
    for (var seed = 0; seed < runs; seed++) {
      final words = _randomWords(Random(seed));
      final questions =
          buildTrueFalseQuestions(words: words, random: Random(seed));
      for (final q in questions) {
        final word = words.firstWhere((w) => w.id == q.wordId);
        final lines = q.prompt.split('\n');
        final why = '씨앗 $seed, ${word.word}(${word.meaning}) → ${q.prompt}';
        expect(q.choices, wordGameTrueFalseChoices, reason: why);
        expect(lines.first, word.word.trim(), reason: why);
        final shown = lines.sublist(1).join('\n');
        expect(shown.trim(), isNotEmpty, reason: '$why: 빈 뜻을 보였다');
        if (q.answerIndex == 0) {
          expect(shown, wordGameShownMeaning(word), reason: why);
        } else {
          for (final m in meaningsOfSameText(words, word)) {
            expect(meaningsNearlyOverlap(m, shown), isFalse,
                reason: "$why: 틀린 짝이라던 뜻이 맞는 뜻 '$m'과 겹친다");
          }
        }
      }
    }
  });

  test('쓰기 게임: 제 정답을 받고, 같이 받는 답은 정말 맞는 답이다', () {
    for (var seed = 0; seed < runs; seed++) {
      final words = _randomWords(Random(seed));
      for (final q
          in buildSpellingQuestions(words: words, random: Random(seed))) {
        final word = words.firstWhere((w) => w.id == q.wordId);
        final why =
            '씨앗 $seed, 스펠링 ${word.meaning} → ${q.answer} ${q.alsoAccepted}';
        expect(q.answer.trim(), isNotEmpty, reason: why);
        expect(q.accepts(q.answer), isTrue, reason: why);
        for (final other in q.alsoAccepted) {
          expect(other.trim(), isNotEmpty, reason: why);
          // 그 글의 단어 가운데 뜻이 겹치는 것이 있어야 한다.
          expect(
              words.any((w) =>
                  _norm(w.word) == _norm(other) &&
                  meaningsOverlap(w.meaning, word.meaning)),
              isTrue,
              reason: "$why: '$other'는 이 뜻의 단어가 아니다");
        }
      }
      for (final q
          in buildMeaningTypingQuestions(words: words, random: Random(seed))) {
        final word = words.firstWhere((w) => w.id == q.wordId);
        final why =
            '씨앗 $seed, 뜻 쓰기 ${word.word} → ${q.answer} ${q.alsoAccepted}';
        expect(q.answer.trim(), isNotEmpty, reason: why);
        expect(q.accepts(q.answer), isTrue, reason: why);
        for (final other in q.alsoAccepted) {
          expect(other.trim(), isNotEmpty, reason: why);
          expect(
              words.any((w) =>
                  _norm(w.word) == _norm(word.word) &&
                  w.meaning.trim() == other),
              isTrue,
              reason: "$why: '$other'는 이 단어의 뜻이 아니다");
        }
      }
    }
  });

  test('카드 짝 맞추기: 한 단어에 카드 둘이고, 겹치는 글이 없다', () {
    for (var seed = 0; seed < runs; seed++) {
      final words = _randomWords(Random(seed));
      final cards = buildMatchCards(words: words, random: Random(seed));
      final why = '씨앗 $seed → ${[for (final c in cards) c.text]}';
      if (cards.isEmpty) continue;
      expect(cards.length.isEven, isTrue, reason: why);
      expect(cards.length, inInclusiveRange(4, wordMatchPairCount * 2),
          reason: why);
      final ids = {for (final c in cards) c.wordId};
      for (final id in ids) {
        final mine = cards.where((c) => c.wordId == id).toList();
        expect(mine.length, 2, reason: why);
        expect(mine.where((c) => c.isWord).length, 1, reason: why);
        expect(wordMatchCardsPair(mine[0], mine[1]), isTrue, reason: why);
      }
      final wordTexts = [
        for (final c in cards)
          if (c.isWord) _norm(c.text),
      ];
      expect(wordTexts.toSet().length, wordTexts.length,
          reason: '$why: 같은 글의 단어 카드가 둘이다');
      final meaningCards = [
        for (final c in cards)
          if (!c.isWord) c,
      ];
      for (final a in meaningCards) {
        expect(a.text.trim(), isNotEmpty, reason: why);
        for (final b in meaningCards) {
          if (identical(a, b)) continue;
          expect(meaningsNearlyOverlap(a.text, b.text), isFalse,
              reason: "$why: 뜻 카드 '${a.text}'와 '${b.text}'가 겹친다");
        }
      }
    }
  });
}
