// 하루 한 번 주는 성취 XP 기록이 깨져 있을 때(반복 754).
//
// 커버리지(반복 743)에서 `ParrotXpDay._read`의 '읽다 넘어지면 빈 기록' 갈래가
// 안 돌았다. 적어 둔 글이 깨졌거나 꼴이 다르면 오늘 기록이 없는 것으로 보고
// 새로 적는다. 넘어진 채 두면 그 계정은 하루 첫 성취 XP를 영영 못 받는다
// (`claim`이 늘 false).
//
// 실행: flutter test test/core/content/parrot_xp_day_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 8, 12);

  test('적어 둔 글이 깨졌으면 새로 적고 오늘 첫 성취를 준다', () async {
    SharedPreferences.setMockInitialValues(
        {ParrotXpDay.key('tester'): '{broken'});

    expect(await markFirstPracticeToday('tester', now: now), isTrue);
    expect(await markFirstPracticeToday('tester', now: now), isFalse,
        reason: '고쳐 적었으니 두 번째는 안 준다');
  });

  test('적어 둔 것이 표가 아니어도 새로 적는다', () async {
    SharedPreferences.setMockInitialValues(
        {ParrotXpDay.key('tester'): '[1, 2]'});

    expect(await markDailyGoalToday('tester', now: now), isTrue);
  });

  // 전에는 홈에만 있어서 보관함에서 목표를 채운 사람은 못 받았다(12-26).
  test('오늘 목표를 채운 그때 한 번만 준다', () async {
    SharedPreferences.setMockInitialValues({});
    final gains = <int>[];
    for (var i = 0; i < 7; i++) {
      final data = await PracticeCalendar.recordOne('me', now: now);
      gains.add(await grantDailyGoalXp('me', data, now: now));
    }
    expect(gains, [0, 0, 0, 0, dailyGoalXp, 0, 0]);
    expect(await loadParrotXp('me'), dailyGoalXp);

    final next = now.add(const Duration(days: 1));
    for (var i = 0; i < 5; i++) {
      final data = await PracticeCalendar.recordOne('me', now: next);
      gains.add(await grantDailyGoalXp('me', data, now: next));
    }
    expect(gains.last, dailyGoalXp, reason: '다음 날에는 또 준다');
  });

  test('계정마다 따로 센다', () async {
    SharedPreferences.setMockInitialValues({});

    expect(await markFirstWordsToday('a', now: now), isTrue);
    expect(await markFirstWordsToday('b', now: now), isTrue);
    expect(await markFirstWordsToday('a', now: now), isFalse);
  });
}
