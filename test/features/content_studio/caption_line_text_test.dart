// 자막 줄을 나누고 합칠 때 글이 어떻게 옮겨지는지(손님 눈 목록 32 '츠2', 12-26).
//
// 실행: flutter test test/features/content_studio/caption_line_text_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/captioning/domain/utils/caption_line_text.dart';

void main() {
  test('문장이 끝난 자리에서 먼저 나눈다', () {
    expect(splitLineText('Hello there. How are you doing today?', 0.5),
        ('Hello there.', 'How are you doing today?'));
    expect(
        splitLineText('안녕하세요. 오늘 어떻게 지내세요?', 0.5), ('안녕하세요.', '오늘 어떻게 지내세요?'));
    expect(splitLineText('"Really?!" she asked me twice', 0.4),
        ('"Really?!"', 'she asked me twice'));
  });

  test('멀리 있는 문장 끝보다 가까운 띄어쓴 자리가 낫다', () {
    expect(
        splitLineText(
            'Hi. I was thinking about going to the store tomorrow', 0.8),
        ('Hi. I was thinking about going to the store', 'tomorrow'));
  });

  test('낱말과 줄임말, 숫자 가운데는 자르지 않는다', () {
    expect(splitLineText("I don't know 3.5 percent", 0.7),
        ("I don't know 3.5", 'percent'));
    expect(splitLineText('Good morning', 0.1), ('Good', 'morning'));
    expect(splitLineText('Supercalifragilistic', 0.5),
        ('Supercalifragilistic', ''));
    expect(splitLineText('  ', 0.5), ('', ''));
  });

  test('일본어·중국어는 부호 뒤에서 나눈다', () {
    expect(splitLineText('おはよう。元気ですか？', 0.5), ('おはよう。', '元気ですか？'));
    expect(splitLineText('你好，你今天怎么样', 0.4), ('你好，', '你今天怎么样'));
    expect(splitLineText('「はい。」と言った', 0.5), ('「はい。」', 'と言った'));
  });

  test('합칠 때 영어·한국어는 띄우고, 일본어·중국어끼리는 붙인다', () {
    expect(joinLineText('Hello there.', 'How are you?'),
        'Hello there. How are you?');
    expect(joinLineText('안녕', '잘 지내?'), '안녕 잘 지내?');
    expect(joinLineText('おはよう。', '元気ですか'), 'おはよう。元気ですか');
    expect(joinLineText('', ' Hi '), 'Hi');
    expect(joinLineText('Hi', ''), 'Hi');
  });

  test('나눴다 합치면 그대로다', () {
    for (final text in ['Hello there. How are you?', 'おはよう。元気ですか？', 'Hi']) {
      final (a, b) = splitLineText(text, 0.5);
      expect(joinLineText(a, b), text);
    }
  });
}
