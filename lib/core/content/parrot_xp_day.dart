// 하루에 한 번만 주는 성취 XP를 적어 두는 곳(5차 566, 사용자 요청).
//
// XP는 반복이 아니라 **한 번만 생기는 일**에 붙는다. 같은 일로 두 번
// 받지 않으려면 오늘 무엇을 이미 줬는지 적어 둬야 한다. 날이 바뀌면
// 적어 둔 것은 없는 것으로 본다.

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'practice_calendar.dart';
import 'speaking_xp.dart';
import 'package:parrokit/core/content/kst_day.dart';

/// 하루 첫 따라 말하기.
///
/// 첫 레벨업이 그날 안에 일어나야 한다. 이것(2) + 목표 달성(6) + 문장
/// 한 단계(2)면 Lv.1을 넘는 10 XP가 된다.
const int firstPracticeXp = 2;

/// 하루 목표를 채웠을 때. 하루에 가장 큰 한 덩이다.
const int dailyGoalXp = 6;

/// 하루 첫 단어 복습 묶음(10개).
const int firstWordsXp = 3;

/// 몇 개를 풀면 한 묶음으로 보는지.
const int wordReviewXpCount = 10;

/// 방금 답한 것까지 치면 오늘 한 묶음을 끝낸 것인지(12-26).
///
/// 오늘 답한 수([answeredToday])가 열 개를 넘었거나, 이 창에 나온 오늘 것
/// [dueInWindow]개를 다 풀었으면(열 개가 안 되는 날) 끝낸 것이다. 전에는 **한
/// 창에서** 답한 수만 세어서, 몇 개씩 풀고 닫는 사람은 하루에 서른 개를 풀어도
/// 못 받았다.
bool finishesWordBatch({
  required int answeredToday,
  required int answeredInWindow,
  required int dueInWindow,
}) =>
    answeredToday >= wordReviewXpCount || answeredInWindow >= dueInWindow;

// 단어로 하는 일에 주는 XP(사용자 요청 2026-12-28: "단어 게임할 때마다 경험치좀
// 오르게 하자 … 복습할때도 알아요 눌러도 … 단어에 예문 채울때도").
//
// 전에는 XP가 하루에 한 번 생기는 일에만 붙어, 게임을 몇 판을 해도 막대가 그대로
// 였다. 셋을 합쳐 하루에 받는 수를 [wordActivityDailyXp]로 묶는다 - 복습할 단어가
// 수백 개인 사람이 '알아요'만 눌러 레벨을 올리지 못하게.

/// 단어 게임 한 판을 끝까지 했을 때.
const int wordGameXp = 2;

/// 단어 복습에서 '알아요'·'쉬워요'로 답했을 때('다시'는 없다).
const int wordReviewAnswerXp = 1;

/// 단어에 예문을 채웠을 때(예문 생성 한 번).
const int wordExampleFillXp = 1;

/// 위 셋을 합쳐 하루에 받는 가장 많은 XP.
const int wordActivityDailyXp = 20;

/// 받은 XP를 적는 말.
String xpEarnedText(int gain) => '경험치 +$gain';

/// 하루를 가르는 열쇠. 한국 자정 기준으로 앱의 다른 하루치와 같다.
String parrotXpDay(DateTime now) => kstDayKey(now);

/// 오늘 이미 준 성취들.
class ParrotXpDay {
  ParrotXpDay._();

  static String key(String accountId) => 'parrokit.parrot.xp_day.v1.$accountId';

  static Future<Map<String, dynamic>> _read(
      SharedPreferences prefs, String accountId, DateTime now) async {
    try {
      final raw = prefs.getString(key(accountId));
      if (raw == null) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      // 날이 바뀌었으면 어제 적어 둔 것은 없는 것으로 본다.
      if (decoded['day'] != parrotXpDay(now)) return {};
      return decoded;
    } catch (_) {
      return {};
    }
  }

  /// [what]을 오늘 처음 한 것이면 적어 두고 true를 돌려준다.
  ///
  /// 이미 적혀 있으면 false다. 못 적으면 false로 둔다 - 못 적은 채
  /// true를 주면 앱을 다시 켤 때마다 같은 XP를 또 받는다.
  static Future<bool> claim(
    String accountId,
    String what, {
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = await _read(prefs, accountId, at);
      if (today[what] == true) return false;
      final next = {...today, 'day': parrotXpDay(at), what: true};
      return prefs.setString(key(accountId), jsonEncode(next));
    } catch (_) {
      return false;
    }
  }

  /// 하루 [cap]까지인 몫 [what]에서 [want]만큼 받는다. 실제로 받은 수를 적어 두고
  /// 돌려준다(몫이 모자라면 남은 만큼, 다 썼거나 못 적으면 0).
  static Future<int> take(
    String accountId,
    String what, {
    required int want,
    required int cap,
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = await _read(prefs, accountId, at);
      final used = (today[what] as num?)?.toInt() ?? 0;
      final got = math.min(want, cap - used);
      if (got <= 0) return 0;
      final next = {...today, 'day': parrotXpDay(at), what: used + got};
      return await prefs.setString(key(accountId), jsonEncode(next)) ? got : 0;
    } catch (_) {
      return 0;
    }
  }
}

/// 단어로 하는 일의 XP를 준다. 오늘 남은 몫 안에서 실제로 준 수([gain])와, 그것으로
/// 레벨이 올랐으면 오른 레벨을 돌려준다. 몫을 다 썼으면 0이다.
Future<({int gain, int? level})> grantWordActivityXp(
  String accountId,
  int want, {
  DateTime? now,
}) async {
  final gain = await ParrotXpDay.take(accountId, 'wordXp',
      want: want, cap: wordActivityDailyXp, now: now);
  if (gain <= 0) return (gain: 0, level: null);
  final total = await grantParrotXp(accountId, gain);
  return (
    gain: gain,
    level: total == null ? null : levelReached(total: total, gain: gain),
  );
}

/// 하루 첫 따라 말하기면 적어 두고 true. 두 번째부터는 false다.
Future<bool> markFirstPracticeToday(String accountId, {DateTime? now}) =>
    ParrotXpDay.claim(accountId, 'firstPractice', now: now);

/// 오늘 하루 목표를 처음 채운 것이면 적어 두고 true.
Future<bool> markDailyGoalToday(String accountId, {DateTime? now}) =>
    ParrotXpDay.claim(accountId, 'goal', now: now);

/// 오늘 단어 복습 묶음을 처음 끝낸 것이면 적어 두고 true.
Future<bool> markFirstWordsToday(String accountId, {DateTime? now}) =>
    ParrotXpDay.claim(accountId, 'words', now: now);

/// [data](방금 따라 말한 것까지 센 기록)로 오늘 목표를 처음 채웠으면 성취 XP를
/// 주고, 준 수를 돌려준다. 아니면 0.
///
/// 따라 말하는 자리(홈·보관함 문장 창)가 같이 쓴다. 전에는 홈에만 있어서,
/// 보관함에서 목표를 채운 사람은 도움말이 말하는 '하루 목표 달성' XP를 못
/// 받았다(12-26).
Future<int> grantDailyGoalXp(String accountId, PracticeCalendarData data,
    {DateTime? now}) async {
  final at = now ?? DateTime.now();
  final today = data.counts[PracticeCalendar.dateKey(at)] ?? 0;
  if (today < data.dailyGoal) return 0;
  if (!await markDailyGoalToday(accountId, now: at)) return 0;
  await grantParrotXp(accountId, dailyGoalXp);
  return dailyGoalXp;
}

/// 오늘 목표를 채웠다는 말.
const String dailyGoalDoneText = '오늘 목표를 채웠어요';

/// 성취 XP를 더한다. 쌓인 값을 돌려주고, 저장에 실패하면 null.
Future<int?> grantParrotXp(String accountId, int gain) =>
    addParrotXp(accountId, gain);
