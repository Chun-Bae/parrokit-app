import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/content/sentence_assist.dart';

/// 자동 채우기가 실패했을 때 사람에게 적을 말(정리 잡 반복 108).
///
/// 전에는 이 갈래가 **다섯 곳에 손으로** 적혀 있었다 — 문장 고치기, 낱말
/// 고치기 둘(뜻·발음 / 예문), 낱말 미리보기 둘(뜻·발음 / 예문).
///
/// **왜 거리인가**: 5차 517이 바로 이 갈래의 결함이었다. 예문 한도와 뜻·발음
/// 한도는 **다른 축**인데 서버가 둘 다 `resource-exhausted`로 돌려준다. 어느
/// 쪽을 다 썼는지는 `SentenceAssistQuotaExceeded.examples`에만 있다. 다섯 곳이
/// 저마다 적으면 **한 곳만 그 칸을 안 보고 엉뚱한 한도를 알린다** — 실제로
/// 두 곳(뜻·발음 쪽)이 그 칸을 보지 않고 있었다.
///
/// 뜻·발음 부름은 `wantsExamples`가 false라 그 칸도 false로 온다
/// (`cloud_sentence_assist.dart`). 그래서 그 두 곳의 말은 지금도, 이 함수로
/// 바꾼 뒤에도 `assistQuotaExhaustedMessage`다 — **보이는 말은 바뀌지 않는다.**
///
/// [fallback]은 한도·막힘이 아닌 다른 실패에 적을 말이다. 화면마다 다르다
/// ('뜻을 채우지 못했어요', '예문을 받지 못했어요'…).
String assistErrorNote(Object error, {required String fallback}) {
  if (error is SentenceAssistQuotaExceeded) {
    // 다 쓴 쪽을 적는다(5차 517).
    return error.examples
        ? exampleQuotaExhaustedText
        : assistQuotaExhaustedMessage;
  }
  if (error is SentenceAssistUnavailable) {
    // 서버가 준 까닭을 그대로 적는다('로그인하면 쓸 수 있어요.' 등).
    return error.reason;
  }
  if (error is SentenceAssistTooLong) {
    return assistTooLongMessage(error.maxLength);
  }
  return fallback;
}

/// 글이 길어 자동으로 채울 수 없을 때.
String assistTooLongMessage(int maxLength) =>
    '$maxLength글자가 넘는 글은 자동으로 채울 수 없어요. 직접 적어 주세요.';
