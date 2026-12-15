// 이상한 글자가 든 단어로 모든 게임의 문제를 만들어 본다(2026-12-12).
//
// 단어·뜻·발음·유의어·예문은 쓰는 사람이 적는 글이다. 정규식에서 뜻이 있는
// 부호(`C++`, `[abc]`, `\d`), 그림 글자, 글자 뒤에 붙는 표, 폭이 없는 글자,
// 줄 바꿈, 아주 긴 글이 들어와도 문제를 만들다 죽으면 안 된다 - 게임을 누르는
// 순간 앱이 멈춘다. 처음 쟀을 때 죽는 곳은 없었다. 그대로 묶어 둔다.
//
// 실행: flutter test test/core/content/word_game_odd_text_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

final List<String> _odd = [
  // 정규식에서 뜻이 있는 부호.
  'C++', 'a+b', '?!', r'\d', '[abc]', '(', ')', '.*', '^', r'$', '|', '{2}',
  'a{2}', r'\', '/', '-', r'${x}', '%s', '<i>', '&amp;',
  // 빈칸 글과 띄어쓰기뿐인 글.
  '_____', '__', ' ', '\n', 'a\nb', '\t',
  // 그림 글자, 글자 뒤에 붙는 표, 폭이 없는 글자, 방향을 바꾸는 글자.
  '😀', '👨‍👩‍👧', '\u{1F1F0}\u{1F1F7}', 'e\u0301', '\u0301', '\u200b',
  String.fromCharCode(0x202e),
  'A\u0000B',
  // 대소문자를 바꾸면 길이가 달라지는 글자, 전각.
  'İstanbul', 'ß', 'ǅ', 'ﬁ', 'Ａ', '１',
  // 덧말·틀 표시의 조각.
  '~', '~ing', '(v.)', '()', '((', 'a (', ') a',
  // 일본어·중국어의 부호와 한 글자짜리 말.
  '…', '。', '、', 'ー', 'っ', 'ん', 'する', 'い', 'る', '々', '𠮷', 'ㅋㅋ',
  // 꼴이 바뀌는 일본어 끝 앞에 정규식 부호가 온 말(앞부분을 그대로 찾는다).
  'C++する', 'Ctrl+Cする', '(する', '[x]い', '.*る', '?く', r'\dる',
  // 따옴표.
  "'", '"', "''", '’', 'O’Brien', 'rock’n’roll',
  // 대문자·줄임말·숫자가 섞인 말.
  'I', 'i', "I'm", 'TV', 'iPhone', 'e.g.', 'a.m.', 'U.S.', 'Mr.', '3D', '100%',
  r'$5', '#1', '@home', 'a/b', 'a&b', 'x=y',
  // 앱이 받는 가장 긴 단어.
  'a' * 80,
];

String _pick(int i) => _odd[i % _odd.length];

List<MyWord> _words(String language) => [
      for (final (i, text) in _odd.indexed)
        MyWord(
          id: '$i',
          language: language,
          word: text,
          meaning: _pick(i * 7 + 3),
          pronunciation: _pick(i * 5 + 1),
          synonyms: [_pick(i * 3 + 2)],
          examples: [
            WordExample(
                text: '$text ${_pick(i + 1)} $text.',
                translation: _pick(i + 2)),
            WordExample(text: text),
            WordExample(text: '${_pick(i + 4)}$text${_pick(i + 9)}'),
            WordExample(
                text: 'Oh, ${text.toUpperCase()} and ${text.toLowerCase()}!'),
          ],
        ),
    ];

void _checkChoices(List<WordGameQuestion> questions, String why) {
  for (final q in questions) {
    expect(q.answerIndex, inInclusiveRange(0, q.choices.length - 1),
        reason: why);
    expect(q.choices.length, lessThanOrEqualTo(wordGameChoiceCount),
        reason: why);
  }
}

void main() {
  for (final language in ['영어', '일본어', '중국어']) {
    test('$language: 고르는 게임의 문제를 만들다 죽지 않는다', () {
      final words = _words(language);
      for (var seed = 0; seed < 3; seed++) {
        final cloze = buildClozeQuestions(
            words: words, language: language, random: Random(seed), count: 999);
        _checkChoices(cloze, '$language 빈칸 $seed');
        for (final q in cloze) {
          expect(q.prompt, contains(wordGameBlank));
        }
        _checkChoices(
            buildMeaningQuestions(
                words: words, random: Random(seed), count: 999),
            '$language 뜻 $seed');
        _checkChoices(
            buildListenQuestions(
                words: words, random: Random(seed), count: 999),
            '$language 듣기 $seed');
        _checkChoices(
            buildTrueFalseQuestions(
                words: words, random: Random(seed), count: 999),
            '$language OX $seed');
        final cards =
            buildMatchCards(words: words, random: Random(seed), pairs: 40);
        expect(cards.length.isEven, isTrue);
      }
    });

    test('$language: 쓰는 게임의 문제를 만들고 답을 매기다 죽지 않는다', () {
      final words = _words(language);
      final questions = [
        ...buildSpellingQuestions(words: words, random: Random(1), count: 999),
        ...buildMeaningTypingQuestions(
            words: words, random: Random(1), count: 999),
      ];
      expect(questions, isNotEmpty);
      for (final q in questions) {
        // 제 답은 늘 맞다.
        expect(q.accepts(q.answer), isTrue, reason: '[${q.answer}]');
        for (final typed in _odd) {
          q.accepts(typed);
          q.isClose(typed);
          missedAnswerLetters(typed, q.answer);
        }
        firstLetterHint(q.answer);
        firstLetterHintSpoken(q.answer);
        optionalAnswerLetters(q.answer);
      }
    });

    test('$language: 어떤 글에서 어떤 단어를 찾아도 죽지 않는다', () {
      for (final text in _odd) {
        for (final word in _odd) {
          final blanked =
              blankOutWord('x $text y $word z', word, language: language);
          // 띄어쓰기뿐인 단어는 찾지 않는다.
          if (word.trim().isEmpty) expect(blanked, isNull);
          meaningsNearlyOverlap(text, word);
        }
        wordMeaningKind(text);
        wordGameSpokenText(text);
        meaningRoots(text);
      }
    });
  }
}
