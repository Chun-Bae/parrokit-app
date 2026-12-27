// 문장 상세 '단어 저장'의 낱말 나누기(손님 눈 목록 25 '처2', 12-25).
//
// 실행: flutter test test/core/content/sentence_words_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/sentence_words.dart';

void main() {
  for (final (text, words) in [
    (
      'I’m so happy 😀🎉 … “Really?” she said — it’s 5★!',
      ['I’m', 'so', 'happy', 'Really', 'she', 'said', 'it’s', '5']
    ),
    ('Wait—what?', ['Wait', 'what']),
    ('Well...I guess', ['Well', 'I', 'guess']),
    ('Hmm…okay', ['Hmm', 'okay']),
    ('Yes--no', ['Yes', 'no']),
    ('Tea and/or coffee', ['Tea', 'and', 'or', 'coffee']),
    ('We are open 24/7', ['We', 'are', 'open', '24/7']),
    ('so cute🐶love it', ['so', 'cute', 'love', 'it']),
    ('A well-known co-worker', ['A', 'well-known', 'co-worker']),
    ('It costs \$1,000 at 3:30', ['It', 'costs', '1,000', 'at', '3:30']),
    // 줄임말의 점은 남는다(목록 44 '오3', 12-27).
    ("It's 10:30 a.m.", ["It's", '10:30', 'a.m.']),
    ('In the U.S., e.g. L.A', ['In', 'the', 'U.S.', 'e.g.', 'L.A']),
    ('Dr. Kim is here.', ['Dr', 'Kim', 'is', 'here']),
    // 홑따옴표.
    ('‘Really?’ she said', ['Really', 'she', 'said']),
    ("'Hello there' he said", ['Hello', 'there', 'he', 'said']),
    ("The dogs' toys", ['The', "dogs'", 'toys']),
    ("I'm goin' home", ["I'm", "goin'", 'home']),
    ('No no NO', ['No']),
    ('Hello!', ['Hello']),
    ('Hello', <String>[]),
    ('😀🎉', <String>[]),
    ('', <String>[]),
  ]) {
    test(text, () => expect(sentenceWords(text), words));
  }

  test('열두 개까지만', () {
    expect(sentenceWords([for (var i = 0; i < 20; i++) 'w$i'].join(' ')),
        hasLength(12));
  });
}
