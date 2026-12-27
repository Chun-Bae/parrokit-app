import 'package:parrokit/core/content/spaced_review_book.dart';

import 'my_word_store.dart';

/// 복습하고 고르는 답. SM-2의 네 칸 중 '어려움'은 빼고 셋만 쓴다.
enum ReviewRating {
  /// 못 떠올렸다. 오늘 다시 보고, 쉬움 계수를 내린다.
  again,

  /// 떠올렸다. 보통 간격으로 민다.
  known,

  /// 바로 떠올랐다. 더 멀리 민다.
  easy,
}

/// 복습에서 뺀 것을 적는 말. 목록 줄, 상세, 모아 보는 칩이 같이 쓴다.
const String reviewRestingLabel = '복습 안 함';

/// 자꾸 틀리는 단어를 모아 보는 말([WordReview.isMissed]). 단어 탭의 칩, 게임
/// 설정, 시험지의 조건이 같이 쓴다.
const String wordMissedLabel = '틀린 단어';

/// 단어 하나의 복습 상태.
class WordReview {
  const WordReview({
    this.step = 0,
    this.dueAt,
    this.lastReviewedAt,
    this.ease,
    this.intervalDays,
    this.againCount = 0,
    this.knownCount = 0,
    this.easyCount = 0,
    this.gamePlays = const {},
    this.resting = false,
    this.restChangedAt,
    this.rightsSinceMiss,
  });

  /// 몇 번 연달아 맞췄는지. 0이면 새 단어거나 "다시"를 누른 단어.
  /// 화면의 복습 단계 점이 이 값을 쓴다.
  final int step;

  /// 이 시각이 지나면 오늘 다시 볼 단어다. 없으면 바로 볼 단어(새 단어).
  final DateTime? dueAt;
  final DateTime? lastReviewedAt;

  /// 이 단어가 얼마나 쉬운지(SM-2의 ease factor). 클수록 간격이 빨리 벌어진다.
  /// 예전 기록에는 없어서 null이면 [WordReviewStore.defaultEase]로 본다(5차).
  final double? ease;

  /// 지금 간격(일). 예전 기록에는 없어서 null이면 [step]으로 환산한다.
  final int? intervalDays;

  /// '다시'·'알아요'·'쉬워요'를 누른 횟수(2026-12-09, 사용자 요청). 단어
  /// 상세가 보여 준다. 이 칸이 생기기 전에 누른 것은 남아 있지 않아 0부터
  /// 센다.
  final int againCount;
  final int knownCount;
  final int easyCount;

  /// 단어 게임에서 이 단어를 푼 횟수, 게임별로(2026-12-10, 사용자 요청).
  /// 키는 게임의 이름(`WordGame.name`)이다. 한 번도 안 푼 게임은 없다.
  /// 단어 상세가 보여 준다.
  final Map<String, int> gamePlays;

  /// 오늘 복습에 안 나오게 뺐는지(손님 눈 목록 46 '무3', 12-27). 다 외운 단어를
  /// 그만 보려면 지우는 수밖에 없었다. 기한과 단계는 그대로 두어, 다시 넣으면
  /// 하던 데서 잇는다.
  final bool resting;

  /// [resting]을 마지막으로 바꾼 때. 두 기기의 기록을 합칠 때 나중 것을 따른다.
  final DateTime? restChangedAt;

  /// [now]에 다시 볼 것인지. 기한이 없으면(처음 보는 것) 바로 볼 것이다.
  static bool isDue(WordReview? review, DateTime now) {
    if (review?.resting ?? false) return false;
    final due = review?.dueAt;
    return due == null || !due.isAfter(now);
  }

  /// [game]에서 이 단어를 푼 횟수.
  int gamePlayCount(String game) => gamePlays[game] ?? 0;

  /// [gamePlays]에서 게임에서 틀린 횟수를 적는 이름. 푼 횟수와 한 칸에 두어 두
  /// 기기의 기록을 합칠 때도 함께 모인다.
  static const String gameMissKey = 'missed';

  /// 게임에서 틀린 횟수. 전에는 게임에서 틀린 것이 아무 데도 남지 않았다(손님 눈
  /// 목록 46 '수3', 12-27).
  int get gameMissCount => gamePlays[gameMissKey] ?? 0;

  /// 복습에서 '다시'를 고르거나 게임에서 틀린 횟수.
  int get missCount => againCount + gameMissCount;

  /// 마지막으로 틀린 뒤 복습과 게임에서 맞힌 횟수. 게임에서 맞히거나 틀린 적이
  /// 없으면 null이고 [step]과 같다.
  final int? rightsSinceMiss;

  /// 틀린 뒤 이만큼 맞히면 이제 아는 것으로 보고 [isMissed]에서 빠진다.
  static const int rightsToRecover = 3;

  /// 틀렸고 아직 다시 익히지 못한 것인지.
  bool get isMissed =>
      missCount > 0 && (rightsSinceMiss ?? step) < rightsToRecover;

  double get easeOrDefault => ease ?? WordReviewStore.defaultEase;

  /// 지금 간격. 예전 기록(step만 있는 것)도 쓰던 간격 그대로 이어받는다.
  int get intervalOrFromStep =>
      intervalDays ?? WordReviewStore.intervalForStep(step);
}

/// "오늘 다시 볼 단어"를 정한다. 기기에만 둔다(복습 기록은 계정 간 옮길 필요가
/// 작고, 서버에 매번 쓰지 않으려고).
///
/// 간격은 SM-2로 정한다(5차, 사용자 요청). 전에는 1·3·7·14·30일 고정이라
/// 쉬운 단어도 30일에서 멈췄고, 자꾸 틀리는 단어도 남들과 같은 속도로 벌어졌다.
/// 이제 단어마다 '쉬움 계수(ease)'를 들고 다니며 간격을 곱해 간다.
class WordReviewStore {
  WordReviewStore._();

  /// 예전 기록을 읽을 때와 화면의 복습 단계 점에 쓰는 간격 표.
  static const intervals = [1, 3, 7, 14, 30];

  /// SM-2 기본 쉬움 계수. 맞출 때마다 간격이 대략 이 배로 늘어난다.
  static const double defaultEase = 2.5;

  /// 계수가 이보다 내려가지는 않는다(SM-2와 같다). 너무 자주 나오는 것을 막는다.
  static const double minEase = 1.3;

  /// 처음 맞췄을 때와 두 번째 맞췄을 때의 간격(일). 그 뒤부터 곱해 간다.
  static const int firstInterval = 1;
  static const int secondInterval = 3;

  /// 처음 보는 단어에 '쉬워요'를 고르면 바로 이만큼 뛴다. 1일에 1.3을 곱하면
  /// 반올림해서 또 1일이라, '알아요'와 다른 점이 없었다(Anki도 이 칸을 따로 둔다).
  static const int easyFirstInterval = 4;

  /// 간격이 아무리 벌어져도 이 날을 넘지 않는다. 1년쯤에서 멈춘다.
  static const int maxInterval = 365;

  /// 예전 기록(step만 있는 것)이 쓰던 간격.
  static int intervalForStep(int step) =>
      step <= 0 ? 0 : intervals[(step - 1).clamp(0, intervals.length - 1)];

  /// 답에 따라 바뀐 쉬움 계수. SM-2의 식을 셋으로 줄여 쓴다.
  static double nextEase(double ease, ReviewRating rating) {
    final next = switch (rating) {
      ReviewRating.again => ease - 0.2,
      ReviewRating.known => ease,
      ReviewRating.easy => ease + 0.15,
    };
    return next.clamp(minEase, 3.5);
  }

  /// 답에 따라 바뀐 간격(일). '다시'는 0(오늘 다시 본다).
  static int nextInterval({
    required int interval,
    required int step,
    required double ease,
    required ReviewRating rating,
  }) {
    if (rating == ReviewRating.again) return 0;
    if (rating == ReviewRating.easy && step == 0) return easyFirstInterval;
    final base = switch (step) {
      0 => firstInterval,
      1 => secondInterval,
      _ => (interval * ease).round(),
    };
    // 바로 떠오른 단어는 한 번 더 밀어 준다(SM-2의 easy bonus).
    final withBonus = rating == ReviewRating.easy ? (base * 1.3).round() : base;
    return withBonus.clamp(1, maxInterval);
  }

  /// 이 저장소 키의 앞머리(정리 잡 반복 127).
  ///
  /// `progress_transfer.dart`가 **백업에 담을 목록**에 같은 글을 손으로 적어
  /// 둔다. 앞머리를 열어 두면 **그 목록과 테스트로 묶을 수 있다** — 판을
  /// 올렸는데(`v1` → `v2`) 목록을 안 고치면 **이 기록만 백업·이어받기에서
  /// 조용히 빠진다**(5차 566이 그 꼴이었다).
  static const String keyPrefix = 'parrokit.word_reviews.v1.';

  /// 기록 읽기·쓰기는 문장 복습과 함께 쓰는 [SpacedReviewBook]이 맡는다
  /// (2026-12-02, "문장도 단어처럼 복습"). 키와 알림은 전과 같다.
  static final SpacedReviewBook book =
      SpacedReviewBook(keyPrefix: keyPrefix, revision: MyWordStore.revision);

  static Future<Map<String, WordReview>> loadAll(String accountId) =>
      book.loadAll(accountId);

  /// [now] 기준으로 복습할 단어. 기한이 지난 것부터, 새 단어는 뒤에.
  static List<MyWord> dueWords(
    List<MyWord> words,
    Map<String, WordReview> reviews,
    DateTime now,
  ) =>
      SpacedReviewBook.dueOf(words, (w) => w.id, reviews, now);

  /// [at]에서 [days]일 뒤 그날 0시(기기 시간). 예전엔 정확히 n일 뒤 같은
  /// 시각이라, 밤 11시에 '알아요'를 누른 단어는 다음 날 밤 11시가 돼야 다시
  /// 나왔다(5차). 단어 앱처럼 그날이 되면 아침부터 나온다.
  static DateTime dueDayAfter(DateTime at, int days) =>
      DateTime(at.year, at.month, at.day + days);

  /// 지금 이 답을 고르면 며칠 뒤에 다시 나오는지. 화면이 버튼에 적는다(5차).
  static int previewInterval(WordReview? review, ReviewRating rating) {
    final current = review ?? const WordReview();
    return nextInterval(
      interval: current.intervalOrFromStep,
      step: current.step,
      ease: nextEase(current.easeOrDefault, rating),
      rating: rating,
    );
  }

  /// 며칠 뒤인지 적는 말. 0이면 오늘, 1이면 내일.
  static String intervalLabel(int days) => switch (days) {
        <= 0 => '오늘',
        1 => '내일',
        _ => '$days일 뒤',
      };

  /// 목록에서 "언제 다시 보는지" 적는 말.
  ///
  /// 전에는 '오늘'만 적혀 있어 무엇의 오늘인지 알 수 없었다(추가한 날? 복습일?).
  /// 위의 배너('오늘 다시 볼 단어 N개')와 같은 결로 적는다(5차).
  static String nextSeenLabel(DateTime? dueAt, DateTime now) =>
      '${dueLabel(dueAt, now)} 다시';

  /// 단어 목록 줄에 적는 짧은 기한(2026-12-09, 사용자 요청). 'N일 뒤 다시'
  /// 대신 오늘이거나 지났으면 'D-day', 아니면 'D-N'.
  static String dDayLabel(DateTime? dueAt, DateTime now,
      {bool resting = false}) {
    if (resting) return reviewRestingLabel;
    if (dueAt == null) return 'D-day';
    final days = DateTime(dueAt.year, dueAt.month, dueAt.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    return days <= 0 ? 'D-day' : 'D-$days';
  }

  /// 기한까지 며칠 남았는지 적는 말. 지났거나 오늘이면 '오늘'.
  static String dueLabel(DateTime? dueAt, DateTime now) {
    if (dueAt == null) return '오늘';
    final days = DateTime(dueAt.year, dueAt.month, dueAt.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    return intervalLabel(days);
  }

  /// 복습 결과를 남긴다. 간격과 쉬움 계수를 함께 갱신한다.
  ///
  /// [notify]가 false면 [MyWordStore.revision]을 올리지 않는다. 복습 창은 꺼
  /// 두고 쓰고, 창을 닫을 때 [notifyChanged]를 한 번 부른다(2026-12-14).
  static Future<WordReview> record(
    String accountId,
    String wordId, {
    required ReviewRating rating,
    DateTime? now,
    bool notify = true,
    void Function(WordReview? before)? onBefore,
  }) =>
      book.record(accountId, wordId,
          rating: rating, now: now, notify: notify, onBefore: onBefore);

  /// 아직 기한이 안 된 단어를 오늘 복습할 것으로 당긴다. 단어 게임에서 틀린
  /// 단어에 쓴다(2026-12-10, 사용자 결정). 기한만 바꾸고 등급은 그대로다.
  /// 바꾼 것이 있으면 true.
  ///
  /// [notify]가 false면 [MyWordStore.revision]을 올리지 않는다(아래
  /// [notifyChanged] 참고).
  static Future<bool> bringForward(
    String accountId,
    String wordId, {
    DateTime? now,
    bool notify = true,
  }) =>
      book.bringForward(accountId, wordId, now: now, notify: notify);

  /// 단어 게임 [game]에서 이 단어를 한 번 푼 것으로 센다(2026-12-10, 사용자
  /// 요청). 복습 기한·등급은 건드리지 않는다.
  /// 썼으면 true.
  static Future<bool> countGamePlay(
    String accountId,
    String wordId, {
    required String game,
    bool right = true,
    bool notify = true,
  }) =>
      book.countGamePlay(accountId, wordId,
          game: game, right: right, notify: notify);

  /// 단어 게임에서 이 단어를 틀린 것으로 센다. 썼으면 true.
  static Future<bool> countGameMiss(String accountId, String wordId,
          {bool notify = true}) =>
      book.countGameMiss(accountId, wordId, notify: notify);

  /// 알림 없이(`notify: false`) 쓴 것을 한 번에 알린다(2026-12-12).
  ///
  /// [MyWordStore.revision]이 오르면 단어 탭과 홈이 단어와 기록을 전부 다시
  /// 읽는다 - 로그인 계정은 서버에서 단어 전체를 다시 받는다. 단어 게임은 답
  /// 하나마다 한두 번씩 써서, 열 문제짜리 한 판에 알림이 열 번에서 스무 번
  /// 갔다. 게임은 알림을 꺼 두고 쓰고, 판을 닫을 때 이것을 한 번 부른다.
  static void notifyChanged() => book.notifyChanged();
}
