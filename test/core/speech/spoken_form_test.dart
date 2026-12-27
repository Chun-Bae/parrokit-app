// 바르게 말했는데 폰이 다르게 적어 떨어지던 것(손님 눈 목록 41 '파3', 12-27).
//
// 'seven thirty'를 '7:30'으로 적으면 48점, '她很好'를 '他很好'로 적으면 67점이라
// 통과선(80점)에 못 미쳤다.
//
// 실행: flutter test test/core/speech/spoken_form_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/hant_hans.dart';
import 'package:parrokit/core/speech/japanese_reading.dart';
import 'package:parrokit/core/speech/speech_match.dart';
import 'package:parrokit/core/speech/spoken_form.dart';

String _spoken(String text, String language) =>
    spokenPieces(text, language: language).map((one) => one.letters).join();

void main() {
  const same = {
    'en_US': [
      ("Let's meet at seven thirty.", "let's meet at 7:30"),
      ('See you at 7:30.', 'see you at seven thirty'),
      ("It's five o'clock.", "it's 5:00"),
      ('The meeting is at 3.', 'the meeting is at three'),
      ('It costs twenty dollars.', r'it costs $20'),
      ('I have two brothers.', 'I have 2 brothers'),
      ("She's twenty-one years old.", "she's 21 years old"),
      ('One hundred and five people came.', '100 and 5 people came'),
      ('Fifty percent of them left.', '50% of them left'),
      ('My birthday is May third.', 'my birthday is May 3rd'),
      ("It's the twentieth floor.", "it's the 20th floor"),
      ("I'm gonna go.", "I'm going to go"),
      ('Okay, let me check.', 'ok let me check'),
      ('Mr. Kim is here.', 'mister Kim is here'),
      // 숫자·돈·줄임말이 든 문장(손님 눈 목록 44 '오3', 12-27).
      (r"That's $3.50.", "that's three fifty"),
      (r"That's $3.50.", "that's three dollars fifty"),
      (r"That's $3.50.", "that's 3:50"),
      (r"That's $3.50.", r"that's $350"),
      ("It's three fifty.", r"it's $3.50"),
      ("It's three dollars and fifty cents.", r"it's $3.50"),
      ("It's 99 cents.", r"it's $0.99"),
      ("It's €15.", "it's 15 euros"),
      ("It's 15 pounds.", "it's £15"),
      ('Five million dollars', r'$5 million'),
      (r'It was $1.5 million.', 'it was one point five million dollars'),
      (r'I paid $1,250.', 'I paid twelve fifty'),
      (r'It costs $100.', 'it costs a hundred dollars'),
      ('I was born in 1999.', 'I was born in nineteen ninety nine'),
      ('I was born in nineteen ninety nine.', 'I was born in 1999'),
      ('See you in 2026.', 'see you in twenty twenty six'),
      ('See you in 2026.', 'see you in two thousand twenty six'),
      ('Back in the 1990s', 'back in the nineteen nineties'),
      ("He's in his 20s.", "he's in his twenties"),
      ('We have 1,200 people.', 'we have twelve hundred people'),
      ('Room 305, please.', 'room three oh five please'),
      ('Room 305, please.', 'room three hundred and five please'),
      ('Call me at 010-1234-5678.', 'call me at 01012345678'),
      (
        'Call me at 010-1234-5678.',
        'call me at oh one oh one two three four five six seven eight'
      ),
      ('My number is 555-1234, okay?', 'my number is 555 1234 ok'),
      ('Call 911!', 'call nine one one'),
      ('10:30', '1030'),
      ("It's May 5.", "it's May fifth"),
      ('Half a cup of sugar', '1/2 a cup of sugar'),
      ('1/2 cup of sugar', 'half cup of sugar'),
      ('Two thirds agreed.', '2/3 agreed'),
      ("It's 30°C.", "it's 30 degrees Celsius"),
      ("It's 30°C.", "it's thirty degrees"),
      ('I ran ten kilometers.', 'I ran 10 km'),
      ("We're #1!", "we're number one"),
      ("It's No. 1.", "it's #1"),
      ('I live on Main Street.', 'I live on Main St'),
      ("Saint Patrick's Day", "St. Patrick's Day"),
      ('Turn left on 5th Ave.', 'turn left on fifth avenue'),
      ('Hi, Mrs. Smith.', 'hi missus Smith'),
      ('I have two dogs.', 'I have to dogs'),
    ],
    'ja_JP': [
      ('水をください。', '水を下さい'),
      ('わかりません。', '分かりません'),
      ('おいしいです。', '美味しいです'),
      ('できますか。', '出来ますか'),
      ('ともだちとあそぶ', '友達と遊ぶ'),
      ('わたしは がくせいです。', '私は学生です'),
      ('三時に会いましょう。', '3時に会いましょう'),
      ('さんじに会いましょう。', '3時に会いましょう'),
      ('四時半です。', '4時半です'),
      ('コーヒーを一つください。', 'コーヒーを1つください'),
      ('ひとつください。', '一つください'),
      ('ふたりです。', '2人です'),
      ('今日は十二月二十五日です。', '今日は12月25日です'),
      ('ついたちに行きます。', '1日に行きます'),
      ('三百円です。', '300円です'),
      ('一番好きです。', 'いちばん好きです'),
      ('10:30です。', '10時半です'),
      ('10時半です。', '10時30分です'),
      ('500円です。', '¥500です'),
      ('1,200円です。', '1200円です'),
      ('電話は090-1234-5678です。', '電話は09012345678です'),
      ('3.5キロです。', '3.5kmです'),
      ('ねこがいます。', 'ネコがいます'),
    ],
    'zh_CN': [
      ('她很好。', '他很好'),
      ('我們一起去吃飯吧。', '我们一起去吃饭吧'),
      ('請給我一杯咖啡。', '请给我1杯咖啡'),
      ('现在三点半。', '现在3:30'),
      ('现在三点三十分。', '现在3点半'),
      ('我有两个哥哥。', '我有2个哥哥'),
      ('一共一百二十块。', '一共120块'),
      ('一百零五个人。', '105个人'),
      ('二零二六年。', '2026年'),
      ('你在哪儿？', '你在哪'),
      ('二十块钱。', '20元'),
      ('20块钱。', '¥20'),
      ('三块五。', '3.5元'),
      ('三块五毛。', '¥3.5'),
      ('一千二百块。', '1,200块'),
      ('我的电话是138-1234-5678。', '我的电话是13812345678'),
    ],
  };
  for (final MapEntry(key: locale, value: cases) in same.entries) {
    for (final (target, heard) in cases) {
      test('$locale: "$target"를 "$heard"로 적어도 다 맞은 것이다', () {
        expect(speechMatchScore(target, heard, locale: locale), 1);
      });
    }
  }

  test('틀리게 말한 것은 그대로 틀린 것이다', () {
    for (final (target, heard, locale) in [
      ("Let's meet at seven thirty.", "let's meet at 8:15", 'en_US'),
      ('三時に会いましょう。', '9時に会いましょう', 'ja_JP'),
      ('水をください。', 'お茶を下さい', 'ja_JP'),
      ('我有三个哥哥。', '我有2个哥哥', 'zh_CN'),
      ('他很好。', '你很好', 'zh_CN'),
    ]) {
      expect(speechMatchScore(target, heard, locale: locale), lessThan(1),
          reason: target);
    }
  });

  test('수를 틀리게 말하면 통과하지 못하고, 그 수만 꺼진다', () {
    for (final (target, heard, wrong) in [
      (r"That's $3.15.", r"that's $3.50", r'$3.15.'),
      ('Meet at 10.', 'meet at 11', '10.'),
      ('Meet at ten.', 'meet at 11', 'ten.'),
      ("It's 10:30.", "it's 11:30", '10:30.'),
      ("I'm 30 years old.", "I'm 13 years old", '30'),
      ('Is it 7:15 or 7:50?', 'is it 7:15 or 7:15', '7:50?'),
    ]) {
      final match = matchSpeech(target, heard);
      expect(match.score, lessThan(speechPassScore), reason: target);
      expect([
        for (final (text, on) in saidRuns(target, match.said))
          if (!on) text.trim()
      ], [
        wrong
      ]);
    }
  });

  test('수를 읽는 말로 바꾼다', () {
    expect(_spoken('1,250', 'en'), 'onethousandtwohundredfifty');
    expect(_spoken('3.14', 'en'), 'threepointonefour');
    expect(_spoken('7:05', 'en'), 'sevenohfive');
    expect(_spoken(r'$5.50', 'en'), 'fivedollarsfiftycents');
    expect(_spoken('12th', 'en'), 'twelfth');
    expect(_spoken('007', 'en'), 'zerozeroseven');
    expect(_spoken('99999999999999', 'en'), startsWith('ninenine'));
    expect(_spoken('3800', 'ja'), 'さんぜんはっぴゃく');
    expect(_spoken('2万', 'ja'), _spoken('二万', 'ja'));
    expect(_spoken('14時', 'ja'), 'じゅうよじ');
    expect(_spoken('8:10', 'ja'), 'はちじじゅっぷん');
    expect(_spoken('110', 'zh'), '一百一十');
    expect(_spoken('10010', 'zh'), '一万零一十');
    expect(_spoken('50%', 'zh'), '百分之五十');
  });

  test('이모지와 부호는 읽지 않고, 두 자리 글자도 깨지지 않는다', () {
    expect(_spoken('Hi ❤️👨‍👩‍👧!', 'en'), 'hi');
    expect(speechMatchScore('Good 😀 job', 'good job'), 1);
    expect(_spoken('𠮷野家', 'ja'), startsWith('𠮷'));
  });

  test('조각은 글 전체를 빈틈없이 덮는다', () {
    for (final (text, language) in [
      ("It's \$5 at 7:30, o'clock 😀.", 'en'),
      ('今日は十二月二十五日、LINEで連絡して！', 'ja'),
      ('現在三點半，她在哪兒？', 'zh'),
    ]) {
      var at = 0;
      for (final piece in spokenPieces(text, language: language)) {
        expect(piece.start, at);
        at = piece.end;
      }
      expect(at, text.length);
    }
  });

  group('말한 곳만 켠다', () {
    List<String> lit(String target, String heard, [String locale = 'en_US']) =>
        [
          for (final (text, on) in saidRuns(
              target, matchSpeech(target, heard, locale: locale).said))
            if (on) text.trim()
        ];

    test('뒤만 말하면 뒤만 켜진다', () {
      expect(lit("I'd like a coffee, please.", 'a coffee please'),
          ['a coffee, please.']);
    });

    test('틀린 낱말만 꺼진다', () {
      expect(lit("I'd like a coffee, please.", "I'd like a tea please"),
          ["I'd like a", 'please.']);
      expect(lit('水をください。', 'お茶を下さい', 'ja_JP'), ['をください。']);
    });

    test('다 맞으면 따옴표와 부호까지 다 켜진다', () {
      expect(lit('“Really?” she said.', 'really she said'),
          ['“Really?” she said.']);
    });

    test('아직 말하지 않았으면 다 꺼져 있다', () {
      expect(saidRuns('Hello', null), [('Hello', false)]);
      expect(lit('Hello', ''), isEmpty);
    });
  });

  test('번체 표는 짝이 맞는다', () {
    for (final (hant, hans) in [
      ('們', '们'),
      ('飯', '饭'),
      ('點', '点'),
      ('龜', '龟')
    ]) {
      expect(toHans(hant), hans);
      expect(toHans(hans), hans);
    }
  });

  test('읽기 표의 읽기는 가나뿐이고 같은 말이 두 번 나오지 않는다', () {
    final words = <String>{};
    for (final (word, kana) in readings) {
      expect(kana, matches(RegExp(r'^[\u3041-\u3096]+$')), reason: word);
      expect(words.add(word), isTrue, reason: word);
    }
  });
}
