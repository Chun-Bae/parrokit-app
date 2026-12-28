// 학습 캘린더의 단어 복습 수 글(정리 잡 반복 591).
//
// `wordReviewLabel`을 직접 보는 테스트가 없었다. '0이면 적지 않는다'의 `<= 0`을
// `< 0`으로 바꿔도 다 통과했다 - 그러면 복습을 안 한 달·날에도 '단어 복습 0개'가
// 붙는다.
//
// 실행: flutter test test/core/content/word_review_label_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_goal_text.dart';

void main() {
  test('0이면 적지 않고, 하나라도 있으면 개 단위로 적는다', () {
    expect(wordReviewLabel(0), isNull);
    expect(wordReviewLabel(-1), isNull);
    expect(wordReviewLabel(1), '단어 복습 1$wordReviewCountUnit');
    expect(wordReviewLabel(12), '단어 복습 12개');
  });
}
