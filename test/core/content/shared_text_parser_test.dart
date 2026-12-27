// 다른 앱이 공유로 보낸 글 다듬기(사용자 요청 2026-12-25).
//
// 실행: flutter test test/core/content/shared_text_parser_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_text_parser.dart';

void main() {
  SharedSentenceDraft? parse(String raw, {String home = '영어', int max = 200}) =>
      parseSharedText(raw, homeLanguage: home, maxLength: max);

  test('크롬이 붙이는 따옴표와 주소를 뗀다', () {
    final draft = parse('"Where there is a will, there is a way."\n'
        ' https://example.com/page#:~:text=Where%20there')!;
    expect(draft.text, 'Where there is a will, there is a way.');
    expect(draft.language, '영어');
    expect(draft.translation, isEmpty);
  });

  test('주소만 오거나 비었으면 담을 글이 없다', () {
    expect(parse('https://example.com/a'), isNull);
    expect(parse('https://a.com\nhttps://b.com/c?d=1'), isNull);
    expect(parse('  \n '), isNull);
  });

  test('글 가운데의 주소와 안쪽 따옴표는 그대로 둔다', () {
    expect(parse('See https://a.com for more')!.text,
        'See https://a.com for more');
    expect(parse('"Yes" and "no"')!.text, '"Yes" and "no"');
    expect(parse('She said "hi"')!.text, 'She said "hi"');
  });

  test('줄바꿈은 한 문장으로 잇는다', () {
    expect(parse('How are\nyou today?')!.text, 'How are you today?');
  });

  group('언어', () {
    test('글자를 보고 고른다', () {
      expect(parse('今日はどうでしたか？')!.language, '일본어');
      expect(parse('カフェ')!.language, '일본어');
      expect(parse('你今天过得怎么样？')!.language, '중국어');
      expect(parse('Good morning', home: '일본어')!.language, '영어');
    });

    test('한자만 있으면 일본어를 배우는 사람에게는 일본어다', () {
      expect(parse('約束', home: '일본어')!.language, '일본어');
      // 약자(学·国·会)는 일본어에서도 쓴다.
      expect(parse('学校', home: '일본어')!.language, '일본어');
      expect(parse('国会', home: '일본어')!.language, '일본어');
    });

    test('중국어에만 쓰는 글자가 있으면 일본어를 배우는 중이어도 중국어다(하3, 12-27)', () {
      for (final text in ['请给我一杯咖啡。', '你好', '谢谢', '我们走吧', '这个多少钱']) {
        expect(parse(text, home: '일본어')!.language, '중국어', reason: text);
      }
      // 가나가 있으면 일본어다.
      expect(parse('「谢谢」はありがとうです', home: '일본어')!.language, '일본어');
      expect(parse('約束')!.language, '중국어');
    });

    test('한국어는 배우는 언어의 뜻 칸으로 간다', () {
      final draft = parse('오늘 하루 어땠어요?', home: '중국어')!;
      expect(draft.text, isEmpty);
      expect(draft.translation, '오늘 하루 어땠어요?');
      expect(draft.language, '중국어');
      // 낱말 하나가 섞인 것은 그 언어의 문장이다.
      expect(parse('I love 김치 so much')!.text, 'I love 김치 so much');
    });

    test('글자로 가릴 수 없으면 배우는 언어', () {
      expect(parse('2026!', home: '일본어')!.language, '일본어');
    });
  });

  group('길면', () {
    test('문장 끝에서 자른다', () {
      expect(parse('First one. Second one is longer.', max: 20)!.text,
          'First one.');
      expect(parse('今日は晴れ。明日は雨が降るでしょう', max: 10)!.text, '今日は晴れ。');
    });

    test('잘랐는지 알려 준다', () {
      expect(parse('First one. Second one is longer.', max: 20)!.cut, isTrue);
      expect(parse('First one.', max: 20)!.cut, isFalse);
      // 주소와 따옴표를 뗀 것은 자른 것이 아니다.
      expect(
          parse('"First one."\n https://example.com/long/address', max: 20)!
              .cut,
          isFalse);
      expect(parse('오늘 하루 어땠어요? 저는 아주 좋았어요.', max: 15)!.cut, isTrue);
    });

    test('문장 끝이 없으면 낱말 사이에서 자른다', () {
      expect(parse('one two three four five', max: 12)!.text, 'one two');
    });
  });
}
