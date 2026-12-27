// 다른 앱에서 복사해 온 글을 문장 한 줄로 다듬는다(손님 눈 목록 3 '러', 12-24).
//
// 에뮬레이터에서 줄바꿈이 든 문장을 넣으니 목록·상세·따라 말하기에서 두 줄로
// 끊겨 보였다. 웹이나 PDF에서 복사한 문장이 이렇게 온다.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/pasted_text.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';

void main() {
  group('줄 잇기', () {
    test('줄바꿈은 빈칸 하나가 된다', () {
      expect(joinPastedLines('Line one\nline two'), 'Line one line two');
      expect(joinPastedLines('Line one\r\nline two'), 'Line one line two');
      expect(joinPastedLines('Line one  \n\n\n   line two'), 'Line one line two');
    });

    test('한글도 빈칸으로 잇는다', () {
      expect(joinPastedLines('오늘은 날씨가\n좋아요'), '오늘은 날씨가 좋아요');
    });

    test('한자·가나 사이의 줄바꿈은 빈칸 없이 붙인다', () {
      expect(joinPastedLines('駅は\nどこですか?'), '駅はどこですか?');
      expect(joinPastedLines('请给我\n一杯咖啡。'), '请给我一杯咖啡。');
      expect(joinPastedLines('こんにちは。\n元気ですか'), 'こんにちは。元気ですか');
    });

    test('한자와 영어가 만나는 자리는 빈칸을 둔다', () {
      expect(joinPastedLines('東京\nTokyo'), '東京 Tokyo');
      expect(joinPastedLines('Tokyo\n東京'), 'Tokyo 東京');
    });

    test('줄바꿈이 없으면 그대로 둔다(치는 중의 빈칸을 지우지 않는다)', () {
      expect(joinPastedLines('Hello  there '), 'Hello  there ');
      expect(joinPastedLines(''), '');
    });
  });

  group('저장할 글로 다듬기', () {
    test('줄을 잇고 이어진 빈칸을 하나로 줄이고 앞뒤를 뗀다', () {
      expect(tidyPastedText('  Line one\n   line   two \n'), 'Line one line two');
    });

    test('탭과 끊기지 않는 빈칸도 보통 빈칸이 된다', () {
      expect(tidyPastedText('I\u00A0want\tto go'), 'I want to go');
    });

    test('보이지 않는 글자는 뺀다', () {
      expect(tidyPastedText('\uFEFFHello\u200B there'), 'Hello there');
    });

    test('멀쩡한 문장은 그대로다', () {
      expect(tidyPastedText('How was your day?'), 'How was your day?');
      expect(tidyPastedText('駅はどこですか?'), '駅はどこですか?');
    });
  });

  group('입력칸', () {
    TextEditingValue typed(String text, {int? cursor}) => TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: cursor ?? text.length),
        );

    test('붙여 넣은 글의 줄바꿈을 잇고 커서는 끝에 둔다', () {
      final out = const PastedLineJoiner()
          .formatEditUpdate(typed(''), typed('Line one\nline two'));
      expect(out.text, 'Line one line two');
      expect(out.selection.baseOffset, out.text.length);
    });

    test('가운데에 붙여 넣으면 커서가 붙인 글 뒤에 남는다', () {
      // 'A |Z'의 | 자리에 'x\ny'를 붙였다.
      final out = const PastedLineJoiner()
          .formatEditUpdate(typed('A Z', cursor: 2), typed('A x\ny Z', cursor: 5));
      expect(out.text, 'A x y Z');
      expect(out.text.substring(0, out.selection.baseOffset), 'A x y');
    });

    test('줄바꿈이 없으면 받은 값을 그대로 돌려준다', () {
      final value = typed('Hello ');
      expect(const PastedLineJoiner().formatEditUpdate(typed('Hello'), value),
          same(value));
    });
  });
}
