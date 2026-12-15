// 올리기 전에 거르는 낱말(2026-12-15, 애플 1.2).
//
// 두 갈래를 같이 본다. 욕은 띄어 쓰거나 기호를 넣어도 걸리고, 언어를 배우는
// 앱이라 보통 말은 걸리면 안 된다. 한쪽만 보면 '다 막는' 목록도 통과한다.
//
// 실행: flutter test test/features/community/shared/objectionable_text_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';

void main() {
  group('걸린다', () {
    for (final text in [
      '이런 씨발',
      '병신같이 굴지 마',
      '개새끼야',
      'ㅅㅂ 진짜',
      '존나 웃기네',
      // 띄어 쓰거나 기호·숫자를 넣은 꼼수
      '씨 발',
      '시.발',
      '시1발',
      '병 신',
      'what the fuck',
      'FUCKING great',
      'f u c k',
      'f.u.c.k',
      'you are a b!tch',
      'sh1t happens',
      'motherfucker',
    ]) {
      test(text, () => expect(isObjectionableText(text), isTrue));
    }
  });

  group('보통 말은 걸리지 않는다', () {
    for (final text in [
      '',
      '   ',
      '오늘 날씨가 좋네요',
      '보지 마세요', // 보지(보다)
      '이제 자지 말고 일어나',
      '껌을 씹다',
      '강아지 새끼가 태어났어요',
      '그 사건이 모든 일의 시발점이었다',
      '당뇨병 신경병증', // 띄어 쓴 두 낱말을 붙이지 않는다
      'What the hell is this?',
      'I passed the class',
      'Moby Dick is a novel',
      'This hit song',
      'shiitake mushrooms',
      'Assess the situation',
    ]) {
      test(text.isEmpty ? '(빈 글)' : text,
          () => expect(isObjectionableText(text), isFalse));
    }
  });

  test('여러 칸 중 하나라도 걸리면 걸린다. null·빈 칸은 건너뛴다', () {
    expect(hasObjectionableText(['제목', null, '', '시발']), isTrue);
    expect(hasObjectionableText(['제목', null, '', '내용']), isFalse);
    expect(hasObjectionableText(const []), isFalse);
  });
}
