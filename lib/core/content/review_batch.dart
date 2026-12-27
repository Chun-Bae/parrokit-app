/// 오늘 복습을 한 판씩 끊는 규칙. 문장 복습과 단어 복습이 같이 쓴다.
///
/// 전에는 오늘 볼 것을 통째로 한 판에 담아서, 단어 500개를 불러온 사람은 514장이
/// 한 판으로 나왔다(사용자 요청 2026-12-25). 이제 한 판은 20장이고, 끝나면 다음
/// 판을 더 할 수 있다. 앞에서부터 끊으므로 기한이 지난 것이 먼저, 새 것이 뒤다
/// (`SpacedReviewBook.dueOf`의 차례).
library;

/// 한 판에 보는 장 수.
const int reviewBatchSize = 20;

/// 이만큼까지는 넘쳐도 끊지 않는다. 21장을 20장과 1장으로 나누지 않으려는 것이다.
const int reviewBatchSlack = 5;

/// 남은 것이 [left]장일 때 다음 한 판의 장 수.
int nextReviewBatch(int left) =>
    left <= reviewBatchSize + reviewBatchSlack ? left : reviewBatchSize;

/// [all]의 앞을 한 판으로 떼고, 남은 것을 함께 돌려준다.
({List<T> batch, List<T> rest}) splitReviewBatch<T>(List<T> all) {
  final count = nextReviewBatch(all.length);
  return (batch: all.take(count).toList(), rest: all.skip(count).toList());
}
