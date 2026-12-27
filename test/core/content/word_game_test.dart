// 단어 게임의 문제 만들기(2026-12-10, 사용자 요청).
//
// 실행: flutter test test/core/content/word_game_test.dart
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';

MyWord _word(String id, String word, String meaning,
        {String example = '', String exampleTranslation = ''}) =>
    MyWord(
      id: id,
      language: '영어',
      word: word,
      meaning: meaning,
      example: example,
      exampleTranslation: exampleTranslation,
    );

void main() {
  group('빈칸 만들기', () {
    test('그 단어를 대소문자와 상관없이 모두 비운다', () {
      expect(blankOutWord('Run fast. I run every day.', 'run', language: '영어'),
          '$wordGameBlank fast. I $wordGameBlank every day.');
    });

    // 단어와 예문이 따옴표·붙임표의 꼴만 다를 때(2026-12-12). 아이폰 자판은
    // 작은따옴표를 둥근 것(’)으로 넣는다. 단어는 곧은 것(don't)으로 모으고
    // 예문은 폰에서 적으면(I don’t know.) 빈칸 문제가 아예 안 났다.
    test('작은따옴표는 곧은 것과 둥근 것을 가리지 않는다', () {
      expect(blankOutWord('I don’t know.', "don't", language: '영어'),
          'I $wordGameBlank know.');
      expect(blankOutWord("I don't know.", 'don’t', language: '영어'),
          'I $wordGameBlank know.');
      expect(blankOutWord('It’s ten o‘clock.', "o'clock", language: '영어'),
          'It’s ten $wordGameBlank.');
      expect(
          blankOutWord('Rockʼnʼroll is back.', "rock'n'roll", language: '영어'),
          '$wordGameBlank is back.');
      expect(blankOutWord('I don＇t know.', "don't", language: '영어'),
          'I $wordGameBlank know.',
          reason: '전각 작은따옴표');
      // 따옴표가 없는 글과는 여전히 다르다.
      expect(blankOutWord('I dont know.', "don't", language: '영어'), isNull);
      expect(blankOutWord("I don't know.", 'dont', language: '영어'), isNull);
    });

    test('붙임표는 꼴이 달라도 가리지 않는다', () {
      for (final hyphen in ['-', '\u2010', '\u2011', '\u2012', '\u2013']) {
        expect(
            blankOutWord('It is a well${hyphen}known fact.', 'well-known',
                language: '영어'),
            'It is a $wordGameBlank fact.',
            reason: 'U+${hyphen.runes.first.toRadixString(16)}');
      }
      expect(
          blankOutWord('It is a well-known fact.', 'well\u2011known',
              language: '영어'),
          'It is a $wordGameBlank fact.');
      // 띄어 쓴 것과는 여전히 다르다.
      expect(blankOutWord('It is well known.', 'well-known', language: '영어'),
          isNull);
    });

    test('낱말 사이의 빈칸은 꼴과 수를 가리지 않는다(영어가 아니어도)', () {
      expect(
          blankOutWord('S’il vous\u00A0plaît, merci.', "s'il vous plaît",
              language: '프랑스어'),
          '$wordGameBlank, merci.');
      expect(
          blankOutWord('Por  favor, gracias.', 'por favor', language: '스페인어'),
          '$wordGameBlank, gracias.');
      expect(blankOutWord('Porfavor.', 'por favor', language: '스페인어'), isNull);
      // 단어 쪽에 빈칸이 둘이어도 예문의 빈칸 하나와 맞는다.
      expect(blankOutWord('Por favor.', 'por  favor', language: '스페인어'),
          '$wordGameBlank.');
    });

    test('따옴표만 다른 예문으로도 빈칸 문제가 난다', () {
      final words = [
        _word('a', "don't", '하지 않다', example: 'I don’t know.'),
        _word('b', 'well-known', '잘 알려진',
            example: 'It’s a well\u2011known fact.'),
        _word('c', 'trend', '경향'),
        _word('d', 'schedule', '일정'),
      ];
      final questions =
          buildClozeQuestions(words: words, language: '영어', random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b'});
      // 예문에 든 단어는 꼴이 달라도 틀린 보기로 내지 않는다.
      final crowded = [
        _word('a', 'know', '알다', example: 'I don’t know.'),
        _word('b', "don't", '하지 않다'),
        _word('c', 'trend', '경향'),
        _word('d', 'schedule', '일정'),
      ];
      for (var seed = 0; seed < 20; seed++) {
        final q = buildClozeQuestions(
                words: crowded, language: '영어', random: Random(seed))
            .single;
        expect(q.choices, isNot(contains("don't")), reason: '씨앗 $seed');
      }
    });

    // 일본어·중국어 글에는 전각 영문자·숫자가 섞여 있다(2026-12-12). 단어는
    // 'Tシャツ'로 모으고 예문은 'Ｔシャツを買った'이면 빈칸을 못 찾았다. 적은 답을
    // 견줄 때는 이미 같은 글자로 본다 - 예문에서 찾을 때도 그렇게 한다.
    test('전각 영문자·숫자는 반각과 가리지 않는다', () {
      for (final (text, word, language, want) in [
        ('Ｔシャツを買った。', 'Tシャツ', '일본어', '$wordGameBlankを買った。'),
        ('Tシャツを買った。', 'Ｔシャツ', '일본어', '$wordGameBlankを買った。'),
        ('１０時に会おう。', '10時', '일본어', '$wordGameBlankに会おう。'),
        ('10時に会おう。', '１０時', '일본어', '$wordGameBlankに会おう。'),
        ('ＯＫです。', 'OK', '일본어', '$wordGameBlankです。'),
        ('OKです。', 'ＯＫ', '일본어', '$wordGameBlankです。'),
        ('Ｗｉ－Ｆｉはありますか。', 'Wi-Fi', '일본어', '$wordGameBlankはありますか。'),
        ('ｗｉ－ｆｉはありますか。', 'Wi-Fi', '일본어', '$wordGameBlankはありますか。'),
        ('我有３个苹果。', '3个', '중국어', '我有$wordGameBlank苹果。'),
        ('我用ＡＰＰ学习。', 'APP', '중국어', '我用$wordGameBlank学习。'),
        ('He said ＯＫ.', 'OK', '영어', 'He said $wordGameBlank.'),
        ('Ｃ＋＋を学ぶ。', 'C++', '일본어', '$wordGameBlankを学ぶ。'),
      ]) {
        expect(blankOutWord(text, word, language: language), want,
            reason: '$word in $text');
      }
    });

    test('전각으로 적은 낱말도 다른 낱말의 일부는 비우지 않는다', () {
      expect(blankOutWord('I read books.', 'ＯＫ', language: '영어'), isNull);
      expect(blankOutWord('ＢＯＯＫＳを読む。', 'OK', language: '일본어'), isNull);
      expect(blankOutWord('ＢＯＯＫＳを読む。', 'ＯＫ', language: '일본어'), isNull);
      expect(blankOutWord('ｂｏｏｋｓを読む。', 'OK', language: '일본어'), isNull,
          reason: '전각 소문자 사이');
      expect(blankOutWord('１００時', '10時', language: '일본어'), isNull,
          reason: '100時의 일부가 아니다');
      // 앞에 붙은 전각 숫자도 낱말의 일부다('１０時'의 '０時'는 0시가 아니다).
      expect(blankOutWord('１０時に会おう。', '0時', language: '일본어'), isNull);
      expect(blankOutWord('10時に会おう。', '０時', language: '일본어'), isNull);
      // 한자·가나에 붙은 것은 낱말이다.
      expect(blankOutWord('これはＯＫです。', 'OK', language: '일본어'),
          'これは$wordGameBlankです。');
    });

    test('물결표는 꼴이 달라도 가리지 않는다', () {
      for (final (text, word) in [
        ('朝から晩〜まで働く。', '晩～まで'),
        ('朝から晩～まで働く。', '晩〜まで'),
        ('朝から晩~まで働く。', '晩〜まで'),
      ]) {
        expect(
            blankOutWord(text, word, language: '일본어'), '朝から$wordGameBlank働く。',
            reason: '$word in $text');
      }
    });

    // 단어에 덧말을 붙여 모은 것(2026-12-12): 'run (v.)', 'be good at ~',
    // '食べる(たべる)', '喜欢 (xǐhuan)'. 덧말째로는 예문에 없으니 빈칸 문제가 아예
    // 안 났다. 쓰기 게임은 이미 덧말을 안 적어도 받는다 - 예문에서 찾을 때도
    // 덧말과 틀 표시를 떼고 찾는다.
    test('단어에 붙인 덧말·틀 표시는 떼고 찾는다', () {
      for (final (text, word, language, want) in [
        ('He runs fast.', 'run (v.)', '영어', 'He $wordGameBlank fast.'),
        ('I run every day.', 'run (v.)', '영어', 'I $wordGameBlank every day.'),
        (
          'She is good at math.',
          'be good at ~',
          '영어',
          'She $wordGameBlank math.'
        ),
        (
          'I look forward to seeing you.',
          'look forward to ~ing',
          '영어',
          'I $wordGameBlank seeing you.'
        ),
        (
          'It costs an arm and a leg.',
          'cost an arm and a leg (idiom)',
          '영어',
          'It $wordGameBlank.'
        ),
        ('ご飯を食べる。', '食べる(たべる)', '일본어', 'ご飯を$wordGameBlank。'),
        ('ご飯を食べた。', '食べる(たべる)', '일본어', 'ご飯を$wordGameBlankた。'),
        ('ご飯を食べる。', '食べる [たべる]', '일본어', 'ご飯を$wordGameBlank。'),
        ('ご飯を食べる。', '食べる【たべる】', '일본어', 'ご飯を$wordGameBlank。'),
        ('我喜欢你。', '喜欢 (xǐhuan)', '중국어', '我$wordGameBlank你。'),
        ('你好，世界！', '你好（nǐ hǎo）', '중국어', '$wordGameBlank，世界！'),
      ]) {
        expect(blankOutWord(text, word, language: language), want,
            reason: '$word in $text');
      }
    });

    test('덧말째로 예문에 들어 있으면 그것을 먼저 비운다', () {
      expect(blankOutWord('Type run (v.) here.', 'run (v.)', language: '영어'),
          'Type $wordGameBlank here.');
    });

    test('덧말을 떼면 남는 것이 없는 단어는 그대로 찾는다', () {
      expect(blankOutWord('회사는 (주)입니다.', '(주)', language: '영어'),
          '회사는 $wordGameBlank입니다.');
      expect(blankOutWord('회사입니다.', '(주)', language: '영어'), isNull);
      expect(
          blankOutWord('물결 ~ 표시', '~', language: '영어'), '물결 $wordGameBlank 표시');
    });

    test('다른 낱말의 일부는 비우지 않는다', () {
      expect(blankOutWord('We start with art.', 'art', language: '영어'),
          'We start with $wordGameBlank.');
      expect(blankOutWord('We start now.', 'art', language: '영어'), isNull);
    });

    test('영어는 꼴이 바뀐 낱말도 비운다', () {
      expect(blankOutWord('She is running late.', 'run', language: '영어'),
          'She is $wordGameBlank late.');
      expect(blankOutWord('He studies hard.', 'study', language: '영어'),
          'He $wordGameBlank hard.');
    });

    // 규칙대로 바뀌지 않는 꼴(2026-12-11). go·buy·eat처럼 먼저 모으는 동사일수록
    // 규칙을 따르지 않아, 과거형 예문에서는 빈칸 문제가 나지 않았다.
    test('영어: 규칙대로 바뀌지 않는 꼴도 찾는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      const b = wordGameBlank;
      expect(blank('I bought a new phone.', 'buy'), 'I $b a new phone.');
      expect(blank('We went home early.', 'go'), 'We $b home early.');
      expect(blank('She has gone already.', 'go'), 'She has $b already.');
      expect(blank('He ate my lunch.', 'eat'), 'He $b my lunch.');
      expect(blank('It was written in ink.', 'write'), 'It was $b in ink.');
      expect(blank('The children are asleep.', 'child'), 'The $b are asleep.');
      expect(blank('This one is better.', 'good'), 'This one is $b.');
      expect(blank('Went there once.', 'go'), '$b there once.',
          reason: '대소문자는 보지 않는다');
      expect(blank('I was there.', 'be'), 'I $b there.',
          reason: '짧은 꼴(was)도 찾는다. 규칙으로 짐작하는 쪽은 네 글자부터다');
      // 여러 번 나오면 모두 비운다.
      expect(blank('He took it and she took it back.', 'take'),
          'He $b it and she $b it back.');
    });

    test('영어: 그대로 든 것이나 규칙대로 바뀐 것이 있으면 불규칙 꼴은 두고 그것만 비운다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      const b = wordGameBlank;
      expect(blank('I have had enough.', 'have'), 'I $b had enough.');
      expect(blank('She is taking what he took.', 'take'),
          'She is $b what he took.');
    });

    test('영어: 불규칙 꼴이어도 다른 낱말은 비우지 않는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      expect(blank('He was late.', 'eat'), isNull, reason: 'late 안의 ate가 아니다');
      expect(blank('We went home.', 'come'), isNull);
      expect(blank('I bought a phone.', 'bring'), isNull);
      expect(blank('We went home.', 'go out'), isNull,
          reason: 'went home은 go out의 꼴이 아니다');
      expect(blankOutWord('We went home.', 'go', language: '독일어'), isNull,
          reason: '영어일 때만 본다');
    });

    test('불규칙 꼴의 표: 바뀐 꼴에서 원형을 찾는다', () {
      expect(englishIrregularBaseOf('went'), 'go');
      expect(englishIrregularBaseOf(' Bought '), 'buy');
      expect(englishIrregularBaseOf('children'), 'child');
      expect(englishIrregularBaseOf('go'), isNull, reason: '원형은 바뀐 꼴이 아니다');
      expect(englishIrregularBaseOf('walked'), isNull);
      // 표가 스스로 어긋나지 않는다: 소문자 한 낱말이고, 한 꼴이 두 원형에 걸리지
      // 않고, 원형이 제 바뀐 꼴에 들지 않는다.
      final seen = <String, String>{};
      for (final entry in englishIrregularForms.entries) {
        expect(entry.value, isNotEmpty, reason: entry.key);
        for (final form in [entry.key, ...entry.value]) {
          expect(form, matches(RegExp(r'^[a-z]+$')), reason: form);
        }
        for (final form in entry.value) {
          expect(form, isNot(entry.key), reason: form);
          expect(seen[form], isNull,
              reason: '$form: ${seen[form]}와 ${entry.key} 두 곳에 있다');
          seen[form] = entry.key;
        }
      }
    });

    test('영어가 아니면 꼴 바뀐 것을 짐작하지 않고, 붙여 쓴 글에서도 찾는다', () {
      expect(
          blankOutWord('She is running late.', 'run', language: '독일어'), isNull);
      expect(blankOutWord('今日は天気がいい。', '天気', language: '일본어'),
          '今日は$wordGameBlankがいい。');
    });

    // 일본어는 끝 글자가 바뀐다(食べる → 食べた). 바뀌지 않는 앞부분으로 찾는다
    // (2026-12-11).
    test('일본어: 끝이 바뀐 꼴은 바뀌지 않는 앞부분으로 찾아 비운다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      expect(blank('朝ごはんを食べた。', '食べる'), '朝ごはんを$wordGameBlankた。');
      expect(blank('先生が教えてくれた。', '教える'), '先生が$wordGameBlankてくれた。');
      expect(blank('新しく買った靴。', '新しい'), '$wordGameBlankく買った靴。');
      expect(blank('やっと終わった。', '終わる'), 'やっと$wordGameBlankった。');
      expect(blank('静かに話す。', '静かな'), '$wordGameBlankに話す。');
      // する로 끝나는 말은 する만 바뀐다.
      expect(blank('毎日勉強している。', '勉強する'), '毎日$wordGameBlankしている。');
      expect(blank('予約をキャンセルした。', 'キャンセルする'), '予約を$wordGameBlankした。');
    });

    test('일본어: 그대로 든 것이 있으면 그것을 비운다', () {
      expect(
          blankOutWord('毎日食べる。', '食べる', language: '일본어'), '毎日$wordGameBlank。');
      expect(blankOutWord('試験の前に緊張した。', '緊張', language: '일본어'),
          '試験の前に$wordGameBlankした。');
    });

    test('일본어: 한자만 같은 다른 낱말은 비우지 않는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      expect(blank('値段が上がった。', '上げる'), isNull, reason: '上がる는 다른 낱말이다');
      expect(blank('食事をした。', '食べる'), isNull);
      expect(blank('食べ物を買った。', '食べる'), isNull, reason: '食べ物는 다른 낱말이다');
      expect(blank('勉強が好きだ。', '勉強する'), isNull, reason: 'する가 이어지지 않는다');
    });

    // 끝 글자 하나만 가나인 말(書く·見る·高い)은 한자만 남는다. 한자만으로는 다른
    // 낱말과 가릴 수 없어, 그 끝 가나가 바뀌는 글자가 뒤따를 때만 찾는다
    // (2026-12-11). 흔한 동사가 거의 이 꼴이라, 전에는 예문에 사전 꼴 그대로
    // 든 것만 문제로 났다.
    test('일본어: 끝 가나가 하나뿐인 말도 꼴이 바뀐 것을 찾는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      const b = wordGameBlank;
      // 끝 가나마다 하나씩: う·く·ぐ·す·つ·ぬ·ぶ·む.
      expect(blank('服を買った。', '買う'), '服を$bった。');
      expect(blank('手紙を書いた。', '書く'), '手紙を$bいた。');
      expect(blank('海で泳いだ。', '泳ぐ'), '海で$bいだ。');
      expect(blank('友達と話した。', '話す'), '友達と$bした。');
      expect(blank('駅で待っている。', '待つ'), '駅で$bっている。');
      expect(blank('犬が死んだ。', '死ぬ'), '犬が$bんだ。');
      expect(blank('公園で遊んだ。', '遊ぶ'), '公園で$bんだ。');
      expect(blank('本を読んでいる。', '読む'), '本を$bんでいる。');
      // 줄의 다른 소리들.
      expect(blank('名前を書きます。', '書く'), '名前を$bきます。');
      expect(blank('何も書かない。', '書く'), '何も$bかない。');
      expect(blank('ここに書けばいい。', '書く'), 'ここに$bけばいい。');
      expect(blank('手紙を書こう。', '書く'), '手紙を$bこう。');
      expect(blank('学校に行った。', '行く'), '学校に$bった。', reason: '行く는 行った다');
      expect(blank('何も買わない。', '買う'), '何も$bわない。');
      expect(blank('二人の手伝いが要る。', '手伝う'), '二人の$bいが要る。', reason: '한자가 둘이어도 같다');
      // る: 五段도 一段도.
      expect(blank('家に帰った。', '帰る'), '家に$bった。');
      expect(blank('もう帰ります。', '帰る'), 'もう$bります。');
      expect(blank('映画を見た。', '見る'), '映画を$bた。');
      expect(blank('テレビを見ている。', '見る'), 'テレビを$bている。');
      expect(blank('毎日見ます。', '見る'), '毎日$bます。');
      expect(blank('何も見ない。', '見る'), '何も$bない。');
      // い: 형용사.
      expect(blank('値段が高かった。', '高い'), '値段が$bかった。');
      expect(blank('あまり高くない。', '高い'), 'あまり$bくない。');
    });

    // 가나로만 적은 말(たべる·できる)은 한자가 없어 다른 말과 겹치기 쉽다. 그래서
    // 세 글자가 넘는 말만, 끝 가나가 바뀌는 글자가 뒤따를 때만 찾는다
    // (2026-12-11). 처음 배우는 사람은 낱말을 가나로 모으는 일이 많다.
    test('일본어: 가나로만 적은 말도 꼴이 바뀐 것을 찾는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      const b = wordGameBlank;
      expect(blank('あさごはんをたべた。', 'たべる'), 'あさごはんを$bた。');
      expect(blank('まいにちたべます。', 'たべる'), 'まいにち$bます。');
      expect(blank('なにもたべない。', 'たべる'), 'なにも$bない。');
      expect(blank('にほんごができます。', 'できる'), 'にほんごが$bます。');
      expect(blank('やっとわかった。', 'わかる'), 'やっと$bった。');
      expect(blank('ともだちとはなした。', 'はなす'), 'ともだちと$bした。');
      expect(blank('とてもおいしかった。', 'おいしい'), 'とても$bかった。');
      expect(blank('じゅぎょうをサボった。', 'サボる'), 'じゅぎょうを$bった。');
      expect(blank('けいかくがダメになった。', 'ダメになる'), 'けいかくが$bった。');
      expect(blank('まいにちゲームをやった。', 'ゲームをやる'), 'まいにち$bった。',
          reason: '긴소리표(ー)가 든 말도 가나로만 된 말이다');
      // する로 끝나는 말은 가나여도 する만 바뀐다(전부터 됐다).
      expect(blank('しりょうをコピーした。', 'コピーする'), 'しりょうを$bした。');
      // 그대로 든 것이 있으면 그것을 비운다.
      expect(blank('やさいをたべる。', 'たべる'), 'やさいを$b。');
    });

    test('일본어: 가나로만 적은 말은 겹치는 다른 말을 비우지 않는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      expect(blank('たべものをかった。', 'たべる'), isNull, reason: 'たべもの는 다른 낱말이다');
      expect(blank('わかいひとがおおい。', 'わかる'), isNull, reason: 'わかい는 다른 낱말이다');
      expect(blank('はなをかった。', 'はなす'), isNull, reason: 'はな(꽃)는 다른 낱말이다');
      // 두 글자짜리는 꼴이 바뀐 것을 찾지 않는다. 한 글자만 남아 어디에나 걸린다.
      // いる·ある만 자주 쓰는 꼴을 따로 찾는다(2026-12-13 -
      // word_japanese_short_verb_table_test.dart).
      expect(blank('ここにいます。', 'いる'), 'ここに$wordGameBlank。');
      expect(blank('みずをのんだ。', 'のむ'), isNull);
      expect(blank('いっぱいある。', 'いく'), isNull);
    });

    test('일본어: 끝 가나가 하나뿐인 말은 한자가 같은 다른 낱말을 비우지 않는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '일본어');
      expect(blank('書類を出した。', '書く'), isNull, reason: '한자가 이어진다');
      expect(blank('図書館に行く。', '書く'), isNull);
      expect(blank('写真を見せてください。', '見る'), isNull, reason: '見せる는 다른 낱말이다');
      expect(blank('山が見える。', '見る'), isNull, reason: '見える는 다른 낱말이다');
      expect(blank('工場を見学した。', '見る'), isNull);
      expect(blank('宿題を出した。', '出る'), isNull, reason: '出す의 꼴이다');
      expect(blank('家を出た。', '出す'), isNull, reason: '出る의 꼴이다');
      expect(blank('高校に行く。', '高い'), isNull);
      expect(blank('買物に行く。', '買う'), isNull);
    });

    test('일본어가 아니면 앞부분으로 찾지 않는다', () {
      expect(blankOutWord('朝ごはんを食べた。', '食べる', language: '중국어'), isNull);
      expect(blankOutWord('朝ごはんを食べた。', '食べる', language: '영어'), isNull);
    });

    test('일본어 낱말의 바뀌지 않는 앞부분', () {
      expect(japaneseInflectionStem('食べる'), '食べ');
      expect(japaneseInflectionStem('新しい'), '新し');
      expect(japaneseInflectionStem('気をつける'), '気をつけ');
      expect(japaneseInflectionStem('勉強する'), '勉強');
      expect(japaneseInflectionStem('キャンセルする'), 'キャンセル');
      // 끝 가나가 하나뿐이면 한자만 남는다.
      expect(japaneseInflectionStem('書く'), '書');
      expect(japaneseInflectionStem('見る'), '見');
      expect(japaneseInflectionStem('高い'), '高');
      expect(japaneseInflectionStem('手伝う'), '手伝');
      // 가나로만 적은 말도 끝 글자만 뺀다. 세 글자가 넘을 때만이다.
      expect(japaneseInflectionStem('たべる'), 'たべ');
      expect(japaneseInflectionStem('できる'), 'でき');
      expect(japaneseInflectionStem('おいしい'), 'おいし');
      expect(japaneseInflectionStem('サボる'), 'サボ');
      expect(japaneseInflectionStem('ダメになる'), 'ダメにな');
      expect(japaneseInflectionStem('コピーする'), 'コピー');
      expect(japaneseInflectionStem('ゲームをやる'), 'ゲームをや', reason: '긴소리표도 가나다');
      for (final word in [
        '少し', // 끝 가나가 꼴이 바뀌는 글자가 아니다
        '必ず',
        '祭り',
        '緊張',
        '食べ物',
        'いる', // 가나 두 글자: 한 글자만 남는다
        'のむ',
        'する',
        'さくら', // 끝 글자가 꼴이 바뀌는 글자가 아니다
        'ゆっくり',
        'カメラ', // 히라가나로 끝나지 않는다
        'aiる', // 가나로만 된 말이 아니다
        'AIだよね',
        '',
        'run',
      ]) {
        expect(japaneseInflectionStem(word), isNull, reason: word);
      }
    });

    test('일본어 예문으로 빈칸 문제가 난다', () {
      MyWord ja(String id, String word, String meaning, String example) =>
          MyWord(
              id: id,
              language: '일본어',
              word: word,
              meaning: meaning,
              example: example);
      final words = [
        ja('a', '食べる', '먹다', '朝ごはんを食べた。'),
        ja('b', '教える', '가르치다', '先生が教えてくれた。'),
        ja('c', '緊張', '긴장', ''),
        ja('d', '天気', '날씨', ''),
        ja('e', '書く', '쓰다', '手紙を書いた。'),
      ];
      final questions =
          buildClozeQuestions(words: words, language: '일본어', random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b', 'e'});
      expect(questions.firstWhere((q) => q.wordId == 'e').prompt,
          '手紙を$wordGameBlankいた。');
      final q = questions.firstWhere((q) => q.wordId == 'a');
      expect(q.prompt, '朝ごはんを$wordGameBlankた。');
      expect(q.answer, '食べる');
      expect(q.reveal, '朝ごはんを食べた。');
    });

    test('여러 낱말로 된 말도 통째로 비운다', () {
      expect(blankOutWord("Don't give up now.", 'give up', language: '영어'),
          "Don't $wordGameBlank now.");
    });

    // 구동사는 예문에 꼴이 바뀌어 드는 일이 더 많다(He gave up). 그대로만
    // 찾으면 그런 단어는 빈칸 문제로 나지 않는다(2026-12-11).
    test('영어: 여러 낱말로 된 말은 낱말의 꼴이 바뀌어도 통째로 비운다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      const b = wordGameBlank;
      expect(blank('He gave up smoking.', 'give up'), 'He $b smoking.');
      expect(blank('He gives up easily.', 'give up'), 'He $b easily.');
      expect(blank('She is giving up.', 'give up'), 'She is $b.');
      expect(blank('I ran out of time.', 'run out of'), 'I $b time.');
      expect(blank('GAVE UP already.', ' Give  Up '), '$b already.');
      expect(blank('She  looked\nup the word.', 'look up'), 'She  $b the word.',
          reason: '띄어쓰기가 여럿이거나 줄이 바뀌어도 이어진 것이다');
      expect(
          blank(
              'We took care of it and she takes care of him.', 'take care of'),
          'We $b it and she $b him.');
      expect(blank('Never give up; he gave up.', 'give up'), 'Never $b; he $b.',
          reason: '그대로 든 것과 꼴이 바뀐 것을 다 비운다');
      expect(blank('He goes goes goes home.', 'go go'), 'He $b goes home.',
          reason: '겹쳐 걸리는 자리는 앞의 것만 비운다');
    });

    test('영어: 여러 낱말로 된 말을 엉뚱한 자리에서 찾지 않는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      // 사이에 대명사가 낀 꼴은 찾는다(2026-12-13). 아무 말이나 낀 것은 아니다.
      expect(blank('She looked it up.', 'look up'),
          'She $wordGameBlank it $wordGameBlank.');
      expect(blank('She looked at the sky up there.', 'look up'), isNull,
          reason: '사이에 낀 말이 대명사나 관사로 시작하지 않는다');
      expect(blank('He gave uptown directions.', 'give up'), isNull);
      expect(blank('He gave-up early.', 'give up'), isNull,
          reason: '띄어쓰기로 이어진 것만 본다');
      expect(blank('He gave. Up we went.', 'give up'), isNull);
      expect(blank('Up he gave.', 'give up'), isNull, reason: '차례가 다르다');
      expect(blank('He forgave up front.', 'give up'), isNull);
      expect(blank('He gave.', 'give up'), isNull, reason: '뒤 낱말이 없다');
      expect(blankOutWord('He gave up.', 'give up', language: '독일어'), isNull,
          reason: '영어일 때만 본다');
      expect(blank('I gave up.', 'give'), 'I $wordGameBlank up.',
          reason: '한 낱말짜리는 전처럼 그 낱말만 비운다');
    });

    test('영어: -ie로 끝나는 동사의 -ying 꼴과 -f 명사의 복수도 찾는다', () {
      String? blank(String text, String word) =>
          blankOutWord(text, word, language: '영어');
      const b = wordGameBlank;
      expect(blank('She is lying.', 'lie'), 'She is $b.');
      expect(blank('He was dying.', 'die'), 'He was $b.');
      expect(blank('The leaves fell.', 'leaf'), 'The $b fell.');
      expect(blank('Their lives changed.', 'life'), 'Their $b changed.');
      expect(blank('Sharp knives.', 'knife'), 'Sharp $b.');
    });

    test('단어나 예문이 비었거나 예문에 없으면 null', () {
      expect(blankOutWord('', 'run', language: '영어'), isNull);
      expect(blankOutWord('I walk.', '  ', language: '영어'), isNull);
      expect(blankOutWord('I walk.', 'run', language: '영어'), isNull);
    });
  });

  group('예문 빈칸 채우기', () {
    final words = [
      _word('a', 'nervous', '긴장한',
          example: 'I was nervous before the test.',
          exampleTranslation: '시험 전에 긴장했어요.'),
      _word('b', 'schedule', '일정', example: 'Check the schedule.'),
      _word('c', 'trend', '경향'), // 예문 없음
      _word('d', 'brittle', '잘 부러지는', example: 'It breaks easily.'), // 단어 없음
      _word('e', 'huge', '거대한'),
    ];

    test('예문에 그 단어가 든 단어만 문제가 된다', () {
      final questions =
          buildClozeQuestions(words: words, language: '영어', random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b'});
    });

    test('빈칸 예문·해석·채운 예문을 싣고, 정답은 그 단어다', () {
      final q =
          buildClozeQuestions(words: words, language: '영어', random: Random(1))
              .firstWhere((q) => q.wordId == 'a');
      expect(q.prompt, 'I was $wordGameBlank before the test.');
      expect(q.hint, '시험 전에 긴장했어요.');
      expect(q.reveal, 'I was nervous before the test.');
      expect(q.answer, 'nervous');
    });

    test('보기는 넷이고 겹치지 않으며 정답이 하나 들어 있다', () {
      for (var seed = 0; seed < 20; seed++) {
        for (final q in buildClozeQuestions(
            words: words, language: '영어', random: Random(seed))) {
          expect(q.choices, hasLength(wordGameChoiceCount));
          expect(q.choices.toSet(), hasLength(wordGameChoiceCount));
          expect(q.choices[q.answerIndex], q.answer);
          expect(q.choices.where((c) => c == q.answer), hasLength(1));
        }
      }
    });

    test('단어가 모자라면 보기가 줄고, 혼자뿐이면 문제를 내지 않는다', () {
      final two = buildClozeQuestions(
          words: words.sublist(0, 2), language: '영어', random: Random(1));
      expect(two, hasLength(2));
      expect(two.first.choices, hasLength(2));

      expect(
          buildClozeQuestions(
            words: words.sublist(0, 1),
            language: '영어',
          ),
          isEmpty);
    });
  });

  group('뜻 고르기', () {
    final words = [
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
      _word('d', 'brittle', ''), // 뜻 없음
      _word('e', 'huge', '거대한'),
      _word('f', 'plan', '일정'), // 뜻이 b와 같다
    ];

    test('뜻이 적힌 단어만 문제가 되고, 단어를 보여 주고 뜻을 고르게 한다', () {
      final questions = buildMeaningQuestions(words: words, random: Random(3));
      expect({for (final q in questions) q.wordId}, {'a', 'b', 'c', 'e', 'f'});
      final q = questions.firstWhere((q) => q.wordId == 'a');
      expect(q.prompt, 'nervous');
      expect(q.answer, '긴장한');
    });

    test('보기에 빈 뜻이나 같은 뜻이 두 번 들어가지 않는다', () {
      for (var seed = 0; seed < 20; seed++) {
        for (final q
            in buildMeaningQuestions(words: words, random: Random(seed))) {
          expect(q.choices, everyElement(isNotEmpty));
          expect(q.choices.toSet(), hasLength(q.choices.length));
          expect(q.choices[q.answerIndex], q.answer);
        }
      }
    });
  });

  group('듣고 고르기', () {
    final words = [
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
      _word('d', 'brittle', ''), // 뜻 없음
    ];

    test('단어는 읽어 주기만 하고 글은 감춘다. 답한 뒤에 단어를 보여 준다', () {
      final questions = buildListenQuestions(words: words, random: Random(2));
      expect({for (final q in questions) q.wordId}, {'a', 'b', 'c'});
      final q = questions.firstWhere((q) => q.wordId == 'a');
      expect(q.speak, 'nervous');
      expect(q.prompt, isEmpty, reason: '글로 보이면 듣는 문제가 아니다');
      expect(q.hint, isEmpty, reason: '발음 적은 글도 답을 알려 준다');
      expect(q.reveal, 'nervous');
      expect(q.answer, '긴장한');
      expect(q.choices, hasLength(3));
    });

    test('다른 게임의 문제는 읽어 줄 글이 없다', () {
      expect(buildMeaningQuestions(words: words).map((q) => q.speak),
          everyElement(isEmpty));
    });
  });

  // 답한 뒤에 듣기 단추로 들려줄 글(2026-12-11).
  group('답한 뒤 들려줄 글', () {
    final words = [
      _word('a', 'nervous', '긴장한', example: 'I was nervous before the test.'),
      _word('b', 'schedule', '일정', example: 'Check the schedule.'),
      _word('c', 'trend', '경향'),
    ];

    test('뜻 고르기·OX 퀴즈·쓰기 게임은 그 단어를 들려준다', () {
      for (final q in buildMeaningQuestions(words: words, random: Random(1))) {
        expect(q.say, q.prompt);
      }
      for (final q
          in buildTrueFalseQuestions(words: words, random: Random(1))) {
        expect(q.say, q.prompt.split('\n').first);
      }
      for (final q in buildSpellingQuestions(words: words, random: Random(1))) {
        expect(q.say, q.answer, reason: '스펠링 쓰기의 답이 그 단어다');
      }
      for (final q
          in buildMeaningTypingQuestions(words: words, random: Random(1))) {
        expect(q.say, q.prompt, reason: '뜻 그대로 쓰기는 단어를 보여 준다');
      }
    });

    test('예문 빈칸 채우기는 채운 예문을 들려준다', () {
      final questions =
          buildClozeQuestions(words: words, language: '영어', random: Random(1));
      expect(questions, hasLength(2));
      for (final q in questions) {
        expect(q.say, q.reveal);
        expect(q.say, isNot(contains(wordGameBlank)));
      }
    });

    test('듣고 고르기는 듣기 단추가 이미 있어 따로 두지 않는다', () {
      for (final q in buildListenQuestions(words: words, random: Random(1))) {
        expect(q.say, isEmpty);
        expect(q.speak, isNotEmpty);
      }
    });
  });

  // OX 퀴즈(2026-12-11): 단어와 뜻 한 쌍을 보여 주고 맞는 짝인지 고른다.
  group('OX 퀴즈', () {
    final words = [
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
      _word('d', 'brittle', ''), // 뜻 없음
      _word('e', 'huge', '거대한'),
    ];
    final meaningOf = {for (final w in words) w.id: w.meaning};
    final wordOf = {for (final w in words) w.id: w.word};

    test('뜻이 적힌 단어만 내고, 보기는 맞아요·아니에요 둘이다', () {
      final questions =
          buildTrueFalseQuestions(words: words, random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b', 'c', 'e'});
      for (final q in questions) {
        expect(q.choices, wordGameTrueFalseChoices);
        expect(q.choices, ['맞아요', '아니에요']);
      }
    });

    test('맞는 짝은 제 뜻을, 틀린 짝은 다른 단어의 뜻을 붙여 보여 준다', () {
      var trues = 0, falses = 0;
      for (var seed = 0; seed < 30; seed++) {
        for (final q
            in buildTrueFalseQuestions(words: words, random: Random(seed))) {
          final word = wordOf[q.wordId]!;
          final meaning = meaningOf[q.wordId]!;
          final [shownWord, shownMeaning] = q.prompt.split('\n');
          expect(shownWord, word);
          expect(q.recap, (word, meaning), reason: '결과에는 단어와 제 뜻을 적는다');
          if (q.answerIndex == 0) {
            trues++;
            expect(shownMeaning, meaning);
            expect(q.reveal, isEmpty);
            expect(q.wrongNote, '맞는 짝이에요');
          } else {
            falses++;
            expect(shownMeaning, isNot(meaning));
            expect(meaningOf.values, contains(shownMeaning));
            expect(q.reveal, '$word\n$meaning', reason: '답한 뒤에 제 뜻을 보여 준다');
            expect(q.wrongNote, '뜻은 $meaning');
          }
        }
      }
      expect(trues, greaterThan(20), reason: '맞는 짝도 낸다');
      expect(falses, greaterThan(20), reason: '틀린 짝도 낸다');
    });

    test('사실은 맞는 뜻을 틀린 짝으로 내지 않는다', () {
      final lookalikes = [
        _word('brittle', 'brittle', '잘 부러지는, 깨지기 쉬운'),
        _word('fragile', 'fragile', '깨지기 쉬운'),
        _word('bank1', 'bank', '은행'),
        _word('bank2', 'Bank', '둑'),
        _word('a', 'nervous', '긴장한'),
      ];
      for (var seed = 0; seed < 60; seed++) {
        final byId = {
          for (final q in buildTrueFalseQuestions(
              words: lookalikes, random: Random(seed)))
            q.wordId: q,
        };
        String shown(String id) => byId[id]!.prompt.split('\n').last;
        if (byId['brittle']!.answerIndex == 1) {
          expect(shown('brittle'), isNot('깨지기 쉬운'));
        }
        if (byId['fragile']!.answerIndex == 1) {
          expect(shown('fragile'), isNot('잘 부러지는, 깨지기 쉬운'));
        }
        if (byId['bank1']!.answerIndex == 1) {
          expect(shown('bank1'), isNot('둑'));
        }
        if (byId['bank2']!.answerIndex == 1) {
          expect(shown('bank2'), isNot('은행'));
        }
      }
    });

    test('붙일 다른 뜻이 없으면 맞는 짝으로만 낸다', () {
      for (var seed = 0; seed < 20; seed++) {
        final alone =
            buildTrueFalseQuestions(words: [words.first], random: Random(seed));
        expect(alone.single.answerIndex, 0);
        expect(alone.single.prompt, 'nervous\n긴장한');
      }
    });

    test('틀린 짝에 쓸 뜻은 pool에서 뽑는다', () {
      final falses = [
        for (var seed = 0; seed < 30; seed++)
          ...buildTrueFalseQuestions(
                  words: [words.first], pool: words, random: Random(seed))
              .where((q) => q.answerIndex == 1),
      ];
      expect(falses, isNotEmpty);
      for (final q in falses) {
        expect(['일정', '경향', '거대한'], contains(q.prompt.split('\n').last));
      }
    });

    test('한 판의 수와 복습할 단어 먼저 내기는 다른 게임과 같다', () {
      final many = [for (var i = 0; i < 15; i++) _word('w$i', 'word$i', '뜻$i')];
      final questions = buildTrueFalseQuestions(
          words: many, dueIds: const {'w13', 'w14'}, random: Random(2));
      expect(questions, hasLength(wordGameQuestionCount));
      expect({for (final q in questions.take(2)) q.wordId}, {'w13', 'w14'});
      expect(buildTrueFalseQuestions(words: many, count: 5), hasLength(5));
    });
  });

  group('내는 차례와 수', () {
    final words = [
      for (var i = 0; i < 15; i++) _word('w$i', 'word$i', '뜻$i'),
    ];

    test('한 판은 열 문제까지', () {
      expect(buildMeaningQuestions(words: words),
          hasLength(wordGameQuestionCount));
      expect(buildMeaningQuestions(words: words, count: 3), hasLength(3));
    });

    test('복습할 때가 된 단어를 먼저 낸다', () {
      for (var seed = 0; seed < 10; seed++) {
        final questions = buildMeaningQuestions(
            words: words,
            dueIds: const {'w12', 'w13', 'w14'},
            random: Random(seed));
        expect({for (final q in questions.take(3)) q.wordId},
            {'w12', 'w13', 'w14'});
      }
    });

    // 듣고 고르기는 뜻 고르기의 문제를 받아 쓴다. 복습할 단어를 안 넘겨도
    // 잡는 테스트가 없었다(2026-12-12, 망가뜨려 보다 찾았다).
    test('듣고 고르기도 복습할 때가 된 단어를 먼저 낸다', () {
      for (var seed = 0; seed < 10; seed++) {
        final questions = buildListenQuestions(
            words: words,
            dueIds: const {'w12', 'w13', 'w14'},
            random: Random(seed));
        expect({for (final q in questions.take(3)) q.wordId},
            {'w12', 'w13', 'w14'});
      }
    });
  });

  // 답을 글로 적는 게임(사용자 요청 2026-12-10: 뜻 그대로 쓰기·스펠링 쓰기).
  group('적은 답 견주기', () {
    test('글자가 빠짐없이 같으면 맞다. 대소문자·띄어쓰기·문장 부호는 보지 않는다', () {
      expect(typedAnswerMatches('Nervous', 'nervous'), isTrue);
      expect(typedAnswerMatches('  nervous ', 'nervous'), isTrue);
      expect(typedAnswerMatches('잘부러지는 깨지기쉬운', '잘 부러지는, 깨지기 쉬운'), isTrue);
      expect(typedAnswerMatches('dont give up', "Don't give up!"), isTrue);
    });

    test('글자가 하나라도 빠지거나 다르면 틀리다', () {
      expect(typedAnswerMatches('nervos', 'nervous'), isFalse);
      expect(typedAnswerMatches('잘 부러지는', '잘 부러지는, 깨지기 쉬운'), isFalse);
      expect(typedAnswerMatches('', 'nervous'), isFalse);
      expect(typedAnswerMatches('nervousness', 'nervous'), isFalse);
    });

    test('부호만으로 된 정답은 그대로 견준다', () {
      expect(typedAnswerMatches('?', '?'), isTrue);
      expect(typedAnswerMatches('', '?'), isFalse);
      expect(typedAnswerMatches('!', '?'), isFalse);
    });

    // 일본어·중국어 글에는 전각 영문자·숫자가 섞여 있고(Ｔシャツ, １０時), 자판에
    // 따라 같은 글자가 전각으로도 반각으로도 들어간다(2026-12-12). 실제 같은
    // 단어로 재 보니 'ＯＫ'를 'OK'로 적으면 틀렸다고 했다.
    test('전각 영문자·숫자는 반각과 같은 글자로 본다', () {
      expect(typedAnswerMatches('OK', 'ＯＫ'), isTrue);
      expect(typedAnswerMatches('ｏｋ', 'OK'), isTrue);
      expect(typedAnswerMatches('Tシャツ', 'Ｔシャツ'), isTrue);
      expect(typedAnswerMatches('Ｔシャツ', 'tシャツ'), isTrue);
      expect(typedAnswerMatches('10時', '１０時'), isTrue);
      expect(typedAnswerMatches('１０時', '10時'), isTrue);
      expect(typedAnswerMatches('Ｗｉ－Ｆｉ', 'wifi'), isTrue, reason: '전각 부호도 부호다');
      expect(typedAnswerMatches('？', '?'), isTrue, reason: '부호만으로 된 정답도');
      expect(typedAnswerMatches('！', '?'), isFalse);
      expect(typedAnswerMatches('！', '!'), isTrue, reason: '전각의 첫 글자');
      expect(typedAnswerMatches('～', '~'), isTrue, reason: '전각의 끝 글자');
      // 다른 글자는 여전히 다르다.
      expect(typedAnswerMatches('ＮＯ', 'OK'), isFalse);
      expect(typedAnswerMatches('１１時', '10時'), isFalse);
      // 견줄 수 없는 것은 그대로 엄격하다: 가나의 갈래, 한자와 읽는 소리,
      // 간체와 번체(바꿔 주는 표가 없다).
      expect(typedAnswerMatches('こーひー', 'コーヒー'), isFalse);
      expect(typedAnswerMatches('たべる', '食べる'), isFalse);
      expect(typedAnswerMatches('謝謝', '谢谢'), isFalse);
    });

    test('전각·반각만 다른 글자는 틀린 글자로 짚지 않고, 거의 맞은 답도 그렇게 견준다', () {
      expect(missedAnswerLetters('Tシャツ', 'Ｔシャツ'), isEmpty);
      expect(missedAnswerLetters('Ｔシヤツ', 'tシャツ'), {2});
      expect(missedAnswerLetters('ｎｅｒｖｏｓ', 'nervous'), {5});
      expect(typedAnswerIsClose('ｎｅｒｖｏｓ', 'nervous'), isTrue);
      expect(typedAnswerIsClose('nervos', 'ｎｅｒｖｏｕｓ'), isTrue);
    });

    test('뜻을 견줄 때도 전각·반각을 가리지 않는다', () {
      expect(meaningsOverlap('ＣＤ, 음반', 'cd'), isTrue);
      expect(meaningParts('１０시'), {'10시'});
    });
  });

  // 뜻을 다 맞게 적었는데 틀렸다는 말을 듣는 경우(2026-12-12). 실제 같은 뜻
  // 글로 '뜻 그대로 쓰기'를 재 보니, 낱뜻의 차례만 바꿔 적거나 괄호로 붙인
  // 덧말·'~을' 같은 틀 표시를 빼고 적으면 틀렸다고 했다.
  group('너그럽게 받는 답', () {
    test('낱뜻을 다 적었으면 차례가 달라도 맞다', () {
      expect(typedAnswerFits('연기하다, 미루다', '미루다, 연기하다'), isTrue);
      expect(typedAnswerFits('연기하다 미루다', '미루다, 연기하다'), isTrue,
          reason: '쉼표 없이 적어도');
      expect(typedAnswerFits('미루다 연기하다', '미루다, 연기하다'), isTrue);
      expect(typedAnswerFits('c b a', 'a; b / c'), isTrue);
      expect(typedAnswerFits('ab a', 'a, ab'), isTrue,
          reason: '앞이 같은 낱뜻도 맞춰 본다');
      expect(typedAnswerFits('colour color', 'color, colour'), isTrue);
      expect(typedAnswerFits('?', '?'), isTrue, reason: '부호만으로 된 정답');
      expect(typedAnswerFits('!', '?'), isFalse);
    });

    test('낱뜻 하나만 적은 것은 여전히 틀리다(뜻 그대로 쓰기)', () {
      expect(typedAnswerFits('미루다', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('연기하다', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('미루다 미루다', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('미루다 연기하다 취소하다', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('미루다 연기하', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('', '미루다, 연기하다'), isFalse);
      expect(typedAnswerFits('  ', '미루다, 연기하다'), isFalse);
    });

    test('괄호로 붙인 덧말은 안 적어도 된다', () {
      expect(typedAnswerFits('비싼', '(값이) 비싼'), isTrue);
      expect(typedAnswerFits('값이 비싼', '(값이) 비싼'), isTrue, reason: '적어도 된다');
      expect(typedAnswerFits('포기하다', '포기하다 (give up)'), isTrue);
      expect(typedAnswerFits('먹다', '먹다 (밥, 음식을)'), isTrue);
      expect(typedAnswerFits('먹다', '먹다[음식을]'), isTrue);
      expect(typedAnswerFits('높은, 비싼', '(값이) 비싼, 높은'), isTrue,
          reason: '덧말을 빼고 차례를 바꿔도');
      expect(typedAnswerFits('run', 'run (v.)'), isTrue, reason: '단어에 붙인 덧말도');
      expect(typedAnswerFits('높은, 값이 비싼', '(값이) 비싼, 높은'), isTrue,
          reason: '덧말을 적고 차례를 바꿔도');
      // 덧말만 적은 것은 답이 아니다.
      expect(typedAnswerFits('값이', '(값이) 비싼'), isFalse);
      expect(typedAnswerFits('give up', '포기하다 (give up)'), isFalse);
      // 뜻이 덧말뿐이면 그것이 답이다.
      expect(typedAnswerFits('동사', '(동사)'), isTrue);
      expect(typedAnswerFits('명사', '(동사)'), isFalse);
    });

    test("'~을' 같은 틀 표시는 안 적어도 된다", () {
      expect(typedAnswerFits('기대하다', '~을 기대하다'), isTrue);
      expect(typedAnswerFits('을 기대하다', '~을 기대하다'), isTrue, reason: '적어도 된다');
      expect(typedAnswerFits('기대하다', '~을/를 기대하다'), isTrue);
      expect(typedAnswerFits('의존하다', '～에 의존하다'), isTrue, reason: '전각 물결표');
      expect(typedAnswerFits('돌보다, 보살피다', '~을 돌보다, ~을 보살피다'), isTrue);
      expect(typedAnswerFits('을 기대하다', '(구어) ~을 기대하다'), isTrue,
          reason: '덧말만 빼고 틀 표시는 적어도');
      expect(typedAnswerFits('기대하다', '(구어) ~을 기대하다'), isTrue);
      // 낱말 가운데의 물결표는 틀 표시가 아니다.
      expect(typedAnswerFits('약 10', '약 10~20분'), isFalse);
      expect(typedAnswerFits('약 10 20분', '약 10~20분'), isTrue);
      expect(typedAnswerFits('기대', '~을 기대하다'), isFalse);
      expect(typedAnswerFits('을', '~을 기대하다'), isFalse);
    });

    test('낱뜻이 아주 많으면 적어 둔 차례대로만 받는다', () {
      const many = 'a, b, c, d, e, f, g';
      expect(typedPartsMaxCount, 6);
      expect(typedAnswerFits('a b c d e f g', many), isTrue);
      expect(typedAnswerFits('g f e d c b a', many), isFalse);
      expect(typedAnswerFits('a b c d e f g', '(글자) $many'), isTrue,
          reason: '덧말을 뺀 것도 차례대로면 받는다');
      expect(typedAnswerFits('g f e d c b a', '(글자) $many'), isFalse);
      expect(typedAnswerFits('f e d c b a', 'a, b, c, d, e, f'), isTrue,
          reason: '여섯까지는 맞춰 본다');
    });

    test('쓰기 문제가 이 규칙으로 답을 받는다(같이 받는 답도)', () {
      const question = WordTypingQuestion(
        wordId: 'a',
        prompt: 'postpone',
        answer: '미루다, 연기하다',
        alsoAccepted: ['(값이) 비싼'],
      );
      expect(question.accepts('연기하다 미루다'), isTrue);
      expect(question.accepts('비싼'), isTrue);
      expect(question.accepts('미루다'), isFalse);
      expect(question.isClose('연기하다 미루다'), isFalse,
          reason: '맞은 답은 거의 맞은 답이 아니다');
    });
  });

  // 괄호 덧말과 '~을' 같은 틀 표시는 안 적어도 된다. 그러면 힌트와 틀린 글자
  // 짚기도 그 글자를 빼고 봐야 한다(2026-12-12). 재 보니 '(값이) 비싼'의 힌트가
  // '(값·) ··'였고(덧말의 글자를 첫 글자로 보였다), '~을 기대하다'에 '기대하디'를
  // 적으면 '을'을 틀렸다고 짚었다.
  group('안 적어도 되는 글자', () {
    test('괄호 덧말과 틀 표시의 자리를 찾는다', () {
      expect(optionalAnswerLetters('(값이) 비싼'), {0, 1, 2, 3});
      expect(optionalAnswerLetters('포기하다 (give up)'),
          {5, 6, 7, 8, 9, 10, 11, 12, 13});
      expect(optionalAnswerLetters('~을 기대하다'), {0, 1});
      expect(optionalAnswerLetters('~을/를 돌보다, ～에 기대다'), {0, 1, 2, 3, 10, 11});
      expect(optionalAnswerLetters('(구어) ~을 기대하다'), {0, 1, 2, 3, 5, 6});
      // 덧말에 바로 붙은 틀 표시도 찾는다. 덧말을 뗀 뒤에 보면 낱말 맨 앞이다
      // (받아 주는 규칙 typedAnswerFits와 같게 본다).
      expect(optionalAnswerLetters('(구어)~을 기대하다'), {0, 1, 2, 3, 4, 5});
      expect(typedAnswerFits('기대하다', '(구어)~을 기대하다'), isTrue);
      expect(optionalAnswerLetters('미루다, 연기하다'), isEmpty);
      expect(optionalAnswerLetters('약 10~20분'), isEmpty,
          reason: '낱말 가운데의 물결표는 틀 표시가 아니다');
      expect(optionalAnswerLetters(''), isEmpty);
    });

    test('그것을 빼면 적을 글자가 없는 정답은 전부 적어야 한다', () {
      expect(optionalAnswerLetters('(동사)'), isEmpty);
      expect(optionalAnswerLetters('~하다'), isEmpty);
      expect(optionalAnswerLetters('(구어) ~하다'), isEmpty);
      expect(optionalAnswerLetters('(동사), (명사)'), isEmpty);
    });

    test('글자 번호는 이모지처럼 두 칸짜리 글자가 있어도 글자 단위다', () {
      // '😀'는 코드 단위로는 둘이지만 글자로는 하나다.
      expect(optionalAnswerLetters('😀 (웃음) 좋다'), {2, 3, 4, 5});
    });

    test('힌트는 적어야 하는 첫 글자를 보이고, 덧말·틀 표시는 넣지 않는다', () {
      expect(firstLetterHint('(값이) 비싼'), '비·');
      expect(firstLetterHint('포기하다 (give up)'), '포···');
      expect(firstLetterHint('~을 기대하다'), '기···');
      expect(firstLetterHint('~을/를 돌보다, 보살피다'), '돌··, ····');
      expect(firstLetterHint('run (v.)'), 'r··');
      expect(firstLetterHint('be good at ~'), 'b· ···· ··');
      expect(firstLetterHint('  포기하다 (give up)  '), '포···',
          reason: '앞뒤 빈칸을 떼도 자리가 어긋나지 않는다');
      // 덧말에 읽는 법·다른 철자를 적어 둔 단어: 덧말이 곧 답이라 보이면 안 된다.
      expect(firstLetterHint('食べる(たべる)'), '食··');
      expect(firstLetterHint('colour (color)'), 'c·····');
      expect(firstLetterHint('学校【がっこう】'), '学·');
      // 덧말이 빠진 자리에 빈칸이 겹쳐 남지 않는다.
      expect(firstLetterHint('be (very) good'), 'b· ····');
      expect(firstLetterHint('가다 (어디로), 오다'), '가·, ··');
      // 전부 적어야 하는 정답은 예전 그대로다.
      expect(firstLetterHint('(동사)'), '(동·)');
      expect(firstLetterHint('give up'), 'g··· ··');
      // 적을 글자가 하나뿐이면 그것이 곧 정답이라 힌트가 없다.
      expect(firstLetterHint('(값이) 큰'), '');
    });

    test('읽어 주는 힌트도 적어야 하는 글자만 센다', () {
      expect(firstLetterHintSpoken('(값이) 비싼'), '첫 글자 비, 모두 2글자');
      expect(firstLetterHintSpoken('~을 기대하다'), '첫 글자 기, 모두 4글자');
      expect(firstLetterHintSpoken('포기하다 (give up)'), '첫 글자 포, 모두 4글자');
      expect(firstLetterHintSpoken('(동사)'), '첫 글자 동, 모두 2글자');
      expect(firstLetterHintSpoken('(값이) 큰'), '');
    });

    test('틀린 글자는 적어야 하는 글자에서만 짚는다', () {
      expect(missedAnswerLetters('비산', '(값이) 비싼'), {6});
      expect(missedAnswerLetters('값이 비산', '(값이) 비싼'), {6},
          reason: '덧말을 적었어도 같다');
      expect(missedAnswerLetters('기대하디', '~을 기대하다'), {6});
      expect(missedAnswerLetters('을 기대하디', '~을 기대하다'), {6});
      expect(missedAnswerLetters('포기하디', '포기하다 (give up)'), {3});
      expect(missedAnswerLetters('rnu', 'run (v.)'), {1});
      expect(missedAnswerLetters('동시', '(동사)'), {2}, reason: '전부 적어야 하는 정답');
      expect(missedAnswerLetters('비싼', '(값이) 비싼'), isEmpty);
    });

    test("덧말을 빼고 글자 하나 차이여도 '거의 맞았어요'다", () {
      const withNote = WordTypingQuestion(
          wordId: 'a', prompt: 'give up', answer: '포기하다 (give up)');
      expect(withNote.isClose('포기하디'), isTrue);
      expect(withNote.isClose('포기하다'), isFalse, reason: '맞은 답이다');
      expect(withNote.isClose('포기'), isFalse);
      const withMark = WordTypingQuestion(
          wordId: 'b', prompt: 'look forward to', answer: '~을 기대하다');
      expect(withMark.isClose('기대하디'), isTrue);
      expect(withMark.isClose('을 기대하디'), isTrue);
      const also = WordTypingQuestion(
        wordId: 'c',
        prompt: 'quit',
        answer: '그만두다',
        alsoAccepted: ['포기하다 (구어)'],
      );
      expect(also.isClose('포기하디'), isTrue);
      const short = WordTypingQuestion(
          wordId: 'd', prompt: 'expensive', answer: '(값이) 비싼');
      expect(short.isClose('비산'), isFalse, reason: '짧은 정답은 보지 않는다');
    });
  });

  // 낱뜻의 차례를 바꿔 적어도 맞다. 그러면 틀렸을 때 짚는 글자도 적은 차례에
  // 맞춰 봐야 한다(2026-12-12). 재 보니 '미루다, 연기하다'에 '연기하다 미루디'를
  // 적으면 '미루다' 석 자를 다 짚었다(틀린 것은 '디' 하나다).
  group('차례를 바꿔 적은 답의 틀린 글자', () {
    test('적은 차례에 맞춰 짚는다', () {
      expect(missedAnswerLetters('연기하다 미루디', '미루다, 연기하다'), {2});
      expect(missedAnswerLetters('깨지기 쉬운 잘 부러지느', '잘 부러지는, 깨지기 쉬운'), {5});
      expect(missedAnswerLetters('c bx a', 'a; bb / c'), {4});
      // 적어 둔 차례대로 적은 것은 예전과 같다.
      expect(missedAnswerLetters('미루디 연기하다', '미루다, 연기하다'), {2});
      expect(missedAnswerLetters('sugestin', 'suggestion'), {3, 8});
    });

    test('빠뜨린 낱뜻은 통째로 짚는다', () {
      expect(missedAnswerLetters('연기하다', '미루다, 연기하다'), {0, 1, 2});
      expect(missedAnswerLetters('미루다', '미루다, 연기하다'), isEmpty,
          reason: '절반을 못 적었으면 짚지 않는다(거의 다 짚이면 알려 주는 것이 없다)');
    });

    test('쉼표가 겹치거나 끝에 붙어도 빈 낱뜻을 세지 않는다', () {
      // 빈 낱뜻까지 세면 넷을 넘어 차례를 안 바꿔 본다.
      expect(
          missedAnswerLetters(
              'bbbb aaaa cccc dddx', 'aaaa,, bbbb,; cccc, dddd'),
          {23});
      expect(
          missedAnswerLetters('bbbb aaaa cccc dddx', 'aaaa, bbbb, cccc, dddd,'),
          {21});
      const trailing = WordTypingQuestion(
          wordId: 'a', prompt: 'x', answer: 'aaaa, bbbb, cccc, dddd,');
      expect(trailing.isClose('bbbb aaaa cccc dddx'), isTrue);
    });

    test('똑같이 맞으면 적어 둔 차례로 짚는다', () {
      // 'ab'는 'ab, ba'의 어느 차례로 봐도 두 글자가 맞는다.
      expect(missedAnswerLetters('ab', 'ab, ba'), {4, 5});
    });

    test('덧말 안의 쉼표에서는 낱뜻을 가르지 않는다', () {
      expect(missedAnswerLetters('마시다 먹디', '먹다 (밥, 음식을), 마시다'), {1});
      // 덧말이 낱뜻 가운데에 끼어 있어도 한 낱뜻이다. 둘로 가르면 앞뒤를 바꿔
      // 적은 것('좋다 아주')이 다 맞은 것처럼 보인다.
      expect(missedAnswerLetters('좋다 아주', '아주 (정말, 매우) 좋다'), hasLength(2));
    });

    test('낱뜻이 넷까지는 차례를 바꿔 보고, 더 많으면 적어 둔 차례로만 본다', () {
      expect(typedReorderMaxParts, 4);
      expect(
          missedAnswerLetters('bbbb aaaa cccc dddx', 'aaaa, bbbb, cccc, dddd'),
          {21});
      expect(
          missedAnswerLetters(
              'bbbb aaaa cccc dddd eeee', 'aaaa, bbbb, cccc, dddd, eeee'),
          hasLength(4),
          reason: '차례를 안 바꿔 보니 한 낱뜻이 통째로 짚인다');
    });

    test("차례를 바꿔 적고 글자 하나가 다르면 '거의 맞았어요'다", () {
      const question = WordTypingQuestion(
          wordId: 'a', prompt: 'postpone', answer: '미루다, 연기하다');
      expect(question.isClose('연기하다 미루디'), isTrue);
      expect(question.isClose('미루디 연기하다'), isTrue);
      expect(question.isClose('연기하다 미루다'), isFalse, reason: '맞은 답이다');
      expect(question.isClose('연기 미루'), isFalse);
      const withNote = WordTypingQuestion(
          wordId: 'b', prompt: 'expensive', answer: '(값이) 비싼, 높은 가격의');
      expect(withNote.isClose('높은 가격의 비산'), isTrue, reason: '덧말을 빼고 차례를 바꿔도');
      const many = WordTypingQuestion(
          wordId: 'c', prompt: 'x', answer: 'aaaa, bbbb, cccc, dddd, eeee');
      expect(many.isClose('bbbb aaaa cccc dddd eeex'), isFalse,
          reason: '낱뜻이 많으면 차례를 바꿔 보지 않는다');
      expect(many.isClose('aaaa bbbb cccc dddd eeex'), isTrue);
    });
  });

  // 스펠링 쓰기는 자판이 답을 알려 주지 않게 추천을 끈다. 그런데 안드로이드는
  // '추천 끔'을 비밀번호 칸 방식으로 넘겨받아 영문 전용 자판을 띄운다
  // (2026-12-12, Flutter 엔진 TextInputPlugin.java로 확인). 일본어·중국어 답은
  // 아예 못 적는다. 영문 자판으로 적을 수 있는 답일 때만 끈다.
  group('영문 자판으로 적을 수 있는 답', () {
    test('로마자로만 된 답은 그렇다', () {
      expect(typedWithLatinKeys('nervous'), isTrue);
      expect(typedWithLatinKeys('Give up'), isTrue);
      expect(typedWithLatinKeys("don't"), isTrue);
      expect(typedWithLatinKeys('café'), isTrue);
      expect(typedWithLatinKeys('naïve über señor'), isTrue);
      expect(typedWithLatinKeys('Tiếng Việt'), isTrue);
      expect(typedWithLatinKeys('cafe\u0301'), isTrue, reason: '따로 붙인 악센트');
      expect(typedWithLatinKeys('route 66'), isTrue, reason: '숫자는 어느 자판에나 있다');
      expect(typedWithLatinKeys('ＯＫ'), isTrue, reason: "전각은 'OK'로 적어도 맞다");
      expect(typedWithLatinKeys('ｒｏｕｔｅ ６６'), isTrue, reason: '전각 숫자도');
      expect(typedWithLatinKeys('C++'), isTrue, reason: '기호');
      expect(typedWithLatinKeys(''), isTrue);
      expect(typedWithLatinKeys('?!'), isTrue);
    });

    test('다른 글자가 하나라도 들면 아니다', () {
      expect(typedWithLatinKeys('食べる'), isFalse);
      expect(typedWithLatinKeys('コーヒー'), isFalse);
      expect(typedWithLatinKeys('ありがとう'), isFalse);
      expect(typedWithLatinKeys('你好'), isFalse);
      expect(typedWithLatinKeys('Tシャツ'), isFalse);
      expect(typedWithLatinKeys('10時'), isFalse);
      expect(typedWithLatinKeys('안녕'), isFalse);
      expect(typedWithLatinKeys('привет'), isFalse);
      expect(typedWithLatinKeys('γεια'), isFalse);
      expect(typedWithLatinKeys('สวัสดี'), isFalse);
    });
  });

  // 오타쯤으로 틀린 것을 알려 준다(2026-12-11). 맞은 것으로 치지는 않는다.
  group('거의 맞은 답', () {
    test('글자 하나가 빠지거나, 더 있거나, 다르거나, 이웃한 둘이 뒤바뀌면 거의 맞았다', () {
      expect(typedAnswerIsClose('nervos', 'nervous'), isTrue, reason: '하나 빠짐');
      expect(typedAnswerIsClose('nervouss', 'nervous'), isTrue, reason: '하나 더');
      expect(typedAnswerIsClose('nervoas', 'nervous'), isTrue, reason: '하나 다름');
      expect(typedAnswerIsClose('nevrous', 'nervous'), isTrue, reason: '뒤바뀜');
      expect(typedAnswerIsClose('ervous', 'nervous'), isTrue, reason: '맨 앞 빠짐');
      expect(typedAnswerIsClose('nervou', 'nervous'), isTrue, reason: '맨 끝 빠짐');
      expect(typedAnswerIsClose(' Nervos! ', 'nervous'), isTrue,
          reason: '대소문자·띄어쓰기·부호는 보지 않는다');
      expect(typedAnswerIsClose('잘 부러지는 깨지기 쉬움', '잘 부러지는, 깨지기 쉬운'), isTrue);
    });

    test('둘 넘게 다르면 거의 맞은 것이 아니다', () {
      expect(typedAnswerIsClose('nervs', 'nervous'), isFalse, reason: '둘 빠짐');
      expect(typedAnswerIsClose('narvoas', 'nervous'), isFalse, reason: '둘 다름');
      expect(typedAnswerIsClose('nrevuos', 'nervous'), isFalse,
          reason: '두 군데 뒤바뀜');
      expect(typedAnswerIsClose('suovren', 'nervous'), isFalse);
      expect(typedAnswerIsClose('nurvoes', 'nervous'), isFalse,
          reason: '떨어진 두 글자가 뒤바뀐 것은 오타 하나가 아니다');
      expect(typedAnswerIsClose('nxyvous', 'nervous'), isFalse,
          reason: '이웃한 두 글자가 다 다르다');
      expect(typedAnswerIsClose('narvos', 'nervous'), isFalse,
          reason: '하나 빠지고 하나 다르다');
      expect(typedAnswerIsClose('nervousxx', 'nervous'), isFalse,
          reason: '둘 더 적었다');
      expect(typedAnswerIsClose('', 'nervous'), isFalse);
    });

    test('똑같으면 거의가 아니라 맞은 것이고, 짧은 말은 보지 않는다', () {
      expect(typedAnswerIsClose('nervous', 'nervous'), isFalse);
      expect(typedCloseMinLength, 4);
      expect(typedAnswerIsClose('cut', 'cat'), isFalse);
      expect(typedAnswerIsClose('긴장', '긴장한'), isFalse, reason: '세 글자');
      expect(typedAnswerIsClose('hugee', 'huge'), isTrue, reason: '네 글자부터');
    });

    test('문제는 다른 정답과도 견준다. 맞은 답은 거의가 아니다', () {
      const q = WordTypingQuestion(
          wordId: 'a',
          prompt: '깨지기 쉬운',
          answer: 'fragile',
          alsoAccepted: ['brittle']);
      expect(q.isClose('fragil'), isTrue);
      expect(q.isClose('britle'), isTrue);
      expect(q.isClose('brittle'), isFalse, reason: '맞은 답이다');
      expect(q.isClose('nervous'), isFalse);
      expect(q.accepts('fragil'), isFalse, reason: '거의 맞아도 틀린 것이다');

      // 다른 정답을 그대로 적었으면, 그것이 정답과 한 글자 차이여도 맞은 것이다.
      const spelling = WordTypingQuestion(
          wordId: 'b', prompt: '색', answer: 'color', alsoAccepted: ['colour']);
      expect(spelling.accepts('colour'), isTrue);
      expect(spelling.isClose('colour'), isFalse);
    });
  });

  // 틀린 답에 정답을 보일 때, 어느 글자를 빠뜨렸거나 다르게 적었는지 밑줄로
  // 짚는다(2026-12-11). 여기서는 그 자리를 고르는 것만 본다.
  group('틀린 글자 짚기', () {
    test('빠뜨린 글자, 다르게 적은 글자의 자리를 정답에서 짚는다', () {
      expect(missedAnswerLetters('nervos', 'nervous'), {5}, reason: 'u');
      expect(missedAnswerLetters('narvous', 'nervous'), {1}, reason: 'e');
      expect(missedAnswerLetters('shedul', 'schedule'), {1, 7}, reason: 'c, e');
      expect(missedAnswerLetters('ervous', 'nervous'), {0}, reason: '첫 글자');
      expect(missedAnswerLetters('nervou', 'nervous'), {6}, reason: '끝 글자');
      expect(missedAnswerLetters('britle', 'brittle'), {4},
          reason: '같은 글자가 이어지면 뒤의 것');
      expect(missedAnswerLetters('recieve', 'receive'), {3},
          reason: '뒤바뀐 두 글자는 앞의 것 하나만 짚인다(e i → i e)');
      expect(missedAnswerLetters('깨지기 쉬움', '깨지기 쉬운'), {5});
      expect(missedAnswerLetters('たべた', 'たべる'), {2});
    });

    test('대소문자·띄어쓰기·부호는 안 보고, 자리는 정답의 원래 글자로 센다', () {
      expect(missedAnswerLetters('giv up', 'Give up!'), {3});
      expect(missedAnswerLetters('GIVEUP', 'give up'), isEmpty);
      // 적은 답 쪽도 같다: 대문자로 적었거나 사이에 부호·빈칸을 넣었어도 같은
      // 글자로 본다.
      expect(missedAnswerLetters('NERVOS', 'nervous'), {5});
      expect(missedAnswerLetters('n-e r.v!os', 'nervous'), {5});
      expect(missedAnswerLetters('dont giv up', "Don't give up"), {9});
      // 한 글자가 코드 둘인 글자(이모지 옆의 글자)도 글자 하나로 센다.
      expect(missedAnswerLetters('𠮷野屋', '𠮷野家'), {2});
    });

    test('짚어 줄 것이 없으면 비운다', () {
      expect(missedAnswerLetters('nervous', 'nervous'), isEmpty, reason: '맞았다');
      expect(missedAnswerLetters('', 'nervous'), isEmpty, reason: '안 적었다');
      expect(missedAnswerLetters('  ?! ', 'nervous'), isEmpty);
      expect(missedAnswerLetters('nervouss', 'nervous'), isEmpty,
          reason: '정답의 글자는 다 적었다(더 적었을 뿐)');
      expect(missedAnswerLetters('nervous', '!!'), isEmpty,
          reason: '견줄 글자가 없다');
      expect(missedAnswerLetters('happy', 'nervous'), isEmpty,
          reason: '다른 말이다 - 거의 다 밑줄이면 알려 주는 것이 없다');
    });

    test('맞게 적은 글자가 정답의 절반은 되어야 짚는다', () {
      // 여덟 글자 가운데 넷이 맞으면 짚고, 셋이면 안 짚는다.
      expect(missedAnswerLetters('sche', 'schedule'), {4, 5, 6, 7});
      expect(missedAnswerLetters('sch', 'schedule'), isEmpty);
    });

    test('너무 길면 견주지 않는다', () {
      final answer = 'a' * typedDiffMaxLength;
      expect(missedAnswerLetters('${'a' * (typedDiffMaxLength - 1)}b', answer),
          {typedDiffMaxLength - 1});
      expect(missedAnswerLetters('${'a' * typedDiffMaxLength}b', '${answer}c'),
          isEmpty,
          reason: '정답이 길다');
      expect(
          missedAnswerLetters('a' * typedDiffMaxLength, '${answer}c'), isEmpty,
          reason: '적은 답은 안 길어도 정답이 길면 견주지 않는다');
      // 길이는 견주는 글자만 센다. 빈칸을 섞어 적어 글이 길어져도 견준다.
      expect(
          missedAnswerLetters('a ' * (typedDiffMaxLength - 1),
              '${'a' * (typedDiffMaxLength - 1)}b'),
          {typedDiffMaxLength - 1});
      expect(
          missedAnswerLetters('${'a' * typedDiffMaxLength}b',
              '${'a' * (typedDiffMaxLength - 1)}c'),
          isEmpty,
          reason: '적은 답이 길다');
    });

    test('아무 글이나 넣어도: 짚은 자리는 정답 안이고, 그 글자를 빼면 적은 답에 차례대로 들어 있다', () {
      const letters = ['a', 'b', 'c', 'A', ' ', '-', '가', '나', 'é'];
      final rng = Random(7);
      String pick() => [
            for (var i = 0; i < rng.nextInt(9); i++)
              letters[rng.nextInt(letters.length)],
          ].join();
      String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s-]'), '');
      for (var round = 0; round < 3000; round++) {
        final typed = pick();
        final answer = pick();
        final missed = missedAnswerLetters(typed, answer);
        final runes = answer.runes.toList();
        final why = "'$typed' / '$answer' → $missed";
        expect(missed.every((i) => i >= 0 && i < runes.length), isTrue,
            reason: why);
        // 짚은 글자를 뺀 정답이 적은 답에 차례대로 들어 있어야 한다.
        final kept = norm(String.fromCharCodes([
          for (var i = 0; i < runes.length; i++)
            if (!missed.contains(i)) runes[i],
        ]));
        if (missed.isEmpty) continue;
        final got = norm(typed);
        var at = 0;
        for (final letter in kept.split('')) {
          at = got.indexOf(letter, at) + 1;
          expect(at, greaterThan(0), reason: '$why: $letter가 적은 답에 없다');
        }
        expect(kept.length * 2, greaterThanOrEqualTo(norm(answer).length),
            reason: '$why: 절반도 안 맞았는데 짚었다');
      }
    });
  });

  group('쓰기 게임 문제', () {
    final words = [
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', ''), // 뜻 없음
    ];

    test('스펠링 쓰기: 뜻을 보여 주고 단어를 적게 한다', () {
      final questions = buildSpellingQuestions(words: words, random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b'});
      final q = questions.firstWhere((q) => q.wordId == 'a');
      expect(q.prompt, '긴장한');
      expect(q.answer, 'nervous');
      expect(q.hint, isEmpty, reason: '발음 적은 글은 답을 알려 준다');
    });

    test('뜻 그대로 쓰기: 단어를 보여 주고 뜻을 적게 한다', () {
      final questions =
          buildMeaningTypingQuestions(words: words, random: Random(1));
      expect({for (final q in questions) q.wordId}, {'a', 'b'});
      final q = questions.firstWhere((q) => q.wordId == 'b');
      expect(q.prompt, 'schedule');
      expect(q.answer, '일정');
    });

    // 보여 준 글만으로 가릴 수 없는 답은 어느 쪽을 적어도 맞다(2026-12-11).
    final lookalikes = [
      _word('brittle', 'brittle', '잘 부러지는, 깨지기 쉬운'),
      _word('fragile', 'fragile', '깨지기 쉬운'),
      _word('bank1', 'bank', '은행'),
      _word('bank2', 'Bank', '둑'),
      _word('a', 'nervous', '긴장한'),
    ];
    WordTypingQuestion of(List<WordTypingQuestion> questions, String id) =>
        questions.firstWhere((q) => q.wordId == id);

    test('스펠링 쓰기: 뜻이 겹치는 다른 단어를 적어도 맞다', () {
      final questions =
          buildSpellingQuestions(words: lookalikes, random: Random(1));
      final fragile = of(questions, 'fragile');
      expect(fragile.answer, 'fragile');
      expect(fragile.accepts('fragile'), isTrue);
      expect(fragile.accepts(' Brittle '), isTrue);
      expect(fragile.accepts('nervous'), isFalse);
      expect(of(questions, 'brittle').accepts('fragile'), isTrue);
      expect(of(questions, 'a').alsoAccepted, isEmpty);
      expect(of(questions, 'bank1').accepts('nervous'), isFalse,
          reason: '뜻이 다르면 글이 같아도 다른 답이 아니다');
    });

    test('뜻 그대로 쓰기: 글이 같은 단어의 다른 뜻을 적어도 맞다', () {
      final questions =
          buildMeaningTypingQuestions(words: lookalikes, random: Random(1));
      final bank = of(questions, 'bank1');
      expect(bank.answer, '은행');
      expect(bank.accepts('은행'), isTrue);
      expect(bank.accepts('둑'), isTrue);
      expect(bank.accepts('긴장한'), isFalse);
      expect(of(questions, 'bank2').accepts('은행'), isTrue);
      expect(of(questions, 'fragile').alsoAccepted, isEmpty,
          reason: '뜻이 겹쳐도 글이 다르면 다른 단어다');
    });

    test('다른 정답은 pool에서 찾는다. 낼 단어를 걸러도 놓치지 않는다', () {
      final asked = [lookalikes[1], lookalikes[2]]; // fragile, bank1
      expect(
          of(buildSpellingQuestions(words: asked, pool: lookalikes), 'fragile')
              .accepts('brittle'),
          isTrue);
      expect(
          of(buildSpellingQuestions(words: asked), 'fragile')
              .accepts('brittle'),
          isFalse);
      expect(
          of(buildMeaningTypingQuestions(words: asked, pool: lookalikes),
                  'bank1')
              .accepts('둑'),
          isTrue);
      expect(
          of(buildMeaningTypingQuestions(words: asked), 'bank1').accepts('둑'),
          isFalse);
    });

    test('다른 정답이 없으면 정답 하나만 받는다', () {
      const q =
          WordTypingQuestion(wordId: 'a', prompt: '긴장한', answer: 'nervous');
      expect(q.accepts('Nervous'), isTrue);
      expect(q.accepts('nervou'), isFalse);
      expect(q.accepts(''), isFalse);
    });

    test('한 판은 열 문제까지, 복습할 때가 된 단어부터', () {
      final many = [for (var i = 0; i < 15; i++) _word('w$i', 'word$i', '뜻$i')];
      for (var seed = 0; seed < 5; seed++) {
        final questions = buildSpellingQuestions(
            words: many, dueIds: const {'w13', 'w14'}, random: Random(seed));
        expect(questions, hasLength(wordGameQuestionCount));
        expect({for (final q in questions.take(2)) q.wordId}, {'w13', 'w14'});
      }
    });
  });

  // 맞게 골랐는데 틀렸다는 말을 듣지 않게 한다(2026-12-11).
  group('정답으로도 맞는 것은 틀린 보기로 내지 않는다', () {
    test('뜻 글의 낱뜻을 나눠 견준다', () {
      expect(meaningParts('잘 부러지는, 깨지기 쉬운'), {'잘부러지는', '깨지기쉬운'});
      expect(meaningsOverlap('잘 부러지는, 깨지기 쉬운', '깨지기쉬운'), isTrue);
      expect(meaningsOverlap('약한 / 깨지기 쉬운', '깨지기 쉬운; 섬세한'), isTrue);
      expect(meaningsOverlap('Fragile', 'fragile · weak'), isTrue);
      expect(meaningsOverlap('긴장한', '긴장'), isFalse, reason: '일부만 같은 것은 다른 뜻이다');
      expect(meaningsOverlap('', ''), isFalse);
      expect(meaningsOverlap(', ', '긴장한'), isFalse);
    });

    final words = [
      _word('brittle', 'brittle', '잘 부러지는, 깨지기 쉬운'),
      _word('fragile', 'fragile', '깨지기 쉬운'),
      _word('bank1', 'bank', '은행'),
      _word('bank2', 'Bank', '둑'), // 글이 같은 단어를 뜻만 달리 모았다
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
    ];

    // 끝만 다른 한글 뜻(좋다·좋은, 크다·큰, 긴장한·긴장하다)은 같은 뜻이다
    // (2026-12-12). 실제 같은 단어로 문제를 만들어 읽어 보니 'OK'의 보기에
    // '좋아'(정답)와 '좋다'(틀린 보기)가 같이 나왔다. 틀린 보기·틀린 짝을 고를
    // 때는 끝을 떼고 견준다. 적은 답을 받아 줄 때는 엄격한 쪽 그대로다.
    test('끝만 다른 한글 뜻은 같은 뜻으로 본다', () {
      expect(meaningsNearlyOverlap('좋다', '좋은'), isTrue);
      expect(meaningsNearlyOverlap('크다', '큰'), isTrue);
      expect(meaningsNearlyOverlap('긴장한', '긴장하다'), isTrue);
      expect(meaningsNearlyOverlap('예쁜, 고운', '예쁘다'), isTrue);
      expect(meaningsNearlyOverlap('먹다', '먹는'), isTrue);
      expect(meaningsNearlyOverlap('크게 기대하다', '기대하는'), isFalse,
          reason: '앞에 다른 말이 붙었다');
      // '~을' 같은 틀 표시는 다른 말이 아니다(2026-12-12에 바꿨다).
      expect(meaningsNearlyOverlap('~을 기대하다', '기대하는'), isTrue);
      expect(meaningsNearlyOverlap('잘 부러지는, 깨지기 쉬운', '깨지기쉬운'), isTrue,
          reason: '글자 그대로 같은 것도 물론 겹친다');
      // 다른 말은 다른 말이다.
      expect(meaningsNearlyOverlap('긴장한', '긴장'), isFalse, reason: '이름씨와는 다르다');
      expect(meaningsNearlyOverlap('일본', '일본어'), isFalse);
      expect(meaningsNearlyOverlap('좋다', '싫다'), isFalse);
      expect(meaningsNearlyOverlap('good', 'goods'), isFalse,
          reason: '한글의 끝만 뗀다');
      expect(meaningsNearlyOverlap('', ''), isFalse);
      expect(meaningsNearlyOverlap('다', '은'), isFalse,
          reason: '뗄 것만 있는 글은 그대로 둔다');
      // 엄격한 쪽은 그대로다.
      expect(meaningsOverlap('좋다', '좋은'), isFalse);
    });

    // 괄호 덧말과 '~을' 같은 틀 표시만 다른 뜻도 같은 뜻이다(2026-12-12). 재
    // 보니 'pricey'의 보기에 '비싼'(정답)과 '(값이) 비싼'(틀린 보기)이 같이
    // 나왔다.
    test('덧말·틀 표시만 다른 뜻은 같은 뜻으로 본다', () {
      expect(meaningsNearlyOverlap('(값이) 비싼', '비싼'), isTrue);
      expect(meaningsNearlyOverlap('비싼', '(값이) 비싼'), isTrue);
      expect(meaningsNearlyOverlap('~을 기대하다', '기대하다'), isTrue);
      expect(meaningsNearlyOverlap('포기하다 (give up)', '포기하다'), isTrue);
      expect(meaningsNearlyOverlap('(값이) 비싼', '비싸다'), isTrue,
          reason: '덧말을 떼고 끝도 뗀다');
      expect(meaningsNearlyOverlap('먹다 (밥, 음식을)', '먹다'), isTrue,
          reason: '덧말 안의 쉼표에서 끊기지 않는다');
      expect(meaningsNearlyOverlap('은행 (나무)', '은행 (금융)'), isTrue,
          reason: '보이는 말이 같으면 같이 내지 않는다');
      expect(meaningsNearlyOverlap('(구어) ~을 기대하다', '기대하는'), isTrue);
      expect(meaningsNearlyOverlap('（값이） 비싼', '비싼'), isTrue, reason: '전각 괄호');
      expect(meaningsNearlyOverlap('[구어] 먹다', '먹다'), isTrue, reason: '꺾쇠 괄호');
      expect(meaningsNearlyOverlap('～에 의존하다', '의존하다'), isTrue,
          reason: '전각 물결표');
      expect(meaningsNearlyOverlap('〜에 의존하다', '의존하다'), isTrue, reason: '물결 줄표');
      // 덧말·틀 표시를 적은 꼴과도 여전히 겹친다.
      expect(meaningsNearlyOverlap('(값이) 비싼', '값이 비싼'), isTrue);
      expect(meaningsNearlyOverlap('~을 기대하다', '을 기대하다'), isTrue);
      // 덧말만 같은 것은 겹치는 것이 아니다.
      expect(meaningsNearlyOverlap('(값이) 비싼', '값이'), isFalse);
      expect(meaningsNearlyOverlap('포기하다 (give up)', 'give up'), isFalse);
      expect(meaningsNearlyOverlap('(구어) 먹다', '(구어) 가다'), isFalse);
      // 뜻이 덧말뿐이면 그것으로 본다.
      expect(meaningsNearlyOverlap('(동사)', '동사'), isTrue);
      expect(meaningRoots('(동사)'), {'동사'});
      // 엄격한 쪽은 그대로다 - 적은 답을 받아 줄 때는 덧말이 뜻을 가른다.
      expect(meaningsOverlap('(값이) 비싼', '비싼'), isFalse);
      expect(meaningsOverlap('은행 (나무)', '은행 (금융)'), isFalse);
    });

    final noteWords = [
      _word('expensive', 'expensive', '(값이) 비싼',
          example: 'That bag is too expensive.'),
      _word('pricey', 'pricey', '비싼'),
      _word('look', 'look forward to', '~을 기대하다'),
      _word('expect', 'expect', '기대하다'),
      _word('give up', 'give up', '포기하다 (give up)'),
      _word('quit', 'quit', '포기하다'),
      _word('schedule', 'schedule', '일정'),
      _word('weather', 'weather', '날씨'),
      _word('advice', 'advice', '조언'),
      _word('opinion', 'opinion', '의견'),
    ];
    const notePairs = [
      ('(값이) 비싼', '비싼'),
      ('~을 기대하다', '기대하다'),
      ('포기하다 (give up)', '포기하다'),
    ];

    test('덧말만 다른 뜻은 한 문제의 보기에 같이 나오지 않는다(정답과도, 틀린 보기끼리도)', () {
      for (var seed = 0; seed < 80; seed++) {
        final questions = buildMeaningQuestions(
            words: noteWords, random: Random(seed), count: noteWords.length);
        expect(questions, hasLength(noteWords.length));
        for (final q in questions) {
          for (final (a, b) in notePairs) {
            expect(q.choices.contains(a) && q.choices.contains(b), isFalse,
                reason: '씨앗 $seed, ${q.prompt} → ${q.choices}');
          }
          expect(q.choices, hasLength(wordGameChoiceCount),
              reason: '씨앗 $seed: 다른 단어가 넉넉하니 보기는 넷이다');
        }
      }
    });

    test('덧말만 다른 뜻: OX의 틀린 짝·예문 빈칸의 보기·짝 맞추기 판에도 같이 안 나온다', () {
      for (var seed = 0; seed < 80; seed++) {
        for (final q in buildTrueFalseQuestions(
            words: noteWords, random: Random(seed), count: noteWords.length)) {
          if (q.answerIndex == 0) continue;
          final shown = q.prompt.split('\n').last;
          if (q.wordId == 'pricey') expect(shown, isNot('(값이) 비싼'));
          if (q.wordId == 'expensive') expect(shown, isNot('비싼'));
          if (q.wordId == 'expect') expect(shown, isNot('~을 기대하다'));
          if (q.wordId == 'quit') expect(shown, isNot('포기하다 (give up)'));
        }
        final cloze = buildClozeQuestions(
                words: noteWords, language: '영어', random: Random(seed))
            .single;
        expect(cloze.answer, 'expensive');
        expect(cloze.choices, isNot(contains('pricey')), reason: '씨앗 $seed');
        final texts = {
          for (final card
              in buildMatchCards(words: noteWords, random: Random(seed)))
            card.text,
        };
        for (final (a, b) in notePairs) {
          expect(texts.containsAll([a, b]), isFalse,
              reason: '씨앗 $seed: $texts');
        }
      }
    });

    test('스펠링 쓰기는 덧말이 다르면 같이 받지 않는다(덧말이 뜻을 가를 수 있다)', () {
      final words = [
        _word('ginkgo', 'ginkgo', '은행 (나무)'),
        _word('bank', 'bank', '은행 (금융)'),
        _word('c', 'schedule', '일정'),
      ];
      final questions = buildSpellingQuestions(words: words, random: Random(1));
      expect(questions.firstWhere((q) => q.wordId == 'ginkgo').alsoAccepted,
          isEmpty);
    });

    // 사용자가 '유의어'로 적어 둔 단어(2026-12-12). big의 유의어에 large를 적어
    // 두고 large도 따로 모았으면, big 문제에서 large(와 그 뜻)는 틀린 보기가
    // 아니다 - 사용자가 같은 뜻이라고 적어 둔 것이다. 재 보니 200판 가운데
    // 예문 빈칸은 79번, 뜻 고르기는 75번 틀린 보기로 나왔다.
    final synonymWords = [
      // 유의어는 대소문자·앞뒤 빈칸이 달라도 같은 말이다.
      MyWord(
          id: 'big',
          language: '영어',
          word: 'big',
          meaning: '큰',
          example: 'They live in a big house.',
          synonyms: const ['Large', ' huge ']),
      _word('large', 'large', '커다란', example: 'A large dog ran by.'),
      // 모은 단어 쪽이 대문자로 시작해도 같은 말이다.
      _word('huge', 'Huge', '거대한', example: 'It was a huge mistake.'),
      _word('nervous', 'nervous', '긴장한'),
      _word('schedule', 'schedule', '일정'),
      _word('trend', 'trend', '경향'),
      _word('weather', 'weather', '날씨'),
      _word('advice', 'advice', '조언'),
      _word('opinion', 'opinion', '의견'),
      _word('receipt', 'receipt', '영수증'),
    ];

    test('유의어로 적어 둔 단어의 뜻은 뜻 고르기·OX의 틀린 보기가 아니다(어느 쪽에 적었든)', () {
      for (var seed = 0; seed < 80; seed++) {
        for (final q in buildMeaningQuestions(
            words: synonymWords, random: Random(seed))) {
          if (q.wordId == 'big') {
            expect(q.choices, isNot(contains('커다란')), reason: '씨앗 $seed');
            expect(q.choices, isNot(contains('거대한')), reason: '씨앗 $seed');
            expect(q.choices, hasLength(wordGameChoiceCount));
          }
          // large에는 big을 안 적었지만, big에 large를 적어 두었다.
          if (q.wordId == 'large' || q.wordId == 'huge') {
            expect(q.choices, isNot(contains('큰')), reason: '씨앗 $seed');
          }
        }
        for (final q in buildTrueFalseQuestions(
            words: synonymWords, random: Random(seed))) {
          if (q.answerIndex == 0) continue;
          final shown = q.prompt.split('\n').last;
          if (q.wordId == 'big') {
            expect(shown, isNot(anyOf('커다란', '거대한')), reason: '씨앗 $seed');
          }
          if (q.wordId == 'large' || q.wordId == 'huge') {
            expect(shown, isNot('큰'), reason: '씨앗 $seed');
          }
        }
      }
    });

    test('유의어로 적어 둔 단어는 예문 빈칸의 틀린 보기가 아니다(어느 쪽에 적었든)', () {
      for (var seed = 0; seed < 80; seed++) {
        for (final q in buildClozeQuestions(
            words: synonymWords, language: '영어', random: Random(seed))) {
          if (q.wordId == 'big') {
            expect(q.choices, isNot(contains('large')), reason: '씨앗 $seed');
            expect(q.choices, isNot(contains('Huge')), reason: '씨앗 $seed');
            expect(q.choices, hasLength(wordGameChoiceCount));
          }
          if (q.wordId == 'large' || q.wordId == 'huge') {
            expect(q.choices, isNot(contains('big')), reason: '씨앗 $seed');
          }
        }
      }
    });

    test('예문 빈칸: 다른 단어가 모자라도 유의어로 적어 둔 단어는 보기로 안 낸다', () {
      // 다른 단어가 셋뿐이라, 유의어를 빼지 않으면 셋이 다 보기가 된다.
      // 유의어는 앞뒤 빈칸과 대소문자가 달라도 같은 말이다.
      final few = [
        MyWord(
            id: 'big',
            language: '영어',
            word: 'big',
            meaning: '큰',
            example: 'They live in a big house.',
            synonyms: const [' Huge ']),
        _word('huge', 'huge', '거대한'),
        _word('schedule', 'schedule', '일정'),
        _word('trend', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 20; seed++) {
        final q = buildClozeQuestions(
                words: few, language: '영어', random: Random(seed))
            .single;
        expect(q.choices, unorderedEquals(['big', 'schedule', 'trend']),
            reason: '씨앗 $seed');
      }
    });

    // 유의어와 모은 단어가 덧말만 다를 때(2026-12-12). 유의어에는 'large'라고
    // 적고 단어는 'large (adj.)'로 모았으면 같은 말이다. 재 보니 100번 가운데
    // 100번 틀린 보기로 나왔다.
    test('유의어와 모은 단어가 덧말만 달라도 같은 말로 본다', () {
      MyWord withSynonyms(String word, String meaning, List<String> synonyms,
              {String example = ''}) =>
          MyWord(
              id: word,
              language: '영어',
              word: word,
              meaning: meaning,
              example: example,
              synonyms: synonyms);
      for (final words in [
        [
          withSynonyms('big', '큰', const ['large'],
              example: 'They live in a big house.'),
          _word('large', 'large (adj.)', '커다란', example: 'A large dog.'),
          _word('schedule', 'schedule', '일정'),
          _word('trend', 'trend', '경향'),
        ],
        [
          // 유의어 쪽에 덧말을 붙였다.
          withSynonyms('big', '큰', const ['large (크기가)'],
              example: 'They live in a big house.'),
          _word('large', 'large', '커다란', example: 'A large dog.'),
          _word('schedule', 'schedule', '일정'),
          _word('trend', 'trend', '경향'),
        ],
      ]) {
        final large = words[1];
        for (var seed = 0; seed < 20; seed++) {
          for (final q in buildClozeQuestions(
              words: words, language: '영어', random: Random(seed))) {
            if (q.wordId == 'big') {
              expect(q.choices, unorderedEquals(['big', 'schedule', 'trend']),
                  reason: '씨앗 $seed');
            }
            if (q.wordId == 'large') {
              expect(q.choices, isNot(contains('big')), reason: '씨앗 $seed');
            }
          }
          for (final q
              in buildMeaningQuestions(words: words, random: Random(seed))) {
            if (q.wordId == 'big') {
              expect(q.choices, isNot(contains(large.meaning)),
                  reason: '씨앗 $seed');
            }
            if (q.wordId == 'large') {
              expect(q.choices, isNot(contains('큰')), reason: '씨앗 $seed');
            }
          }
          final ids = {
            for (final card
                in buildMatchCards(words: words, random: Random(seed)))
              card.wordId,
          };
          expect(ids.containsAll(['big', 'large']), isFalse,
              reason: '씨앗 $seed');
        }
      }
    });

    test('유의어로 적어 둔 단어는 짝 맞추기의 한 판에 같이 놓지 않는다', () {
      var largeAndHuge = 0;
      for (var seed = 0; seed < 80; seed++) {
        final ids = {
          for (final card
              in buildMatchCards(words: synonymWords, random: Random(seed)))
            card.wordId,
        };
        expect(ids.containsAll(['big', 'large']), isFalse, reason: '씨앗 $seed');
        expect(ids.containsAll(['big', 'huge']), isFalse, reason: '씨앗 $seed');
        if (ids.containsAll(['large', 'huge'])) largeAndHuge++;
      }
      expect(largeAndHuge, greaterThan(0),
          reason: 'large와 huge는 서로 유의어로 적지 않았다 - 같이 놓여도 된다');
    });

    test('스펠링 쓰기는 유의어를 정답으로 받지 않는다(엄격한 쪽 그대로)', () {
      final big = buildSpellingQuestions(words: synonymWords, random: Random(1))
          .firstWhere((q) => q.wordId == 'big');
      expect(big.alsoAccepted, isEmpty);
      expect(big.accepts('large'), isFalse);
    });

    test('낱뜻에서 끝을 뗀 꼴', () {
      expect(koreanMeaningRoot('좋다'), '좋');
      expect(koreanMeaningRoot('좋은'), '좋');
      expect(koreanMeaningRoot('먹는'), '먹');
      expect(koreanMeaningRoot('큰'), '크');
      expect(koreanMeaningRoot('예쁜'), '예쁘');
      expect(koreanMeaningRoot('긴장한'), '긴장하');
      expect(koreanMeaningRoot('긴장하다'), '긴장하');
      expect(koreanMeaningRoot('긴장'), '긴장', reason: '받침이 ㄴ이 아니면 그대로');
      expect(koreanMeaningRoot('fragile'), 'fragile');
      // 한글이 아닌 글자는 받침 셈에 넣지 않는다. 넣으면 h로 끝나는 말의 끝
      // 글자가 바뀐다(글자 번호를 28로 나눈 나머지가 우연히 ㄴ 자리다).
      expect(koreanMeaningRoot('fresh'), 'fresh');
      expect(koreanMeaningRoot('English'), 'English');
      expect(koreanMeaningRoot('食べる'), '食べる');
      expect(koreanMeaningRoot('다'), '다');
      expect(koreanMeaningRoot(''), '');
    });

    // 꾸미는 꼴에서 받침이 바뀌거나 빠지는 말. 끝만 떼면 뿌리가 하나로 모이지
    // 않는다('쉽다'는 '쉽', '쉬운'은 '쉬우') - 79쌍 가운데 43쌍을 놓쳤다
    // (2026-12-12).
    test('불규칙하게 바뀌는 말도 같은 말로 본다', () {
      const pairs = [
        // ㅂ이 '우'로.
        ('쉽다', '쉬운'), ('어렵다', '어려운'), ('춥다', '추운'), ('덥다', '더운'),
        ('맵다', '매운'), ('무겁다', '무거운'), ('아름답다', '아름다운'), ('고맙다', '고마운'),
        ('새롭다', '새로운'), ('돕다', '도운'),
        // ㄹ이 빠짐.
        ('길다', '긴'), ('멀다', '먼'), ('힘들다', '힘든'), ('달다', '단'), ('살다', '사는'),
        ('알다', '아는'), ('만들다', '만든'), ('둥글다', '둥근'), ('낯설다', '낯선'),
        // ㅎ이 빠짐.
        ('하얗다', '하얀'), ('노랗다', '노란'), ('빨갛다', '빨간'), ('파랗다', '파란'),
        ('까맣다', '까만'), ('그렇다', '그런'), ('어떻다', '어떤'), ('커다랗다', '커다란'),
        // ㅅ이 빠짐.
        ('낫다', '나은'), ('짓다', '지은'), ('붓다', '부은'),
        // ㄷ이 ㄹ로.
        ('듣다', '들은'), ('걷다', '걸은'), ('묻다', '물은'), ('깨닫다', '깨달은'),
      ];
      for (final (plain, modifier) in pairs) {
        expect(meaningsNearlyOverlap(plain, modifier), isTrue,
            reason: '$plain / $modifier');
        expect(meaningsNearlyOverlap(modifier, plain), isTrue,
            reason: '$modifier / $plain');
      }
    });

    test('규칙대로 바뀌는 말은 전처럼 같은 말이고, 다른 말은 다른 말이다', () {
      for (final (a, b) in const [
        ('크다', '큰'),
        ('좋다', '좋은'),
        ('먹다', '먹는'),
        ('배우다', '배운'),
        ('싸우다', '싸운'),
        ('예쁘다', '예쁜'),
        ('빠르다', '빠른'),
        ('있다', '있는'),
      ]) {
        expect(meaningsNearlyOverlap(a, b), isTrue, reason: '$a / $b');
      }
      for (final (a, b) in const [
        ('크다', '작다'),
        ('쉬운', '어려운'),
        ('추운', '더운'),
        ('긴', '짧은'),
        ('하얀', '까만'),
        ('큰', '거대한'),
        ('빠른', '바른'),
        ('무거운', '무서운'),
        ('새로운', '놀라운'),
        ('사는', '아는'),
        ('높은', '낮은'),
        ('먼', '멀리'),
        ('긴장한', '긴'),
        ('화난', '화'),
        ('쉬운', '쉬다'),
      ]) {
        expect(meaningsNearlyOverlap(a, b), isFalse, reason: '$a / $b');
      }
    });

    test('될 수 있는 뿌리들: 첫째는 끝만 뗀 것, 불규칙이면 본디 뿌리를 더한다', () {
      expect(koreanMeaningRoots('쉬운'), {'쉬우', '쉽'});
      expect(koreanMeaningRoots('사는'), {'사', '살'});
      expect(koreanMeaningRoots('나은'), {'나', '낫'});
      expect(koreanMeaningRoots('들은'), {'들', '듣'});
      expect(koreanMeaningRoots('힘든'), {'힘드', '힘들', '힘듷'});
      expect(koreanMeaningRoots('긴'), {'기', '길', '깋'});
      // 받침이 있는 줄기는 바뀔 것이 없다.
      expect(koreanMeaningRoots('좋은'), {'좋'});
      expect(koreanMeaningRoots('먹는'), {'먹'});
      expect(koreanMeaningRoots('쉽다'), {'쉽'});
      expect(koreanMeaningRoots('행운'), {'행우'},
          reason: '받침이 있는 줄기의 받침을 ㅂ으로 바꾸지 않는다');
      expect(koreanMeaningRoots('맑은'), {'맑'});
      // 꾸미는 꼴이 아니면 그대로다.
      expect(koreanMeaningRoots('긴장'), {'긴장'});
      expect(koreanMeaningRoots('fresh'), {'fresh'});
      expect(koreanMeaningRoots('食べる'), {'食べる'});
      expect(koreanMeaningRoots('a운'), {'a우'},
          reason: '한글이 아닌 줄기에는 받침을 붙이지 않는다');
      expect(koreanMeaningRoots(''), {''});
    });

    final nearWords = [
      _word('good', 'good', '좋은', example: 'This is a good book.'),
      _word('fine', 'fine', '좋다'),
      _word('big', 'big', '큰'),
      _word('large', 'large', '크다'),
      _word('a', 'nervous', '긴장한'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
      _word('d', 'day', '하루'),
    ];

    test('뜻 고르기·OX 퀴즈: 끝만 다른 뜻을 틀린 보기·틀린 짝으로 내지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        for (final q
            in buildMeaningQuestions(words: nearWords, random: Random(seed))) {
          if (q.wordId == 'good') {
            expect(q.choices, isNot(contains('좋다')), reason: '씨앗 $seed');
          }
          if (q.wordId == 'large') {
            expect(q.choices, isNot(contains('큰')), reason: '씨앗 $seed');
          }
        }
        for (final q in buildTrueFalseQuestions(
            words: nearWords, random: Random(seed))) {
          if (q.wordId == 'good' && q.answerIndex == 1) {
            expect(q.prompt, isNot(contains('좋다')), reason: '씨앗 $seed');
          }
        }
      }
    });

    test('예문 빈칸: 끝만 다른 뜻의 단어를 틀린 보기로 내지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        final q = buildClozeQuestions(
                words: nearWords, language: '영어', random: Random(seed))
            .single;
        expect(q.answer, 'good');
        expect(q.choices, isNot(contains('fine')), reason: '씨앗 $seed');
      }
    });

    test('짝 맞추기: 끝만 다른 뜻은 한 판에 하나만 놓는다', () {
      for (var seed = 0; seed < 60; seed++) {
        final texts = {
          for (final card
              in buildMatchCards(words: nearWords, random: Random(seed)))
            card.text,
        };
        expect(texts.containsAll(['좋은', '좋다']), isFalse, reason: '씨앗 $seed');
        expect(texts.containsAll(['큰', '크다']), isFalse, reason: '씨앗 $seed');
      }
    });

    test('스펠링 쓰기는 엄격하게 본다: 끝만 다른 뜻의 단어는 같이 받지 않는다', () {
      final questions =
          buildSpellingQuestions(words: nearWords, random: Random(1));
      final big = questions.firstWhere((q) => q.wordId == 'big');
      expect(big.alsoAccepted, isEmpty,
          reason: '끝을 뗀 꼴이 우연히 같은 다른 말(산·사다)을 정답으로 받으면 안 된다');
    });

    // 예문 빈칸에도 같은 규칙이 든다(2026-12-12). 실제 같은 단어 서른 개로
    // 문제를 만들어 읽어 보니, brittle을 묻는 'Old paper becomes _____.'에
    // fragile이 틀린 보기로 나왔다 - 둘 다 '깨지기 쉬운'이라 그 빈칸에 들어맞는다.
    test('예문 빈칸: 뜻이 겹치는 단어를 틀린 보기로 내지 않는다', () {
      final cloze = [
        MyWord(
            id: 'brittle',
            language: '영어',
            word: 'brittle',
            meaning: '잘 부러지는, 깨지기 쉬운',
            example: 'Old paper becomes brittle over time.'),
        _word('fragile', 'fragile', '깨지기 쉬운, 연약한'),
        _word('weak', 'weak', '연약한'), // fragile과는 겹치지만 brittle과는 아니다
        _word('a', 'nervous', '긴장한'),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
      ];
      var sawWeak = false;
      for (var seed = 0; seed < 60; seed++) {
        final q = buildClozeQuestions(
                words: cloze, language: '영어', random: Random(seed))
            .single;
        expect(q.answer, 'brittle');
        expect(q.choices, isNot(contains('fragile')),
            reason: '씨앗 $seed: ${q.choices}');
        expect(q.choices, hasLength(wordGameChoiceCount));
        sawWeak = sawWeak || q.choices.contains('weak');
      }
      expect(sawWeak, isTrue, reason: '정답과 뜻이 안 겹치는 단어는 보기로 나온다');
    });

    test('예문 빈칸: 보기를 따로 넘겨도, 대소문자만 달라도 뜻이 겹치면 뺀다', () {
      final asked = [
        MyWord(
            id: 'brittle',
            language: '영어',
            word: 'brittle',
            meaning: '잘 부러지는, 깨지기 쉬운',
            example: 'Old paper becomes brittle over time.'),
      ];
      // 묻는 단어는 보기 주머니에 없다. 뜻이 겹치는 단어는 대문자로 모았다.
      final pool = [
        _word('fragile', 'Fragile', '깨지기 쉬운'),
        _word('a', 'nervous', '긴장한'),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
        _word('d', 'huge', '거대한'),
      ];
      for (var seed = 0; seed < 40; seed++) {
        final q = buildClozeQuestions(
                words: asked, pool: pool, language: '영어', random: Random(seed))
            .single;
        expect(q.choices, isNot(contains('Fragile')),
            reason: '씨앗 $seed: ${q.choices}');
      }
    });

    test('예문 빈칸: 글이 같은 단어의 다른 뜻과 겹치는 단어도 뺀다', () {
      // bank를 '은행'과 '둑'으로 두 번 모았다. shore의 '둑'도 bank의 맞는 뜻이다.
      final cloze = [
        MyWord(
            id: 'bank1',
            language: '영어',
            word: 'bank',
            meaning: '은행',
            example: 'We sat on the bank of the river.'),
        _word('bank2', 'bank', '둑'),
        _word('shore', 'shore', '둑, 물가'),
        _word('a', 'nervous', '긴장한'),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 60; seed++) {
        final questions = buildClozeQuestions(
            words: cloze, language: '영어', random: Random(seed));
        for (final q in questions) {
          expect(q.choices, isNot(contains('shore')),
              reason: '씨앗 $seed: ${q.choices}');
        }
      }
    });

    test('뜻 고르기·듣고 고르기: 뜻이 겹치는 단어와 글이 같은 단어의 뜻을 뺀다', () {
      for (var seed = 0; seed < 40; seed++) {
        for (final build in [buildMeaningQuestions, buildListenQuestions]) {
          final byId = {
            for (final q in build(words: words, random: Random(seed)))
              q.wordId: q,
          };
          expect(byId['brittle']!.choices, isNot(contains('깨지기 쉬운')));
          expect(byId['fragile']!.choices, isNot(contains('잘 부러지는, 깨지기 쉬운')));
          expect(byId['bank1']!.choices, isNot(contains('둑')));
          expect(byId['bank2']!.choices, isNot(contains('은행')));
          expect(byId['a']!.choices, hasLength(4), reason: '상관없는 단어는 그대로다');
        }
      }
    });

    test('예문 빈칸 채우기: 그 예문에 든 단어와 꼴만 다른 단어를 뺀다', () {
      final cloze = [
        _word('run', 'run', '달리다', example: 'He is running fast.'),
        _word('running', 'running', '달리기'), // 빈칸에 그대로 들어맞는다
        _word('fast', 'fast', '빠른'), // 예문에 이미 보인다
        _word('a', 'nervous', '긴장한'),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 40; seed++) {
        final q = buildClozeQuestions(
                words: cloze, language: '영어', random: Random(seed))
            .singleWhere((q) => q.wordId == 'run');
        expect(q.prompt, 'He is $wordGameBlank fast.');
        expect(q.choices, isNot(contains('running')));
        expect(q.choices, isNot(contains('fast')));
        expect(q.choices, hasLength(4));
      }
    });

    test('카드 짝 맞추기: 뜻이 겹치는 단어는 한 판에 하나만 놓는다', () {
      for (var seed = 0; seed < 40; seed++) {
        final ids = {
          for (final c in buildMatchCards(words: words, random: Random(seed)))
            c.wordId,
        };
        expect(ids.containsAll({'brittle', 'fragile'}), isFalse);
        expect(ids, hasLength(4), reason: '겹치는 둘에서 하나씩, 나머지 둘');
      }
    });
  });

  // 쓰기 게임에서 모르겠다고 넘기기 전에 볼 수 있는 힌트(2026-12-11).
  // 틀린 보기를 정답과 같은 꼴에서 먼저 뽑는다(2026-12-12). 실제 같은 단어로
  // 문제를 만들어 읽어 보니 '거대한'의 보기가 '강둑'·'월요일'·'상관없다'였다 -
  // 뜻을 몰라도 꼴만 보고 고른다.
  group('틀린 보기의 꼴', () {
    // 흔한 뜻 360개와 따로 둔 270개로 재서 넓혔다(2026-12-12). 그 전에는 흔한
    // 꾸미는 말 133개 가운데 29개를 놓쳤다 - 큰, 긴, 싼, 노란, 힘든, 멋진.
    test('끝 글자만으로는 못 가리던 흔한 꾸미는 말도 꾸미는 꼴이다', () {
      for (final meaning in [
        // 한 글자.
        '큰', '긴', '싼', '짠', '쓴', '흰', '먼', '빈', '센', '헌',
        // 끝 글자를 더한 것.
        '더 큰', '힘든', '모든', '하얀', '새하얀', '닫힌', '막힌', '가득 찬', '활기찬',
        // 끝이 이름에도 흔해 통째로 적어 둔 것.
        '화난', '뛰어난', '잘난', '엄청난', '지난', '노란', '파란', '빨간', '커다란',
        '동그란', '조그만', '새까만', '둥근', '멋진', '값진', '깨진', '낯선',
        // 되거나 달라진 것.
        '알려진', '숨겨진', '망가진', '정해진', '떨어진', '주어진', '가진',
        // 여러 낱말이면 끝 낱말로 본다.
        '아주 멋진', '매우 힘든', '덜 익은',
      ]) {
        expect(wordMeaningKind(meaning), WordMeaningKind.modifier,
            reason: meaning);
      }
    });

    test('꾸미는 꼴처럼 끝나는 이름은 꾸미는 꼴이 아니다', () {
      for (final meaning in [
        // 받침 ㄴ으로 끝나는 흔한 이름.
        '시간', '사진', '장난', '가난', '재난', '계란', '혼란', '공간', '인간', '중간',
        '최근', '당근', '지진', '승진', '우선', '생선', '질문', '기분', '주인', '병원',
        '도서관', '한국인', '디자인', '온라인', '버튼', '런던',
        // 더한 끝 글자로 끝나는 이름.
        '가든', '반찬', '칭찬', '만찬',
        // 전부터 보던 끝 글자로 끝나는 이름(따로 재서 걸린 것).
        '기한', '무한', '원한', '최대한', '부친', '모친', '절친', '오픈', '수은',
        '여운', '어른', '기린', '행운', '제한',
        // 한 글자 이름.
        '문', '산', '돈', '눈', '손', '신', '간', '난', '란',
        // 빛깔 이름.
        '노랑', '파랑', '빨강', '하양', '검정',
      ]) {
        expect(wordMeaningKind(meaning), WordMeaningKind.other,
            reason: meaning);
      }
    });

    test('한글 뜻의 끝으로 꼴을 가른다', () {
      expect(wordMeaningKind('먹다'), WordMeaningKind.predicate);
      expect(wordMeaningKind('포기하다'), WordMeaningKind.predicate);
      expect(wordMeaningKind('비싸다, 높다'), WordMeaningKind.predicate);
      expect(wordMeaningKind('긴장한'), WordMeaningKind.modifier);
      expect(wordMeaningKind('좋은'), WordMeaningKind.modifier);
      expect(wordMeaningKind('달리는'), WordMeaningKind.modifier);
      expect(wordMeaningKind('빠른'), WordMeaningKind.modifier);
      expect(wordMeaningKind('느린'), WordMeaningKind.modifier);
      expect(wordMeaningKind('예쁜'), WordMeaningKind.modifier);
      expect(wordMeaningKind('슬픈'), WordMeaningKind.modifier);
      expect(wordMeaningKind('깨지기 쉬운 / 약한'), WordMeaningKind.modifier);
      expect(wordMeaningKind('일정'), WordMeaningKind.other);
      expect(wordMeaningKind('시간'), WordMeaningKind.other,
          reason: 'ㄴ으로 끝난다고 꾸미는 꼴은 아니다');
      expect(wordMeaningKind('일, 일하다'), WordMeaningKind.other,
          reason: '첫 낱뜻으로 본다');
      expect(wordMeaningKind(' 먹다 '), WordMeaningKind.predicate);
      expect(wordMeaningKind('fragile'), WordMeaningKind.other);
      expect(wordMeaningKind('다'), WordMeaningKind.other,
          reason: '한 글자는 가르지 않는다');
      expect(wordMeaningKind(''), WordMeaningKind.other);
      expect(wordMeaningKind(', 먹다'), WordMeaningKind.predicate,
          reason: '빈 낱뜻은 건너뛴다');
      // 실제 같은 단어로 읽어 보니 잘못 가르던 것들.
      expect(wordMeaningKind('비싼'), WordMeaningKind.modifier);
      expect(wordMeaningKind('잘생긴'), WordMeaningKind.modifier);
      expect(wordMeaningKind('지친'), WordMeaningKind.modifier);
      expect(wordMeaningKind('오래된'), WordMeaningKind.modifier);
      expect(wordMeaningKind('긍정적인'), WordMeaningKind.modifier);
      expect(wordMeaningKind('주인'), WordMeaningKind.other,
          reason: "'인'으로 끝난다고 꾸미는 꼴은 아니다");
      expect(wordMeaningKind('사진'), WordMeaningKind.other);
      expect(wordMeaningKind('장난'), WordMeaningKind.other);
      // 끝만 그렇게 생긴 흔한 말.
      for (final lookalike in ['바다', '캐나다', '어른', '기린', '행운', '제한', '사실은']) {
        expect(wordMeaningKind(lookalike), WordMeaningKind.other,
            reason: lookalike);
      }
      expect(wordMeaningKind('바다, 해변'), WordMeaningKind.other);
      // 덧말과 끝의 부호는 떼고 본다.
      expect(wordMeaningKind('포기하다 (give up)'), WordMeaningKind.predicate);
      expect(wordMeaningKind('(값이) 비싼'), WordMeaningKind.modifier);
      expect(wordMeaningKind('먹다 (밥, 음식을)'), WordMeaningKind.predicate,
          reason: '괄호 안의 쉼표에서 끊지 않는다');
      expect(wordMeaningKind('미루다[연기하다]'), WordMeaningKind.predicate);
      expect(wordMeaningKind('거대한.'), WordMeaningKind.modifier);
      expect(wordMeaningKind('먹다~ '), WordMeaningKind.predicate);
      expect(wordMeaningKind('(동사)'), WordMeaningKind.other);
    });

    // 꼴마다 여덟 개씩: 움직임 말, 꾸미는 말, 이름.
    const verbs = ['먹다', '가다', '오다', '보다', '사다', '주다', '받다', '쓰다'];
    const modifiers = ['큰', '작은', '조용한', '빠른', '느린', '밝은', '어두운', '긴장한'];
    const nouns = ['일정', '은행', '날씨', '회사', '친구', '학교', '시간', '사진'];
    final bigVocabulary = [
      for (final (i, m) in verbs.indexed)
        _word('v$i', 'verb$i', m, example: 'We verb$i it today.'),
      for (final (i, m) in modifiers.indexed)
        // '큰'만 한 글자라 꼴을 가르지 않는다. 나머지 일곱이 꾸미는 꼴이다.
        _word('m$i', 'mod$i', m, example: 'It is a mod$i thing.'),
      for (final (i, m) in nouns.indexed)
        _word('n$i', 'noun$i', m, example: 'I saw the noun$i there.'),
    ];
    WordMeaningKind kindOfId(String id) =>
        wordMeaningKind(bigVocabulary.firstWhere((w) => w.id == id).meaning);
    MyWord byMeaning(String meaning) =>
        bigVocabulary.firstWhere((w) => w.meaning == meaning);
    MyWord byText(String text) => bigVocabulary
        .firstWhere((w) => w.word.toLowerCase() == text.toLowerCase());

    test('뜻 고르기: 같은 꼴이 넉넉하면 틀린 보기가 모두 정답과 같은 꼴이다', () {
      for (var seed = 0; seed < 30; seed++) {
        final questions = buildMeaningQuestions(
            words: bigVocabulary, random: Random(seed), count: 24);
        expect(questions, hasLength(24));
        for (final q in questions) {
          final kind = kindOfId(q.wordId);
          if (q.wordId == 'm0') continue; // '큰'(가르지 않는 한 글자)
          for (final choice in q.choices) {
            expect(wordMeaningKind(choice), kind,
                reason: '씨앗 $seed, ${q.prompt} → ${q.choices}');
          }
        }
      }
    });

    test('예문 빈칸: 틀린 보기로 나온 단어의 뜻이 정답의 뜻과 같은 꼴이다', () {
      for (var seed = 0; seed < 30; seed++) {
        final questions = buildClozeQuestions(
            words: bigVocabulary,
            language: '영어',
            random: Random(seed),
            count: 24);
        expect(questions, hasLength(24));
        for (final q in questions) {
          if (q.wordId == 'm0') continue;
          final kind = kindOfId(q.wordId);
          for (final choice in q.choices) {
            expect(wordMeaningKind(byText(choice).meaning), kind,
                reason: '씨앗 $seed, ${q.prompt} → ${q.choices}');
          }
        }
      }
    });

    test('OX 퀴즈: 틀린 짝에 붙인 뜻이 제 뜻과 같은 꼴이다', () {
      var wrongPairs = 0;
      var sameKind = 0;
      for (var seed = 0; seed < 30; seed++) {
        for (final q in buildTrueFalseQuestions(
            words: bigVocabulary, random: Random(seed), count: 24)) {
          if (q.answerIndex == 0 || q.wordId == 'm0') continue;
          wrongPairs++;
          final shown = q.prompt.split('\n').last;
          if (wordMeaningKind(shown) == kindOfId(q.wordId)) sameKind++;
          expect(byMeaning(shown).id, isNot(q.wordId));
        }
      }
      expect(wrongPairs, greaterThan(100));
      // 한 판에 같은 뜻을 두 번 붙이지 않으므로(2026-12-13), 같은 꼴을 그 판에서
      // 다 쓰면 다른 꼴을 붙인다. 스물네 문제 판에서도 거의 다 같은 꼴이다.
      expect(sameKind / wrongPairs, greaterThan(0.9));
    });

    test('같은 꼴이 모자라면 가리지 않고 뽑는다(같은 보기만 되풀이하지 않게)', () {
      // 꾸미는 말이 넷뿐이다(자기를 빼면 셋). 그것만 보기로 내면 물을 때마다
      // 같은 묶음이 나온다.
      final few = [
        for (final (i, m) in modifiers.take(5).indexed)
          _word('m$i', 'mod$i', m),
        for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
      ];
      expect(wordGameSameKindMinPool, 6);
      final seen = <WordMeaningKind>{};
      for (var seed = 0; seed < 40; seed++) {
        final q = buildMeaningQuestions(
                words: few, random: Random(seed), count: few.length)
            .firstWhere((q) => q.wordId == 'm1');
        for (final (i, choice) in q.choices.indexed) {
          if (i != q.answerIndex) seen.add(wordMeaningKind(choice));
        }
      }
      expect(seen, contains(WordMeaningKind.other), reason: '이름 꼴의 뜻도 보기로 나온다');
    });

    test('같은 꼴이 여섯이면 그 가운데서 뽑고, 다섯이면 가리지 않는다', () {
      const sixOthers = ['작은', '빠른', '느린', '밝은', '어두운', '긴장한'];
      Set<WordMeaningKind> wrongKinds(int alike) {
        final words = [
          _word('ask', 'ask', '조용한'),
          for (final (i, m) in sixOthers.take(alike).indexed)
            _word('m$i', 'mod$i', m),
          for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
        ];
        final seen = <WordMeaningKind>{};
        for (var seed = 0; seed < 40; seed++) {
          final q = buildMeaningQuestions(
                  words: words, random: Random(seed), count: words.length)
              .firstWhere((q) => q.wordId == 'ask');
          for (final (i, choice) in q.choices.indexed) {
            if (i != q.answerIndex) seen.add(wordMeaningKind(choice));
          }
        }
        return seen;
      }

      expect(wrongKinds(6), {WordMeaningKind.modifier});
      expect(wrongKinds(5), contains(WordMeaningKind.other));
    });

    test('고른 단어만 물을 때도 모은 단어 전체에서 같은 꼴을 찾는다', () {
      final asked = [byMeaning('조용한')];
      var wrongPairs = 0;
      for (var seed = 0; seed < 60; seed++) {
        final meaning = buildMeaningQuestions(
                words: asked, pool: bigVocabulary, random: Random(seed))
            .single;
        for (final choice in meaning.choices) {
          expect(wordMeaningKind(choice), WordMeaningKind.modifier,
              reason: '씨앗 $seed: ${meaning.choices}');
        }
        final cloze = buildClozeQuestions(
                words: asked,
                pool: bigVocabulary,
                language: '영어',
                random: Random(seed))
            .single;
        for (final choice in cloze.choices) {
          expect(
              wordMeaningKind(byText(choice).meaning), WordMeaningKind.modifier,
              reason: '씨앗 $seed: ${cloze.choices}');
        }
        final pair = buildTrueFalseQuestions(
                words: asked, pool: bigVocabulary, random: Random(seed))
            .single;
        if (pair.answerIndex == 0) continue;
        wrongPairs++;
        expect(wordMeaningKind(pair.prompt.split('\n').last),
            WordMeaningKind.modifier,
            reason: '씨앗 $seed: ${pair.prompt}');
      }
      expect(wrongPairs, greaterThan(10));
    });

    test('OX 퀴즈: 같은 꼴에 붙일 뜻이 없으면 다른 꼴에서 고른다', () {
      // 움직임 말 여섯이 모두 같은 뜻이라 틀린 짝으로 못 쓴다.
      final words = [
        _word('v0', 'eat', '먹다'),
        for (var i = 1; i <= 6; i++) _word('v$i', 'eat$i', '먹다'),
        for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
      ];
      var wrongPairs = 0;
      for (var seed = 0; seed < 40; seed++) {
        final q = buildTrueFalseQuestions(
                words: words, random: Random(seed), count: words.length)
            .firstWhere((q) => q.wordId == 'v0');
        if (q.answerIndex == 1) {
          wrongPairs++;
          expect(nouns, contains(q.prompt.split('\n').last));
        }
      }
      expect(wrongPairs, greaterThan(5));
    });

    // 단어가 열 개 남짓인 작은 단어장에서는 같은 꼴이 여섯이 안 된다. 그래도
    // 정답만 그 꼴이면 꼴만 보고 고른다(2026-12-12, 시뮬레이터에서 봤다:
    // nervous → 경향/단어/긴장한/일정. 열한 단어로 재니 뜻 고르기의 18%가
    // 그랬다). 같은 꼴 단어가 하나라도 있으면 틀린 보기에 하나는 넣는다.
    final smallVocabulary = [
      _word('nervous', 'nervous', '긴장한',
          example: 'I was nervous before the interview.'),
      _word('schedule', 'schedule', '일정', example: 'My schedule is full.'),
      _word('brittle', 'brittle', '잘 부러지는, 깨지기 쉬운',
          example: 'Dry twigs are brittle.'),
      _word('trend', 'trend', '경향', example: 'This is a new trend.'),
      _word('suggestion', 'suggestion', '제안',
          example: 'Thanks for the suggestion.'),
      _word('does', 'does', '하다', example: 'She does it well.'),
      _word('what', 'What', '무엇', example: 'What is this?'),
      _word('word', 'word', '단어', example: 'I learned a new word.'),
      _word('huge', 'huge', '거대한', example: 'They live in a huge house.'),
      _word('slowly', 'slowly', '천천히', example: 'He walked slowly.'),
      _word('nuance', 'nuance', '미묘한 차이', example: 'There is a nuance.'),
    ];
    WordMeaningKind smallKind(String id) =>
        wordMeaningKind(smallVocabulary.firstWhere((w) => w.id == id).meaning);
    int sameKindOthers(String id) => smallVocabulary
        .where((w) => w.id != id && smallKind(w.id) == smallKind(id))
        .length;

    test('작은 단어장: 같은 꼴 단어가 있으면 정답만 그 꼴인 보기가 되지 않는다', () {
      for (var seed = 0; seed < 100; seed++) {
        for (final q in buildMeaningQuestions(
            words: smallVocabulary, random: Random(seed), count: 11)) {
          if (sameKindOthers(q.wordId) == 0) continue;
          final same = q.choices
              .where((c) => wordMeaningKind(c) == smallKind(q.wordId))
              .length;
          expect(same, greaterThan(1),
              reason: '씨앗 $seed, ${q.prompt} → ${q.choices}');
          expect(q.choices, hasLength(wordGameChoiceCount));
        }
        for (final q in buildClozeQuestions(
            words: smallVocabulary,
            language: '영어',
            random: Random(seed),
            count: 11)) {
          if (sameKindOthers(q.wordId) == 0) continue;
          final same = q.choices
              .where((c) =>
                  // 문장 첫머리의 빈칸은 보기를 대문자로 시작하게 한다.
                  smallKind(smallVocabulary
                      .firstWhere(
                          (w) => w.word.toLowerCase() == c.toLowerCase())
                      .id) ==
                  smallKind(q.wordId))
              .length;
          expect(same, greaterThan(1),
              reason: '씨앗 $seed, ${q.prompt} → ${q.choices}');
        }
      }
    });

    test('작은 단어장: 넣는 것은 하나뿐이라 보기가 판마다 달라진다', () {
      final companions = <String>{};
      final sets = <String>{};
      var bothModifiers = 0;
      for (var seed = 0; seed < 100; seed++) {
        final q = buildMeaningQuestions(
                words: smallVocabulary, random: Random(seed), count: 11)
            .firstWhere((q) => q.wordId == 'nervous');
        final wrong = [
          for (final (i, c) in q.choices.indexed)
            if (i != q.answerIndex) c,
        ];
        companions.addAll(
            wrong.where((c) => wordMeaningKind(c) == WordMeaningKind.modifier));
        if (wrong
                .where((c) => wordMeaningKind(c) == WordMeaningKind.modifier)
                .length ==
            2) {
          bothModifiers++;
        }
        sets.add((wrong..sort()).join('|'));
      }
      expect(companions, {'거대한', '잘 부러지는, 깨지기 쉬운'},
          reason: '같은 꼴 단어 둘이 번갈아 나온다');
      expect(sets.length, greaterThan(10), reason: '늘 같은 보기 묶음이 아니다');
      expect(bothModifiers, lessThan(60),
          reason: '같은 꼴을 다 몰아넣지 않는다(하나만 먼저 넣는다)');
    });

    test('작은 단어장: 먼저 넣을 같은 꼴 단어가 정답으로도 맞으면 다음 것을 넣는다', () {
      final words = [
        _word('huge', 'huge', '거대한'),
        _word('enormous', 'enormous', '거대한'),
        _word('giant', 'giant', '거대하다'),
        // 글은 다르지만 뜻이 겹쳐 정답으로도 맞는 같은 꼴 단어.
        _word('vast', 'vast', '거대한, 광대한'),
        _word('nervous', 'nervous', '긴장한'),
        for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
      ];
      for (var seed = 0; seed < 60; seed++) {
        final q = buildMeaningQuestions(
                words: words, random: Random(seed), count: words.length)
            .firstWhere((q) => q.wordId == 'huge');
        expect(q.choices, contains('긴장한'), reason: '씨앗 $seed: ${q.choices}');
        expect(q.choices.where((c) => c == '거대한'), hasLength(1));
        expect(q.choices, isNot(contains('거대하다')));
        expect(q.choices, isNot(contains('거대한, 광대한')));
        expect(q.choices, hasLength(wordGameChoiceCount));
      }
      // 같은 꼴이 모두 정답으로도 맞으면 다른 꼴에서만 뽑는다.
      final onlySame = [
        _word('huge', 'huge', '거대한'),
        _word('enormous', 'enormous', '거대한'),
        for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
      ];
      for (var seed = 0; seed < 20; seed++) {
        final q = buildMeaningQuestions(
                words: onlySame, random: Random(seed), count: onlySame.length)
            .firstWhere((q) => q.wordId == 'huge');
        expect(q.choices, hasLength(wordGameChoiceCount));
        expect(q.choices.where((c) => c == '거대한'), hasLength(1));
      }
    });

    test('같은 꼴에서 다 못 채우면 다른 꼴에서 잇는다', () {
      // 움직임 말 여덟 가운데 여섯이 뜻이 같아 보기로 못 쓴다.
      final words = [
        _word('v0', 'eat', '먹다'),
        for (var i = 1; i <= 6; i++) _word('v$i', 'eat$i', '먹다'),
        _word('v7', 'go', '가다'),
        for (final (i, m) in nouns.indexed) _word('n$i', 'noun$i', m),
      ];
      for (var seed = 0; seed < 20; seed++) {
        final q = buildMeaningQuestions(
                words: words, random: Random(seed), count: words.length)
            .firstWhere((q) => q.wordId == 'v0');
        expect(q.choices, hasLength(wordGameChoiceCount),
            reason: '씨앗 $seed: ${q.choices}');
        expect(q.choices, contains('가다'), reason: '같은 꼴의 것이 먼저다');
      }
    });
  });

  group('첫 글자 힌트', () {
    test('첫 글자만 보이고 나머지 글자는 가린다', () {
      expect(firstLetterHint('nervous'), 'n······');
      expect(firstLetterHint('  Schedule '), 'S·······');
      expect(firstLetterHint('긴장한'), '긴··');
      expect(firstLetterHint('勉強'), '勉·');
    });

    test('띄어쓰기와 문장 부호는 그대로 둔다', () {
      expect(firstLetterHint('give up'), 'g··· ··');
      expect(firstLetterHint('잘 부러지는, 깨지기 쉬운'), '잘 ····, ··· ··');
      expect(firstLetterHint("don't care!"), "d··'· ····!");
      // 괄호로 붙인 것은 안 적어도 되는 덧말이라 힌트에 넣지 않는다(2026-12-12).
      expect(firstLetterHint("(don't) care"), 'c···');
    });

    test('글자가 하나뿐이면 힌트가 없다. 첫 글자가 곧 정답이다', () {
      expect(firstLetterHint('木'), '');
      expect(firstLetterHint('a'), '');
      expect(firstLetterHint(' a. '), '');
      expect(firstLetterHint(''), '');
      expect(firstLetterHint('!!'), '');
      expect(firstLetterHint('go'), 'g·');
    });

    test('가린 글자 수는 적어야 하는 글자 수와 같다', () {
      for (final answer in ['nervous', 'give up', '잘 부러지는, 깨지기 쉬운', 'café']) {
        final hint = firstLetterHint(answer);
        expect(hint.runes.length, answer.runes.length, reason: answer);
      }
    });

    test('화면 읽기가 읽을 말: 첫 글자와 글자 수', () {
      expect(firstLetterHintSpoken('nervous'), '첫 글자 n, 모두 7글자');
      expect(firstLetterHintSpoken('give up'), '첫 글자 g, 모두 6글자',
          reason: '띄어쓰기는 세지 않는다');
      expect(firstLetterHintSpoken('잘 부러지는, 깨지기 쉬운'), '첫 글자 잘, 모두 10글자');
      expect(firstLetterHintSpoken("  don't care! "), '첫 글자 d, 모두 8글자');
      expect(firstLetterHintSpoken("  (don't) care "), '첫 글자 c, 모두 4글자');
      // 세는 글자 수는 가린 글의 글자 수(첫 글자 + 가린 표)와 같다.
      for (final answer in ['nervous', 'give up', '잘 부러지는, 깨지기 쉬운', 'go']) {
        final masked = wordGameMaskedLetter.allMatches(firstLetterHint(answer));
        expect(firstLetterHintSpoken(answer),
            endsWith('모두 ${masked.length + 1}글자'),
            reason: answer);
      }
      // 힌트가 없는 정답에는 읽을 말도 없다.
      for (final answer in ['木', 'a', '', '!!', '😀😀😀']) {
        expect(firstLetterHintSpoken(answer), '', reason: answer);
        expect(firstLetterHint(answer), '', reason: answer);
      }
    });

    test('그림 글자는 부호로 쳐서 가리지 않는다. 그것뿐이면 힌트가 없다', () {
      // 견줄 때도 부호·기호는 보지 않는다(typedAnswerMatches).
      expect(firstLetterHint('😀😀😀'), '');
      expect(firstLetterHint('ok 😀'), 'o· 😀');
    });
  });

  // 아무 단어 묶음으로 문제를 만들어 보는 테스트(word_game_property_test.dart)가
  // 찾았다(2026-12-11): bank를 '은행'과 '둑'으로 두 번 모아 두면, shore의 '둑'이
  // bank(은행) 문제의 틀린 보기로 나왔다. '둑'도 bank의 맞는 뜻이다.
  group('같은 글을 뜻만 달리 두 번 모았을 때', () {
    final bank = _word('bank1', 'bank', '은행');
    final bankAgain = _word('bank2', 'Bank', '둑'); // 대소문자만 다르다
    final shore = _word('shore', 'shore', '둑, 제방');
    final rest = [
      _word('t', 'trend', '경향'),
      _word('h', 'huge', '거대한'),
      _word('n', 'nervous', '긴장한'),
    ];

    test('뜻 고르기·듣고 고르기: 다른 단어의 뜻이 그 한쪽과 겹치면 틀린 보기로 내지 않는다', () {
      final words = [bank, bankAgain, shore, ...rest];
      for (final build in [buildMeaningQuestions, buildListenQuestions]) {
        for (var seed = 0; seed < 40; seed++) {
          final q = build(words: words, random: Random(seed))
              .firstWhere((q) => q.wordId == 'bank1');
          expect(q.answer, '은행');
          expect(q.choices, isNot(contains('둑, 제방')), reason: '씨앗 $seed');
          expect(q.choices, isNot(contains('둑')), reason: '씨앗 $seed');
        }
      }
    });

    test('글이 같은 단어의 뜻은 낱뜻을 가릴 수 없는 글이어도 틀린 보기로 내지 않는다', () {
      // 뜻이 부호뿐이면 낱뜻으로 나눌 것이 없어 '겹친다'로는 못 거른다. 글이 같은
      // 단어라는 것만으로 거른다.
      final words = [bank, _word('bank3', 'BANK', '!!'), ...rest];
      for (var seed = 0; seed < 40; seed++) {
        final q = buildMeaningQuestions(words: words, random: Random(seed))
            .firstWhere((q) => q.wordId == 'bank1');
        expect(q.choices, isNot(contains('!!')), reason: '씨앗 $seed');
        final ox = buildTrueFalseQuestions(words: words, random: Random(seed))
            .firstWhere((q) => q.wordId == 'bank1');
        expect(ox.prompt, isNot(contains('!!')), reason: '씨앗 $seed');
      }
    });

    test('OX 퀴즈: 그 뜻을 틀린 짝으로 보이지 않는다', () {
      final words = [bank, bankAgain, shore, ...rest];
      for (var seed = 0; seed < 80; seed++) {
        final q = buildTrueFalseQuestions(words: words, random: Random(seed))
            .firstWhere((q) => q.wordId == 'bank1');
        if (q.answerIndex == 0) continue;
        expect(q.prompt, isNot(contains('둑')), reason: '씨앗 $seed: ${q.prompt}');
      }
    });

    test('글이 같은 다른 단어가 조건에 걸려 이번 판에 안 나와도 그 뜻을 맞는 뜻으로 친다', () {
      // 낼 단어에는 bank(은행)만 있고, bank(둑)은 모은 단어 전체(pool)에만 있다.
      final asked = [bank, shore, ...rest];
      final pool = [...asked, bankAgain];
      for (var seed = 0; seed < 40; seed++) {
        final q = buildMeaningQuestions(
                words: asked, pool: pool, random: Random(seed))
            .firstWhere((q) => q.wordId == 'bank1');
        expect(q.choices, isNot(contains('둑, 제방')), reason: '씨앗 $seed');
        final ox = buildTrueFalseQuestions(
                words: asked, pool: pool, random: Random(seed))
            .firstWhere((q) => q.wordId == 'bank1');
        if (ox.answerIndex == 1) {
          expect(ox.prompt, isNot(contains('둑')), reason: '씨앗 $seed');
        }
      }
    });
  });

  // ── 갈림길을 망가뜨려 보니 묶이지 않았던 자리들(2026-12-11) ─────────────
  group('섞기', () {
    final words = [
      for (var i = 0; i < 8; i++)
        _word('w$i', 'word$i', '뜻$i', example: 'This is word$i here.'),
    ];

    test('정답이 늘 같은 자리에 오지 않는다', () {
      for (final build in [buildMeaningQuestions, buildListenQuestions]) {
        final positions = <int>{};
        for (var seed = 0; seed < 20; seed++) {
          for (final q in build(words: words, random: Random(seed))) {
            positions.add(q.answerIndex);
          }
        }
        expect(positions, {0, 1, 2, 3});
      }
      final cloze = <int>{};
      for (var seed = 0; seed < 20; seed++) {
        for (final q in buildClozeQuestions(
            words: words, language: '영어', random: Random(seed))) {
          cloze.add(q.answerIndex);
        }
      }
      expect(cloze, {0, 1, 2, 3});
    });

    test('내는 차례가 판마다 다르다. 복습할 단어끼리도, 나머지끼리도 섞는다', () {
      const due = {'w0', 'w1', 'w2', 'w3'};
      final dueFirsts = <String>{}, restFirsts = <String>{};
      for (var seed = 0; seed < 30; seed++) {
        final ids = [
          for (final q in buildMeaningQuestions(
              words: words, dueIds: due, random: Random(seed)))
            q.wordId,
        ];
        expect(ids.take(4).toSet(), due, reason: '복습할 단어가 먼저다');
        dueFirsts.add(ids.first);
        restFirsts.add(ids[4]);
      }
      expect(dueFirsts.length, greaterThan(1));
      expect(restFirsts.length, greaterThan(1));
    });

    test('짝 맞추기 카드는 짝끼리 나란히 놓이지 않는다', () {
      var alwaysAdjacent = true;
      for (var seed = 0; seed < 10; seed++) {
        final cards = buildMatchCards(words: words, random: Random(seed));
        for (var i = 0; i < cards.length; i += 2) {
          if (cards[i].wordId != cards[i + 1].wordId) alwaysAdjacent = false;
        }
      }
      expect(alwaysAdjacent, isFalse);
    });

    test('OX 퀴즈의 틀린 짝에 붙는 뜻이 판마다 다르다', () {
      final shown = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        final q = buildTrueFalseQuestions(words: words, random: Random(seed))
            .firstWhere((q) => q.wordId == 'w0');
        if (q.answerIndex == 1) shown.add(q.prompt.split('\n').last);
      }
      expect(shown.length, greaterThan(2), reason: '$shown');
      expect(shown, isNot(contains('뜻0')));
    });
  });

  // 글을 견주는 자리가 여럿이다: 예문에서 찾기, 적은 답 견주기, 뜻 견주기,
  // 유의어 견주기, 글이 같은 단어인지 보기. 한 자리만 너그럽게 고치면 다른
  // 자리가 어긋난다 - 며칠에 걸쳐 한 자리씩 뒤늦게 찾았다(2026-12-12). 같은
  // 짝을 모든 자리에 대 본다. 새 꼴을 받게 하면 여기에 짝을 더한다.
  group('꼴만 다른 글은 어느 자리에서나 같은 글이다', () {
    const pairs = [
      ("don't", 'don’t', '영어'),
      ('well-known', 'well\u2011known', '영어'),
      ('Tシャツ', 'Ｔシャツ', '일본어'),
      ('10時', '１０時', '일본어'),
      ('晩〜まで', '晩～まで', '일본어'),
      ('give up', 'give  up', '영어'),
      ('give up', 'give\u00A0up', '영어'),
      ('run (v.)', 'run', '영어'),
      ('be good at ~', 'be good at', '영어'),
      ('食べる(たべる)', '食べる', '일본어'),
      ('What', 'what', '영어'),
      ('ＯＫ', 'ok', '영어'),
      // 악센트가 든 말(2026-12-12): 한 글자 é, 악센트 없이, e 뒤에 표를 따로.
      ('café', 'cafe', '영어'),
      ('café', 'cafe\u0301', '영어'),
      ('résumé', 'resume', '영어'),
      ('naïve', 'naive', '영어'),
      ('Pokémon', 'pokemon', '영어'),
    ];
    MyWord word(String id, String text, String meaning,
            {List<String> synonyms = const []}) =>
        MyWord(
            id: id,
            language: '영어',
            word: text,
            meaning: meaning,
            synonyms: synonyms);
    final fillers = [
      word('x', 'schedule', '일정'),
      word('y', 'trend', '경향'),
    ];
    // [id]를 묻는 뜻 고르기에 [meaning]이 틀린 보기로 나온 적이 있는지.
    bool offered(List<MyWord> words, String id, String meaning) {
      for (var seed = 0; seed < 20; seed++) {
        final q = buildMeaningQuestions(words: words, random: Random(seed))
            .firstWhere((q) => q.wordId == id);
        if (q.choices.contains(meaning)) return true;
      }
      return false;
    }

    for (final (a, b, language) in pairs) {
      test('$a = $b', () {
        expect(blankOutWord('앞 $b 뒤', a, language: language), isNotNull,
            reason: '예문에서 찾기');
        expect(typedAnswerFits(b, a), isTrue, reason: '적은 답 견주기');
        expect(meaningsNearlyOverlap(a, b), isTrue, reason: '뜻 견주기');
        expect(
            offered([
              word('big', 'big', '큰', synonyms: [a]),
              word('other', b, '다른뜻'),
              ...fillers,
            ], 'big', '다른뜻'),
            isFalse,
            reason: '유의어로 적어 둔 말');
        expect(
            offered([
              word('one', a, '첫뜻'),
              word('two', b, '둘째뜻'),
              ...fillers,
            ], 'one', '둘째뜻'),
            isFalse,
            reason: '글이 같은 단어');
        final board = buildMatchCards(words: [
          word('one', a, '첫뜻'),
          word('two', b, '둘째뜻'),
          ...fillers,
        ], random: Random(1));
        expect(
            {for (final card in board) card.wordId}.containsAll(['one', 'two']),
            isFalse,
            reason: '짝 맞추기의 한 판');
      });
    }

    test('다른 글은 어느 자리에서나 다른 글이다', () {
      expect(blankOutWord('앞 trend 뒤', 'schedule', language: '영어'), isNull);
      expect(typedAnswerFits('trend', 'schedule'), isFalse);
      expect(meaningsNearlyOverlap('schedule', 'trend'), isFalse);
      final words = [
        word('big', 'big', '큰', synonyms: const ['schedule']),
        word('other', 'trend', '다른뜻'),
        word('x', 'nervous', '긴장'),
        word('y', 'advice', '조언'),
      ];
      expect(offered(words, 'big', '다른뜻'), isTrue);
    });

    test('부호뿐인 글은 서로 다른 글이다(열쇠가 비어 같아지지 않는다)', () {
      // 단어가 부호뿐: '?'와 '!'는 다른 단어다.
      final marks = [
        word('q', '?', '물음표'),
        word('e', '!', '느낌표'),
        ...fillers,
      ];
      expect(offered(marks, 'q', '느낌표'), isTrue);
      final board = buildMatchCards(words: marks, random: Random(1));
      expect({for (final card in board) card.wordId}, containsAll(['q', 'e']));
      // 뜻이 그림 글자뿐: 둘 다 보기로 나올 수 있다.
      final emoji = [
        word('a', 'like', '👍'),
        word('b', 'party', '🎉'),
        word('c', 'sun', '☀️'),
        word('d', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 10; seed++) {
        final q = buildMeaningQuestions(words: emoji, random: Random(seed))
            .firstWhere((q) => q.wordId == 'd');
        expect(q.choices, hasLength(wordGameChoiceCount),
            reason: '씨앗 $seed: ${q.choices}');
      }
    });

    test('꼴만 다른 글로 두 번 모은 단어의 다른 뜻도 맞는 뜻이다', () {
      // don't를 꼴만 달리 두 번 모았다. 둘째의 뜻과 겹치는 뜻은 첫째 문제의
      // 틀린 보기가 아니다. 뜻 고르기와 예문 빈칸 모두.
      final words = [
        MyWord(
            id: 'one',
            language: '영어',
            word: "don't",
            meaning: '하지 않다',
            example: "I don't know."),
        word('two', 'don’t', '하지 마'),
        word('stop', 'stop it', '하지 마'),
        ...fillers,
      ];
      expect(offered(words, 'one', '하지 마'), isFalse);
      for (var seed = 0; seed < 20; seed++) {
        final q = buildClozeQuestions(
                words: words, language: '영어', random: Random(seed))
            .single;
        expect(q.choices, isNot(contains('stop it')), reason: '씨앗 $seed');
        expect(q.choices, isNot(contains('don’t')), reason: '씨앗 $seed');
      }
    });

    test('예문 빈칸의 보기에 꼴만 다른 단어를 둘 다 내지 않는다', () {
      final words = [
        MyWord(
            id: 'k',
            language: '영어',
            word: 'know',
            meaning: '알다',
            example: 'You know it.'),
        word('a', "can't", '할 수 없다'),
        word('b', 'can’t', '못 하다'),
        word('c', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 20; seed++) {
        final q = buildClozeQuestions(
                words: words, language: '영어', random: Random(seed))
            .single;
        expect(q.choices.where((c) => c.startsWith('can')), hasLength(1),
            reason: '씨앗 $seed: ${q.choices}');
      }
    });
  });

  // 단어에 덧말을 붙여 모았으면 읽어 줄 때는 덧말을 뺀다(2026-12-12).
  // 'run (v.)'를 'run v'로, '食べる(たべる)'를 두 번, '喜欢 (xǐhuan)'의 병음을
  // 글자대로 읽었다.
  group('덧말이 붙은 단어', () {
    final words = [
      MyWord(
          id: 'a',
          language: '영어',
          word: 'run (v.)',
          meaning: '달리다',
          example: 'He runs fast.'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
    ];

    test('예문 빈칸 문제가 난다', () {
      final q =
          buildClozeQuestions(words: words, language: '영어', random: Random(1))
              .single;
      expect(q.wordId, 'a');
      expect(q.prompt, 'He $wordGameBlank fast.');
      expect(q.answer, 'run (v.)', reason: '보기에는 모은 그대로 적는다');
    });

    test('읽어 줄 글에서는 덧말을 뺀다', () {
      expect(wordGameSpokenText('run (v.)'), 'run');
      expect(wordGameSpokenText('食べる(たべる)'), '食べる');
      expect(wordGameSpokenText('喜欢 (xǐhuan)'), '喜欢');
      expect(wordGameSpokenText('be good at ~'), 'be good at');
      expect(wordGameSpokenText('look forward to ~ing'), 'look forward to');
      expect(wordGameSpokenText(' nervous '), 'nervous');
      expect(wordGameSpokenText('give (it) up'), 'give up', reason: '빈칸은 하나로');
      expect(wordGameSpokenText('食べる〔たべる〕'), '食べる');
      expect(wordGameSpokenText('食べる【たべる】'), '食べる');
      expect(wordGameSpokenText('give up'), 'give up');
      // 떼면 남는 것이 없으면 그대로 읽는다.
      expect(wordGameSpokenText('(주)'), '(주)');
      expect(wordGameSpokenText(''), '');

      String sayOf(Iterable<({String wordId, String say})> all) =>
          all.firstWhere((q) => q.wordId == 'a').say;
      final meaning = buildMeaningQuestions(words: words, random: Random(1));
      expect(sayOf([for (final q in meaning) (wordId: q.wordId, say: q.say)]),
          'run');
      final ox = buildTrueFalseQuestions(words: words, random: Random(1));
      expect(
          sayOf([for (final q in ox) (wordId: q.wordId, say: q.say)]), 'run');
      final spelling = buildSpellingQuestions(words: words, random: Random(1));
      expect(sayOf([for (final q in spelling) (wordId: q.wordId, say: q.say)]),
          'run');
      final typing =
          buildMeaningTypingQuestions(words: words, random: Random(1));
      expect(sayOf([for (final q in typing) (wordId: q.wordId, say: q.say)]),
          'run');

      final listen = buildListenQuestions(words: words, random: Random(1))
          .firstWhere((q) => q.wordId == 'a');
      expect(listen.speak, 'run', reason: '듣고 고르기가 읽는 글');
      expect(listen.reveal, 'run (v.)', reason: '답한 뒤에는 모은 그대로 보인다');
    });
  });

  group('예문이 여럿인 단어', () {
    final word = MyWord(
      id: 'a',
      language: '영어',
      word: 'nervous',
      meaning: '긴장한',
      examples: const [
        WordExample(text: 'I was nervous.', translation: '긴장했어요.'),
        WordExample(text: 'She looks nervous today.', translation: '긴장해 보여요.'),
        WordExample(text: 'No such word here.'),
      ],
    );
    final words = [
      word,
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
    ];

    // 예문 하나가 다른 단어를 모두 담고 있으면 그 예문으로는 틀린 보기를 못
    // 만든다. 그래도 다른 예문으로 문제를 낸다(2026-12-12). 전에는 그 예문이
    // 먼저 뽑히면 그 단어를 건너뛰었다 - 예문을 섞으니 판마다 됐다 안 됐다 했다.
    test('한 예문으로 보기를 못 만들면 다른 예문으로 낸다', () {
      final crowded = [
        MyWord(
          id: 'a',
          language: '영어',
          word: 'nervous',
          meaning: '긴장한',
          examples: const [
            WordExample(text: 'The nervous schedule followed a trend.'),
            WordExample(text: 'I was nervous.'),
          ],
        ),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final questions = buildClozeQuestions(
            words: crowded, language: '영어', random: Random(seed));
        expect(questions, hasLength(1), reason: '씨앗 $seed');
        expect(questions.single.reveal, 'I was nervous.');
        expect(questions.single.choices,
            unorderedEquals(['nervous', 'schedule', 'trend']));
      }
    });

    test('한 단어는 한 판에 한 문제만 낸다', () {
      for (var seed = 0; seed < 20; seed++) {
        final questions = buildClozeQuestions(
            words: words, language: '영어', random: Random(seed));
        expect(questions.where((q) => q.wordId == 'a'), hasLength(1));
      }
    });

    test('그 단어가 든 예문 가운데 판마다 다른 것을 쓴다', () {
      final used = <String>{};
      for (var seed = 0; seed < 30; seed++) {
        final q = buildClozeQuestions(
                words: words, language: '영어', random: Random(seed))
            .single;
        used.add(q.reveal);
        expect(q.hint, isNotEmpty, reason: '그 예문의 해석을 싣는다');
      }
      expect(used, {'I was nervous.', 'She looks nervous today.'});
    });
  });

  group('글이 빈 단어', () {
    final words = [
      MyWord(
          id: 'a',
          language: '영어',
          word: 'nervous',
          meaning: '긴장한',
          pronunciation: '너버스'),
      _word('b', 'schedule', '일정'),
      _word('noWord', '  ', '일정, 계획'), // 단어 글이 비었다. 뜻은 b와 겹친다
      _word('noMeaning', 'Schedule', ''), // 뜻이 비었다. 글은 b와 같다
      _word('c', 'trend', '경향'),
    ];

    test('뜻 고르기는 발음을 작게 싣는다', () {
      final questions = buildMeaningQuestions(words: words, random: Random(1));
      expect(questions.firstWhere((q) => q.wordId == 'a').hint, '너버스');
      expect(questions.firstWhere((q) => q.wordId == 'b').hint, isEmpty);
    });

    test('단어 글이 빈 것은 쓰기 게임·OX 퀴즈·짝 맞추기에 내지 않는다', () {
      for (var seed = 0; seed < 10; seed++) {
        final random = Random(seed);
        final ids = {
          ...buildSpellingQuestions(words: words, random: random)
              .map((q) => q.wordId),
          ...buildMeaningTypingQuestions(words: words, random: random)
              .map((q) => q.wordId),
          ...buildTrueFalseQuestions(words: words, random: random)
              .map((q) => q.wordId),
          ...buildMatchCards(words: words, random: random).map((c) => c.wordId),
        };
        expect(ids, isNot(contains('noWord')));
        expect(ids, isNot(contains('noMeaning')));
      }
    });

    test('빈 글은 다른 정답으로 받지 않는다', () {
      final spelling = buildSpellingQuestions(words: words, random: Random(1))
          .firstWhere((q) => q.wordId == 'b');
      expect(spelling.alsoAccepted, isEmpty, reason: '뜻이 겹치는 단어의 글이 비었다');
      final meaning =
          buildMeaningTypingQuestions(words: words, random: Random(1))
              .firstWhere((q) => q.wordId == 'b');
      expect(meaning.alsoAccepted, isEmpty, reason: '글이 같은 단어의 뜻이 비었다');
    });

    test('짝 맞추기: 뜻이 부호뿐이어도 같은 뜻은 한 판에 하나만 놓는다', () {
      final marks = [
        _word('x', 'wow', '!!'),
        _word('y', 'yay', '!!'),
        _word('z', 'trend', '경향'),
      ];
      for (var seed = 0; seed < 10; seed++) {
        final ids = {
          for (final c in buildMatchCards(words: marks, random: Random(seed)))
            c.wordId,
        };
        expect(ids.containsAll({'x', 'y'}), isFalse);
      }
    });
  });

  // 보기의 길이만 보고 답을 고를 수 없어야 한다. 2026-12-11에는 '긴 뜻 하나에
  // 짧은 뜻 셋이 붙으면 길이로 맞힌다'며 길이가 가까운 것을 먼저 뽑았는데,
  // 2026-12-13에 재 보니 오히려 '혼자 가장 긴 보기 고르기'가 36% 맞았다 - 길이가
  // 튀는 뜻은 틀린 보기로 안 나와 나오기만 하면 답이었다. 길이를 안 보니 25%.
  group('보기의 길이로 답을 고를 수 없다', () {
    // 혼자 가장 긴(짧은) 보기가 있을 때 그것이 답인 비율.
    (double, double) lengthGuess(List<WordGameQuestion> questions) {
      var longHit = 0, longN = 0, shortHit = 0, shortN = 0;
      for (final q in questions) {
        final lengths = [for (final c in q.choices) c.length];
        final most = lengths.reduce(max), least = lengths.reduce(min);
        if (lengths.where((l) => l == most).length == 1) {
          longN++;
          if (lengths[q.answerIndex] == most) longHit++;
        }
        if (lengths.where((l) => l == least).length == 1) {
          shortN++;
          if (lengths[q.answerIndex] == least) shortHit++;
        }
      }
      return (longHit / max(longN, 1), shortHit / max(shortN, 1));
    }

    const meanings = [
      '긴장한', '일정', '잘 부러지는, 깨지기 쉬운', '경향', '제안', '하다', '무엇', //
      '단어', '거대한', '천천히', '미묘한 차이', '빌리다, 꾸다', '포기하다',
      '조용한, 고요한', '사과', '(값이) 비싼', '미루다, 연기하다', '바다', '친구',
      '알아차리다', '여유가 되다', '추천하다', '지친, 기진맥진한', '상기시키다', '날씨',
      '설명하다', '우산', '붐비는', '지하철', '면접',
    ];
    final thirty = [
      for (final (i, m) in meanings.indexed)
        _word('t$i', 'w${'x' * (i % 9 + 1)}$i', m,
            example: 'I saw w${'x' * (i % 9 + 1)}$i there.'),
    ];
    final split = [
      for (var i = 0; i < 10; i++)
        _word('L$i', 'extraordinarily$i', '아주 길게 풀어서 적어 둔 뜻풀이 $i',
            example: 'It is extraordinarily$i here.'),
      for (var i = 0; i < 10; i++)
        _word('S$i', 'ab$i', '뜻$i', example: 'It is ab$i here.'),
    ];

    for (final (name, words) in [('서른 단어', thirty), ('긴 것 열·짧은 것 열', split)]) {
      test('$name: 혼자 가장 긴·짧은 보기를 골라도 넷 가운데 하나쯤만 맞는다', () {
        for (final build in ['뜻', '빈칸']) {
          final questions = [
            for (var seed = 0; seed < 300; seed++)
              ...(build == '뜻'
                  ? buildMeaningQuestions(
                      words: words, random: Random(seed), count: 99)
                  : buildClozeQuestions(
                      words: words,
                      language: '영어',
                      random: Random(seed),
                      count: 99)),
          ];
          final (long, short) = lengthGuess(questions);
          expect(long, inInclusiveRange(0.18, 0.32), reason: '$build: 가장 긴 것');
          expect(short, inInclusiveRange(0.18, 0.32),
              reason: '$build: 가장 짧은 것');
        }
      });
    }

    test('틀린 보기는 길이를 가리지 않고 나온다', () {
      // 묻는 뜻은 10글자, 나머지는 11~22글자. 먼 것도 나온다.
      final stepped = [
        _word('ask', 'ask', '가' * 10),
        for (var n = 11; n <= 22; n++) _word('n$n', 'word$n', '나' * n),
      ];
      final seen = <int>{};
      for (var seed = 0; seed < 60; seed++) {
        final q = buildMeaningQuestions(
                words: stepped, random: Random(seed), count: 20)
            .firstWhere((q) => q.wordId == 'ask');
        seen.addAll([
          for (final c in q.choices)
            if (c != q.answer) c.length,
        ]);
      }
      expect(seen, containsAll([11, 22]));
    });
  });

  // 낼 단어를 걸러도 보기는 모은 단어 전체에서 나온다(2026-12-11).
  group('틀린 보기를 뽑는 단어를 따로 준다', () {
    final all = [
      _word('a', 'nervous', '긴장한', example: 'I was nervous.'),
      _word('b', 'schedule', '일정'),
      _word('c', 'trend', '경향'),
      _word('e', 'huge', '거대한'),
    ];
    final asked = [all.first];

    test('묻는 것은 words에서, 틀린 보기는 pool에서 뽑는다', () {
      final meaning =
          buildMeaningQuestions(words: asked, pool: all, random: Random(1));
      expect(meaning.single.wordId, 'a');
      expect(meaning.single.choices, hasLength(4));

      final listen =
          buildListenQuestions(words: asked, pool: all, random: Random(1));
      expect(listen.single.choices, hasLength(4));

      final cloze = buildClozeQuestions(
          words: asked, pool: all, language: '영어', random: Random(1));
      expect(cloze.single.wordId, 'a');
      expect(cloze.single.choices, hasLength(4));
    });

    test('pool을 주지 않으면 words에서 뽑는다', () {
      expect(buildMeaningQuestions(words: asked), isEmpty,
          reason: '혼자뿐이면 보기를 못 만든다');
      expect(
          buildMeaningQuestions(words: all, random: Random(1)), hasLength(4));
    });
  });

  group('카드 짝 맞추기', () {
    final words = [
      for (var i = 0; i < 9; i++) _word('w$i', 'word$i', '뜻$i'),
      _word('empty', 'blank', ''), // 뜻 없음
      _word('same-meaning', 'other', '뜻0'), // 뜻이 w0과 같다
      _word('same-word', 'WORD1', '다른 뜻'), // 글이 w1과 같다
    ];

    test('여섯 짝을 놓는다: 단어마다 단어 카드 하나와 뜻 카드 하나', () {
      for (var seed = 0; seed < 10; seed++) {
        final cards = buildMatchCards(words: words, random: Random(seed));
        expect(cards, hasLength(wordMatchPairCount * 2));
        final ids = {for (final c in cards) c.wordId};
        expect(ids, hasLength(wordMatchPairCount));
        for (final id in ids) {
          final pair = cards.where((c) => c.wordId == id).toList();
          expect(pair.where((c) => c.isWord), hasLength(1));
          expect(pair.where((c) => !c.isWord), hasLength(1));
        }
      }
    });

    test('글이 같은 카드가 한 판에 두 장 놓이지 않는다', () {
      for (var seed = 0; seed < 30; seed++) {
        final cards = buildMatchCards(words: words, random: Random(seed));
        final texts = [for (final c in cards) c.text.toLowerCase()];
        expect(texts.toSet(), hasLength(texts.length));
        expect(cards.map((c) => c.wordId), isNot(contains('empty')));
      }
    });

    test('짝은 같은 단어의 단어 카드와 뜻 카드뿐이다', () {
      const word = WordMatchCard(wordId: 'a', text: 'nervous', isWord: true);
      const meaning = WordMatchCard(wordId: 'a', text: '긴장한', isWord: false);
      const other = WordMatchCard(wordId: 'b', text: '일정', isWord: false);
      expect(wordMatchCardsPair(word, meaning), isTrue);
      expect(wordMatchCardsPair(meaning, word), isTrue);
      expect(wordMatchCardsPair(word, other), isFalse);
      expect(wordMatchCardsPair(word, word), isFalse);
    });

    test('두 짝이 안 되면 판을 놓지 않고, 복습할 때가 된 단어를 먼저 넣는다', () {
      expect(buildMatchCards(words: words.sublist(0, 1)), isEmpty);
      expect(buildMatchCards(words: words.sublist(0, 2)), hasLength(4));

      final cards = buildMatchCards(
          words: words,
          dueIds: const {'w7', 'w8'},
          random: Random(4),
          pairs: 2);
      expect({for (final c in cards) c.wordId}, {'w7', 'w8'});
    });
  });
  // 복습할 때가 안 된 단어는 그 게임에서 덜 푼 것부터 낸다(2026-12-12). 그냥
  // 섞기만 하면 단어 200개에 열 문제씩 스무 판을 해도 71개가 한 번도 안 나왔다.
  group('덜 푼 단어부터 낸다', () {
    final words = [
      for (var i = 0; i < 30; i++)
        MyWord(
            id: 'w$i',
            language: '영어',
            word: 'word$i',
            meaning: '뜻$i',
            example: 'This is word$i here.'),
    ];

    /// 게임마다: 낸 단어의 id를 낸 차례대로.
    final games = <String,
        List<String> Function(
            Map<String, int> plays, Set<String> dueIds, int seed)>{
      '예문 빈칸': (plays, due, seed) => [
            for (final q in buildClozeQuestions(
                words: words,
                language: '영어',
                dueIds: due,
                plays: plays,
                random: Random(seed)))
              q.wordId,
          ],
      '뜻 고르기': (plays, due, seed) => [
            for (final q in buildMeaningQuestions(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              q.wordId,
          ],
      '듣고 고르기': (plays, due, seed) => [
            for (final q in buildListenQuestions(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              q.wordId,
          ],
      'OX 퀴즈': (plays, due, seed) => [
            for (final q in buildTrueFalseQuestions(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              q.wordId,
          ],
      '스펠링 쓰기': (plays, due, seed) => [
            for (final q in buildSpellingQuestions(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              q.wordId,
          ],
      '뜻 그대로 쓰기': (plays, due, seed) => [
            for (final q in buildMeaningTypingQuestions(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              q.wordId,
          ],
      '카드 짝 맞추기': (plays, due, seed) => {
            for (final card in buildMatchCards(
                words: words, dueIds: due, plays: plays, random: Random(seed)))
              card.wordId,
          }.toList(),
    };

    for (final MapEntry(key: name, value: ask) in games.entries) {
      test('$name: 한 번도 안 푼 단어가 푼 단어보다 먼저 나온다', () {
        // 스무 개는 한 번씩 풀었고 열 개는 안 풀었다.
        final plays = {for (var i = 0; i < 20; i++) 'w$i': 1};
        final fresh = {for (var i = 20; i < 30; i++) 'w$i'};
        for (var seed = 0; seed < 10; seed++) {
          final asked = ask(plays, const {}, seed);
          expect(asked, isNotEmpty);
          expect(asked.toSet().difference(fresh), isEmpty,
              reason: '씨앗 $seed: $asked');
        }
      });

      test('$name: 푼 횟수가 적은 차례로 돈다(판마다 횟수를 올리면 모든 단어가 한 번씩)', () {
        final plays = <String, int>{};
        var rounds = 0;
        while (plays.length < words.length && rounds < 20) {
          for (final id in ask(plays, const {}, rounds)) {
            plays[id] = (plays[id] ?? 0) + 1;
          }
          rounds++;
        }
        expect(plays.keys.toSet(), {for (final w in words) w.id},
            reason: '$rounds판 안에 모든 단어가 나온다');
        expect(plays.values.toSet(), {1}, reason: '한 바퀴를 도는 동안 두 번 나온 단어가 없다');
      });

      // 사용자 결정(2026-12-14): 푼 횟수가 먼저, 같으면 복습할 단어가 먼저다.
      // 전에는 복습할 단어를 많이 풀었어도 늘 먼저 내서, 복습하기 전까지 다른
      // 단어가 안 나왔다.
      test('$name: 푼 횟수가 같으면 복습할 때가 된 단어가 먼저 나온다', () {
        const due = {'w3', 'w4'};
        // 모두 한 번씩 풀었다 - 복습할 단어 둘이 먼저다.
        final plays = {for (final w in words) w.id: 1};
        for (var seed = 0; seed < 10; seed++) {
          final asked = ask(plays, due, seed);
          if (name == '카드 짝 맞추기') {
            expect(asked, containsAll(due), reason: '씨앗 $seed');
          } else {
            expect(asked.take(2).toSet(), due, reason: '씨앗 $seed: $asked');
          }
        }
      });

      test('$name: 복습할 단어를 더 많이 풀었으면 덜 푼 다른 단어가 먼저다', () {
        const due = {'w3', 'w4'};
        final plays = {'w3': 9, 'w4': 7, for (var i = 5; i < 20; i++) 'w$i': 1};
        for (var seed = 0; seed < 10; seed++) {
          final asked = ask(plays, due, seed);
          expect(asked, isNot(contains('w3')), reason: '씨앗 $seed: $asked');
          expect(asked, isNot(contains('w4')), reason: '씨앗 $seed: $asked');
        }
      });
    }

    // 복습한 적 없는 단어는 모두 '복습할 때가 된 단어'다. 그 묶음을 그냥 섞으면
    // 게임만 하는 사람에게는 달라지는 것이 없다(처음에 그렇게 고쳤다가 앱이
    // 부르는 길로 다시 재서 알았다).
    for (final MapEntry(key: name, value: ask) in games.entries) {
      test('$name: 복습할 때가 된 단어끼리도 덜 푼 것부터 낸다', () {
        final due = {for (final w in words) w.id};
        final plays = {for (var i = 0; i < 20; i++) 'w$i': 1};
        final fresh = {for (var i = 20; i < 30; i++) 'w$i'};
        for (var seed = 0; seed < 10; seed++) {
          final asked = ask(plays, due, seed);
          expect(asked, isNotEmpty);
          expect(asked.toSet().difference(fresh), isEmpty,
              reason: '씨앗 $seed: $asked');
        }
      });

      test('$name: 모두 복습할 때가 됐어도 판마다 돌리면 모든 단어가 한 번씩 나온다', () {
        final due = {for (final w in words) w.id};
        final plays = <String, int>{};
        var rounds = 0;
        while (plays.length < words.length && rounds < 20) {
          for (final id in ask(plays, due, rounds)) {
            plays[id] = (plays[id] ?? 0) + 1;
          }
          rounds++;
        }
        expect(plays.keys.toSet(), due, reason: '$rounds판 안에 모든 단어가 나온다');
        expect(plays.values.toSet(), {1}, reason: '한 바퀴를 도는 동안 두 번 나온 단어가 없다');
      });
    }

    test('푼 횟수가 같은 단어끼리는 판마다 섞인다', () {
      final plays = {for (final w in words) w.id: 2};
      final orders = {
        for (var seed = 0; seed < 10; seed++)
          games['뜻 고르기']!(plays, const {}, seed).join(','),
      };
      expect(orders.length, greaterThan(5));
    });

    test('횟수가 0·1·2로 갈리면 0인 것 다 나온 뒤 1, 그 뒤 2다', () {
      final plays = {
        for (var i = 0; i < 10; i++) 'w$i': 2,
        for (var i = 10; i < 20; i++) 'w$i': 1,
      };
      for (var seed = 0; seed < 10; seed++) {
        final asked = [
          for (final q in buildSpellingQuestions(
              words: words, plays: plays, count: 30, random: Random(seed)))
            int.parse(q.wordId.substring(1)),
        ];
        expect(asked, hasLength(30));
        expect(asked.take(10).every((i) => i >= 20), isTrue, reason: '$asked');
        expect(asked.skip(10).take(10).every((i) => i >= 10 && i < 20), isTrue,
            reason: '$asked');
        expect(asked.skip(20).every((i) => i < 10), isTrue, reason: '$asked');
      }
    });

    test('횟수를 안 넘기면 전처럼 섞기만 한다', () {
      for (var seed = 0; seed < 5; seed++) {
        expect(games['뜻 고르기']!(const {}, const {}, seed), [
          for (final q
              in buildMeaningQuestions(words: words, random: Random(seed)))
            q.wordId,
        ]);
      }
      // 안 푼 단어가 없다는 것도 넘긴 것이다: 모두 0이면 섞인 차례 그대로다.
      final asked = {
        for (var seed = 0; seed < 20; seed++)
          ...games['뜻 고르기']!(const {}, const {}, seed),
      };
      expect(asked.length, greaterThan(20), reason: '씨앗마다 다른 단어가 나온다');
    });
  });
  // 답을 달아 둔 예문 122개로 재서 더했다(2026-12-12). 그 전에는 비교급·최상급과
  // -oes 복수로 든 단어 13개를 못 찾아, 그런 예문만 있는 단어는 빈칸 문제로
  // 나지 않았다.
  group('영어 예문의 비교급·최상급과 복수 꼴', () {
    String? blank(String word, String text, {bool adjective = false}) =>
        blankOutWord(text, word, language: '영어', adjective: adjective);

    test('꾸미는 말은 비교급·최상급으로 든 것도 찾는다', () {
      for (final (word, text, want) in const [
        ('big', 'This one is bigger.', 'This one is _____.'),
        ('big', 'It is the biggest house.', 'It is the _____ house.'),
        ('happy', 'She looks happier now.', 'She looks _____ now.'),
        ('happy', 'He is the happiest boy.', 'He is the _____ boy.'),
        ('nice', 'That is nicer.', 'That is _____.'),
        ('large', 'The largest room is here.', 'The _____ room is here.'),
        ('hot', 'It is hotter today.', 'It is _____ today.'),
        ('easy', 'This is the easiest way.', 'This is the _____ way.'),
        ('old', 'My older brother came.', 'My _____ brother came.'),
        ('cold', 'It was the coldest night.', 'It was the _____ night.'),
      ]) {
        expect(blank(word, text, adjective: true), want,
            reason: '$word | $text');
      }
    });

    test('꾸미는 말이 아니면 -er·-est를 그 단어의 꼴로 보지 않는다', () {
      // teach를 묻는데 teacher가, work를 묻는데 worker가 비워지면 안 된다.
      for (final (word, text) in const [
        ('teach', 'My teacher is kind.'),
        ('work', 'The worker left.'),
        ('play', 'The player scored.'),
        ('big', 'This one is bigger.'),
        ('for', 'We walked in the forest.'),
      ]) {
        expect(blank(word, text), isNull, reason: '$word | $text');
      }
    });

    test('꾸미는 말이어도 글자만 겹치는 다른 말은 찾지 않는다', () {
      for (final (word, text) in const [
        ('hot', 'We stayed at a hotel.'),
        ('big', 'He is a bigot.'),
        ('nice', 'He spoke nicely.'),
        ('quick', 'She ran quickly.'),
        ('happy', 'Happiness matters.'),
        ('good', 'Goodbye, friend.'),
        ('late', 'He ate a plate of food.'),
      ]) {
        expect(blank(word, text, adjective: true), isNull,
            reason: '$word | $text');
      }
    });

    test('-oes·-zzes 복수를 찾는다. 짧은 말은 보지 않는다', () {
      expect(blank('potato', 'I bought potatoes.'), 'I bought _____.');
      expect(blank('hero', 'They are heroes.'), 'They are _____.');
      expect(blank('tomato', 'Two tomatoes, please.'), 'Two _____, please.');
      expect(blank('quiz', 'We had two quizzes.'), 'We had two _____.');
      // toes를 to로, shoes를 sho로 보지 않는다.
      expect(blank('to', 'My toes are cold.'), isNull);
      expect(blank('sho', 'New shoes are nice.'), isNull);
    });

    test('규칙대로 바뀌지 않는 비교급: farther·further·less·least', () {
      expect(blank('far', 'He went farther.'), 'He went _____.');
      expect(blank('far', 'Read further.'), 'Read _____.');
      expect(blank('little', 'I have less time.'), 'I have _____ time.');
      expect(blank('little', 'At least try.'), 'At _____ try.');
    });

    MyWord entry(String id, String text, String meaning, String example) =>
        MyWord(
            id: id,
            language: '영어',
            word: text,
            meaning: meaning,
            example: example);

    test('문제 만들기: 뜻이 꾸미는 말인 단어만 비교급 예문으로 문제가 난다', () {
      final words = [
        entry('big', 'big', '큰', 'This one is bigger.'),
        entry('teach', 'teach', '가르치다', 'My teacher is kind.'),
        entry('work', 'work', '일', 'The worker left.'),
        for (var i = 0; i < 8; i++) entry('f$i', 'filler$i', '채움$i', ''),
      ];
      for (var seed = 0; seed < 10; seed++) {
        final questions = buildClozeQuestions(
            words: words, language: '영어', random: Random(seed));
        expect([for (final q in questions) q.wordId], ['big'],
            reason: '씨앗 $seed');
        expect(questions.single.prompt, 'This one is $wordGameBlank.');
        expect(questions.single.reveal, 'This one is bigger.');
      }
    });

    test('문제 만들기: 예문에 비교급으로 든 꾸미는 말은 틀린 보기로 내지 않는다', () {
      // house를 묻는 예문에 bigger가 있다. big은 그 문장에 이미 든 말이다.
      final words = [
        entry('house', 'house', '집', 'We need a bigger house.'),
        entry('big', 'big', '큰', ''),
        entry('car', 'car', '차', ''),
        entry('tree', 'tree', '나무', ''),
        entry('door', 'door', '문', ''),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final question = buildClozeQuestions(
                words: words, language: '영어', random: Random(seed))
            .single;
        expect(question.choices, isNot(contains('big')), reason: '씨앗 $seed');
      }
    });
  });
  // 스펠링 쓰기는 자판의 자동 고침을 꺼서 é를 적으려면 e를 길게 눌러야 한다.
  // 답을 달아 둔 90쌍으로 재 보니 같은 답 61쌍 가운데 12쌍을 안 받았는데 전부
  // 악센트였다(2026-12-12).
  group('악센트가 든 말', () {
    bool accepts(String answer, String typed) =>
        WordTypingQuestion(wordId: 'x', prompt: 'p', answer: answer)
            .accepts(typed);

    test('악센트 없이 적어도, 표를 따로 붙여 적어도 맞다', () {
      for (final (answer, typed) in const [
        ('café', 'cafe'),
        ('café', 'Cafe'),
        ('café', 'cafe\u0301'),
        ('cafe\u0301', 'café'),
        ('résumé', 'resume'),
        ('cliché', 'cliche'),
        ('naïve', 'naive'),
        ('fiancé', 'fiance'),
        ('jalapeño', 'jalapeno'),
        ('déjà vu', 'deja vu'),
        ('Pokémon', 'pokemon'),
        ('façade', 'facade'),
        ('piñata', 'pinata'),
        ('crème brûlée', 'creme brulee'),
        ('über', 'uber'),
        ('nǐ hǎo', 'ni hao'),
        ('cafe', 'café'),
      ]) {
        expect(accepts(answer, typed), isTrue, reason: '$answer ← $typed');
      }
    });

    test('악센트 말고 다른 글자가 다르면 틀리다', () {
      for (final (answer, typed) in const [
        ('café', 'caffe'),
        ('café', 'caf'),
        ('résumé', 'resumes'),
        ('naïve', 'native'),
        ('jalapeño', 'jalapino'),
      ]) {
        expect(accepts(answer, typed), isFalse, reason: '$answer ← $typed');
      }
    });

    test('라틴 글자가 아닌 것은 건드리지 않는다', () {
      // 가나의 탁점, 키릴 글자의 표는 다른 글자를 만든다.
      for (final (answer, typed) in const [
        ('が', 'か'),
        ('ガ', 'カ'),
        ('ぱ', 'は'),
        ('й', 'и'),
        ('ё', 'е'),
        ('straße', 'strasse'),
        ('æon', 'aeon'),
      ]) {
        expect(accepts(answer, typed), isFalse, reason: '$answer ← $typed');
      }
      expect(accepts('コーヒー', 'コーヒー'), isTrue);
      expect(accepts('한글', '한글'), isTrue);
    });

    test('예문에서 찾을 때도 악센트를 가리지 않는다', () {
      String? blank(String word, String text) =>
          blankOutWord(text, word, language: '영어');
      expect(blank('café', 'I went to a cafe yesterday.'),
          'I went to a _____ yesterday.');
      expect(blank('cafe', 'I went to a café yesterday.'),
          'I went to a _____ yesterday.');
      expect(blank('café', 'I went to a cafe\u0301 yesterday.'),
          'I went to a _____ yesterday.',
          reason: '표를 따로 붙인 é도 통째로 비운다');
      expect(blank('cafe\u0301', 'I went to a café yesterday.'),
          'I went to a _____ yesterday.');
      expect(blank('naive', 'She is so naïve.'), 'She is so _____.');
      expect(blank('jalapeño', 'I like jalapenos.'), 'I like _____.',
          reason: '꼴이 바뀐 것도 찾는다');
      // 다른 말 속의 글자는 찾지 않는다.
      expect(blank('cafe', 'The cafeteria is open.'), isNull);
      expect(blank('café', 'The cafeteria is open.'), isNull);
      // 표를 따로 붙여 적은 단어도 같다: 끝이 낱말 글자라 경계를 본다.
      expect(blank('cafe\u0301', 'The cafeteria is open.'), isNull);
      expect(blank('jalapen\u0303o', 'I like jalapenos.'), 'I like _____.');
      // 악센트가 붙은 글자도 낱말의 글자다: caf는 café의 앞부분일 뿐이다.
      expect(blank('caf', 'A café is nearby.'), isNull);
      expect(blank('cole', 'The école is old.'), isNull);
    });

    test('힌트는 글자 뒤에 따로 붙인 악센트 표를 글자로 세지 않는다', () {
      expect(firstLetterHint('café'), 'c···');
      expect(firstLetterHint('cafe\u0301'), 'c···');
      expect(firstLetterHintSpoken('cafe\u0301'), '첫 글자 c, 모두 4글자');
      // 보이는 첫 글자의 악센트는 둔다.
      expect(firstLetterHint('e\u0301clair'), 'e\u0301·····');
      expect(firstLetterHint('éclair'), 'é·····');
    });

    test('틀린 글자를 짚을 때 악센트만 다른 글자는 짚지 않는다', () {
      // 'caffe'로 적었다: 남는 f만 문제고, é는 e로 적어도 맞은 글자다.
      expect(missedAnswerLetters('cafe', 'café'), isEmpty);
      // 적은 쪽에 악센트가 있어도, 두 쪽의 악센트가 달라도 같다.
      expect(missedAnswerLetters('café', 'cafe'), isEmpty);
      expect(missedAnswerLetters('cafè', 'café'), isEmpty);
      expect(missedAnswerLetters('caf', 'café'), {3});
    });
  });

  // 예문이 그 단어뿐이면(Absolutely!) 빈칸을 내고 나면 부호만 남는다. 해석도
  // 없으면 보기 넷에서 찍는 문제다(2026-12-12에 쟀다: 스물세 단어 가운데 아홉).
  group('빈칸만 남는 예문', () {
    MyWord one(String id, String word, String example,
            {String translation = '', String language = '영어'}) =>
        MyWord(
          id: id,
          language: language,
          word: word,
          meaning: '뜻 $id',
          example: example,
          exampleTranslation: translation,
        );
    // 틀린 보기로 쓸 단어들. 예문이 없어 문제가 되지 않는다.
    List<MyWord> fillers(String language) => [
          for (final (i, text)
              in ['alpha', 'bravo', 'charlie', 'delta'].indexed)
            MyWord(id: 'f$i', language: language, word: text, meaning: '채움 $i'),
        ];
    List<WordGameQuestion> ask(List<MyWord> words,
            {String language = '영어', int seed = 1}) =>
        buildClozeQuestions(
          words: [...words, ...fillers(language)],
          language: language,
          random: Random(seed),
          count: 99,
        );

    test('해석이 없으면 문제로 내지 않는다', () {
      for (final example in [
        'Absolutely!',
        'Absolutely',
        '  absolutely.  ',
        '"Absolutely."',
        'Absolutely...',
        'Absolutely! Absolutely!',
        '- Absolutely?!',
      ]) {
        expect(ask([one('1', 'absolutely', example)]), isEmpty,
            reason: example);
      }
      // 해석 칸에 띄어쓰기만 있어도 없는 것이다.
      expect(ask([one('1', 'absolutely', 'Absolutely!', translation: '  ')]),
          isEmpty);
    });

    test('일본어·중국어의 부호와 여러 낱말로 된 말도 같다', () {
      expect(ask([one('1', 'すごい', 'すごい！', language: '일본어')], language: '일본어'),
          isEmpty);
      expect(ask([one('1', '大丈夫', '「大丈夫？」', language: '일본어')], language: '일본어'),
          isEmpty);
      expect(ask([one('1', '谢谢', '谢谢。', language: '중국어')], language: '중국어'),
          isEmpty);
      expect(ask([one('1', '加油', '加油！加油！', language: '중국어')], language: '중국어'),
          isEmpty);
      expect(ask([one('1', 'thank you', 'Thank you.')]), isEmpty);
      // 꼴이 바뀌어 든 것도 빈칸만 남으면 같다.
      expect(ask([one('1', 'run', 'Running!')]), isEmpty);
    });

    test('해석이 있으면 낸다 - 해석을 보고 고를 수 있다', () {
      final questions =
          ask([one('1', 'absolutely', 'Absolutely!', translation: ' 물론이지! ')]);
      expect(questions, hasLength(1));
      expect(questions.single.prompt, '$wordGameBlank!');
      expect(questions.single.hint, '물론이지!');
    });

    test('글자가 하나라도 남으면 낸다', () {
      expect(ask([one('1', 'sorry', 'Oh, sorry.')]).single.prompt,
          'Oh, $wordGameBlank.');
      expect(ask([one('1', 'apple', 'An apple a day.')]).single.prompt,
          'An $wordGameBlank a day.');
      expect(
          ask([one('1', '学校', '学校に行く。', language: '일본어')], language: '일본어')
              .single
              .prompt,
          '$wordGameBlankに行く。');
      expect(
          ask([one('1', '喜欢', '我喜欢你。', language: '중국어')], language: '중국어')
              .single
              .prompt,
          '我$wordGameBlank你。');
      // 숫자도 실마리다.
      expect(ask([one('1', 'apples', '3 apples!')]).single.prompt,
          '3 $wordGameBlank!');
    });

    test('빈칸만 남는 예문은 건너뛰고 다른 예문으로 낸다', () {
      final word = MyWord(
        id: '1',
        language: '영어',
        word: 'absolutely',
        meaning: '물론',
        examples: const [
          WordExample(text: 'Absolutely!'),
          WordExample(text: 'You are absolutely right.'),
          WordExample(text: '"Absolutely."'),
        ],
      );
      // 예문을 섞으니 씨앗마다 차례가 다르다. 어느 차례에서나 같은 예문이다.
      for (var seed = 0; seed < 20; seed++) {
        final questions = ask([word], seed: seed);
        expect(questions, hasLength(1), reason: '씨앗 $seed');
        expect(questions.single.prompt, 'You are $wordGameBlank right.',
            reason: '씨앗 $seed');
      }
    });

    test('건너뛴 단어가 다른 단어의 문제를 막지 않는다', () {
      final questions = ask([
        one('1', 'absolutely', 'Absolutely!'),
        one('2', 'nervous', 'I am nervous about it.'),
        one('3', 'wait', 'Wait'),
      ]);
      expect([for (final q in questions) q.wordId], ['2']);
      // 건너뛴 단어도 틀린 보기로는 나올 수 있다.
      expect(questions.single.choices, hasLength(wordGameChoiceCount));
    });
  });

  // 듣고 고르기는 단어를 소리로만 낸다. 소리가 같은 단어(暑い·熱い)의 뜻이 틀린
  // 보기로 나오면 둘 다 맞는 답인데 하나는 틀렸다고 한다(2026-12-12에 쟀다:
  // 단어 열여섯 개에서 그런 단어 문제의 20~42%).
  group('듣고 고르기: 소리가 같은 단어', () {
    var next = 0;
    MyWord heard(String word, String meaning, String sound,
            {String language = '일본어'}) =>
        MyWord(
          id: 's${next++}',
          language: language,
          word: word,
          meaning: meaning,
          pronunciation: sound,
        );
    // 소리가 같은 짝 둘과 다른 단어 넷.
    List<MyWord> japanese({String hot = '아츠이', String heat = '아츠이'}) => [
          heard('暑い', '덥다', hot),
          heard('熱い', '뜨겁다', heat),
          heard('紙', '종이', '카미'),
          heard('髪', '머리카락', '카미'),
          heard('猫', '고양이', '네코'),
          heard('水', '물', '미즈'),
          heard('学校', '학교', '각코'),
          heard('寒い', '춥다', '사무이'),
        ];

    /// [words]로 [seeds]번 문제를 만들어, [word]의 문제에 나온 틀린 보기를 모은다.
    Set<String> wrongChoicesFor(
      String word,
      List<MyWord> words, {
      bool listen = true,
      int seeds = 120,
    }) {
      final seen = <String>{};
      for (var seed = 0; seed < seeds; seed++) {
        final questions = listen
            ? buildListenQuestions(
                words: words, random: Random(seed), count: 99)
            : buildMeaningQuestions(
                words: words, random: Random(seed), count: 99);
        for (final q in questions) {
          if ((listen ? q.reveal : q.prompt) != word) continue;
          seen.addAll([
            for (final (i, choice) in q.choices.indexed)
              if (i != q.answerIndex) choice,
          ]);
        }
      }
      return seen;
    }

    test('발음이 같은 단어의 뜻은 틀린 보기로 내지 않는다', () {
      final words = japanese();
      expect(wrongChoicesFor('暑い', words), isNot(contains('뜨겁다')));
      expect(wrongChoicesFor('熱い', words), isNot(contains('덥다')));
      expect(wrongChoicesFor('紙', words), isNot(contains('머리카락')));
      expect(wrongChoicesFor('髪', words), isNot(contains('종이')));
      // 소리가 다른 단어의 뜻은 그대로 나온다.
      expect(wrongChoicesFor('暑い', words), containsAll(['춥다', '종이', '물']));
      // 문제는 그대로 난다 - 보기가 모자라지 않다.
      expect(wrongChoicesFor('猫', words), isNotEmpty);
    });

    test('중국어와 영어도 같다', () {
      final chinese = [
        heard('他', '그', '타', language: '중국어'),
        heard('她', '그녀', '타', language: '중국어'),
        heard('做', '하다', '쭈어', language: '중국어'),
        heard('坐', '앉다', '쭈어', language: '중국어'),
        heard('朋友', '친구', '펑요우', language: '중국어'),
        heard('学校', '학교', '쉬에샤오', language: '중국어'),
        heard('吃', '먹다', '츠', language: '중국어'),
        heard('水', '물', '쉐이', language: '중국어'),
      ];
      expect(wrongChoicesFor('他', chinese), isNot(contains('그녀')));
      expect(wrongChoicesFor('坐', chinese), isNot(contains('하다')));
      final english = [
        heard('flower', '꽃', '플라워', language: '영어'),
        heard('flour', '밀가루', '플라워', language: '영어'),
        heard('nervous', '긴장한', '너버스', language: '영어'),
        heard('apple', '사과', '애플', language: '영어'),
        heard('run', '달리다', '런', language: '영어'),
        heard('quiet', '조용한', '콰이엇', language: '영어'),
      ];
      expect(wrongChoicesFor('flower', english), isNot(contains('밀가루')));
      expect(wrongChoicesFor('flour', english), isNot(contains('꽃')));
    });

    test('글이 보이는 뜻 고르기에서는 그대로 낸다', () {
      // 글이 다르니 가릴 수 있다. 헷갈리는 좋은 보기다.
      final words = japanese();
      expect(wrongChoicesFor('暑い', words, listen: false), contains('뜨겁다'));
      expect(wrongChoicesFor('紙', words, listen: false), contains('머리카락'));
    });

    test('발음을 안 적은 단어는 소리가 같다고 보지 않는다', () {
      // 둘 다 비었다고 같은 소리가 아니다.
      expect(
          wrongChoicesFor('暑い', japanese(hot: '', heat: '')), contains('뜨겁다'));
      // 한쪽만 적었다.
      expect(wrongChoicesFor('暑い', japanese(hot: '아츠이', heat: '')),
          contains('뜨겁다'));
      expect(wrongChoicesFor('暑い', japanese(hot: '', heat: '아츠이')),
          contains('뜨겁다'));
      // 부호만 적은 것도 안 적은 것이다.
      expect(wrongChoicesFor('暑い', japanese(hot: '-', heat: '-')),
          contains('뜨겁다'));
    });

    test('발음의 띄어쓰기·부호·대소문자는 가리지 않는다', () {
      expect(wrongChoicesFor('暑い', japanese(hot: ' 아츠 이 ', heat: '아츠이')),
          isNot(contains('뜨겁다')));
      expect(wrongChoicesFor('暑い', japanese(hot: '[아츠이]', heat: '아츠-이')),
          isNot(contains('뜨겁다')));
      expect(wrongChoicesFor('暑い', japanese(hot: 'Atsui', heat: 'atsui')),
          isNot(contains('뜨겁다')));
      // 소리가 다르면 그대로 나온다.
      expect(wrongChoicesFor('暑い', japanese(hot: '아츠이', heat: '아쯔이')),
          contains('뜨겁다'));
    });

    test('소리가 같은 단어의 뜻과 겹치는 다른 단어의 뜻도 내지 않는다', () {
      // 熱い의 뜻('뜨겁다')도 '아츠이'의 맞는 뜻이다. 그 뜻과 겹치는 뜻을 가진
      // 다른 단어(소리는 다르다)도 틀린 보기가 될 수 없다.
      final words = [
        ...japanese(),
        heard('ホット', '뜨거운, 핫한', '홋토'),
      ];
      expect(wrongChoicesFor('暑い', words), isNot(contains('뜨거운, 핫한')));
      // 소리가 같은 짝이 없는 단어에는 그대로 나온다.
      expect(wrongChoicesFor('猫', words), contains('뜨거운, 핫한'));
    });

    test('뜻을 그림 글자로만 적은 단어도 소리로 가린다', () {
      // 그런 뜻은 견줄 낱뜻이 없어 '뜻이 겹친다'로는 안 걸린다. 소리로 걸러야 한다.
      final words = [
        heard('暑い', '덥다', '아츠이'),
        heard('熱い', '🔥', '아츠이'),
        heard('猫', '고양이', '네코'),
        heard('水', '물', '미즈'),
        heard('学校', '학교', '각코'),
        heard('愛', '♥', '아이'),
      ];
      expect(wrongChoicesFor('暑い', words), isNot(contains('🔥')));
      // 소리가 다른 단어의 그림 글자 뜻은 그대로 나온다.
      expect(wrongChoicesFor('暑い', words), contains('♥'));
      expect(wrongChoicesFor('猫', words), contains('🔥'));
    });

    test('낼 단어만 넘겨도 모은 단어 전체의 발음으로 가린다', () {
      final all = japanese();
      final seen = <String>{};
      for (var seed = 0; seed < 120; seed++) {
        final questions = buildListenQuestions(
            words: [all.first], pool: all, random: Random(seed), count: 99);
        expect(questions, hasLength(1));
        seen.addAll([
          for (final (i, choice) in questions.single.choices.indexed)
            if (i != questions.single.answerIndex) choice,
        ]);
      }
      expect(seen, isNot(contains('뜨겁다')));
      expect(seen, contains('춥다'));
    });
  });

  // 같은 단어를 뜻만 달리 두 번 모았으면 어느 쪽 뜻을 적어도 맞다. '같은
  // 단어'는 다른 게임과 같은 열쇠로 본다(2026-12-12에 쟀다: 뜻 고르기는 같은
  // 단어로 보는 여덟 짝 가운데 일곱을 여기서는 다른 단어로 봤다).
  group('뜻 그대로 쓰기: 글의 꼴만 다른 같은 단어', () {
    var next = 0;
    MyWord one(String word, String meaning) =>
        MyWord(id: 'k${next++}', language: '영어', word: word, meaning: meaning);
    List<MyWord> fillers() => [
          one('alpha', '가'),
          one('bravo', '나'),
          one('charlie', '다'),
        ];
    WordTypingQuestion ask(String prompt, List<MyWord> words,
            {List<MyWord>? pool}) =>
        buildMeaningTypingQuestions(
                words: words, pool: pool, random: Random(1), count: 99)
            .firstWhere((q) => q.prompt == prompt);

    // (단어, 뜻, 꼴만 다른 같은 단어, 그 뜻)
    const same = [
      ('bank', '은행', 'Bank', '둑'),
      ("don't", '하지 마', 'don’t', '~않다'),
      ('café', '카페', 'cafe', '찻집'),
      ('Ｔシャツ', '티셔츠', 'Tシャツ', '반팔'),
      ('run (v.)', '달리다', 'run (n.)', '달리기'),
      ('well-known', '유명한', 'well‑known', '잘 알려진'),
      ('ice cream', '아이스크림', 'ice  cream', '빙과'),
      ('O.K.', '좋아', 'OK', '괜찮아'),
    ];

    test('어느 쪽 뜻을 적어도 맞다', () {
      for (final (a, am, b, bm) in same) {
        final words = [one(a, am), one(b, bm), ...fillers()];
        expect(ask(a, words).alsoAccepted, [bm], reason: '$a / $b');
        expect(ask(a, words).accepts(bm), isTrue, reason: '$a ← $bm');
        expect(ask(b, words).alsoAccepted, [am], reason: '$b / $a');
        expect(ask(b, words).accepts(am), isTrue, reason: '$b ← $am');
        // 제 뜻은 물론 맞다.
        expect(ask(a, words).accepts(am), isTrue);
      }
    });

    test('뜻 고르기와 같은 기준이다: 서로의 뜻을 틀린 보기로 내지 않는다', () {
      for (final (a, am, b, bm) in same) {
        final words = [one(a, am), one(b, bm), ...fillers()];
        for (var seed = 0; seed < 30; seed++) {
          for (final q in buildMeaningQuestions(
              words: words, random: Random(seed), count: 99)) {
            if (q.prompt == a) {
              expect(q.choices, isNot(contains(bm)), reason: '$a / $b');
            }
          }
        }
      }
    });

    test('다른 단어의 뜻은 받지 않는다', () {
      final words = [
        one('run', '달리다'),
        one('runs', '운영하다'),
        one('ran', '달렸다'),
        one('rum', '럼주'),
        ...fillers(),
      ];
      final question = ask('run', words);
      expect(question.alsoAccepted, isEmpty);
      expect(question.accepts('운영하다'), isFalse);
      expect(question.accepts('럼주'), isFalse);
    });

    test('뜻을 안 적은 같은 단어는 넣지 않고, 제 뜻을 두 번 넣지 않는다', () {
      final words = [
        one('bank', '은행'),
        one('Bank', '  '),
        one('BANK', ' 둑 '),
        ...fillers(),
      ];
      // 앞뒤 띄어쓰기는 다듬어 싣는다.
      expect(ask('bank', words).alsoAccepted, ['둑']);
      expect(ask('BANK', words).alsoAccepted, ['은행']);
    });

    test('낼 단어만 넘겨도 모은 단어 전체에서 찾는다', () {
      final asked = one("don't", '하지 마');
      final all = [asked, one('don’t', '~않다'), ...fillers()];
      final question = ask("don't", [asked], pool: all);
      expect(question.alsoAccepted, ['~않다']);
      // 넘긴 단어에만 있는 것으로는 찾지 않는다(넘긴 것이 전체일 때와 같다).
      expect(ask("don't", [asked]).alsoAccepted, isEmpty);
    });
  });

  // 듣고 고르기는 단어를 읽어 준다. 읽을 글자가 없는 단어는 아무 소리도 안
  // 나서 찍는 문제가 된다(2026-12-12).
  group('듣고 고르기: 읽을 글자가 없는 단어', () {
    var next = 0;
    MyWord one(String word, String meaning) =>
        MyWord(id: 'm${next++}', language: '일본어', word: word, meaning: meaning);
    List<MyWord> words() => [
          one('…', '말줄임'),
          one('♥', '하트'),
          one('😂', '웃겨'),
          one('???', '모름'),
          one('… (줄임표)', '줄임'),
          one('(笑)', '웃음'),
          one('100', '백'),
          one('猫', '고양이'),
          one('水', '물'),
          one('学校', '학교'),
        ];

    test('소리로 낼 수 없는 단어는 내지 않는다', () {
      final asked = {
        for (final q in buildListenQuestions(
            words: words(), random: Random(1), count: 99))
          q.reveal,
      };
      // 덧말만 있는 단어('(笑)')는 그 글을 읽는다. 숫자도 읽는다.
      expect(asked, {'(笑)', '100', '猫', '水', '学校'});
    });

    test('글이 보이는 뜻 고르기는 그대로 낸다', () {
      final asked = {
        for (final q in buildMeaningQuestions(
            words: words(), random: Random(1), count: 99))
          q.prompt,
      };
      expect(asked, containsAll(['…', '♥', '😂', '???', '… (줄임표)']));
      expect(asked, hasLength(10));
    });

    test('그런 단어의 뜻은 틀린 보기로는 나온다', () {
      final seen = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        for (final q in buildListenQuestions(
            words: words(), random: Random(seed), count: 99)) {
          seen.addAll(q.choices);
        }
      }
      expect(seen, containsAll(['말줄임', '하트', '웃겨']));
    });
  });

  // 문장에서 낱말을 눌러 모으면 문장 첫 낱말은 대문자로 들어온다(What). 그
  // 단어를 묻는 빈칸은 보기 넷 가운데 답만 대문자라 답이 드러났다(2026-12-12에
  // 쟀다: 실제 같은 단어 열네 개에서 문제의 8%).
  group('빈칸 채우기: 보기의 첫 글자', () {
    var next = 0;
    MyWord one(String word, {String example = '', String language = '영어'}) =>
        MyWord(
          id: 'c${next++}',
          language: language,
          word: word,
          meaning: '뜻 $next',
          example: example,
        );

    /// [asked]를 묻는 문제 하나. 다른 단어 셋([others])이 모두 틀린 보기가 된다.
    WordGameQuestion ask(MyWord asked, List<String> others,
        {String language = '영어', int seed = 1}) {
      final questions = buildClozeQuestions(
        words: [asked],
        pool: [
          asked,
          for (final text in others) one(text, language: language),
        ],
        language: language,
        random: Random(seed),
      );
      return questions.single;
    }

    String answerOf(WordGameQuestion q) => q.choices[q.answerIndex];

    test('문장 첫머리의 빈칸은 보기를 모두 대문자로 시작하게 한다', () {
      // 대문자로 모은 단어: 답만 대문자가 아니다.
      var q = ask(one('What', example: 'What does this word mean?'),
          ['trend', 'huge', 'slowly']);
      expect(q.prompt, '$wordGameBlank does this word mean?');
      expect(answerOf(q), 'What');
      expect(q.choices.toSet(), {'What', 'Trend', 'Huge', 'Slowly'});
      // 소문자로 모은 단어도 그 자리에 맞춘다.
      q = ask(one('slowly', example: 'Slowly, the door opened.'),
          ['trend', 'What', 'give up']);
      expect(answerOf(q), 'Slowly');
      expect(q.choices.toSet(), {'Slowly', 'Trend', 'What', 'Give up'});
    });

    test('앞 문장이 끝난 뒤와 따옴표 안의 첫머리도 첫머리다', () {
      var q = ask(
          one('actually', example: 'Wait. Actually, I changed my mind.'),
          ['trend', 'huge', 'slowly']);
      expect(q.prompt, 'Wait. $wordGameBlank, I changed my mind.');
      expect(q.choices.toSet(), {'Actually', 'Trend', 'Huge', 'Slowly'});
      q = ask(one('what', example: '"What?" she said.'),
          ['trend', 'huge', 'slowly']);
      expect(q.choices.toSet(), {'What', 'Trend', 'Huge', 'Slowly'});
      q = ask(
          one('run', example: 'Stop! Run! Now!'), ['trend', 'huge', 'slowly']);
      expect(q.choices.toSet(), {'Run', 'Trend', 'Huge', 'Slowly'});
      // 쉼표·쌍점 뒤는 첫머리가 아니다. 거기 든 말이 대문자여도 그대로 둔다.
      q = ask(one('Monday', example: 'Oh, Monday is fine.'),
          ['trend', 'huge', 'slowly']);
      expect(q.choices.toSet(), {'Monday', 'trend', 'huge', 'slowly'});
    });

    test('문장 가운데의 빈칸은 대문자로 모은 답을 소문자로 시작하게 한다', () {
      final q = ask(one('Honestly', example: 'I honestly forgot about it.'),
          ['trend', 'Monday', 'slowly']);
      expect(q.prompt, 'I $wordGameBlank forgot about it.');
      expect(answerOf(q), 'honestly');
      // 틀린 보기는 모은 그대로다(본래 대문자인지 알 길이 없다).
      expect(q.choices.toSet(), {'honestly', 'trend', 'Monday', 'slowly'});
    });

    test('문장 첫머리여도 예문이 소문자로 적혀 있으면 답을 소문자로 맞춘다', () {
      final q = ask(one('What', example: 'what does this word mean?'),
          ['trend', 'huge', 'slowly']);
      expect(q.choices.toSet(), {'what', 'trend', 'huge', 'slowly'});
      expect(answerOf(q), 'what');
    });

    test('본래 대문자인 말은 그대로 둔다', () {
      var q = ask(one('Monday', example: 'See you on Monday.'),
          ['trend', 'huge', 'slowly']);
      expect(q.choices.toSet(), {'Monday', 'trend', 'huge', 'slowly'});
      // 다 대문자인 말은 예문이 소문자여도 바꾸지 않는다(tV가 되지 않는다).
      q = ask(one('TV', example: 'I watch tv at night.'),
          ['trend', 'huge', 'slowly']);
      expect(answerOf(q), 'TV');
      // 예문에 든 꼴이 다른 글자로 시작하면(go와 went) 바꾸지 않는다.
      q = ask(
          one('Go', example: 'She went home.'), ['trend', 'huge', 'slowly']);
      expect(answerOf(q), 'Go');
    });

    test('대문자가 섞인 말과 글자로 시작하지 않는 말은 대문자로 바꾸지 않는다', () {
      final q = ask(one('slowly', example: 'Slowly, the door opened.'),
          ['iPhone', 'TV', "'cause"]);
      expect(q.choices.toSet(), {'Slowly', 'iPhone', 'TV', "'cause"});
    });

    test('빈칸이 첫머리와 가운데에 다 있으면 모은 그대로다', () {
      final q = ask(one('run', example: 'Run fast. I run every day.'),
          ['trend', 'huge', 'slowly']);
      expect(q.prompt, '$wordGameBlank fast. I $wordGameBlank every day.');
      expect(q.choices.toSet(), {'run', 'trend', 'huge', 'slowly'});
      // 둘 다 첫머리면 대문자로 맞춘다.
      final both = ask(one('run', example: 'Run fast. Run far.'),
          ['trend', 'huge', 'slowly']);
      expect(both.choices.toSet(), {'Run', 'Trend', 'Huge', 'Slowly'});
    });

    test('대소문자가 없는 글은 그대로다', () {
      var q = ask(
          one('学校', example: '学校に行く。', language: '일본어'), ['猫', '水', 'ねこ'],
          language: '일본어');
      expect(q.choices.toSet(), {'学校', '猫', '水', 'ねこ'});
      q = ask(one('喜欢', example: '喜欢你。', language: '중국어'), ['朋友', '水', '吃'],
          language: '중국어');
      expect(q.choices.toSet(), {'喜欢', '朋友', '水', '吃'});
    });

    test('답의 자리와 보기 수는 그대로다', () {
      for (var seed = 0; seed < 20; seed++) {
        final q = ask(one('What', example: 'What does this word mean?'),
            ['trend', 'huge', 'slowly'],
            seed: seed);
        expect(q.choices, hasLength(wordGameChoiceCount));
        expect(q.choices.toSet(), hasLength(wordGameChoiceCount));
        expect(answerOf(q), 'What', reason: '씨앗 $seed');
      }
    });
  });

  // 보기를 대문자로 맞출지는 빈칸이 문장(말)의 첫머리인지로 정한다. 자막에는
  // 문장을 끝내는 부호 없이 새 말이 시작되는 자리가 많다(2026-12-12에 쉰네
  // 가지로 쟀다: 처음 규칙은 스물둘을 놓쳤다).
  group('빈칸 채우기: 문장의 첫머리 가리기', () {
    var next = 0;
    MyWord one(String word, [String example = '']) => MyWord(
          id: 'p${next++}',
          language: '영어',
          word: word,
          meaning: '뜻 $next',
          example: example,
        );
    WordGameQuestion ask(String word, String example) {
      final asked = one(word, example);
      return buildClozeQuestions(
        words: [asked],
        pool: [asked, one('trend'), one('huge'), one('slowly')],
        language: '영어',
        random: Random(1),
      ).single;
    }

    /// [prefix] 뒤의 `What`을 문장의 첫 낱말로 보는지: 보기가 모두 대문자로
    /// 시작한다.
    bool seenAsStart(String prefix) => ask('what', '${prefix}What is it?')
        .choices
        .every((choice) => choice[0] == choice[0].toUpperCase());

    // 그 뒤의 낱말이 문장(말)의 첫 낱말인 앞머리.
    const starts = [
      '', '  ', '"', '“', "'", '‘', '(', '[', '- ', '– ', '— ', '-', '¿', '¡',
      // 앞 문장이 끝났다.
      'Wait. ', 'Really? ', 'No! ', 'Well... ', 'Hmm… ', '"Stop." ', 'Oh!" ',
      'OK.) ', 'Hi.\n', 'Hello!\n\n', '- Hi.\n- ', 'Hi. - ', 'Oh no!! ',
      'Really?! ', 'So... ', '... ', '…', '— Wait. — ',
      // 자막의 지문·노래 표시·말하는 사람.
      '(laughs) ', '[music] ', '[Music]\n', '♪ ', '♪♪ ', '* ', '*sigh* ',
      'TOM: ', 'A: ', 'Man: ', 'She asked: ', '<i>', '😂 ',
      // 따옴표 안의 첫 낱말.
      'He said, "', "She said, '", 'He said, “',
      // 목록 표시와 줄 바꿈.
      '1. ', '1) ', '• ', '> ', 'Hey\n', 'Thanks\n- ',
    ];
    // 그 뒤의 낱말이 문장 가운데인 앞머리.
    const mids = [
      'I know ',
      'Oh, ',
      'well - ',
      "the kids' ",
      "It's ",
      'A, B; ',
      'one (two ',
      'I mean, ',
      'So ',
      'but — ',
      'you and ',
      "that's ",
      'the 3 ',
      'is it ',
      'see ',
    ];
    // 가운데일 수도 있지만 첫머리로 본다: 줄을 바꾼 뒤와 따옴표가 열린 뒤. 거기
    // 든 말이 대문자일 때만 쓰는 판단이라, 틀려도 보기가 대문자로 시작할 뿐이다.
    const generous = ['and\n', 'I think that\n', 'the so-called "', 'my "'];

    test('문장의 첫머리를 알아본다', () {
      expect(starts.length, greaterThan(50));
      for (final prefix in starts) {
        expect(seenAsStart(prefix), isTrue,
            reason: '[${prefix.replaceAll('\n', '⏎')}]');
      }
    });

    test('문장 가운데는 첫머리로 보지 않는다', () {
      for (final prefix in mids) {
        expect(seenAsStart(prefix), isFalse, reason: '[$prefix]');
      }
    });

    test('줄을 바꾼 뒤와 따옴표가 열린 뒤는 첫머리로 본다', () {
      for (final prefix in generous) {
        expect(seenAsStart(prefix), isTrue,
            reason: '[${prefix.replaceAll('\n', '⏎')}]');
      }
    });

    test('빈칸이 여럿이면 하나하나 본다', () {
      // 가운데 빈칸에 소문자로 들어 있으면 본래 대문자인 말이 아니다.
      var q = ask('Run', 'Run fast. I run every day.');
      expect(q.choices.toSet(), {'run', 'trend', 'huge', 'slowly'});
      q = ask('Run', 'Run, run, please!');
      expect(q.prompt, '$wordGameBlank, $wordGameBlank, please!');
      expect(q.choices.toSet(), {'run', 'trend', 'huge', 'slowly'});
      // 빈칸 사이의 글(', ')이 첫 빈칸 앞에도 있어도 자리를 맞춘다.
      q = ask('Run', 'Oh, Run, run now!');
      expect(q.prompt, 'Oh, $wordGameBlank, $wordGameBlank now!');
      expect(q.choices[q.answerIndex], 'run');
      // 소문자인 것이 뒤쪽 빈칸이어도 같다.
      q = ask('Actually', 'Actually, yes. I actually did.');
      expect(q.choices[q.answerIndex], 'actually');
      // 모두 대문자이고 모두 첫머리면 대문자로 맞춘다.
      q = ask('run', 'Run fast. Run far. Run!');
      expect(q.choices.toSet(), {'Run', 'Trend', 'Huge', 'Slowly'});
      // 모두 대문자인데 가운데 것이 있으면 본래 대문자인 말이다: 그대로 둔다.
      q = ask('Monday', 'Monday is good. I like Monday.');
      expect(q.choices.toSet(), {'Monday', 'trend', 'huge', 'slowly'});
    });

    test('여러 낱말로 된 말과 꼴이 바뀐 말도 같다', () {
      var q = ask('Give up', "Give up now. Don't give up.");
      expect(q.prompt, "$wordGameBlank now. Don't $wordGameBlank.");
      expect(q.choices[q.answerIndex], 'give up');
      q = ask('give up', 'Giving up is easy.');
      expect(q.choices.toSet(), {'Give up', 'Trend', 'Huge', 'Slowly'});
      // 꼴이 바뀐 것이 다른 글자로 시작하면 그 빈칸으로는 정하지 않는다.
      q = ask('Go', 'She went home.');
      expect(q.choices[q.answerIndex], 'Go');
      q = ask('Go', 'She went home. They go too.');
      expect(q.choices[q.answerIndex], 'go');
    });

    test('빈칸이 붙는 예문(加油加油)은 쓰지 않는다', () {
      // 빈칸 둘이 붙으면 어색한 문제라 쓰지 않는다(2026-12-13). 그래서 붙은
      // 빈칸의 대소문자를 맞추는 일도 없다.
      final asked = MyWord(
          id: 'adj',
          language: '중국어',
          word: '加油',
          meaning: '힘내',
          example: '加油加油，你可以的！');
      final questions = buildClozeQuestions(
        words: [asked],
        pool: [
          asked,
          for (final text in ['朋友', '水', '吃'])
            MyWord(id: text, language: '중국어', word: text, meaning: '뜻 $text'),
        ],
        language: '중국어',
        random: Random(1),
      );
      expect(questions, isEmpty);
    });
  });

  // 한 문장에서 단어를 여럿 모으면 그 문장이 빈칸만 바꿔 한 판에 또 나왔다.
  // 앞 문제에서 답과 함께 본 문장이라 답이 드러난다(2026-12-12에 쟀다: 단어
  // 서른 개를 문장 열일곱에서 모은 단어장의 열 문제 판 가운데 90%).
  group('빈칸 채우기: 한 판에 같은 예문', () {
    var next = 0;
    MyWord one(String word, String example, {List<String> more = const []}) =>
        MyWord(
          id: word,
          language: '영어',
          word: word,
          meaning: '뜻 ${next++}',
          examples: [
            WordExample(text: example),
            for (final text in more) WordExample(text: text),
          ],
        );
    // 문장 하나에서 단어 셋, 둘, 하나씩 모은 단어장: 단어 열둘, 문장 일곱.
    List<MyWord> vocabulary() => [
          one('what', 'What does this word mean?'),
          one('does', 'What does this word mean?'),
          one('word', 'What does this word mean?'),
          one('nervous', 'I am nervous about the interview.'),
          one('interview', 'I am nervous about the interview.'),
          one('schedule', 'Check your schedule before the meeting.'),
          one('meeting', 'Check your schedule before the meeting.'),
          one('huge', 'It was a huge mistake.'),
          one('mistake', 'It was a huge mistake.'),
          one('trend', 'This trend will not last long.'),
          one('suggestion', 'Thanks for the suggestion.'),
          one('afford', 'I cannot afford a new laptop.'),
        ];
    List<WordGameQuestion> round(List<MyWord> words,
            {required int count,
            int seed = 0,
            Set<String> dueIds = const {}}) =>
        buildClozeQuestions(
            words: words,
            language: '영어',
            dueIds: dueIds,
            random: Random(seed),
            count: count);

    test('문장 수만큼까지는 같은 예문이 또 나오지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        for (final count in [3, 5, 7]) {
          final questions = round(vocabulary(), count: count, seed: seed);
          expect(questions, hasLength(count), reason: '씨앗 $seed');
          expect({for (final q in questions) q.reveal}, hasLength(count),
              reason: '씨앗 $seed, $count문제');
        }
      }
    });

    test('문제를 더 내야 하면 같은 예문은 맨 뒤로 가고, 단어는 빠지지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        final questions = round(vocabulary(), count: 20, seed: seed);
        // 단어 열둘이 모두 나온다.
        expect({for (final q in questions) q.wordId}, hasLength(12),
            reason: '씨앗 $seed');
        // 앞의 일곱 문제는 문장이 모두 다르다. 또 나오는 것은 그 뒤다.
        expect({for (final q in questions.take(7)) q.reveal}, hasLength(7),
            reason: '씨앗 $seed');
        // 같은 예문이 바로 이어 나오지 않는다(셋 모은 문장도 한 바퀴에 하나씩).
        for (var i = 1; i < questions.length; i++) {
          expect(questions[i].reveal, isNot(questions[i - 1].reveal),
              reason: '씨앗 $seed, ${i + 1}번째');
        }
      }
    });

    test('다른 예문이 있는 단어는 그 예문으로 낸다', () {
      final words = [
        one('what', 'What does this word mean?'),
        one('word', 'What does this word mean?',
            more: ['I learned a new word today.']),
        one('does', 'What does this word mean?',
            more: ['She does yoga every morning.']),
        one('trend', 'This trend will not last long.'),
        one('afford', 'I cannot afford a new laptop.'),
      ];
      // 예문이 하나뿐인 what이 먼저 나오게 한다(덜 푼 단어가 먼저다). 뒤에
      // 나오는 word와 does는 그 문장을 피해 제 예문으로 낸다.
      const plays = {'word': 1, 'does': 1, 'trend': 1, 'afford': 1};
      for (var seed = 0; seed < 60; seed++) {
        final questions = buildClozeQuestions(
            words: words,
            language: '영어',
            plays: plays,
            random: Random(seed),
            count: 5);
        expect(questions, hasLength(5), reason: '씨앗 $seed');
        expect(questions.first.wordId, 'what');
        expect({for (final q in questions) q.reveal}, hasLength(5),
            reason: '씨앗 $seed: 다섯 문제의 예문이 모두 다르다');
      }
    });

    test('부호·대소문자·띄어쓰기만 다른 문장은 같은 예문이다', () {
      final words = [
        one('what', 'What does this word mean?'),
        one('word', 'what does this  word mean'),
        one('does', '"What does this word mean?!"'),
        one('trend', 'This trend will not last long.'),
        one('afford', 'I cannot afford a new laptop.'),
        one('huge', 'It was a huge mistake.'),
      ];
      for (var seed = 0; seed < 40; seed++) {
        final questions = round(words, count: 4, seed: seed);
        final sameSentence = questions
            .where((q) => q.reveal.toLowerCase().contains('this'))
            .where((q) => q.reveal.toLowerCase().contains('mean'));
        expect(sameSentence.length, lessThanOrEqualTo(1), reason: '씨앗 $seed');
        expect(questions, hasLength(4));
      }
    });

    test('복습할 단어는 예문이 겹쳐도 나머지 단어보다 먼저 나온다', () {
      // 복습할 단어 넷 가운데 셋이 한 문장에서 왔다.
      const due = {'what', 'does', 'word', 'trend'};
      for (var seed = 0; seed < 60; seed++) {
        final questions =
            round(vocabulary(), count: 6, seed: seed, dueIds: due);
        expect(questions, hasLength(6));
        // 앞의 넷이 복습할 단어다.
        expect({for (final q in questions.take(4)) q.wordId}, due,
            reason: '씨앗 $seed');
        // 그 안에서 같은 문장은 미뤄져, 다른 문장(trend)이 사이에 낀다.
        final dueSentences = [for (final q in questions.take(4)) q.reveal];
        expect(dueSentences[0], isNot(dueSentences[1]), reason: '씨앗 $seed');
        // 나머지 두 문제는 복습할 단어가 아니고, 예문이 서로도 앞과도 다르다.
        final rest = questions.skip(4).toList();
        expect(rest.every((q) => !due.contains(q.wordId)), isTrue);
        expect(
            {
              for (final q in questions) q.reveal,
            }.length,
            4,
            reason: '씨앗 $seed: 문장은 넷(겹친 것 하나, trend, 나머지 둘)');
      }
    });

    test('미뤄 둔 단어를 낼 때도 문제 수를 넘기지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        // 문장 일곱을 다 쓰고 하나만 더 낸다(미뤄 둔 단어는 다섯이다).
        final questions = round(vocabulary(), count: 8, seed: seed);
        expect(questions, hasLength(8), reason: '씨앗 $seed');
        expect({for (final q in questions.take(7)) q.reveal}, hasLength(7));
        // 복습할 단어 다섯이 문장 둘에서 왔다. 둘을 내고 셋이 미뤄진 채로
        // 나머지 단어를 만난다 - 미뤄 둔 것 가운데 하나만 내고 끝난다.
        const due = {'what', 'does', 'word', 'nervous', 'interview'};
        final few = round(vocabulary(), count: 3, seed: seed, dueIds: due);
        expect(few, hasLength(3), reason: '씨앗 $seed');
        expect(few.every((q) => due.contains(q.wordId)), isTrue,
            reason: '씨앗 $seed: 복습할 단어만 나온다');
      }
    });

    test('문제 수가 차면 미뤄 둔 단어는 내지 않는다', () {
      // 문장이 넉넉하면 같은 예문의 둘째 단어는 이번 판에 안 나온다.
      for (var seed = 0; seed < 60; seed++) {
        final questions = round(vocabulary(), count: 7, seed: seed);
        final fromFirst = questions
            .where((q) => q.reveal == 'What does this word mean?')
            .length;
        expect(fromFirst, 1, reason: '씨앗 $seed');
      }
    });
  });

  // 틀린 문제를 다시 풀 때 쓰는, 보기의 자리만 섞은 문제(2026-12-13).
  group('보기의 자리만 섞은 문제', () {
    const question = WordGameQuestion(
      wordId: 'w1',
      prompt: 'I was $wordGameBlank.',
      hint: '긴장했어요.',
      reveal: 'I was nervous.',
      speak: '읽을 글',
      wrongNote: '적어 둔 말',
      recap: ('왼쪽', '오른쪽'),
      say: 'I was nervous.',
      choices: ['schedule', 'nervous', 'trend', 'huge'],
      answerIndex: 1,
    );

    test('보기와 정답 글은 그대로이고 자리만 바뀐다', () {
      final places = <int>{};
      final orders = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        final mixed = question.withShuffledChoices(Random(seed));
        expect(mixed.choices.toSet(), question.choices.toSet());
        expect(mixed.choices, hasLength(4));
        expect(mixed.answer, 'nervous', reason: '씨앗 $seed');
        places.add(mixed.answerIndex);
        orders.add(mixed.choices.join('|'));
      }
      expect(places, {0, 1, 2, 3}, reason: '정답이 어느 자리에나 온다');
      expect(orders.length, greaterThan(15));
    });

    test('문제의 다른 것은 그대로다', () {
      final mixed = question.withShuffledChoices(Random(5));
      expect(mixed.wordId, question.wordId);
      expect(mixed.prompt, question.prompt);
      expect(mixed.hint, question.hint);
      expect(mixed.reveal, question.reveal);
      expect(mixed.speak, question.speak);
      expect(mixed.wrongNote, question.wrongNote);
      expect(mixed.recap, question.recap);
      expect(mixed.say, question.say);
      expect(mixed.choicesKeepOrder, isFalse);
      // 받은 문제는 건드리지 않는다.
      expect(question.choices, ['schedule', 'nervous', 'trend', 'huge']);
      expect(question.answerIndex, 1);
    });

    test('자리가 뜻인 보기는 섞지 않는다', () {
      const ox = WordGameQuestion(
        wordId: 'w1',
        prompt: 'nervous\n일정',
        choices: wordGameTrueFalseChoices,
        choicesKeepOrder: true,
        answerIndex: 1,
      );
      for (var seed = 0; seed < 20; seed++) {
        expect(identical(ox.withShuffledChoices(Random(seed)), ox), isTrue);
      }
    });

    test('OX 퀴즈의 문제만 자리를 지킨다', () {
      final words = [
        for (var i = 0; i < 6; i++)
          MyWord(
            id: 'k$i',
            language: '영어',
            word: 'word$i',
            meaning: '뜻$i',
            example: 'I saw word$i there.',
          ),
      ];
      for (final q
          in buildTrueFalseQuestions(words: words, random: Random(1))) {
        expect(q.choicesKeepOrder, isTrue);
        expect(q.choices, wordGameTrueFalseChoices);
      }
      for (final q in [
        ...buildMeaningQuestions(words: words, random: Random(1)),
        ...buildListenQuestions(words: words, random: Random(1)),
        ...buildClozeQuestions(words: words, language: '영어', random: Random(1)),
      ]) {
        expect(q.choicesKeepOrder, isFalse, reason: q.prompt);
      }
    });

    test('보기가 하나뿐이어도 된다', () {
      const lone = WordGameQuestion(
          wordId: 'w', prompt: 'p', choices: ['only'], answerIndex: 0);
      final mixed = lone.withShuffledChoices(Random(1));
      expect(mixed.choices, ['only']);
      expect(mixed.answerIndex, 0);
    });
  });

  // 한 예문에 같은 말이 꼴만 달리 두 번 들면(He runs and ran) 한쪽만 비워
  // 남은 꼴이 답을 알려 줬다(2026-12-13에 쟀다: 그런 예문 열넷 가운데 열셋).
  group('빈칸 채우기: 한 예문의 다른 꼴도 비운다', () {
    var next = 0;
    WordGameQuestion? ask(String language, String word, String example) {
      final asked = MyWord(
          id: 'q${next++}',
          language: language,
          word: word,
          meaning: '뜻 $next',
          example: example);
      final questions = buildClozeQuestions(
        words: [asked],
        pool: [
          asked,
          for (final text in ['alpha', 'bravo', 'charlie'])
            MyWord(
                id: '$text$next',
                language: language,
                word: text,
                meaning: text),
        ],
        language: language,
        random: Random(1),
      );
      return questions.isEmpty ? null : questions.single;
    }

    const b = wordGameBlank;
    const cases = [
      ('영어', 'run', 'He runs fast and ran home.', 'He $b fast and $b home.'),
      (
        '영어',
        'go',
        'I go there, but she went home.',
        'I $b there, but she $b home.'
      ),
      (
        '영어',
        'buy',
        'I buy bread. Yesterday I bought milk.',
        'I $b bread. Yesterday I $b milk.'
      ),
      ('영어', 'eat', 'Eat it. I already ate.', '$b it. I already $b.'),
      ('영어', 'child', 'One child, two children.', 'One $b, two $b.'),
      (
        '영어',
        'see',
        'I see it. I saw it yesterday too.',
        'I $b it. I $b it yesterday too.'
      ),
      ('영어', 'take', 'Take it, he took one too.', '$b it, he $b one too.'),
      ('영어', 'begin', 'Let us begin; it began late.', 'Let us $b; it $b late.'),
      ('영어', 'run', 'Run, runs, running and ran.', '$b, $b, $b and $b.'),
      (
        '영어',
        'pick up',
        'Pick up the phone, then pick it up again.',
        '$b the phone, then $b it $b again.'
      ),
      ('일본어', '走る', '走るのが速い。走って帰った。', '$bのが速い。$bって帰った。'),
      ('일본어', '食べる', '食べるか？もう食べた。', '$bか？もう$bた。'),
      ('일본어', '行く', '行くよ。昨日も行った。', '$bよ。昨日も$bった。'),
    ];

    test('남은 꼴이 없게 모두 비운다', () {
      for (final (language, word, example, want) in cases) {
        final q = ask(language, word, example);
        expect(q, isNotNull, reason: example);
        expect(q!.prompt, want, reason: example);
        // 다시 찾아도 더 비울 꼴이 없다.
        expect(blankOutWord(q.prompt, word, language: language), isNull,
            reason: example);
        expect(q.reveal, example);
      }
    });

    test('빈칸 둘이 붙으면 그 예문은 쓰지 않는다', () {
      expect(ask('영어', 'have', 'I have had enough.'), isNull);
      expect(ask('영어', 'be', 'It is being fixed.'), isNull);
      // 다른 예문이 있으면 그것으로 낸다.
      final word = MyWord(
        id: 'have',
        language: '영어',
        word: 'have',
        meaning: '가지다',
        examples: const [
          WordExample(text: 'I have had enough.'),
          WordExample(text: 'I have a cat.'),
        ],
      );
      for (var seed = 0; seed < 20; seed++) {
        final q = buildClozeQuestions(
          words: [word],
          pool: [
            word,
            for (final text in ['alpha', 'bravo', 'charlie'])
              MyWord(id: text, language: '영어', word: text, meaning: text),
          ],
          language: '영어',
          random: Random(seed),
        ).single;
        expect(q.prompt, 'I $b a cat.', reason: '씨앗 $seed');
      }
    });

    test('한 번 든 예문과 같은 꼴로 여러 번 든 예문은 전과 같다', () {
      const once = [
        ('영어', 'run', 'Run fast. I run every day.', '$b fast. I $b every day.'),
        ('영어', 'go', 'I went home.', 'I $b home.'),
        ('영어', 'child', 'The children played.', 'The $b played.'),
        ('영어', 'have', 'I have a cat.', 'I $b a cat.'),
        ('영어', 'give up', 'He gave up smoking.', 'He $b smoking.'),
        ('영어', 'pick up', 'Pick me up at 7.', '$b me $b at 7.'),
        ('일본어', '食べる', '朝ごはんを食べた。', '朝ごはんを$bた。'),
        ('중국어', '学校', '我去学校。', '我去$b。'),
      ];
      for (final (language, word, example, want) in once) {
        expect(ask(language, word, example)?.prompt, want, reason: example);
      }
    });
  });

  // 뜻에 단어를 붙여 적으면('포기하다 (give up)') 게임이 답을 보여 줬다
  // (2026-12-13에 쟀다: 스펠링 쓰기의 문제 글, 뜻 고르기의 정답 보기, 카드 짝의
  // 뜻 카드, OX의 보인 뜻 모두에서 그런 단어는 늘 그랬다).
  group('게임에 보이는 뜻에서 그 단어를 뺀다', () {
    String shown(String word, String meaning, [String language = '영어']) =>
        wordGameShownMeaning(
            MyWord(id: 'x', language: language, word: word, meaning: meaning));

    test('단어가 든 괄호 덧말과 낱뜻을 뺀다', () {
      expect(shown('give up', '포기하다 (give up)'), '포기하다');
      expect(shown('café', '카페(café)'), '카페');
      expect(shown('cafe', '카페(café)'), '카페', reason: '악센트를 안 가린다');
      expect(shown('OK', 'OK, 좋아'), '좋아');
      expect(shown('run', '달리다 [run, ran, run]'), '달리다');
      expect(shown('look up', '찾아보다 (look it up)'), '찾아보다',
          reason: '사이에 말이 낀 꼴도 그 단어다');
      expect(shown('run', '달리다 (running)'), '달리다', reason: '꼴이 바뀐 것');
      expect(shown('TV', '텔레비전(TV); 티비'), '텔레비전; 티비');
      expect(shown('fine', "좋은 (I'm fine)"), '좋은');
      expect(shown('食べる', '먹다 (食べる)', '일본어'), '먹다');
      expect(shown('食べる', '먹다（食べた）', '일본어'), '먹다');
      expect(shown('学', '배우다 (学习)', '중국어'), '배우다');
      expect(shown('set', 'set, 세트, 두다'), '세트, 두다');
      // 나눈 부호는 남은 것 사이에 그대로 쓴다.
      expect(shown('set', 'set; 세트; 두다'), '세트; 두다');
      expect(shown('set', 'set / 세트 / 두다'), '세트 / 두다');
      expect(shown('set', 'set·세트·두다'), '세트·두다');
      // 빈 낱뜻은 버린다.
      expect(shown('OK', 'OK, , 좋아'), '좋아');
      // 단어가 든 괄호만 빼고 다른 괄호는 둔다.
      expect(shown('run', '달리다 (v.) (run)'), '달리다 (v.)');
    });

    test('단어가 없는 뜻과 덧말은 그대로다', () {
      expect(shown('run', '달리다 (v.)'), '달리다 (v.)');
      expect(shown('bank', '은행 (금융), 둑'), '은행 (금융), 둑');
      expect(shown('食べる', '먹다【たべる】', '일본어'), '먹다【たべる】',
          reason: '읽는 법은 단어 글이 아니다');
      expect(shown('nervous', '  긴장한  '), '긴장한');
      // 단어가 없는 뜻은 적은 그대로다(띄어쓰기도 다듬지 않는다).
      expect(shown('nervous', '긴장한,  불안한 / 떨리는'), '긴장한,  불안한 / 떨리는');
      expect(shown('nervous', ''), '');
      // 다른 말 속의 글자는 그 단어가 아니다.
      expect(shown('cat', '고양이 (category 아님)'), '고양이 (category 아님)');
    });

    test('빼면 남는 것이 없으면 적은 그대로다', () {
      expect(shown('OK', 'OK'), 'OK');
      expect(shown('OK', '(OK)'), '(OK)');
      expect(shown('give up', 'give up, gave up'), 'give up, gave up');
    });

    test('네 게임 모두 그 뜻을 보인다', () {
      var next = 0;
      MyWord one(String word, String meaning) => MyWord(
          id: 'm${next++}',
          language: '영어',
          word: word,
          meaning: meaning,
          example: 'I saw $word there.');
      final words = [
        one('give up', '포기하다 (give up)'),
        one('nervous', '긴장한'),
        one('schedule', '일정'),
        one('huge', '거대한'),
        one('trend', '경향'),
        one('quiet', '조용한'),
      ];
      final giveUp = words.first;
      final spelling = buildSpellingQuestions(
              words: [giveUp], pool: words, random: Random(1))
          .single;
      expect(spelling.prompt, '포기하다');
      expect(spelling.answer, 'give up');
      for (final build in [buildMeaningQuestions, buildListenQuestions]) {
        final q = build(words: [giveUp], pool: words, random: Random(1)).single;
        expect(q.answer, '포기하다');
      }
      final cards = buildMatchCards(words: words, random: Random(1));
      expect(cards.where((c) => c.wordId == giveUp.id && !c.isWord).single.text,
          '포기하다');
      for (var seed = 0; seed < 30; seed++) {
        final q = buildTrueFalseQuestions(
                words: [giveUp], pool: words, random: Random(seed))
            .single;
        final meaning = q.prompt.split('\n').last;
        expect(meaning, isNot(contains('give up')), reason: '씨앗 $seed');
        // 다 맞힌 뒤의 풀이는 적은 그대로다.
        expect(q.recap, ('give up', '포기하다 (give up)'));
      }
    });

    test('틀린 보기에 나온 뜻에서도 그 단어를 뺀다', () {
      var next = 0;
      MyWord one(String word, String meaning) => MyWord(
          id: 'w${next++}', language: '영어', word: word, meaning: meaning);
      final words = [
        one('nervous', '긴장한'),
        one('give up', '포기하다 (give up)'),
        one('café', '카페(café)'),
        one('OK', 'OK, 좋아'),
      ];
      final seen = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final q = buildMeaningQuestions(
                words: [words.first], pool: words, random: Random(seed))
            .single;
        seen.addAll(q.choices);
      }
      expect(seen, {'긴장한', '포기하다', '카페', '좋아'});
    });

    test('OX의 틀린 짝에 붙인 다른 단어의 뜻에서도 그 단어를 뺀다', () {
      var next = 0;
      MyWord one(String word, String meaning) => MyWord(
          id: 'o${next++}', language: '영어', word: word, meaning: meaning);
      final asked = one('nervous', '긴장한');
      final words = [asked, one('give up', '포기하다 (give up)')];
      var wrongPairs = 0;
      for (var seed = 0; seed < 40; seed++) {
        final q = buildTrueFalseQuestions(
                words: [asked], pool: words, random: Random(seed))
            .single;
        if (q.answerIndex == 0) continue;
        wrongPairs++;
        expect(q.prompt, 'nervous\n포기하다', reason: '씨앗 $seed');
      }
      expect(wrongPairs, greaterThan(5));
    });
  });

  // 뜻을 묻는 문제는 단어 아래에 발음을 보인다. 외래어는 발음이 곧 뜻이라
  // (coffee · 커피) 힌트가 답을 보여 줬다(2026-12-13에 쟀다: 외래어 열 개의
  // 뜻 고르기·뜻 그대로 쓰기 문제 모두).
  group('발음 힌트가 뜻과 겹치면 감춘다', () {
    String hint(String word, String meaning, String sound) =>
        wordGamePronunciationHint(MyWord(
            id: 'x',
            language: '영어',
            word: word,
            meaning: meaning,
            pronunciation: sound));

    // (단어, 뜻, 발음) - 외래어. 힌트를 감춘다.
    const loans = [
      ('coffee', '커피', '커피'), ('computer', '컴퓨터', '컴퓨터'),
      ('taxi', '택시', '택시'), ('ice cream', '아이스크림', '아이스크림'),
      ('camera', '카메라, 사진기', '카메라'), ('interview', '인터뷰, 면접', '인터뷰'),
      ('orange', '오렌지, 주황색', '오렌지'), ('pen', '펜', '펜'),
      ('tie', '넥타이, 묶다', '타이'), ('smartphone', '스마트폰', '스마트 폰'),
      ('ski', '스키(를 타다)', '스키'), ('mouse', '쥐, (컴퓨터) 마우스', '마우스'),
      ('team', '팀, 조', '팀'), ('fork', '포크', '포크'),
      // 뜻이 발음 안에 든 것.
      ('T-shirt', '셔츠', '티셔츠'),
      // 적는 법이 여럿인 것.
      ('juice', '주스', '쥬스'), ('chocolate', '초콜릿', '초콜렛'),
    ];
    // 외래어가 아닌 말. 힌트를 그대로 둔다.
    const natives = [
      ('set', '두다, 놓다', '셋'),
      ('bank', '은행', '뱅크'),
      ('sweet', '달콤한', '스위트'),
      ('run', '달리다', '런'),
      ('go', '가다', '고'),
      ('I', '나', '아이'),
      ('be', '이다, 있다', '비'),
      ('lie', '눕다, 거짓말하다', '라이'),
      ('nervous', '긴장한', '너버스'),
      ('bear', '곰, 참다', '베어'),
      ('sea', '바다', '씨'),
      ('tea', '차', '티'),
      ('cool', '시원한', '쿨'),
      ('king', '왕', '킹'),
      ('hope', '희망', '호프'),
      ('road', '도로, 길', '로드'),
      ('pour', '붓다', '포어'),
      ('boat', '배', '보트'),
      ('deer', '사슴', '디어'),
      ('mood', '기분', '무드'),
      ('tower', '탑', '타워'),
      ('nice', '좋은', '나이스'),
      ('lion', '사자', '라이언'),
      ('sir', '선생님', '써'),
      // 한 글자 발음이 뜻 안에 든 것은 같은 말이 아니다.
      ('bee', '벌 (비행 곤충)', '비'),
      // 길이가 다르면 '한 글자 다름'으로 보지 않는다(앞 두 글자만 한 글자 다르다).
      ('sago', '사과', '사고프'),
    ];

    test('외래어는 감춘다', () {
      for (final (word, meaning, sound) in loans) {
        expect(hint(word, meaning, sound), '',
            reason: '$word $sound / $meaning');
      }
    });

    test('외래어가 아닌 말은 그대로 둔다', () {
      for (final (word, meaning, sound) in natives) {
        expect(hint(word, meaning, sound), sound,
            reason: '$word $sound / $meaning');
      }
      // 발음이 없으면 빈 글이다. 앞뒤 띄어쓰기는 다듬는다.
      expect(hint('nervous', '긴장한', ''), '');
      // 부호뿐인 발음도 보일 것이 없다.
      expect(hint('nervous', '긴장한', '-'), '');
      expect(hint('nervous', '긴장한,', ' - '), '');
      expect(hint('nervous', '긴장한', '  너버스 '), '너버스');
      // 뜻이 비었어도 발음은 그대로다.
      expect(hint('nervous', '', '너버스'), '너버스');
    });

    test('두 게임 모두 그 힌트를 쓴다', () {
      var next = 0;
      MyWord one(String word, String meaning, String sound) => MyWord(
          id: 'h${next++}',
          language: '영어',
          word: word,
          meaning: meaning,
          pronunciation: sound);
      final coffee = one('coffee', '커피', '커피');
      final nervous = one('nervous', '긴장한', '너버스');
      final words = [
        coffee,
        nervous,
        one('schedule', '일정', '스케줄'),
        one('huge', '거대한', '휴지'),
        one('quiet', '조용한', '콰이엇'),
      ];
      for (final q in buildMeaningQuestions(words: words, random: Random(1))) {
        expect(q.hint, q.wordId == coffee.id ? '' : isNotEmpty,
            reason: q.prompt);
      }
      for (final q
          in buildMeaningTypingQuestions(words: words, random: Random(1))) {
        expect(q.hint, q.wordId == coffee.id ? '' : isNotEmpty,
            reason: q.prompt);
      }
      expect(
          buildMeaningQuestions(
                  words: [nervous], pool: words, random: Random(1))
              .single
              .hint,
          '너버스');
    });
  });

  // 빈칸 문제 밑의 해석에 그 단어가 영어 그대로 들어 있으면 답이 보였다
  // (2026-12-13에 쟀다: 그런 예문 여덟 모두).
  group('빈칸 채우기: 해석 힌트에서도 그 단어를 비운다', () {
    var next = 0;
    WordGameQuestion? ask(String word, String example, String translation,
        {String meaning = ''}) {
      final asked = MyWord(
          id: 't${next++}',
          language: '영어',
          word: word,
          meaning: meaning.isEmpty ? '뜻 $next' : meaning,
          example: example,
          exampleTranslation: translation);
      final questions = buildClozeQuestions(
        words: [asked],
        pool: [
          asked,
          for (final text in ['alpha', 'bravo', 'charlie'])
            MyWord(id: '$text$next', language: '영어', word: text, meaning: text),
        ],
        language: '영어',
        random: Random(1),
      );
      return questions.isEmpty ? null : questions.single;
    }

    const b = wordGameBlank;

    test('해석에 든 그 단어를 비운다', () {
      for (final (word, example, translation, want) in const [
        ('TV', 'I watch TV every night.', '나는 매일 밤 TV를 본다.', '나는 매일 밤 $b를 본다.'),
        ('OK', "It's OK.", '괜찮아, OK야.', '괜찮아, $b야.'),
        ('iPhone', 'I bought an iPhone.', 'iPhone을 샀다.', '$b을 샀다.'),
        ('Wi-Fi', 'Is there Wi-Fi here?', '여기 Wi‑Fi 있어?', '여기 $b 있어?'),
        ('email', 'Send me an email.', '나한테 Email 보내 줘.', '나한테 $b 보내 줘.'),
        // 꼴이 바뀐 것도, 여러 번 든 것도.
        (
          'app',
          'Download the app.',
          '그 apps 중에 app 하나를 받아.',
          '그 $b 중에 $b 하나를 받아.'
        ),
        ('run', 'I run daily.', '나는 매일 run, 어제도 ran.', '나는 매일 $b, 어제도 $b.'),
        // 빈칸이 붙어도 괜찮다.
        ('OK', "It's OK.", 'OK OK, 괜찮아.', '$b $b, 괜찮아.'),
      ]) {
        expect(ask(word, example, translation)?.hint, want,
            reason: translation);
      }
    });

    // 답한 뒤에는 예문의 빈칸이 채워지는데 해석만 빈칸으로 남았다(손님 눈 목록
    // 10 '투', 12-24 에뮬레이터). 비운 해석에는 채운 해석을 함께 싣는다.
    test('비운 해석에는 답한 뒤에 보일 채운 해석을 싣는다', () {
      final masked = ask('iPhone', 'I bought an iPhone.', ' iPhone을 샀다. ')!;
      expect(masked.hint, '$b을 샀다.');
      expect(masked.hintReveal, 'iPhone을 샀다.');
      // 보기를 섞어도 따라간다(틀린 문제를 다시 풀 때).
      expect(masked.withShuffledChoices(Random(3)).hintReveal, 'iPhone을 샀다.');

      // 비운 것이 없으면 바꿔 보일 것도 없다.
      expect(ask('coffee', 'I drank coffee.', '커피를 마셨다.')!.hintReveal, '');
      // 해석이 빈칸뿐이라 줄을 두지 않은 문제는 답한 뒤에도 줄을 만들지 않는다.
      final gone = ask('OK', 'It is OK.', 'OK!')!;
      expect(gone.hint, '');
      expect(gone.hintReveal, '');
    });

    test('단어가 없는 해석은 그대로다', () {
      expect(ask('coffee', 'I drank coffee.', ' 커피를 마셨다. ')?.hint, '커피를 마셨다.');
      expect(ask('cat', 'The cat sleeps.', '고양이(category 아님)가 잔다.')?.hint,
          '고양이(category 아님)가 잔다.');
      expect(ask('nervous', 'I am nervous.', '')?.hint, '');
    });

    test('비우고 나서 빈칸뿐인 해석은 없는 것이다', () {
      // 예문도 그 단어뿐이면 실마리가 없어 그 예문은 쓰지 않는다.
      expect(ask('OK', 'OK!', 'OK!'), isNull);
      // 예문에 글이 남으면 낸다. 힌트는 비운다.
      final q = ask('OK', 'It is OK.', 'OK!');
      expect(q, isNotNull);
      expect(q!.hint, '');
    });
  });

  // 'quit'의 뜻을 '그만두다 (give up)'로 적었으면, give up을 묻는 문제에 그 뜻을
  // 틀린 보기로 내면 맞게 보이는 보기가 틀렸다고 했다(2026-12-13에 쟀다: 그런
  // 단어의 뜻·듣고 고르기 문제 가운데 40%).
  group('뜻에 다른 단어를 적어 두었으면 같은 말로 본다', () {
    MyWord one(String word, String meaning) =>
        MyWord(id: word, language: '영어', word: word, meaning: meaning);
    List<MyWord> vocab() => [
          one('give up', '포기하다'),
          one('quit', '그만두다 (give up)'),
          one('huge', '거대한'),
          one('enormous', '막대한 (= huge)'),
          one('nervous', '긴장한 (= anxious)'),
          one('anxious', '불안한'),
          one('schedule', '일정'),
          one('trend', '경향'),
          one('quiet', '조용한'),
          one('borrow', '빌리다'),
        ];
    // 서로 같은 말로 적어 둔 짝.
    const pairs = {
      'give up': 'quit',
      'quit': 'give up',
      'huge': 'enormous',
      'enormous': 'huge',
      'nervous': 'anxious',
      'anxious': 'nervous',
    };

    test('뜻·듣고 고르기: 그 짝의 뜻을 틀린 보기로 내지 않는다', () {
      for (var seed = 0; seed < 40; seed++) {
        final words = vocab();
        final byId = {for (final w in words) w.id: w};
        for (final q in [
          ...buildMeaningQuestions(
              words: words, random: Random(seed), count: 99),
          ...buildListenQuestions(
              words: words, random: Random(seed), count: 99),
        ]) {
          final mate = pairs[q.wordId];
          if (mate == null) continue;
          expect(q.choices, isNot(contains(wordGameShownMeaning(byId[mate]!))),
              reason: '씨앗 $seed, ${q.wordId}');
        }
      }
    });

    test('OX: 그 짝의 뜻을 틀린 짝으로 붙이지 않는다', () {
      for (var seed = 0; seed < 60; seed++) {
        final words = vocab();
        final byId = {for (final w in words) w.id: w};
        for (final q
            in buildTrueFalseQuestions(words: words, random: Random(seed))) {
          final mate = pairs[q.wordId];
          if (mate == null || q.answerIndex == 0) continue;
          expect(q.prompt.split('\n').last,
              isNot(wordGameShownMeaning(byId[mate]!)),
              reason: '씨앗 $seed, ${q.wordId}');
        }
      }
    });

    test('카드 짝: 그 짝을 한 판에 같이 놓지 않는다', () {
      for (var seed = 0; seed < 40; seed++) {
        final ids = {
          for (final c in buildMatchCards(words: vocab(), random: Random(seed)))
            c.wordId,
        };
        for (final MapEntry(:key, :value) in pairs.entries) {
          expect(ids.contains(key) && ids.contains(value), isFalse,
              reason: '씨앗 $seed, $key · $value');
        }
      }
    });

    test('다른 단어는 전처럼 틀린 보기로 나온다', () {
      final seen = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final words = vocab();
        seen.addAll(buildMeaningQuestions(
                words: [words.first], pool: words, random: Random(seed))
            .single
            .choices);
      }
      expect(seen, containsAll(['일정', '경향', '조용한', '빌리다', '거대한']));
      expect(seen, isNot(contains('그만두다 (give up)')));
      expect(seen, isNot(contains('그만두다')));
    });

    test('빈칸 채우기: 그 짝을 틀린 보기로 내지 않는다', () {
      MyWord withExample(String word, String meaning, String example) => MyWord(
          id: word,
          language: '영어',
          word: word,
          meaning: meaning,
          example: example);
      final examples = {
        'give up': "Don't give up now.",
        'quit': 'I quit my job.',
        'huge': 'It was a huge house.',
        'enormous': 'An enormous wave hit.',
        'nervous': 'I was nervous.',
        'anxious': 'She felt anxious.',
      };
      List<MyWord> words() => [
            for (final w in vocab())
              withExample(w.word, w.meaning, examples[w.word] ?? ''),
          ];
      var asked = 0;
      for (var seed = 0; seed < 40; seed++) {
        for (final q in buildClozeQuestions(
            words: words(), language: '영어', random: Random(seed), count: 99)) {
          final mate = pairs[q.wordId];
          if (mate == null) continue;
          asked++;
          expect(q.choices.map((c) => c.toLowerCase()), isNot(contains(mate)),
              reason: '씨앗 $seed, ${q.wordId}');
        }
      }
      expect(asked, greaterThan(100));
      // 다른 단어는 틀린 보기로 나온다.
      final seen = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final all = words();
        seen.addAll(buildClozeQuestions(
                words: [all.first],
                pool: all,
                language: '영어',
                random: Random(seed))
            .single
            .choices);
      }
      expect(seen, containsAll(['huge', 'nervous', 'schedule']));
    });

    test('다른 말 속의 글자는 그 단어가 아니다', () {
      final words = [
        one('cat', '고양이'),
        one('category', '범주 (category, 분류)'),
        one('dog', '개'),
        one('bird', '새'),
      ];
      final seen = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        seen.addAll(buildMeaningQuestions(
                words: [words.first], pool: words, random: Random(seed))
            .single
            .choices);
      }
      // category의 뜻은 cat을 적은 것이 아니니 틀린 보기로 나온다(제 단어가
      // 든 괄호는 빼고 보인다).
      expect(seen, contains('범주'));
    });
  });

  // OX 퀴즈 한 판에 같은 뜻을 틀린 짝으로 여러 번 붙이면 '그 뜻은 미끼'로 외워
  // 고른다. 미끼로 본 뜻이 뒤에 제 단어와 맞는 짝으로 나오면 외운 대로 틀린다
  // (2026-12-13, 시뮬레이터에서 '미묘한 차이'가 연달아 틀린 짝으로 나와 쟀다:
  // 열한 단어 단어장의 판 69%).
  group('OX 퀴즈: 한 판의 틀린 짝', () {
    MyWord one(String word, String meaning) =>
        MyWord(id: word, language: '영어', word: word, meaning: meaning);
    List<MyWord> eleven() => [
          one('nervous', '긴장한'),
          one('schedule', '일정'),
          one('brittle', '잘 부러지는, 깨지기 쉬운'),
          one('trend', '경향'),
          one('suggestion', '제안'),
          one('does', '하다'),
          one('What', '무엇'),
          one('word', '단어'),
          one('huge', '거대한'),
          one('slowly', '천천히'),
          one('nuance', '미묘한 차이'),
        ];

    test('같은 뜻을 두 번 붙이지 않는다', () {
      var wrongPairs = 0;
      for (var seed = 0; seed < 200; seed++) {
        final seen = <String>{};
        for (final q
            in buildTrueFalseQuestions(words: eleven(), random: Random(seed))) {
          if (q.answerIndex == 0) continue;
          wrongPairs++;
          final shown = q.prompt.split('\n').last;
          expect(seen.add(shown), isTrue, reason: '씨앗 $seed: $shown');
        }
      }
      // 틀린 짝은 전처럼 절반쯤 나온다.
      expect(wrongPairs, greaterThan(800));
    });

    test('뒤에 물을 단어의 뜻은 되도록 붙이지 않는다', () {
      // 판 앞쪽에서는 거의 모든 단어가 뒤에 물을 단어라 다 피할 수는 없다.
      // 고치기 전에는 틀린 짝의 19%, 고친 뒤 4%(2026-12-13에 쟀다).
      var wrongPairs = 0;
      var decoyLater = 0;
      for (var seed = 0; seed < 300; seed++) {
        final words = eleven();
        final meaningOf = {for (final w in words) w.id: w.meaning};
        final questions =
            buildTrueFalseQuestions(words: words, random: Random(seed));
        for (var i = 0; i < questions.length; i++) {
          if (questions[i].answerIndex == 0) continue;
          wrongPairs++;
          final shown = questions[i].prompt.split('\n').last;
          if (questions
              .skip(i + 1)
              .any((later) => meaningOf[later.wordId] == shown)) {
            decoyLater++;
          }
        }
      }
      expect(decoyLater / wrongPairs, lessThan(0.08));
    });

    test('쓰지 않은 뜻이 없으면 쓴 뜻이라도 붙인다', () {
      // 묻는 둘은 뜻이 겹쳐 서로의 틀린 짝이 될 수 없다. 붙일 뜻은 '사과' 하나뿐.
      final first = one('run', '달리다');
      final second = one('dash', '달리다, 뛰다');
      final pool = [first, second, one('apple', '사과')];
      var both = 0;
      for (var seed = 0; seed < 200; seed++) {
        final questions = buildTrueFalseQuestions(
            words: [first, second], pool: pool, random: Random(seed), count: 2);
        if (questions.every((q) => q.answerIndex == 1)) {
          both++;
          expect(questions.map((q) => q.prompt.split('\n').last), ['사과', '사과']);
        }
      }
      expect(both, greaterThan(20), reason: '둘 다 틀린 짝인 판이 나온다');
    });

    test('붙일 뜻이 모자라면 겹쳐도 붙인다', () {
      // 단어 셋: 뒤에 물을 단어의 뜻이나 이미 쓴 뜻밖에 없을 때가 있다.
      final words = [one('cat', '고양이'), one('dog', '개'), one('bird', '새')];
      var wrongPairs = 0;
      for (var seed = 0; seed < 100; seed++) {
        for (final q in buildTrueFalseQuestions(
            words: words, random: Random(seed), count: 3)) {
          if (q.answerIndex == 1) wrongPairs++;
        }
      }
      expect(wrongPairs, greaterThan(100), reason: '틀린 짝이 사라지지 않는다');
    });
  });

  // 정답이 한 자리에 몰리거나 OX의 '맞아요'가 더 자주 답이면, 단어를 몰라도
  // 그쪽만 골라 맞힌다(2026-12-13에 쟀다: 자리 넷 모두 24~26%, OX 49~50%).
  group('정답 자리와 OX 맞는 짝은 고르다', () {
    List<MyWord> words(List<String> meanings) => [
          for (final (i, m) in meanings.indexed)
            _word('p$i', 'word$i', m, example: 'I saw word$i there.'),
        ];
    final shapes = {
      '열한 단어': words([
        '긴장한', '일정', '잘 부러지는, 깨지기 쉬운', '경향', '제안', //
        '하다', '무엇', '단어', '거대한', '천천히', '미묘한 차이'
      ]),
      '뜻이 겹치는 열 단어': words([
        '큰', '거대한', '커다란', '막대한', '큰, 거대한', //
        '작은', '조그만', '빠른', '느린', '조용한'
      ]),
    };

    for (final MapEntry(key: name, value: pool) in shapes.entries) {
      test('$name: 정답은 네 자리에 고르게 놓인다', () {
        final places = [0, 0, 0, 0];
        for (var seed = 0; seed < 200; seed++) {
          for (final q in [
            ...buildMeaningQuestions(
                words: pool, random: Random(seed), count: 99),
            ...buildClozeQuestions(
                words: pool, language: '영어', random: Random(seed), count: 99),
          ]) {
            if (q.choices.length == 4) places[q.answerIndex]++;
          }
        }
        final total = places.reduce((a, b) => a + b);
        for (final count in places) {
          expect(count / total, inInclusiveRange(0.21, 0.29),
              reason: '$places');
        }
      });

      test('$name: OX는 맞는 짝이 절반쯤이다', () {
        var total = 0, right = 0;
        for (var seed = 0; seed < 200; seed++) {
          for (final q in buildTrueFalseQuestions(
              words: pool, random: Random(seed), count: 99)) {
            total++;
            if (q.answerIndex == 0) right++;
          }
        }
        expect(right / total, inInclusiveRange(0.44, 0.56));
      });
    }
  });

  // 영국 자막에서 colour로 모았는데 스펠링 쓰기에서 color로 적으면 틀렸다
  // (2026-12-13에 쟀다: 서른여섯 가지 가운데 0을 받았다). 같은 말이다.
  group('영국 철자와 미국 철자', () {
    bool accepts(String answer, String typed) =>
        WordTypingQuestion(wordId: 'x', prompt: 'p', answer: answer)
            .accepts(typed);
    const same = [
      ('colour', 'color'), ('favourite', 'favorite'), ('centre', 'center'),
      ('theatre', 'theater'), ('realise', 'realize'), ('organise', 'organize'),
      ('analyse', 'analyze'), ('travelled', 'traveled'), ('grey', 'gray'),
      ('defence', 'defense'), ('catalogue', 'catalog'),
      ('neighbour', 'neighbor'),
      ('behaviour', 'behavior'), ('apologise', 'apologize'),
      ('cancelled', 'canceled'), ('jewellery', 'jewelry'),
      ('programme', 'program'), ('metre', 'meter'),
      // 꼴이 바뀐 것
      ('colours', 'colors'), ('coloured', 'colored'),
      ('neighbourhood', 'neighborhood'), ('realisation', 'realization'),
      ('travelling', 'traveling'), ('organisations', 'organizations'),
      ('favourites', 'favorites'), ('centres', 'centers'),
      ('enrolment', 'enrollment'), ('fulfilment', 'fulfillment'),
      ('in my favourite colour', 'in my favorite color'),
      ('Colour', 'COLOR'),
      ('enrol', 'enroll'),
      ('fulfil', 'fulfill'),
    ];
    // 규칙(our→or 따위)으로 바꾸면 같아지는 다른 말.
    const different = [
      ('your', 'yor'),
      ('four', 'for'),
      ('hour', 'hor'),
      ('fire', 'fier'),
      ('our', 'or'),
      ('colour', 'collar'),
      ('metre', 'mitre'),
      ('grey', 'grew'),
      ('emphasis', 'emphasize'),
      ('analysis', 'analyze'),
      ('real', 'realize'),
      ('total', 'totally'),
      ('practice', 'practical'),
      ('travel', 'traveled'),
      ('program', 'programs'),
    ];

    test('어느 쪽으로 적어도 맞다', () {
      for (final (uk, us) in same) {
        expect(accepts(uk, us), isTrue, reason: '$uk ← $us');
        expect(accepts(us, uk), isTrue, reason: '$us ← $uk');
      }
    });

    test('다른 말은 같게 보지 않는다', () {
      for (final (a, b) in different) {
        expect(accepts(a, b), isFalse, reason: '$a ← $b');
        expect(accepts(b, a), isFalse, reason: '$b ← $a');
      }
    });

    test('같은 단어를 철자만 달리 두 번 모았으면 서로의 뜻을 틀린 보기로 안 낸다', () {
      final words = [
        _word('uk', 'colour', '색'),
        _word('us', 'color', '색깔'),
        _word('a', 'trend', '경향'),
        _word('b', 'huge', '거대한'),
        _word('c', 'quiet', '조용한'),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final q = buildMeaningQuestions(
                words: [words.first], pool: words, random: Random(seed))
            .single;
        expect(q.choices, isNot(contains('색깔')), reason: '씨앗 $seed');
      }
    });

    test('영어가 아닌 글은 그대로다', () {
      expect(accepts('그레이', '그레이'), isTrue);
      expect(accepts('灰色', 'grey'), isFalse);
    });
  });

  // 적은 답 견주기만 영국·미국 철자를 같게 보면, colour를 묻는데 예문이
  // color면 빈칸 문제가 안 났다(2026-12-13에 쟀다: 열둘 가운데 하나만 찾았다).
  group('예문에서 찾기: 영국 철자와 미국 철자', () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '영어');
    const found = [
      ('colour', 'What color is it?', 'What $b is it?'),
      ('color', 'What colour is it?', 'What $b is it?'),
      ('favourite', 'My favorite song.', 'My $b song.'),
      ('favorite', 'My favourite song.', 'My $b song.'),
      ('centre', 'The city center.', 'The city $b.'),
      ('organise', 'We organized it.', 'We $b it.'),
      ('organize', 'We organised it.', 'We $b it.'),
      ('neighbour', 'My neighbors are nice.', 'My $b are nice.'),
      ('grey', 'A gray cat.', 'A $b cat.'),
      ('catalogue', 'Check the catalog.', 'Check the $b.'),
      ('analyse', 'Analyze the data.', '$b the data.'),
      ('program', 'A TV programme.', 'A TV $b.'),
      ('enrol', 'I enrolled today.', 'I $b today.'),
      ('jewelry', 'Nice jewellery.', 'Nice $b.'),
      ('meter', 'Ten metres away.', 'Ten $b away.'),
    ];
    const notFound = [
      // 미국 쪽 글이 다른 뜻으로 흔한 것은 영국 철자로 찾지 않는다.
      ('check', 'Pay by cheque.'), ('tire', 'Change the tyre.'),
      ('curb', 'Step off the kerb.'),
      // 철자가 비슷한 다른 말.
      ('four', 'For you.'), ('hour', 'Our house.'), ('colour', 'A collar.'),
      ('model', 'Modern art.'), ('label', 'Labor day.'),
      ('grey', 'It grew fast.'),
      ('real', 'I realised it.'), ('fuel', 'Full tank.'),
    ];

    test('다른 철자로 적힌 예문에서도 찾는다', () {
      for (final (word, text, want) in found) {
        expect(blank(text, word), want, reason: '$word ← $text');
      }
    });

    test('다른 말이나 다른 뜻으로 흔한 것은 찾지 않는다', () {
      for (final (word, text) in notFound) {
        expect(blank(text, word), isNull, reason: '$word ← $text');
      }
    });

    test('그대로 든 꼴이 있으면 그것을 비운다', () {
      expect(blank('My colour, your color.', 'colour'), 'My $b, your color.');
    });
  });

  // give up을 to give up으로, to borrow를 borrow로 적으면 틀렸다
  // (2026-12-13에 쟀다: 넷 모두 틀렸다). 사전에 to를 붙여 적는 말이 많다.
  group('앞의 to', () {
    bool accepts(String answer, String typed) =>
        WordTypingQuestion(wordId: 'x', prompt: 'p', answer: answer)
            .accepts(typed);
    const same = [
      ('give up', 'to give up'),
      ('borrow', 'to borrow'),
      ('to borrow', 'borrow'),
      ('To borrow', 'borrow'),
      ('look after', 'to look after'),
      ('get along with', 'to get along with'),
      ('to look after', 'look after'),
      ('borrow', 'To  borrow'),
    ];
    // to를 빼면 다른 말이 되는 것.
    const different = [
      ('To be honest', 'be honest'),
      ('to and fro', 'and fro'),
      ('to the point', 'the point'),
      ('to my surprise', 'my surprise'),
      ('to date', 'date'),
      ('to go', 'go'),
      ('together', 'gether'),
      ('tomorrow', 'morrow'),
      ('go to bed', 'go bed'),
      ('look forward to', 'look forward'),
      ('borrow', 'to'),
    ];

    test('있든 없든 맞다', () {
      for (final (answer, typed) in same) {
        expect(accepts(answer, typed), isTrue, reason: '$answer ← $typed');
      }
    });

    test('빼면 다른 말이 되는 것은 받지 않는다', () {
      for (final (answer, typed) in different) {
        expect(accepts(answer, typed), isFalse, reason: '$answer ← $typed');
      }
    });
  });

  // to borrow로 모았으면 Can I borrow your pen?에서 찾지 못해 빈칸 문제가 안
  // 났다(2026-12-13에 쟀다: 넷 모두). 스펠링 쓰기와 같은 줄로 to를 뺀다.
  group('예문에서 찾기: 앞의 to', () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '영어');

    test('to를 뺀 움직임 말을 찾는다', () {
      expect(
          blank('Can I borrow your pen?', 'to borrow'), 'Can I $b your pen?');
      expect(blank("Don't give up now.", 'to give up'), "Don't $b now.");
      expect(blank('She borrowed a book.', 'To borrow'), 'She $b a book.');
      expect(
          blank('I look after my sister.', 'to look after'), 'I $b my sister.');
    });

    test('to까지 든 꼴이 있으면 그것을 비운다', () {
      expect(blank('To be honest, I forgot.', 'to be honest'), '$b, I forgot.');
      expect(blank('I want to go home.', 'to go'), 'I want $b home.');
    });

    test('to를 빼면 다른 말이 되는 것은 to 없이 찾지 않는다', () {
      expect(blank('Please be honest.', 'to be honest'), isNull);
      expect(blank('What is the date today?', 'to date'), isNull);
      expect(blank('Look at my surprise.', 'to my surprise'), isNull);
      expect(blank('Back and fro.', 'to and fro'), isNull);
    });
  });

  // to borrow와 borrow를 둘 다 모았으면 to borrow 문제에 borrow의 뜻이 틀린
  // 보기로 났다(2026-12-13에 쟀다: 서른 판 모두). 같은 단어다.
  group('to를 붙여 두 번 모은 단어', () {
    List<MyWord> poolWith(MyWord a, MyWord b) => [
          a,
          b,
          _word('x', 'trend', '경향'),
          _word('y', 'huge', '거대한'),
          _word('z', 'quiet', '조용한'),
        ];

    test('서로의 뜻을 틀린 보기로 내지 않는다', () {
      for (final (a, b) in [
        (_word('t', 'to borrow', '빌리다'), _word('b', 'borrow', '꾸다')),
        (_word('t', 'give up', '포기하다'), _word('b', 'to give up', '단념하다')),
      ]) {
        for (var seed = 0; seed < 30; seed++) {
          final q = buildMeaningQuestions(
                  words: [a], pool: poolWith(a, b), random: Random(seed))
              .single;
          expect(q.choices, isNot(contains(b.meaning)),
              reason: '${a.word} 씨앗 $seed');
        }
      }
    });

    test('짝 맞추기 한 판에 같이 놓지 않는다', () {
      final words =
          poolWith(_word('t', 'to borrow', '빌리다'), _word('b', 'borrow', '꾸다'));
      for (var seed = 0; seed < 30; seed++) {
        final ids = {
          for (final card
              in buildMatchCards(words: words, random: Random(seed)))
            card.wordId,
        };
        expect(ids.containsAll(['t', 'b']), isFalse, reason: '씨앗 $seed');
      }
    });

    test('to를 빼면 다른 말이 되는 것은 다른 단어다', () {
      final a = _word('t', 'to be honest', '솔직히 말하면');
      final b = _word('b', 'be honest', '솔직해라');
      final seen = <bool>{};
      for (var seed = 0; seed < 30; seed++) {
        final q = buildMeaningQuestions(
                words: [a], pool: poolWith(a, b), random: Random(seed))
            .single;
        seen.add(q.choices.contains(b.meaning));
      }
      expect(seen, contains(true));
    });
  });

  // 띄어쓰기 없는 언어에서 한 글자 단어(学)를 묻는데 모은 더 긴 단어(学习·
  // 学校) 안의 것을 비웠다(2026-12-13에 쟀다: 我想_____习中文, _____校に行く).
  group('예문에서 찾기: 모은 더 긴 단어 안', () {
    MyWord w(String id, String language, String word, String meaning,
            [String example = '']) =>
        MyWord(
            id: id,
            language: language,
            word: word,
            meaning: meaning,
            example: example);
    Set<String> promptsOf(List<MyWord> words, String language) => {
          for (var seed = 0; seed < 20; seed++)
            for (final q in buildClozeQuestions(
                words: [words.first],
                pool: words,
                language: language,
                random: Random(seed)))
              q.prompt,
        };
    List<MyWord> chinese(String example) => [
          w('a', '중국어', '学', '배우다', example),
          w('b', '중국어', '学习', '공부하다'),
          w('c', '중국어', '大学', '대학'),
          w('d', '중국어', '吃', '먹다'),
          w('e', '중국어', '好', '좋다'),
        ];

    test('더 긴 단어 안에만 있으면 문제로 내지 않는다', () {
      expect(promptsOf(chinese('我想学习中文。'), '중국어'), isEmpty);
      expect(promptsOf(chinese('我在大学学习。'), '중국어'), isEmpty);
      expect(
          promptsOf([
            w('a', '일본어', '学', '배움', '学校に行く。'),
            w('b', '일본어', '学校', '학교'),
            w('c', '일본어', '人', '사람'),
            w('d', '일본어', '本', '책'),
          ], '일본어'),
          isEmpty);
    });

    test('밖에 있는 것만 비운다', () {
      expect(promptsOf(chinese('我学了三年。'), '중국어'), {'我$wordGameBlank了三年。'});
      expect(
          promptsOf(chinese('我们学，学习很好。'), '중국어'), {'我们$wordGameBlank，学习很好。'});
    });

    test('같은 글을 뜻만 달리 두 번 모은 것은 가리지 않는다', () {
      final words = [
        w('a', '중국어', '学', '배우다', '我学了三年。'),
        w('b', '중국어', '学', '학문'),
        w('d', '중국어', '吃', '먹다'),
        w('e', '중국어', '好', '좋다'),
      ];
      expect(promptsOf(words, '중국어'), {'我$wordGameBlank了三年。'});
    });

    test('더 긴 단어를 묻는 것은 그대로다', () {
      final words = [
        w('b', '중국어', '学习', '공부하다', '我想学习中文。'),
        w('a', '중국어', '学', '배우다'),
        w('d', '중국어', '吃', '먹다'),
        w('e', '중국어', '好', '좋다'),
      ];
      expect(promptsOf(words, '중국어'), {'我想$wordGameBlank中文。'});
    });

    test('띄어 쓰는 언어는 낱말 경계로 이미 가른다', () {
      final words = [
        w('a', '영어', 'car', '차', 'The car is in the carpark.'),
        w('b', '영어', 'carpark', '주차장'),
        w('c', '영어', 'tree', '나무'),
        w('d', '영어', 'huge', '거대한'),
      ];
      expect(promptsOf(words, '영어'), {'The $wordGameBlank is in the carpark.'});
    });

    test('중국어 단어 8000개에서도 한 판을 금방 만든다', () {
      final words = [
        for (var i = 0; i < 8000; i++)
          w('w$i', '중국어', String.fromCharCode(0x4E00 + i), '뜻$i',
              '我${String.fromCharCode(0x4E00 + i)}了。'),
      ];
      final watch = Stopwatch()..start();
      final questions = buildClozeQuestions(
          words: words, language: '중국어', random: Random(1), count: 20);
      expect(questions, hasLength(20));
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });

  // 일본어 움직임 말의 이어 붙는 꼴(行き·思い) 뒤에 한자가 오면 이름꼴
  // 낱말(行き先·思い出)인데 그 안을 비웠다(2026-12-13에 쟀다: 아홉 가운데
  // 여섯 — `_____き先はどこ？`).
  group('예문에서 찾기: 일본어 이름꼴 낱말 안', () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '일본어');
    const found = [
      ('見る', '昨日映画を見た。', '昨日映画を$bた。'),
      ('食べる', 'もう食べました。', 'もう$bました。'),
      ('行く', '学校に行きます。', '学校に$bきます。'),
      ('来る', '友達が来た。', '友達が$bた。'),
      ('する', '勉強する。', '勉強$b。'),
      ('行く', '行った後で話そう。', '$bった後で話そう。'),
      ('書く', '手紙を書いた。', '手紙を$bいた。'),
      ('高い', '高い本を買った。', '$b本を買った。'),
      ('高い', '高くて買えない。', '$bくて買えない。'),
      ('見る', '見た時に分かった。', '$bた時に分かった。'),
      ('帰る', '家に帰りたい。', '家に$bりたい。'),
      ('話す', '先生と話しました。', '先生と$bしました。'),
      ('読む', '本を読み、寝た。', '本を$bみ、寝た。'),
      ('思う', 'そう思います。', 'そう$bいます。'),
      ('待つ', 'ちょっと待ちなさい。', 'ちょっと$bちなさい。'),
      ('泳ぐ', '海で泳ぎました。', '海で$bぎました。'),
      ('死ぬ', '花が死にました。', '花が$bにました。'),
      ('遊ぶ', '公園で遊びます。', '公園で$bびます。'),
    ];
    const notFound = [
      ('行く', '行き先はどこ？'),
      ('思う', '思い出がある。'),
      ('書く', '書き方を教えて。'),
      ('帰る', '帰り道で会った。'),
      ('話す', '話し合いをしよう。'),
      ('読む', '読み物が好き。'),
      ('待つ', '待ち時間が長い。'),
      ('泳ぐ', '泳ぎ方を習う。'),
      ('遊ぶ', '遊び場に行く。'),
    ];

    test('움직임 말의 바뀐 꼴은 찾는다', () {
      for (final (word, text, want) in found) {
        expect(blank(text, word), want, reason: '$word ← $text');
      }
    });

    test('이름꼴 낱말 안은 비우지 않는다', () {
      for (final (word, text) in notFound) {
        expect(blank(text, word), isNull, reason: '$word ← $text');
      }
    });

    test('같은 예문의 밖에 있는 꼴은 비운다', () {
      expect(blank('行き先に行きます。', '行く'), '行き先に$bきます。');
    });
  });

  // 한 글자 한자 이름꼴(話)을 묻는데 움직임 말 話す의 꼴(話した)에서 話를
  // 비웠다(2026-12-13에 쟀다: 다섯 가운데 넷). 뒤에 히라가나가 이어지면
  // 조사일 때만 받는다.
  group('예문에서 찾기: 일본어 한 글자 한자', () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '일본어');
    const found = [
      ('話', '話を聞いた。', '$bを聞いた。'),
      ('本', '本しか読まない。', '$bしか読まない。'),
      ('雨', '雨が降る。', '$bが降る。'),
      ('本', '本まで持ってきた。', '$bまで持ってきた。'),
      ('人', 'あの人は先生だ。', 'あの$bは先生だ。'),
      ('本', '新しい本。', '新しい$b。'),
      ('話', 'いい話だね。', 'いい$bだね。'),
      ('雨', '雨、雨、雨。', '$b、$b、$b。'),
      ('話', 'その話って本当？', 'その$bって本当？'),
      ('手', '手で書く。', '$bで書く。'),
      ('上', '机の上にある。', '机の$bにある。'),
    ];
    const notFound = [
      ('話', '友達と話した。'),
      ('話', '静かに話す。'),
      ('話', '話しかける。'),
      ('読', '読む。'),
    ];

    test('조사가 이어지거나 낱말이 끝나면 찾는다', () {
      for (final (word, text, want) in found) {
        expect(blank(text, word), want, reason: '$word ← $text');
      }
    });

    test('움직임 말의 꼴 안은 비우지 않는다', () {
      for (final (word, text) in notFound) {
        expect(blank(text, word), isNull, reason: '$word ← $text');
      }
    });

    test('앞뒤에 한자가 붙으면 여러 글자 낱말의 한 글자다', () {
      for (final (word, text) in const [
        ('日', '明日は晴れ。'),
        ('日', '日本語を話す。'),
        ('人', '人生は短い。'),
        ('手', '上手に話せる。'),
        ('話す', '電話してね。'),
        ('持つ', '気持ちがいい。'),
        ('雨', '大雨が降る。'),
      ]) {
        expect(blank(text, word), isNull, reason: '$word ← $text');
      }
    });

    test('때를 나타내는 말 뒤에는 붙어도 찾는다', () {
      expect(blank('今日雨が降る。', '雨'), '今日$bが降る。');
      expect(blank('毎日話します。', '話す'), '毎日$bします。');
      expect(blank('昨日見た。', '見る'), '昨日$bた。');
    });

    test('見に行く(보러 가다)의 見도 찾는다', () {
      expect(blank('映画を見に行った。', '見る'), '映画を$bに行った。');
      expect(blank('寝に帰る。', '寝る'), '$bに帰る。');
    });

    test('두 글자 이상과 중국어는 그대로다', () {
      expect(blank('毎日勉強している。', '勉強'), '毎日$bしている。');
      expect(blankOutWord('我说话了。', '话', language: '중국어'), '我说$b了。');
    });
  });

  // 영어 사전처럼 'look after sb', 'give sth up', 'be good at -ing'로 모으면
  // 예문에서 못 찾았고, 스펠링 쓰기에서 look after만 적으면 틀렸고, 듣기에서
  // sb를 글자대로 읽었다(2026-12-13에 쟀다). '~'처럼 뗀다.
  group('영어 자리 표시(sb·sth·-ing)', () {
    const b = wordGameBlank;
    bool accepts(String answer, String typed) =>
        WordTypingQuestion(wordId: 'x', prompt: 'p', answer: answer)
            .accepts(typed);

    test('읽을 때 뗀다', () {
      expect(wordGameSpokenText('look after sb'), 'look after');
      expect(wordGameSpokenText('give sth up'), 'give up');
      expect(wordGameSpokenText('take care of sb/sth'), 'take care of');
      expect(wordGameSpokenText('be good at -ing'), 'be good at');
      expect(wordGameSpokenText('look after someone'), 'look after');
      expect(wordGameSpokenText('remind sb of sth'), 'remind of');
    });

    test('말의 일부인 것은 그대로다', () {
      for (final word in [
        'do something',
        'someone',
        'something else',
        'SB',
        'USB SB card',
        'sbs',
        'thing',
        "it's",
      ]) {
        expect(wordGameSpokenText(word), word);
      }
    });

    test('예문에서 찾는다', () {
      expect(
          blankOutWord('I look after my sister.', 'look after sb',
              language: '영어'),
          'I $b my sister.');
      expect(
          blankOutWord('She is good at drawing.', 'be good at -ing',
              language: '영어'),
          'She $b drawing.');
      expect(
          blankOutWord('I look after him.', 'look after someone',
              language: '영어'),
          'I $b him.');
    });

    test('힌트에 자리 표시를 넣지 않는다', () {
      expect(firstLetterHint('look after sb'), 'l··· ·····');
      expect(firstLetterHint('give sth up'), 'g··· ··');
      expect(firstLetterHint('be good at -ing'), 'b· ···· ··');
      expect(firstLetterHint('look after someone'), 'l··· ·····');
      expect(firstLetterHint('do something'), 'd· ·········');
      expect(firstLetterHint('sb'), 's·');
      expect(optionalAnswerLetters('look after sb'), {11, 12});
      expect(optionalAnswerLetters('do something'), isEmpty);
    });

    test('스펠링 쓰기에서 떼고 적어도 맞다', () {
      expect(accepts('look after sb', 'look after'), isTrue);
      expect(accepts('look after sb', 'look after sb'), isTrue);
      expect(accepts('give sth up', 'give up'), isTrue);
      expect(accepts('be good at -ing', 'be good at'), isTrue);
      expect(accepts('look after someone', 'look after'), isTrue);
      expect(accepts('do something', 'do'), isFalse);
      expect(accepts('someone', ''), isFalse);
    });
  });

  // 사전의 one's·oneself는 예문에서 my·his·ourselves 따위로 바뀐다. make up
  // one's mind로 모으면 I made up my mind에서 못 찾았다(2026-12-13에 쟀다:
  // 일곱 모두).
  group("예문에서 찾기: one's·oneself", () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '영어');

    test('사람마다의 꼴로 바뀐 것을 찾는다', () {
      for (final (word, text, want) in const [
        ("make up one's mind", 'I made up my mind.', 'I $b.'),
        ('enjoy oneself', 'We enjoyed ourselves.', 'We $b.'),
        ("do one's best", 'She did her best.', 'She $b.'),
        ("lose one's temper", 'He lost his temper.', 'He $b.'),
        ("mind one's own business", 'Mind your own business.', '$b.'),
        ('behave oneself', 'They behaved themselves.', 'They $b.'),
        ("to make up one’s mind", 'I made up my mind.', 'I $b.'),
        ("make up one's mind", 'Make up your mind!', '$b!'),
      ]) {
        expect(blank(text, word), want, reason: '$word ← $text');
      }
    });

    test('one·someone 같은 말은 그대로다', () {
      expect(blank('No one is here.', 'one'), 'No $b is here.');
      expect(blank('Someone is here.', 'someone'), '$b is here.');
      expect(blank('One of them.', "one's"), isNull);
      expect(blank('I made up a story.', "make up one's mind"), isNull);
    });
  });

  // 사전은 중국어 문법 낱말을 因为…所以…, 越…越…처럼 적는다. 글자 그대로
  // 찾아 예문(因为下雨，所以我没去)에서 못 찾았다(2026-12-13에 쟀다: 일곱 모두).
  group('예문에서 찾기: 틀 말(…)', () {
    const b = wordGameBlank;

    test('조각마다 비운다', () {
      for (final (word, text, language, want) in const [
        ('因为…所以…', '因为下雨，所以我没去。', '중국어', '$b下雨，$b我没去。'),
        ('越…越…', '越来越好。', '중국어', '$b来$b好。'),
        ('一…就…', '他一来就走了。', '중국어', '他$b来$b走了。'),
        ('不但...而且...', '不但便宜，而且好吃。', '중국어', '$b便宜，$b好吃。'),
        ('因为..所以..', '因为下雨，所以我没去。', '중국어', '$b下雨，$b我没去。'),
        (
          'not only ... but also',
          'Not only cheap but also good.',
          '영어',
          '$b cheap $b good.'
        ),
        (
          'so ... that',
          'I was so tired that I slept.',
          '영어',
          'I was $b tired $b I slept.'
        ),
      ]) {
        expect(blankOutWord(text, word, language: language), want,
            reason: '$word ← $text');
      }
    });

    test('차례가 바뀌었거나 조각이 모자라면 찾지 않는다', () {
      expect(blankOutWord('所以我没去，因为下雨。', '因为…所以…', language: '중국어'), isNull);
      expect(blankOutWord('I am so happy.', 'so ... that', language: '영어'),
          isNull);
      expect(blankOutWord('soap that works', 'so ... that', language: '영어'),
          isNull);
      expect(blankOutWord('因为所以', '因为…所以…', language: '중국어'), isNull,
          reason: '사이에 낀 글이 있어야 한다');
    });

    // both A and B처럼 교과서식 자리 글자로 적은 말, 〜ば〜ほど처럼 〜로 이은
    // 일본어 틀도 못 찾았다(2026-12-13에 쟀다: 여섯 모두).
    test('A·B 자리 글자와 〜로 이은 틀도 조각마다 비운다', () {
      for (final (word, text, language, want) in const [
        (
          'both A and B',
          'Both Tom and Jerry came.',
          '영어',
          '$b Tom $b Jerry came.'
        ),
        (
          'either A or B',
          'You can either stay or go.',
          '영어',
          'You can $b stay $b go.'
        ),
        (
          'not A but B',
          'It is not red but blue.',
          '영어',
          'It is $b red $b blue.'
        ),
        (
          'prefer A to B',
          'I prefer tea to coffee.',
          '영어',
          'I $b tea $b coffee.'
        ),
        ('〜ば〜ほど', '食べれば食べるほど太る。', '일본어', '食べれ$b食べる$b太る。'),
      ]) {
        expect(blankOutWord(text, word, language: language), want,
            reason: '$word ← $text');
      }
    });

    test('A나 B 하나만 있으면 말의 일부다', () {
      expect(blankOutWord('Plan A and plan B.', 'plan A', language: '영어'),
          '$b and plan B.');
      expect(blankOutWord('Take vitamin B daily.', 'vitamin B', language: '영어'),
          'Take $b daily.');
      expect(blankOutWord("A's and B's", "A's and B's", language: '영어'), b);
      expect(
          blankOutWord('I know it from A to Z.', 'from A to Z', language: '영어'),
          'I know it $b.');
      expect(blankOutWord('Both are fine.', 'both A and B', language: '영어'),
          isNull);
    });

    // 틀 조각의 꼴이 바뀐 예문(preferred·spent·took)에서 못 찾았고, so ... that이
    // 접속사 so that을 '_____ _____'로 비웠다(2026-12-13에 쟀다).
    test('영어 틀 조각은 꼴이 바뀐 것도 찾는다', () {
      for (final (word, text, want) in const [
        ('prefer A to B', 'I preferred tea to coffee.', 'I $b tea $b coffee.'),
        (
          'spend A on B',
          'She spent all her money on clothes.',
          'She $b all her money $b clothes.'
        ),
        (
          'remind A of B',
          'He reminded me of my father.',
          'He $b me $b my father.'
        ),
        ('take A for B', 'He took her for a doctor.', 'He $b her $b a doctor.'),
        (
          'regard A as B',
          'They regard him as a hero.',
          'They $b him $b a hero.'
        ),
      ]) {
        expect(blankOutWord(text, word, language: '영어'), want,
            reason: '$word ← $text');
      }
    });

    test('조각 사이가 띄어쓰기뿐이면 틀이 아니다', () {
      expect(
          blankOutWord('I left early so that I could rest.', 'so ... that',
              language: '영어'),
          isNull);
      expect(blankOutWord('I prefer to stay.', 'prefer A to B', language: '영어'),
          isNull);
      expect(
          blankOutWord('Tea, I prefer. To be honest.', 'prefer A to B',
              language: '영어'),
          'Tea, I $b. $b be honest.',
          reason: '사이 글자는 부호여도 된다');
    });

    test('꼴이 바뀐 조각은 영어에서만, 사이가 너무 멀면 찾지 않는다', () {
      expect(
          blankOutWord('I preferred tea to coffee.', 'prefer A to B',
              language: '일본어'),
          isNull);
      expect(
          blankOutWord(
              'I preferred the very expensive imported green tea from Japan '
                  'to coffee.',
              'prefer A to B',
              language: '영어'),
          isNull);
    });

    test('로마자가 든 말의 〜는 틀 표시다', () {
      expect(
          blankOutWord('I am interested in learning.', 'be interested in 〜ing',
              language: '영어'),
          'I $b learning.');
    });

    test('조각이 하나뿐인 말(Wait...)은 전처럼 그대로 찾는다', () {
      expect(
          blankOutWord('Wait... what?', 'wait...', language: '영어'), '$b what?');
      expect(blankOutWord('Well… okay.', 'well…', language: '영어'), '$b okay.');
    });
  });

  // 맞혔을 때 화면 읽기에 덧붙일 말(2026-12-13).
  group('맞혔을 때 덧붙일 말', () {
    test('OX 퀴즈의 틀린 짝에만 제 뜻을 단다', () {
      final words = [
        _word('a', 'nervous', '긴장한'),
        _word('b', 'schedule', '일정'),
        _word('c', 'trend', '경향'),
        _word('d', 'huge', '거대한'),
      ];
      var sawFalse = false;
      var sawTrue = false;
      for (var seed = 0; seed < 20; seed++) {
        for (final q
            in buildTrueFalseQuestions(words: words, random: Random(seed))) {
          final meaning = words.firstWhere((w) => w.id == q.wordId).meaning;
          if (q.answerIndex == 1) {
            sawFalse = true;
            expect(q.rightNote, '뜻은 $meaning');
          } else {
            sawTrue = true;
            expect(q.rightNote, isEmpty);
          }
        }
      }
      expect(sawFalse && sawTrue, isTrue);
    });

    test('보기를 섞어도 그대로 간다', () {
      const q = WordGameQuestion(
          wordId: 'a',
          prompt: 'p',
          choices: ['x', 'y', 'z'],
          answerIndex: 0,
          rightNote: '덧말');
      expect(q.withShuffledChoices(Random(3)).rightNote, '덧말');
    });
  });

  // OX 퀴즈가 바로 앞 문제 단어의 뜻을 틀린 짝으로 붙였다 - 'suggestion / 제안'
  // 다음에 'nervous / 제안'(2026-12-13에 시뮬레이터에서 보고 쟀다: 열한 단어
  // 단어장의 틀린 짝 33%, 서른 단어 5%). 방금 본 뜻이라 기억만으로 가려낸다.
  group('OX 퀴즈: 방금 본 뜻', () {
    ({int decoys, int previous}) measure(List<MyWord> words) {
      var decoys = 0;
      var previous = 0;
      for (var seed = 0; seed < 200; seed++) {
        final qs = buildTrueFalseQuestions(words: words, random: Random(seed));
        for (var i = 1; i < qs.length; i++) {
          if (qs[i].answerIndex != 1) continue;
          decoys++;
          final before = words.firstWhere((w) => w.id == qs[i - 1].wordId);
          if (qs[i].prompt.split('\n').last == before.meaning) previous++;
        }
      }
      return (decoys: decoys, previous: previous);
    }

    test('단어가 넉넉하면 바로 앞 문제 단어의 뜻을 안 붙인다', () {
      final words = [
        for (var i = 0; i < 30; i++) _word('$i', 'word$i', '뜻$i'),
      ];
      final m = measure(words);
      expect(m.decoys, greaterThan(500));
      expect(m.previous, 0);
    });

    test('작은 단어장에서도 크게 줄인다', () {
      final words = [
        _word('1', 'nervous', '긴장한'),
        _word('2', 'schedule', '일정'),
        _word('3', 'brittle', '잘 부러지는, 깨지기 쉬운'),
        _word('4', 'trend', '경향'),
        _word('5', 'suggestion', '제안'),
        _word('6', 'does', '하다'),
        _word('7', 'What', '무엇'),
        _word('8', 'word', '단어'),
        _word('9', 'huge', '거대한'),
        _word('10', 'slowly', '천천히'),
        _word('11', 'nuance', '뉘앙스'),
      ];
      final m = measure(words);
      expect(m.previous / m.decoys, lessThan(0.25), reason: '고치기 전 0.33');
    });
  });

  // 뜻 고르기·듣고 고르기에서 바로 앞 문제의 정답(방금 본 뜻)이 다음 문제의
  // 틀린 보기로 나와, 기억만으로 하나를 지웠다(2026-12-13에 쟀다: 열한 단어
  // 단어장 31%, 여섯 단어 61%).
  group('뜻 고르기: 방금 본 정답', () {
    double previousRate(List<WordGameQuestion> Function(Random) build) {
      var questions = 0;
      var previous = 0;
      for (var seed = 0; seed < 200; seed++) {
        final qs = build(Random(seed));
        for (var i = 1; i < qs.length; i++) {
          questions++;
          expect(qs[i].choices, hasLength(wordGameChoiceCount));
          if (qs[i].choices.contains(qs[i - 1].answer)) previous++;
        }
      }
      return previous / questions;
    }

    final words = [
      _word('1', 'nervous', '긴장한'),
      _word('2', 'schedule', '일정'),
      _word('3', 'brittle', '잘 부러지는, 깨지기 쉬운'),
      _word('4', 'trend', '경향'),
      _word('5', 'suggestion', '제안'),
      _word('6', 'does', '하다'),
      _word('7', 'What', '무엇'),
      _word('8', 'word', '단어'),
      _word('9', 'huge', '거대한'),
      _word('10', 'slowly', '천천히'),
      _word('11', 'nuance', '뉘앙스'),
    ];

    test('바로 앞 문제의 정답을 틀린 보기로 거의 안 낸다', () {
      expect(
          previousRate((r) => buildMeaningQuestions(words: words, random: r)),
          lessThan(0.05),
          reason: '고치기 전 0.31');
      expect(previousRate((r) => buildListenQuestions(words: words, random: r)),
          lessThan(0.05));
    });

    test('단어가 모자라면 그래도 보기를 채운다', () {
      final few = words.take(5).toList();
      for (var seed = 0; seed < 50; seed++) {
        for (final q
            in buildMeaningQuestions(words: few, random: Random(seed))) {
          expect(q.choices, hasLength(wordGameChoiceCount));
        }
      }
    });
  });

  // 빈칸 채우기도 바로 앞 문제의 답(방금 채운 단어)을 다음 문제의 틀린 보기로
  // 냈다(2026-12-13에 쟀다: 열한 단어 단어장 31%, 여섯 단어 61%).
  group('빈칸 채우기: 방금 채운 단어', () {
    final words = [
      for (final (i, (word, meaning, example)) in const [
        ('nervous', '긴장한', 'I feel nervous today.'),
        ('schedule', '일정', 'Check the schedule first.'),
        ('brittle', '잘 부러지는', 'The leaves are brittle.'),
        ('trend', '경향', 'It is a new trend.'),
        ('suggestion', '제안', 'Thanks for the suggestion.'),
        ('huge', '거대한', 'That is a huge dog.'),
        ('slowly', '천천히', 'Walk slowly, please.'),
        ('nuance', '뉘앙스', 'I missed the nuance.'),
        ('quiet', '조용한', 'Be quiet now.'),
        ('borrow', '빌리다', 'Can I borrow it?'),
        ('ancient', '고대의', 'An ancient city.'),
      ].indexed)
        _word('$i', word, meaning, example: example),
    ];

    test('바로 앞 문제의 답을 틀린 보기로 거의 안 낸다', () {
      var questions = 0;
      var previous = 0;
      for (var seed = 0; seed < 200; seed++) {
        final qs = buildClozeQuestions(
            words: words, language: '영어', random: Random(seed));
        for (var i = 1; i < qs.length; i++) {
          questions++;
          expect(qs[i].choices, hasLength(wordGameChoiceCount));
          if (qs[i].choices.contains(qs[i - 1].answer)) previous++;
        }
      }
      expect(previous / questions, lessThan(0.05), reason: '고치기 전 0.31');
    });
  });

  // 자막에서 can't로 모았는데 예문은 I cannot swim이면 빈칸 문제가 안 났다
  // (2026-12-13에 쟀다: 아홉 모두). 줄인 말과 풀어 쓴 말은 서로 찾는다.
  group('예문에서 찾기: 줄인 말', () {
    const b = wordGameBlank;
    String? blank(String text, String word) =>
        blankOutWord(text, word, language: '영어');

    test('줄인 말과 풀어 쓴 말을 서로 찾는다', () {
      for (final (word, text, want) in const [
        ("can't", 'I cannot swim.', 'I $b swim.'),
        ("can't", 'I can not swim.', 'I $b swim.'),
        ('cannot', "I can't swim.", 'I $b swim.'),
        ("don't", 'I do not know.', 'I $b know.'),
        ('do not', "I don't know.", 'I $b know.'),
        ("won't", 'I will not go.', 'I $b go.'),
        ("isn't", 'It is not here.', 'It $b here.'),
        ("it's", 'It is fine.', '$b fine.'),
        ("it's", 'It has been fun.', '$b been fun.'),
        ("I'm", 'I am here.', '$b here.'),
        ("you're", 'You are kind.', '$b kind.'),
        ("he'd", 'He would go.', '$b go.'),
        ("let's", 'Let us go.', '$b go.'),
        ('gonna', "I'm going to go.", "I'm $b go."),
        ('don’t', 'Do not run.', '$b run.'),
      ]) {
        expect(blank(text, word), want, reason: '$word ← $text');
      }
    });

    test('때가 다른 꼴이나 이름의 s는 찾지 않는다', () {
      expect(blank('I did not know.', "don't"), isNull);
      expect(blank('Tom is here.', "Tom's"), isNull);
      expect(blank('This is a note.', "isn't"), isNull);
      expect(blank('Not now.', "don't"), isNull);
    });

    test('그대로 든 꼴이 있으면 그것을 비운다', () {
      expect(blank("I can't, I cannot.", "can't"), 'I $b, I cannot.');
    });
  });

  // 사용자 결정(2026-12-14): 뜻 그대로 쓰기는 낱뜻 하나만 적어도 맞다. 끝만
  // 다른 꼴('크다'에 '큰')도 맞다. 전에는 '미루다, 연기하다'를 둘 다 적어야 했다.
  group('뜻 그대로 쓰기: 낱뜻 하나', () {
    WordTypingQuestion question(String meaning) {
      final words = [
        _word('a', 'postpone', meaning),
        _word('b', 'trend', '경향'),
      ];
      return buildMeaningTypingQuestions(
              words: [words.first], pool: words, random: Random(1))
          .single;
    }

    test('낱뜻 하나만, 몇 개만, 차례를 바꿔 적어도 맞다', () {
      final q = question('미루다, 연기하다, 늦추다');
      expect(q.anyMeaningPart, isTrue);
      for (final typed in [
        '미루다',
        '연기하다',
        '미루다, 늦추다',
        '늦추다, 미루다, 연기하다',
      ]) {
        expect(q.accepts(typed), isTrue, reason: typed);
      }
      expect(q.accepts('미루다, 취소하다'), isFalse, reason: '하나라도 다르면 틀린다');
      expect(q.accepts(''), isFalse);
    });

    test('끝만 다른 꼴과 덧말을 뺀 꼴도 맞다', () {
      expect(question('큰').accepts('크다'), isTrue);
      expect(question('크다').accepts('큰'), isTrue);
      expect(question('긴장한').accepts('긴장하다'), isTrue);
      expect(question('(값이) 비싼').accepts('비싼'), isTrue);
      expect(question('~을 기대하다').accepts('기대하다'), isTrue);
      expect(question('(값이) 비싼, 고가의').accepts('비싼'), isTrue,
          reason: '덧말을 뺀 낱뜻 하나');
    });

    test('다른 말이나 앞부분만 적은 것은 틀린다', () {
      expect(question('일정').accepts('일'), isFalse);
      expect(question('경향').accepts('경향성'), isFalse);
      expect(question('빌리다').accepts('빌려주다'), isFalse);
      expect(question('하다').accepts('하'), isFalse);
    });

    // 낱뜻 하나를 적다 틀리면 그 낱뜻과 견줘 '거의 맞았어요'와 틀린 글자를
    // 짚는다(2026-12-14). 정답 전체와 견주면 다른 낱뜻을 통째로 빠뜨린 것으로
    // 보아 둘 다 없었다.
    test('낱뜻 하나를 거의 맞게 적으면 그 낱뜻 안에서 짚는다', () {
      final q = question('미루다, 연기하다');
      expect(q.isClose('연기하디'), isTrue);
      expect(q.missedLetters('연기하디'), {8}, reason: "'미루다, 연기하다'의 아홉째 글자(다)");
      expect(q.isClose('미루다'), isFalse, reason: '맞은 것은 거의 맞은 것이 아니다');
      expect(q.isClose('취소하다'), isFalse);
      expect(q.missedLetters('취소하다'), isEmpty);
    });

    test('낱뜻 하나를 맞는 문제가 아니면(스펠링) 전처럼 전체와 견준다', () {
      const q = WordTypingQuestion(
          wordId: 'x', prompt: 'p', answer: 'look after, take care of');
      expect(q.isClose('look aftr'), isFalse);
      expect(q.missedLetters('look aftr'), isEmpty);
    });

    test('스펠링 쓰기는 그대로다(낱뜻이 아니라 단어를 적는다)', () {
      final words = [
        _word('a', 'big', '큰'),
        _word('b', 'trend', '경향'),
      ];
      final q = buildSpellingQuestions(
              words: [words.first], pool: words, random: Random(1))
          .single;
      expect(q.anyMeaningPart, isFalse);
    });
  });
}
