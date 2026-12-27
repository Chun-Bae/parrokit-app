// 뜻이 같은 단어를 여럿 모은 사람의 단어 게임(손님 눈 목록 25 '저2', 12-25).
//
// start를 '시작', begin을 '시작하다'로 모으면 서로의 뜻이 틀린 보기로 나왔다.
// 스펠링 쓰기에서는 '큰'을 보고 large('크다'로 모은 것)를 적으면 틀렸다고 하고
// 오늘 복습에까지 올렸다.
//
// 실행: flutter test test/core/content/word_game_same_meaning_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

MyWord _word(String word, String meaning, {List<String> synonyms = const []}) =>
    MyWord(
      id: word,
      language: '영어',
      word: word,
      meaning: meaning,
      example: 'I like the word $word a lot',
      exampleTranslation: '예문',
      synonyms: synonyms,
    );

/// 같은 말로 모은 단어들(한 줄이 한 묶음).
final _groups = [
  [_word('sofa', '소파'), _word('couch', '소파, 긴 의자'), _word('settee', '(긴) 소파')],
  [_word('begin', '시작하다'), _word('start', '시작'), _word('commence', '시작되다')],
  [_word('big', '큰'), _word('large', '크다')],
  [_word('reply', '대답하다'), _word('answer', '대답')],
  [_word('fix', '고치다'), _word('repair', '수리, 고치기')],
  [_word('jogging', '달리기'), _word('run', '달리다')],
];

void main() {
  test('맞는 답이 둘인 문제를 내지 않는다', () {
    final groupOf = <String, int>{
      for (final (i, group) in _groups.indexed)
        for (final one in group) ...{one.word: i, one.meaning: i},
    };
    final all = [..._groups.expand((group) => group)];
    for (var seed = 0; seed < 150; seed++) {
      final random = Random(seed);
      final words = ([...all]..shuffle(random)).take(8).toList();
      for (final q in [
        ...buildMeaningQuestions(words: words, random: random),
        ...buildListenQuestions(words: words, random: random),
        ...buildClozeQuestions(language: '영어', words: words, random: random),
      ]) {
        final right = [
          for (final choice in q.choices)
            if (groupOf[choice] == groupOf[q.wordId]) choice,
        ];
        expect(right, [q.answer], reason: '${q.wordId}: ${q.choices}');
      }
      final onBoard = [
        for (final card in buildMatchCards(words: words, random: random))
          if (card.isWord) groupOf[card.wordId],
      ];
      expect(onBoard.toSet(), hasLength(onBoard.length));
    }
  });

  group('스펠링 쓰기', () {
    WordTypingQuestion ask(String word, List<MyWord> words) =>
        buildSpellingQuestions(words: words, random: Random(1), count: 99)
            .firstWhere((q) => q.wordId == word);

    test('뜻이 같은 단어는 맞고, 끝만 다른 단어는 다른 단어라고 알린다', () {
      final all = [..._groups.expand((group) => group)];
      expect(ask('sofa', all).accepts('couch'), isTrue);
      for (final (asked, typed) in [
        ('big', 'large'),
        ('large', 'big'),
        ('begin', 'start'),
        ('start', 'begin'),
        ('start', 'commence'),
        ('answer', 'reply'),
        ('fix', 'repair'),
        ('run', 'jogging'),
        ('sofa', 'settee'),
      ]) {
        final question = ask(asked, all);
        expect(question.accepts(typed), isFalse, reason: '$asked · $typed');
        expect(question.isAlike(typed), isTrue, reason: '$asked · $typed');
      }
      expect(ask('big', all).isAlike('big'), isFalse, reason: '맞는 답이다');
      expect(ask('big', all).isAlike('begin'), isFalse);
      expect(ask('big', all).isAlike('huge'), isFalse, reason: '안 모은 단어');
    });

    test('유의어로 적어 둔 단어도 다른 단어라고 알린다', () {
      final words = [
        _word('buy', '사다', synonyms: ['purchase']),
        _word('acquire', '손에 넣다', synonyms: ['buy']),
      ];
      expect(ask('buy', words).isAlike('purchase'), isTrue);
      expect(ask('buy', words).isAlike('acquire'), isTrue);
      expect(ask('acquire', words).isAlike('buy'), isTrue);
    });

    test('꼴이 우연히 같은 말은 비슷하다고 하지 않는다', () {
      final words = [
        _word('buy', '사다'),
        _word('mountain', '산'),
        _word('limit', '제한'),
        _word('my', '제'),
        _word('drum', '북'),
        _word('North Korea', '북한'),
        _word('ruler', '자'),
        _word('sleep', '자다'),
        _word('happy', '행복한'),
        _word('happiness', '행복'),
      ];
      expect(ask('buy', words).isAlike('mountain'), isFalse);
      expect(ask('my', words).isAlike('limit'), isFalse);
      expect(ask('drum', words).isAlike('North Korea'), isFalse);
      expect(ask('ruler', words).isAlike('sleep'), isFalse);
      expect(ask('happiness', words).isAlike('happy'), isFalse,
          reason: '꾸미는 말과 이름을 가리는 문제다');
    });
  });
}
