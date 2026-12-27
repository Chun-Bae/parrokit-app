// 음성 만들기 실패 글의 갈래 둘(정리 잡 반복 666).
//
// `ttsErrorText`의 두 `&&`를 `||`로 바꿔도 테스트가 통과했다.
// - '패롯이 모자라요'는 '패롯'과 '부족'이 둘 다 있을 때만. `||`면 패롯이 들어간
//   다른 실패(서버 오류 등)도 '모자라요'라고 잘못 말한다
// - `[코드] 사람 말` 꼴은 대괄호로 시작할 때만 뒤쪽을 꺼낸다. `||`면 말 중간의
//   '] '에서 잘라 앞의 '패롯이 부족'을 버린다
//
// 실행: flutter test test/features/content_studio/tts_error_text_edges_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_error_text.dart';

const _short = '패롯이 모자라요. 더 채우고 다시 해 주세요.';
const _generic = '음성을 만들지 못했어요. 잠시 뒤 다시 해 주세요.';

void main() {
  test('패롯이나 부족 하나만 있으면 모자라다고 하지 않는다', () {
    expect(ttsErrorText('[firebase_functions/internal] 패롯 차감 기록 실패'), _generic);
    expect(ttsErrorText('[firebase_functions/internal] 글자 수가 부족합니다'), _generic);
  });

  test('서버가 못 만들었다고 답하면 패롯을 돌려받았다고 한다', () {
    expect(ttsErrorText('[firebase_functions/aborted] Failed to generate TTS'),
        contains('쓴 패롯은 돌려받았어요'));
    // 답을 못 받은 것은 돌려받았는지 모른다.
    expect(
        ttsErrorText(
            '[firebase_functions/deadline-exceeded] DEADLINE_EXCEEDED'),
        _generic);
  });

  test('대괄호로 시작하지 않으면 말 중간의 대괄호로 자르지 않는다', () {
    expect(ttsErrorText(Exception('패롯이 부족합니다 [wallet] 확인')), _short);
  });
}
