// 홈 '학습 캘린더'에 적는 곳(5차).
//
// 전에는 홈 무대 화면이 혼자 들고 있어, 보관함 문장 창에서 따라 말하면
// 캘린더에 안 쌓였다. 바로 위 '내 문장 기록'과 어긋나 보였다.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('아무것도 안 했으면 비어 있다', () async {
    final data = await PracticeCalendar.load('me');

    expect(data.counts, isEmpty);
    expect(data.total, 0);
    expect(data.dailyGoal, PracticeCalendar.defaultDailyGoal);
  });

  test('한 문장을 따라 말하면 그날 자리에 쌓인다', () async {
    final day = DateTime(2026, 11, 16);

    final after = await PracticeCalendar.recordOne('me', now: day);

    expect(after.counts[PracticeCalendar.dateKey(day)], 1);
    expect(after.total, 1);
    // 그날의 목표도 함께 적어 둔다(나중에 목표를 바꿔도 지난 날은 그대로).
    expect(after.goals[PracticeCalendar.dateKey(day)],
        PracticeCalendar.defaultDailyGoal);
  });

  test('어느 화면에서 했든 같은 자리에 쌓인다', () async {
    final day = DateTime(2026, 11, 16);

    await PracticeCalendar.recordOne('me', now: day); // 홈 무대
    await PracticeCalendar.recordOne('me', now: day); // 보관함 문장 창
    final data = await PracticeCalendar.load('me');

    expect(data.counts[PracticeCalendar.dateKey(day)], 2);
    expect(data.total, 2);
  });

  test('계정마다 따로 센다', () async {
    final day = DateTime(2026, 11, 16);

    await PracticeCalendar.recordOne('나', now: day);
    final other = await PracticeCalendar.load('남');

    expect(other.counts, isEmpty);
    expect(other.total, 0);
  });

  test('목표를 바꾼 뒤에도 지난 날은 그때 목표로 본다', () async {
    SharedPreferences.setMockInitialValues({
      PracticeCalendar.goalKey('me'): 3,
    });
    final yesterday = DateTime(2026, 11, 15);
    await PracticeCalendar.recordOne('me', now: yesterday);

    SharedPreferences.setMockInitialValues({
      PracticeCalendar.goalKey('me'): 10,
      PracticeCalendar.goalsKey('me'):
          jsonEncode({PracticeCalendar.dateKey(yesterday): 3}),
    });
    final today = DateTime(2026, 11, 16);
    final after = await PracticeCalendar.recordOne('me', now: today);

    expect(after.goals[PracticeCalendar.dateKey(yesterday)], 3);
    expect(after.goals[PracticeCalendar.dateKey(today)], 10);
  });

  test('예전 기록을 그대로 읽는다', () async {
    // 저장 자리와 모양을 바꾸지 않았다.
    SharedPreferences.setMockInitialValues({
      PracticeCalendar.historyKey('me'): jsonEncode({'2026-11-01': 4}),
      PracticeCalendar.totalKey('me'): 4,
    });

    final data = await PracticeCalendar.load('me');

    expect(data.counts['2026-11-01'], 4);
    expect(data.total, 4);
  });

  test('깨진 기록은 버리고 다시 쌓는다', () async {
    SharedPreferences.setMockInitialValues({
      PracticeCalendar.historyKey('me'): '깨진 글',
    });

    final data = await PracticeCalendar.load('me');

    expect(data.counts, isEmpty);
  });

  // 하루 수는 1~99999, 그날 목표는 1~100으로 읽는다. 넘친 것을 버리면 그날
  // 기록이 통째로 사라진다.
  test('범위를 넘는 기록은 끝값으로 읽고, 모자라면 버린다', () async {
    SharedPreferences.setMockInitialValues({
      PracticeCalendar.historyKey('me'):
          jsonEncode({'a': 99999, 'b': 100000, 'c': 1, 'd': 0}),
      PracticeCalendar.goalsKey('me'): jsonEncode({'a': 100, 'b': 101}),
      PracticeCalendar.wordHistoryKey('me'): jsonEncode({'a': 1001}),
    });

    final data = await PracticeCalendar.load('me');

    expect(data.counts, {'a': 99999, 'b': 99999, 'c': 1});
    expect(data.goals, {'a': 100, 'b': 100});
    expect(data.wordCounts, {'a': 1001});
  });

  // 천을 넘으면 버리던 때에는 1,001번째에 오늘 횟수가 0이 되고 1부터 다시
  // 셌다(손님 눈 목록 32 '스2', 12-26).
  test('하루에 천 번을 넘게 해도 오늘 횟수가 이어진다', () async {
    final now = DateTime(2026, 12, 26, 15);
    SharedPreferences.setMockInitialValues({
      PracticeCalendar.historyKey('me'): jsonEncode({'2026-12-26': 1000}),
      PracticeCalendar.wordHistoryKey('me'): jsonEncode({'2026-12-26': 1000}),
    });
    await PracticeCalendar.recordOne('me', now: now);
    await PracticeCalendar.recordOne('me', now: now);
    await PracticeCalendar.recordWordReview('me', now: now);
    await PracticeCalendar.recordWordReview('me', now: now);

    final data = await PracticeCalendar.load('me');
    expect(data.counts, {'2026-12-26': 1002});
    expect(data.wordCounts, {'2026-12-26': 1002});
  });

  group('홈 목표와 같은 자리를 본다(5차 351)', () {
    test('홈이 적은 하루 목표를 그대로 읽는다', () async {
      // 홈의 '목표 바꾸기'가 적는 자리.
      SharedPreferences.setMockInitialValues({
        'parrokit.practice.daily_goal.v1.me': 3,
      });

      final data = await PracticeCalendar.load('me');
      expect(data.dailyGoal, 3);
    });

    test('그날 목표도 사용자가 정한 값으로 적힌다', () async {
      SharedPreferences.setMockInitialValues({
        'parrokit.practice.daily_goal.v1.me': 3,
      });

      final after =
          await PracticeCalendar.recordOne('me', now: DateTime(2026, 11, 17));
      expect(after.goals['2026-11-17'], 3, reason: '전에는 늘 기본값 5로 적혔다');
    });

    test('기록하면 revision이 올라 화면이 다시 읽는다', () async {
      SharedPreferences.setMockInitialValues({});
      final before = PracticeCalendar.revision.value;

      await PracticeCalendar.recordOne('me', now: DateTime(2026, 11, 17));

      expect(PracticeCalendar.revision.value, before + 1);
    });
  });

  test('홈도 같은 곳에서 읽는다', () {
    final code = File(
            'lib/features/home/dashboard/presentation/character_dashboard_screen.dart')
        .readAsStringSync();
    expect(code, contains('PracticeCalendar.load(accountId)'));
    expect(code, contains('PracticeCalendar.revision.addListener'));
    // 홈이 따로 해독하던 코드는 없앴다.
    expect(code.contains("jsonDecode(rawHistory)"), isFalse);
  });

  group('목표 바꾸기도 한 곳에서(5차 352)', () {
    test('바꾼 목표를 홈이 읽는 자리에 적고 오늘 목표도 바꾼다', () async {
      SharedPreferences.setMockInitialValues({});

      final data = await PracticeCalendar.setDailyGoal('me', 3,
          now: DateTime(2026, 11, 17));
      expect(data.dailyGoal, 3);
      expect(data.goals['2026-11-17'], 3);

      final reloaded = await PracticeCalendar.load('me');
      expect(reloaded.dailyGoal, 3);
      expect(reloaded.goals['2026-11-17'], 3);
    });

    test('1~100 밖은 그 안으로 맞춘다', () async {
      SharedPreferences.setMockInitialValues({});
      expect((await PracticeCalendar.setDailyGoal('me', 0)).dailyGoal, 1);
      expect((await PracticeCalendar.setDailyGoal('me', 999)).dailyGoal, 100);
    });

    test('목표를 바꿔도 revision이 올라 화면이 다시 읽는다', () async {
      SharedPreferences.setMockInitialValues({});
      final before = PracticeCalendar.revision.value;
      await PracticeCalendar.setDailyGoal('me', 4);
      expect(PracticeCalendar.revision.value, before + 1);
    });

    test('연습 기록 키를 화면이 따로 들고 있지 않다', () {
      final code = File(
              'lib/features/home/dashboard/presentation/character_dashboard_screen.dart')
          .readAsStringSync();
      expect(code.contains("'parrokit.practice."), isFalse,
          reason: '키는 practice_calendar.dart 한 곳에만 둔다(5차 351의 어긋남)');
      expect(code, contains('PracticeCalendar.setDailyGoal('));
    });
  });

  group('XP 자리에 double이 들어 있을 때(5차 453)', () {
    // 예전 누적 문장 수를 읽으려고 XP 키를 getInt로 읽었는데, XP는 지금
    // double로 적힌다. 그래서 load가 타입 오류로 넘어졌고, recordOne도
    // 함께 넘어져 따라 말하기를 해도 캘린더가 늘 '학습 0일'이었다.
    setUp(() => SharedPreferences.setMockInitialValues({
          'parrokit.speaking.xp.v1.me': 7.4,
        }));

    test('읽다가 넘어지지 않는다', () async {
      final data = await PracticeCalendar.load('me');

      expect(data.total, 7, reason: 'double은 잘라서 읽는다');
      expect(data.dailyGoal, PracticeCalendar.defaultDailyGoal);
    });

    test('따라 말하기가 그날 자리에 쌓인다', () async {
      final day = DateTime(2026, 11, 17);

      final after = await PracticeCalendar.recordOne('me', now: day);

      expect(after.counts[PracticeCalendar.dateKey(day)], 1);
      expect(after.total, 8);

      // 다시 읽어도 남아 있다(저장까지 갔다).
      final reloaded = await PracticeCalendar.load('me');
      expect(reloaded.counts[PracticeCalendar.dateKey(day)], 1);
    });

    test('목표 자리에 double이 있어도 기본값으로 버틴다', () async {
      SharedPreferences.setMockInitialValues({
        'parrokit.practice.daily_goal.v1.me': 5.0,
      });

      final data = await PracticeCalendar.load('me');

      expect(data.dailyGoal, PracticeCalendar.defaultDailyGoal);
    });
  });

  // 단어 복습도 캘린더에 쌓는다(사용자 요청). 따라 말하기와 섞지 않는다 —
  // 하루 목표는 따라 말한 수로 재는데, 단어까지 넣으면 단어만 넘겨도
  // '목표 완료'가 되어 버린다.
  group('단어 복습', () {
    test('복습하면 그날 자리에 쌓인다', () async {
      final day = DateTime(2026, 11, 21);

      final after = await PracticeCalendar.recordWordReview('me', now: day);

      expect(after.wordCounts[PracticeCalendar.dateKey(day)], 1);
      // 다시 읽어도 남아 있다.
      final reloaded = await PracticeCalendar.load('me');
      expect(reloaded.wordCounts[PracticeCalendar.dateKey(day)], 1);
    });

    test('따라 말한 수와 목표는 건드리지 않는다', () async {
      final day = DateTime(2026, 11, 21);

      await PracticeCalendar.recordWordReview('me', now: day);
      await PracticeCalendar.recordWordReview('me', now: day);
      await PracticeCalendar.recordWordReview('me', now: day);

      final data = await PracticeCalendar.load('me');
      expect(data.wordCounts[PracticeCalendar.dateKey(day)], 3);
      expect(data.counts[PracticeCalendar.dateKey(day)], isNull);
      expect(data.total, 0);
    });

    test('따라 말하기를 더해도 단어 수는 남는다', () async {
      final day = DateTime(2026, 11, 21);

      await PracticeCalendar.recordWordReview('me', now: day);
      final after = await PracticeCalendar.recordOne('me', now: day);

      expect(after.counts[PracticeCalendar.dateKey(day)], 1);
      expect(after.wordCounts[PracticeCalendar.dateKey(day)], 1);
    });

    test('목표를 바꿔도 단어 수는 남는다', () async {
      final day = DateTime(2026, 11, 21);

      await PracticeCalendar.recordWordReview('me', now: day);
      final after = await PracticeCalendar.setDailyGoal('me', 9, now: day);

      expect(after.wordCounts[PracticeCalendar.dateKey(day)], 1);
      expect(after.dailyGoal, 9);
    });

    test('계정이 다르면 따로 쌓인다', () async {
      final day = DateTime(2026, 11, 21);

      await PracticeCalendar.recordWordReview('me', now: day);

      final other = await PracticeCalendar.load('you');
      expect(other.wordCounts, isEmpty);
    });

    test('복습 화면이 실제로 이 자리에 적는다', () {
      final source = File(
              'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart')
          .readAsStringSync();
      expect(source, contains('PracticeCalendar.recordWordReview('));
    });
  });

  // 적힌 하루 목표의 범위(정리 잡 반복 907). 적는 쪽도 1~100으로 묶지만, 옛 판·백업
  // 되돌리기로 들어온 값은 모른다. 범위 안 값만 보는 테스트뿐이라 `load`의
  // `clamp(1, 100)`을 빼도 통과했다 - 그러면 0이 들어오면 연습 전에도 '목표 달성'(`todayCount >= dailyGoal`),
  // 터무니없이 큰 값은 영영 못 채운다.
  test('적힌 하루 목표가 범위 밖이면 1~100으로 묶어 읽는다', () async {
    SharedPreferences.setMockInitialValues({PracticeCalendar.goalKey('me'): 0});
    expect((await PracticeCalendar.load('me')).dailyGoal, 1);
    SharedPreferences.setMockInitialValues(
        {PracticeCalendar.goalKey('me'): 500});
    expect((await PracticeCalendar.load('me')).dailyGoal, 100);
  });

  // 계정마다 따로(정리 잡 반복 929). 날짜별 목표 표(`goalsKey`)는 한 계정만 보는 테스트뿐이라
  // 키에서 계정 id를 빼도 통과했다 - 빠지면 **한 계정이 정한 그날 목표가 다른 계정의
  // 달력에도 적힌다**(로그아웃·계정 바꾸기 뒤).
  test('한 계정의 날짜별 목표는 다른 계정에 섞이지 않는다', () async {
    final day = DateTime(2026, 12, 1);
    await PracticeCalendar.setDailyGoal('a', 7, now: day);
    expect(
        (await PracticeCalendar.load('a')).goals[PracticeCalendar.dateKey(day)],
        7);
    expect((await PracticeCalendar.load('b')).goals, isEmpty);
  });
}
