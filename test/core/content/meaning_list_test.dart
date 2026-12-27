import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';

MyWord _word(String word, String meaning) =>
    MyWord(id: word, word: word, language: '영어', meaning: meaning);

void main() {
  group('번호와 품사로 나눈 뜻', () {
    const cases = {
      // 번호
      '1. 떠나다 2. 출발하다': '떠나다, 출발하다',
      '1.떠나다 2.출발하다': '떠나다, 출발하다',
      '1) 떠나다 2) 출발하다': '떠나다, 출발하다',
      '(1) 떠나다 (2) 출발하다': '떠나다, 출발하다',
      '① 떠나다 ② 출발하다': '떠나다, 출발하다',
      '①떠나다②출발하다': '떠나다, 출발하다',
      '1. 떠나다, 2. 출발하다': '떠나다, 출발하다',
      '1. 떠나다, 가다 2. (시간이) 지나다': '떠나다, 가다, (시간이) 지나다',
      '1.떠나다2.출발하다': '떠나다, 출발하다',
      '1. 떠나다': '떠나다',
      // 품사
      'v. 떠나다 n. 휴가': '(v.) 떠나다, (n.) 휴가',
      'v. 떠나다, n. 휴가': '(v.) 떠나다, (n.) 휴가',
      'n. 사과': '(n.) 사과',
      '[동사] 떠나다 [명사] 휴가': '[동사] 떠나다, [명사] 휴가',
      '(동) 떠나다 (명) 휴가': '(동) 떠나다, (명) 휴가',
      '떠나다 (v), 휴가 (n)': '떠나다 (v), 휴가 (n)',
      // 품사와 번호
      '[동사] 1. 떠나다 2. 출발하다 [명사] 1. 휴가': '[동사] 떠나다, 출발하다, [명사] 휴가',
      '동사 1. 떠나다 2. 출발하다 명사 1. 휴가': '(동사) 떠나다, 출발하다, (명사) 휴가',
      'v. 1. 떠나다 2. 출발하다': '(v.) 떠나다, 출발하다',
    };
    for (final MapEntry(key: written, value: tidy) in cases.entries) {
      test(written, () {
        expect(tidyMeaningList(written), tidy);
        expect(tidyMeaningList(tidy), tidy, reason: '두 번 다듬어도 같다');
      });
    }

    test('번호나 품사가 아닌 것은 그대로 둔다', () {
      for (final meaning in [
        '',
        '떠나다',
        '가다, 떠나다 / (시간이) 지나다',
        '3.5배',
        '오전 9. 시작',
        '제2. 외국어',
        '(시제 1) 지나다',
        '1월',
        '100점',
        '10~20분',
        'TV',
        'A.M. 오전',
        '(값이) 비싼',
        '명사',
        '(감) 잡다',
        '카페(café)',
        'U.S. 달러',
      ]) {
        expect(tidyMeaningList(meaning), meaning);
      }
    });

    test('가운뎃점은 자판마다 글자가 달라도 나눈다', () {
      for (final dot in ['·', 'ㆍ', '•', '‧', '|', '\n']) {
        expect(meaningParts('떠나다$dot출발하다'), {'떠나다', '출발하다'},
            reason: 'U+${dot.codeUnitAt(0).toRadixString(16)}');
      }
    });
  });

  group('뜻 쓰기', () {
    WordTypingQuestion asked(String meaning) =>
        buildMeaningTypingQuestions(words: [_word('leave', meaning)]).single;

    test('번호로 나눈 뜻도 하나만 적으면 맞다', () {
      for (final meaning in [
        '1. 떠나다 2. 출발하다',
        '(1) 떠나다 (2) 출발하다',
        '① 떠나다 ② 출발하다',
        'v. 떠나다 n. 휴가',
        '[동사] 떠나다 [명사] 휴가',
        '떠나다ㆍ출발하다',
        '떠나다|출발하다',
      ]) {
        final question = asked(meaning);
        expect(question.accepts('떠나다'), isTrue, reason: meaning);
        expect(question.accepts('가다'), isFalse, reason: meaning);
        expect(question.accepts('1'), isFalse, reason: meaning);
        expect(firstLetterHint(question.answer), startsWith('떠··'),
            reason: meaning);
      }
    });

    test('여러 뜻 가운데 몇 개를 쉼표 없이 띄어 적어도 맞다', () {
      final question = asked('가다, 떠나다, 출발하다');
      expect(question.accepts('가다 떠나다'), isTrue);
      expect(question.accepts('출발하다 가다'), isTrue);
      expect(question.accepts('가다 가다'), isFalse);
      expect(question.accepts('가다 오다'), isFalse);
    });

    test('덧말이 붙은 낱뜻도 글자 하나가 틀리면 거의 맞았다고 하고 짚는다', () {
      final question = asked('가다, (시간, 세월이) 지나가다');
      expect(question.accepts('지나가다'), isTrue);
      expect(question.isClose('지나거다'), isTrue);
      final answer = question.answer.runes.toList();
      expect([
        for (final at in question.missedLetters('지나거다'))
          String.fromCharCode(answer[at])
      ], [
        '가'
      ]);
      expect(answer.indexOf('가'.runes.single), 0);
      expect(question.missedLetters('지나거다').single, greaterThan(5));
    });
  });

  test('번호로 나눈 뜻이 겹치는 단어는 틀린 보기로 안 나온다', () {
    final words = [
      _word('leave', '1. 떠나다 2. 남기다'),
      _word('depart', '떠나다'),
      _word('apple', '사과'),
      _word('water', '물'),
      _word('house', '집'),
      _word('school', '학교'),
    ];
    for (var seed = 0; seed < 40; seed++) {
      for (final question
          in buildMeaningQuestions(words: words, random: Random(seed))) {
        if (question.wordId == 'leave') {
          expect(question.choices, isNot(contains('떠나다')));
        }
        if (question.wordId == 'depart') {
          expect(question.choices, isNot(contains('1. 떠나다 2. 남기다')));
        }
      }
    }
  });

  group('여러 줄로 붙여 넣은 뜻', () {
    test('쉼표로 잇는다', () {
      const cases = {
        '떠나다\n출발하다': '떠나다, 출발하다',
        '1. 떠나다\r\n2. 출발하다\n': '1. 떠나다, 2. 출발하다',
        '떠나다,\n출발하다': '떠나다, 출발하다',
        '[동사]\n1. 떠나다\n2. 출발하다': '[동사] 1. 떠나다, 2. 출발하다',
        '동사\n떠나다': '(동사) 떠나다',
        '동사\n1. 떠나다\n명사\n1. 휴가': '(동사) 1. 떠나다, (명사) 1. 휴가',
        '명사\n': '명사',
        '\n떠나다\n\n출발하다\n': '떠나다, 출발하다',
        '떠나다 ': '떠나다 ',
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(joinPastedMeanings(key), value);
      }
    });

    test('칸에 붙여 넣으면 커서가 끝에 있다', () {
      const text = '떠나다\n출발하다';
      final out = const PastedLineJoiner(join: joinPastedMeanings)
          .formatEditUpdate(
              TextEditingValue.empty,
              const TextEditingValue(
                  text: text,
                  selection: TextSelection.collapsed(offset: text.length)));
      expect(out.text, '떠나다, 출발하다');
      expect(out.selection.extentOffset, out.text.length);
    });
  });
}
