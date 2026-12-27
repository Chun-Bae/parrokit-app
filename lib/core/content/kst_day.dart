// 한국 자정 기준 '하루' 열쇠(정리 잡 반복 323).
//
// 같은 두 줄이 XP 하루치(`parrot_xp_day`), 문장 활동 하루치
// (`sentence_activity_store`), 공유 한도 문서 id(`shared_sentence_repository`)에
// 따로 있었다. 공유 한도 id는 `firestore.rules`의 `shareDayKey()`가, 문장 도움
// 한도는 서버 `sentenceAssist.ts`의 `todayKst()`가 같은 글을 만든다 — 앞에 0을
// 붙이지 않는다('2026-1-5'). 한 곳만 0을 붙이거나 시차를 바꾸면 그 일만 날짜가
// 어긋나 규칙에 막히거나 하루치가 엉뚱한 날에 넘어간다.

/// 한국과 UTC의 시차. 9시간을 적는 곳은 여기 하나다.
const Duration kstOffset = Duration(hours: 9);

/// [now]의 한국 날짜를 'y-m-d'(앞 0 없음)로.
String kstDayKey(DateTime now) {
  final kst = now.toUtc().add(kstOffset);
  return '${kst.year}-${kst.month}-${kst.day}';
}

/// [a]가 [b]보다 늦은 날인지. 앞에 0이 없어 글자로 견주면 12월 9일이 10일보다
/// 늦은 날이 된다.
bool isLaterKstDay(String a, String b) {
  final left = a.split('-').map(int.tryParse).toList();
  final right = b.split('-').map(int.tryParse).toList();
  for (var i = 0; i < 3; i++) {
    final x = i < left.length ? left[i] ?? 0 : 0;
    final y = i < right.length ? right[i] ?? 0 : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// 한국 자정이 [localOffset](UTC와의 차이) 시간대에서는 하루의 몇 분째인지
/// (0~1439). 한국과 시차가 같으면 0이다.
///
/// 하루치 한도가 한국 자정에 돌아오므로, 다른 나라에서 '언제 돌아오는지'를
/// 그곳 시각으로 적을 때 쓴다(로스앤젤레스 겨울이면 420 = 아침 7시).
int kstMidnightAsLocalMinutes(Duration localOffset) =>
    (localOffset.inMinutes - kstOffset.inMinutes) % (24 * 60);

/// 커뮤니티 글·댓글에 적는 시각. '2026-12-26T10:00:00.000+09:00' 꼴이다.
///
/// 전에는 폰의 현지 시각을 시간대 없이 적었다. 목록은 이 글자 차례로 줄을
/// 서므로, 로스앤젤레스에서 방금 올린 글이 한국 글보다 17시간 아래로 갔다(손님
/// 눈 목록 32 '즈2', 12-26). 한국 시각으로 적으면 이미 올라간 글과도 차례가
/// 맞고, 끝의 '+09:00'은 먼저 나간 앱도 바르게 읽는다.
String kstStamp(DateTime at) {
  final kst = at.toUtc().add(kstOffset).toIso8601String();
  return '${kst.substring(0, kst.length - 1)}+09:00';
}

/// [kstStamp]를 읽어 이 폰의 시각으로 돌려준다. 시간대가 없는 옛 글은 한국
/// 시각으로 본다. 서버가 적은 것(끝에 Z)도 읽는다.
DateTime? parseKstStamp(String value) {
  final at = DateTime.tryParse(value);
  if (at == null || at.isUtc) return at?.toLocal();
  return DateTime.utc(at.year, at.month, at.day, at.hour, at.minute, at.second,
          at.millisecond, at.microsecond)
      .subtract(kstOffset)
      .toLocal();
}
