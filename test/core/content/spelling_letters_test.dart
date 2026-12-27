// 스펠링 쓰기에서 눌러 적는 글자(손님 눈 목록 45 '구3', 12-27).
//
// 실행: flutter test test/core/content/spelling_letters_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

void main() {
  test('답의 글자는 다 있고, 다른 글자가 넷 넘게 섞인다', () {
    const others = ['駅', '飲む', '電車', '友達', '映画', '食べる', 'LINE', '学校'];
    for (var seed = 0; seed < 30; seed++) {
      for (final answer in ['食べる', '駅', 'ありがとうございます', 'Tシャツ']) {
        final letters = spellingLetters(answer, others, Random(seed));
        expect(letters, containsAll(answer.split('')));
        expect(letters.toSet(), hasLength(letters.length));
        expect(letters.length, greaterThanOrEqualTo(8));
        expect(letters.length,
            greaterThanOrEqualTo(answer.split('').toSet().length + 4));
      }
    }
  });

  test('단어가 하나뿐이어도 채우고, 부호와 빈칸은 글자가 아니다', () {
    expect(spellingLetters('駅', ['駅'], Random(1)), hasLength(8));
    final letters = spellingLetters('「我 们」。', const [], Random(1));
    expect(letters, containsAll(['我', '们']));
    expect(letters, isNot(contains('「')));
    expect(letters, isNot(contains(' ')));
  });

  test('영문 자판으로 적을 수 있으면 없다', () {
    expect(spellingLetters('café', ['駅'], Random(1)), isEmpty);
    MyWord word(String id, String language, String text) =>
        MyWord(id: id, language: language, word: text, meaning: '뜻 $id');
    final questions = buildSpellingQuestions(words: [
      word('a', '영어', 'schedule'),
      word('b', '일본어', '電車'),
    ]);
    expect({for (final q in questions) q.wordId: q.letters.isEmpty},
        {'a': true, 'b': false});
  });
}
