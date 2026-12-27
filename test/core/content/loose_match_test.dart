// 자판이 덧붙인 것 때문에 같은 말을 다르게 보지 않는지(손님 눈 목록 27 '모2').
//
// 'qaapple'이 있는데 'Qaapple.'을 적으면 묻지도 않고 하나 더 담겼고, 담아 둔
// 'See you at noon'이 'see you at noon.'으로는 찾기에 안 나왔다. 아이폰 자판은
// 따옴표를 굽은 것(’)으로 적어서 don't·I'm이 든 문장도 안 나왔다.
//
// 실행: flutter test test/core/content/loose_match_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('단어에 딸려 온 부호를 뗀다', () {
    for (final (typed, want) in [
      ('Apple. ', 'Apple'),
      (' apple,', 'apple'),
      ('“apple,”', 'apple'),
      ("'give up.'", 'give up'),
      ('りんご。', 'りんご'),
      ('本。', '本'),
      ('「苹果」', '苹果'),
      ('at noon .', 'at noon'),
    ]) {
      expect(tidyTypedWord(typed), want, reason: typed);
    }
  });

  test('말의 일부인 부호는 둔다', () {
    for (final word in [
      'a.m.', 'U.S.', 'at 5 p.m.', 'etc.', 'Mr.', "What's up?", 'Cheers!', //
      'well...', 'C++', 'C#', "goin'", "'cause", 'A.', '.', '...', "don't",
    ]) {
      expect(tidyTypedWord(word), word);
    }
  });

  test('부호와 따옴표 모양이 달라도 같은 단어로 본다', () {
    expect(sameWordKey('Apple. '), sameWordKey('apple'));
    expect(sameWordKey('o’clock'), sameWordKey("o'clock"));
    expect(sameWordKey('give  up'), sameWordKey('Give up,'));
    expect(sameWordKey('C++'), isNot(sameWordKey('C')));
    expect(sameWordKey("we're"), isNot(sameWordKey('were')));
  });

  // 한글은 글자가 쌓이면서 만들어진다. '연습'을 치는 동안 '연ㅅ'에서 목록이
  // 사라졌다 돌아왔다(손님 눈 목록 39 '다3').
  group('치는 중인 한글', () {
    List<String> find(String query, List<String> texts) =>
        searchTyping(query, (has) => texts.where(has).toList(),
            isEmpty: (r) => r.isEmpty) ??
        const [];

    test('글자가 만들어지는 내내 찾는다', () {
      for (final (steps, want) in [
        (['ㅇ', '여', '연', '연ㅅ', '연스', '연습'], '연습용 뜻'),
        (['ㅇ', '여', '옇', '여해', '여행'], '가족 여행'),
        (['ㅅ', '사', '삭', '사고', '사과'], '사과'),
        (['ㄷ', '다', '달', '닭', '달가'], '달가운 손님'),
        (['이', '있', '이쓰'], '이쓰시개'),
        (['ㅇ', '으', '의'], '의자'),
        (['ㄱ', '구', '궈', '권', '권ㅌ', '권투'], '권투'),
        (['가', '갑', '값', '갑시', '갑시다'], '갑시다'),
      ]) {
        for (final step in steps) {
          expect(find(step, [want, 'apple']), [want], reason: step);
        }
      }
    });

    test('그대로 맞는 것이 있으면 그것만 보인다', () {
      expect(find('사', ['사과', '산']), ['사과']);
      expect(find('산', ['사나이', '산']), ['산']);
      // 앞 글자는 다 만들어졌으니 넓히지 않는다.
      expect(find('사ㄱ', ['산길', '사과']), ['사과']);
    });

    test('맞는 것이 없거나 한글로 끝나지 않으면 없다', () {
      expect(find('연ㅅ', ['연필']), isEmpty);
      expect(find('사ㅏ', ['사과']), isEmpty);
      expect(find('연습x', ['연습']), isEmpty);
      expect(find('  ', ['연습']), isEmpty);
      // 부호는 식으로 읽히지 않는다.
      expect(find('c++ㄱ', ['c++ 과제', 'cc 과제']), ['c++ 과제']);
    });

    test('보관함 검색도 치는 중에 목록이 비지 않는다', () {
      const data = LibrarySearchData(
          sentences: [], words: [], clips: [(1, '제주 여행')], segments: []);
      expect(searchLibrary('옇', data).clips.single.clipId, 1);
      expect(searchLibrary('옇', data, limit: 0).moreClips, isTrue);
    });
  });

  group('찾기', () {
    LibrarySearchResults find(String query, String text) => searchLibrary(
        query,
        LibrarySearchData(sentences: [
          DefaultConversationSentence(
              id: 's',
              language: '영어',
              text: text,
              translation: '',
              pronunciation: '',
              topic: '내 문장'),
        ], words: const [], clips: const [], segments: const []));

    test('부호와 따옴표 모양이 달라도 나온다', () {
      for (final (query, text) in [
        ('see you at noon.', 'See you at noon'),
        ('See you, at noon', 'See you at noon'),
        ('don’t', "I don't know."),
        ("I'm so", 'I’m so happy 😀'),
        ('dont', "I don't know."),
        ('wait what', 'Wait—what?'),
        ('?', 'Really?'),
        ('😀', 'I’m so happy 😀'),
      ]) {
        expect(find(query, text).sentences, hasLength(1), reason: query);
      }
    });

    test('다른 말이나 빈 말은 안 나온다', () {
      expect(find('?', 'Really.').sentences, isEmpty);
      expect(find('c++', 'I like cats.').sentences, isEmpty);
      expect(find('  ', 'Really?').isEmpty, isTrue);
    });
  });

  group('단어 담기', () {
    setUp(() {
      MyWordStore.cloud = null;
      SharedPreferences.setMockInitialValues({});
    });

    test('부호가 붙어 와도 떼고 담고, 이미 있으면 알려 준다', () async {
      expect(
          await MyWordStore.add('u',
              language: '영어', word: 'Apple. ', meaning: '사과'),
          WordAddResult.added);
      expect((await MyWordStore.load('u')).single.word, 'Apple');
      expect(await MyWordStore.findSame('u', language: '영어', word: 'apple,'),
          isNotNull);
      expect(await MyWordStore.add('u', language: '영어', word: '“apple”'),
          WordAddResult.duplicate);
    });

    test('예전에 부호째 담긴 단어도 뜻을 고칠 수 있다', () async {
      SharedPreferences.setMockInitialValues({
        'parrokit.my_words.v1.u': '[{"id":"a","language":"영어","word":"apple.",'
            '"meaning":"사과"},{"id":"b","language":"영어","word":"apple",'
            '"meaning":"사과"}]',
      });
      expect(
          await MyWordStore.saveEdits('u', 'a',
              word: 'apple.',
              language: '영어',
              meaning: '사과나무',
              pronunciation: '',
              synonyms: const [],
              examples: const []),
          WordEditResult.saved);
      expect(await MyWordStore.findSame('u', language: '영어', word: 'Apple'),
          isNotNull);
    });

    test('유의어도 부호를 떼고 담는다', () {
      expect(parseSynonymInput('big., “huge”'), ['big', 'huge']);
    });
  });

  test('같은 문장인지는 대소문자·따옴표·끝의 마침표를 안 본다', () {
    expect(sameSentenceKey('See you at noon.'),
        sameSentenceKey('see you  at noon'));
    expect(sameSentenceKey('I’m here'), sameSentenceKey("I'm here."));
    expect(sameSentenceKey('水をください。'), sameSentenceKey('水をください'));
    expect(sameSentenceKey('本当？'), sameSentenceKey('本当?'));
    expect(sameSentenceKey('Really?'), isNot(sameSentenceKey('Really!')));
    expect(sameSentenceKey('Really?'), isNot(sameSentenceKey('Really')));
    expect(sameSentenceKey('Wait...'), isNot(sameSentenceKey('Wait')));
  });

  test('악센트 없이 적어도 찾는다', () {
    expect(searchMatcher('cafe')!("Let's meet at the café."), isTrue);
    expect(searchMatcher('café')!('A new cafe'), isTrue);
    expect(searchMatcher('ni hao')!('nǐ hǎo'), isTrue);
    expect(searchMatcher('cafe')!('coffee'), isFalse);
    // 같은 단어로 치지는 않는다. resume(다시 하다)와 résumé(이력서)는 다르다.
    expect(sameWordKey('resume'), isNot(sameWordKey('résumé')));
  });
}
