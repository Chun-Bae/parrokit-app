import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/content/practice_reward.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 흔들림(jitter)은 5차 505에서 들어왔다. 격자 자체를 보는 테스트는 끄고
  // 본다. 흔들림은 아래 '시각 흔들기와 앵커' 묶음에서 따로 본다.
  group('알림 시각', () {
    test('오늘 그 시각이 아직 안 지났으면 오늘부터', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 9), 20, 0,
          days: 3, jitterMinutes: 0);
      expect(times.first, DateTime(2026, 11, 14, 20));
      expect(times[1], DateTime(2026, 11, 15, 20));
      expect(times.length, 3);
    });

    test('이미 지났으면 내일부터', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 20, 1), 20, 0,
          days: 2, jitterMinutes: 0);
      expect(times.first, DateTime(2026, 11, 15, 20));
      expect(times.last, DateTime(2026, 11, 16, 20));
    });

    test('딱 그 시각이면 내일부터(지금 울릴 알림은 예약하지 않는다)', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 20), 20, 0,
          days: 1, jitterMinutes: 0);
      expect(times.single, DateTime(2026, 11, 15, 20));
    });

    test('너무 가까우면(10초 안쪽) 내일로 미룬다', () {
      // 9초 뒤: 예약이 끝나기도 전에 지나갈 수 있다.
      expect(
          reminderTimes(DateTime(2026, 11, 14, 19, 59, 51), 20, 0,
                  days: 1, jitterMinutes: 0)
              .single,
          DateTime(2026, 11, 15, 20));
      // 11초 뒤: 오늘 울린다.
      expect(
          reminderTimes(DateTime(2026, 11, 14, 19, 59, 49), 20, 0,
                  days: 1, jitterMinutes: 0)
              .single,
          DateTime(2026, 11, 14, 20));
    });

    test('간격은 바꿔 줄 수 있다', () {
      expect(
          reminderTimes(DateTime(2026, 11, 14, 19, 59, 51), 20, 0,
                  days: 1, minLead: Duration.zero, jitterMinutes: 0)
              .single,
          DateTime(2026, 11, 14, 20));
    });

    // 14일치만 걸던 때에는 두 주 쉬면 알림이 말없이 끊겼다(손님 눈 목록 26
    // '로2', 12-25). 쉬는 사람을 부르는 알림이라, 담을 수 있는 만큼 다 건다.
    test('앱을 안 열어도 두 달은 날마다 온다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 9), 20, 0);
      expect(times, hasLength(PracticeReminder.maxPending));
      for (var i = 1; i < times.length; i++) {
        final before = times[i - 1], at = times[i];
        expect(DateTime(at.year, at.month, at.day),
            DateTime(before.year, before.month, before.day + 1));
      }
      expect(times.last.isAfter(DateTime(2027, 1, 12)), isTrue);
    });

    test('달을 넘어가도 날짜가 이어진다', () {
      // 11월 30일 9시에는 그날 8시 30분이 지났으므로 12월 1일부터.
      final times = reminderTimes(DateTime(2026, 11, 30, 9), 8, 30,
          days: 3, jitterMinutes: 0);
      expect(times[0], DateTime(2026, 12, 1, 8, 30));
      expect(times[1], DateTime(2026, 12, 2, 8, 30));
      expect(times[2], DateTime(2026, 12, 3, 8, 30));
    });
  });

  group('알림에 넣을 문장 고르기', () {
    test('문장이 적으면 돌려 쓴다', () {
      expect(pickReminderLines(['a', 'b'], 5), ['a', 'b', 'a', 'b', 'a']);
    });

    test('빈 문장은 빼고 앞뒤 공백을 없앤다', () {
      expect(pickReminderLines(['  a  ', '   ', 'b'], 3), ['a', 'b', 'a']);
    });

    test('쓸 문장이 없으면 빈 목록', () {
      expect(pickReminderLines(const [], 3), isEmpty);
      expect(pickReminderLines(['   '], 3), isEmpty);
      expect(pickReminderLines(['a'], 0), isEmpty);
    });
  });

  group('알림 글', () {
    test('문장은 본문 첫 줄에 그대로 쓰고 크래커 한 줄을 붙인다(5차 505)', () {
      final c = reminderContent('How was your day?');
      expect(c.title, '오늘 따라 말하기');
      expect(c.body.split('\n').first, 'How was your day?');
      expect(c.body, contains(practiceRewardShortInvite));
    });

    test('알림은 받을 크래커 수를 약속하지 않는다', () {
      // 며칠 전에 깔아 둔 알림은 그날 몇 개를 뽑을지 모른다.
      for (final c in [reminderContent('Hi'), reminderContent(null)]) {
        for (final tier in rewardTiers) {
          expect(c.body.contains('${tier.crackers}'), isFalse,
              reason: '${tier.crackers}개를 약속하면 사실이 아닐 수 있다');
        }
      }
    });

    test('문장이 없으면 문장 없이 부른다', () {
      expect(reminderContent(null).body, isNot(contains('null')));
      expect(reminderContent('   ').body, reminderContent(null).body);
      expect(reminderContent(null).body, isNotEmpty);
    });
  });

  group('설정 저장', () {
    test('처음에는 꺼져 있고 저녁 8시다', () async {
      final s = await PracticeReminder.load();
      expect(s.enabled, isFalse);
      expect(s.hour, PracticeReminder.defaultHour);
      expect(s.minute, PracticeReminder.defaultMinute);
      expect(s.label, '오후 8:00');
    });

    test('켜고 시각을 바꾸면 그대로 남는다', () async {
      await PracticeReminder.save(
          const PracticeReminderSettings(enabled: true, hour: 7, minute: 5));
      final s = await PracticeReminder.load();
      expect(s.enabled, isTrue);
      expect(s.label, '오전 7:05');
    });

    test('자정과 정오를 12시로 보여 준다', () {
      expect(
          const PracticeReminderSettings(enabled: true, hour: 0, minute: 0)
              .label,
          '오전 12:00');
      expect(
          const PracticeReminderSettings(enabled: true, hour: 12, minute: 30)
              .label,
          '오후 12:30');
    });

    test('알림에 띄울 문장을 적어 두고 다시 읽는다', () async {
      expect(await PracticeReminder.loadLines(), isEmpty);
      await PracticeReminder.saveLines(['Hello', 'Bye']);
      expect(await PracticeReminder.loadLines(), ['Hello', 'Bye']);
    });

    test('문장 고르는 방식도 그대로 남는다', () async {
      expect((await PracticeReminder.load()).pick, ReminderPick.inOrder);
      await PracticeReminder.save(const PracticeReminderSettings(
          enabled: true, hour: 7, minute: 5, pick: ReminderPick.random));
      expect((await PracticeReminder.load()).pick, ReminderPick.random);
    });

    test('모르는 방식이 적혀 있으면 순서대로로 읽는다', () {
      expect(reminderPickFromKey(null), ReminderPick.inOrder);
      expect(reminderPickFromKey('없는값'), ReminderPick.inOrder);
      expect(
          reminderPickFromKey('least_practiced'), ReminderPick.leastPracticed);
    });
  });

  group('시각 흔들기와 앵커 (5차 505)', () {
    test('같은 날 다시 예약하면 같은 시각이 나온다', () {
      // 앱을 열 때마다 다시 예약한다. 그때마다 다른 값이면 같은 알림이
      // 이리저리 움직인다. 그래서 Random을 쓰지 않는다.
      List<DateTime> run() => reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 5, intervalMinutes: 120, endHour: 21);
      expect(run(), run());
    });

    test('흔들어도 시작~끝 시각 밖으로 나가지 않는다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 7, intervalMinutes: 120, endHour: 21, jitterMinutes: 30);
      for (final at in times) {
        final start = DateTime(at.year, at.month, at.day, 9);
        final end = DateTime(at.year, at.month, at.day, 21);
        expect(at.isBefore(start), isFalse, reason: '$at가 시작 전이다');
        expect(at.isAfter(end), isFalse, reason: '$at가 끝 뒤다');
      }
    });

    test('하루 한 번일 때도 그날을 넘지 않는다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 23, 50,
          days: 10, jitterMinutes: 30);
      for (var i = 0; i < times.length; i++) {
        expect(times[i].hour, greaterThanOrEqualTo(23),
            reason: '${times[i]}가 다음 날로 넘어갔다');
      }
      // 하루 한 번이면 날수만큼 온다. 흔들려서 빠진 날이 없어야 한다.
      expect(times.length, 10);
    });

    test('시각은 언제나 앞의 것보다 뒤다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 7, intervalMinutes: 60, endHour: 21, jitterMinutes: 30);
      for (var i = 1; i < times.length; i++) {
        expect(times[i].isAfter(times[i - 1]), isTrue,
            reason: '${times[i - 1]} 뒤에 ${times[i]}');
      }
    });

    test('흔들어도 지금보다 앞선 알림은 담지 않는다', () {
      final now = DateTime(2026, 11, 14, 9, 30);
      final times = reminderTimes(now, 9, 0,
          days: 3, intervalMinutes: 60, endHour: 21, jitterMinutes: 30);
      for (final at in times) {
        expect(at.isBefore(now.add(reminderMinLead)), isFalse, reason: '$at');
      }
    });

    test('날마다 다른 시각에 온다', () {
      // 흔들림의 목적이다. 같은 분에만 오면 흔든 뜻이 없다.
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 14, intervalMinutes: 0, jitterMinutes: 15);
      expect(times.map((t) => t.minute).toSet().length, greaterThan(3));
    });

    test('고른 간격보다 넓게 흔들지 않는다', () {
      // 흔들림(기본 15분)이 간격보다 크면 흔든 시각이 앞 알림보다 뒤로
      // 가지 못해 그 칸이 통째로 버려졌다. '1분마다'를 골라도 평균 3분,
      // '5분마다'는 8분 간격으로 왔다 - 화면이 적은 간격과 달랐다(5차).
      for (final interval in [1, 5, 10, 30, 60]) {
        final times = reminderTimes(DateTime(2026, 11, 24, 9), 9, 0,
            days: 1, intervalMinutes: interval, endHour: 22);
        expect(times.length, greaterThan(2), reason: '$interval분');
        final span =
            times.last.difference(times.first).inMinutes / (times.length - 1);
        expect(span, closeTo(interval, 1), reason: '$interval분마다인데 평균 $span분');
      }
    });

    test('흔들림을 0으로 주면 예전 격자 그대로다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 2, intervalMinutes: 0, jitterMinutes: 0);
      expect(times, [DateTime(2026, 11, 14, 9), DateTime(2026, 11, 15, 9)]);
    });

    test('흔드는 값은 -흔들림~+흔들림 사이다', () {
      for (var day = 0; day < 40; day++) {
        for (var slot = 0; slot < 20; slot++) {
          final value = reminderJitterFor(0, day, slot, 15);
          expect(value, greaterThanOrEqualTo(-15));
          expect(value, lessThanOrEqualTo(15));
        }
      }
      expect(reminderJitterFor(0, 1, 1, 0), 0);
    });

    // 양 끝 값도 실제로 나온다(정리 잡 반복 833, `+ 1`↔`- 1` 바꾸기). 위 테스트는
    // '범위 안'만 봐서 `h % (jitter * 2 + 1)`의 `+ 1`을 `- 1`로 바꿔도 통과했다 -
    // 그러면 +14·+15분이 영영 안 나와 흔들림이 앞쪽(-15~+13분)으로 쏠린다.
    test('흔드는 값은 -흔들림과 +흔들림까지 다 쓴다', () {
      final seen = <int>{
        for (var day = 0; day < 40; day++)
          for (var slot = 0; slot < 20; slot++)
            reminderJitterFor(0, day, slot, 15),
      };
      expect(seen, containsAll([-15, 15]));
      expect(seen.length, 31, reason: '-15부터 +15까지 서른한 값');
    });
  });

  group('간격으로 받기', () {
    test('간격을 주면 시작 시각부터 끝 시각까지 그 간격마다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 9, 0,
          days: 1, intervalMinutes: 180, endHour: 18, jitterMinutes: 0);
      expect(times, [
        DateTime(2026, 11, 14, 9),
        DateTime(2026, 11, 14, 12),
        DateTime(2026, 11, 14, 15),
        DateTime(2026, 11, 14, 18),
      ]);
    });

    test('끝 시각에 딱 떨어지지 않으면 넘기지 않는다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 9, 0,
          days: 1, intervalMinutes: 300, endHour: 18, jitterMinutes: 0);
      expect(times, [DateTime(2026, 11, 14, 9), DateTime(2026, 11, 14, 14)]);
    });

    test('오늘치는 지금부터 한 간격 뒤에 시작한다(5차 505)', () {
      // 전에는 날마다 9·11·13·15·17시 격자에 박혀 있어서, 13시 30분에 앱을
      // 열어도 다음 알림은 늘 15시였다. 이제는 앱을 연 그때부터 센다.
      final times = reminderTimes(DateTime(2026, 11, 14, 13, 30), 9, 0,
          days: 2, intervalMinutes: 120, endHour: 17, jitterMinutes: 0);
      expect(times.first, DateTime(2026, 11, 14, 15, 30));
      expect(times[1], DateTime(2026, 11, 15, 9), reason: '내일은 시작 시각부터');
    });

    test('시작 시각 전에 열면 시작 시각부터다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 7), 9, 0,
          days: 1, intervalMinutes: 120, endHour: 13, jitterMinutes: 0);
      expect(times.first, DateTime(2026, 11, 14, 9),
          reason: '7시에 열었다고 7시 2시간 뒤(9시)보다 앞서 울리지는 않는다');
      expect(times, [
        DateTime(2026, 11, 14, 9),
        DateTime(2026, 11, 14, 11),
        DateTime(2026, 11, 14, 13),
      ]);
    });

    test('끝 시각을 지나 열면 오늘은 더 오지 않는다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 18), 9, 0,
          days: 2, intervalMinutes: 120, endHour: 17, jitterMinutes: 0);
      expect(times.first, DateTime(2026, 11, 15, 9));
    });

    test('앵커로 세므로 첫 알림이 지금과 너무 가까울 일이 없다', () {
      // 전에는 격자에 박혀 있어서 지금과 5초 떨어진 칸이 나올 수 있었다.
      // 그 칸은 예약이 끝나기도 전에 지나가므로 건너뛰어야 했다. 이제는
      // 언제 열어도 첫 알림이 한 간격 뒤다.
      final now = DateTime(2026, 11, 14, 14, 59, 55);
      final times = reminderTimes(now, 9, 0,
          days: 1, intervalMinutes: 120, endHour: 17, jitterMinutes: 0);
      expect(times.first, now.add(const Duration(minutes: 120)));
      expect(times.first.difference(now), greaterThan(reminderMinLead));
    });

    test('기기가 들고 있을 수 있는 수에서 끊는다', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 0), 9, 0,
          days: 14,
          intervalMinutes: 30,
          endHour: 22,
          maxCount: 5,
          jitterMinutes: 0);
      expect(times.length, 5);
      expect(times.last, DateTime(2026, 11, 14, 11));
    });

    test('시작이 끝보다 늦으면 그날은 한 번만', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 23, 0,
          days: 2, intervalMinutes: 60, endHour: 22, jitterMinutes: 0);
      expect(times, [DateTime(2026, 11, 14, 23), DateTime(2026, 11, 15, 23)]);
    });

    test('가장 짧은 간격은 1분이고 그대로 예약한다', () {
      expect(reminderIntervalChoices.where((m) => m > 0).reduce(min), 1);
      final times = reminderTimes(DateTime(2026, 11, 14, 8, 59), 9, 0,
          days: 1,
          intervalMinutes: 1,
          endHour: 10,
          maxCount: 3,
          jitterMinutes: 0);
      expect(times, [
        DateTime(2026, 11, 14, 9),
        DateTime(2026, 11, 14, 9, 1),
        DateTime(2026, 11, 14, 9, 2),
      ]);
    });

    test('그만 받을 시각은 분까지 본다', () async {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 9, 0,
          days: 1,
          intervalMinutes: 60,
          endHour: 11,
          endMinute: 30,
          jitterMinutes: 0);
      expect(times.last, DateTime(2026, 11, 14, 11));

      await PracticeReminder.save(const PracticeReminderSettings(
          enabled: true,
          hour: 9,
          minute: 0,
          intervalMinutes: 60,
          endHour: 21,
          endMinute: 30));
      final saved = await PracticeReminder.load();
      expect(saved.endMinute, 30);
      expect(saved.endLabel, '오후 9:30');
    });

    test('간격이 0이면 예전처럼 하루 한 번', () {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 9, 0,
          days: 2, intervalMinutes: 0, jitterMinutes: 0);
      expect(times, [DateTime(2026, 11, 14, 9), DateTime(2026, 11, 15, 9)]);
    });

    test('간격과 끝 시각을 저장하고 다시 읽는다', () async {
      expect((await PracticeReminder.load()).intervalMinutes, 0);
      await PracticeReminder.save(const PracticeReminderSettings(
          enabled: true,
          hour: 9,
          minute: 0,
          intervalMinutes: 120,
          endHour: 18));
      final s = await PracticeReminder.load();
      expect(s.intervalMinutes, 120);
      expect(s.endHour, 18);
      expect(s.endMinute, 0);
      expect(s.repeats, isTrue);
    });

    // 간격·끝 시각 칸이 생기기 전에 알림을 켠 사람(정리 잡 반복 843). 위
    // 테스트는 끝 분을 0으로 적어 저장해서, 빈 칸의 `?? 0`을 `?? 1`로 바꿔도
    // 통과했다 - 그러면 옛 설정을 연 사람의 끝 시각이 '오후 10:01'이 된다.
    test('간격·끝 시각 칸이 없는 옛 설정은 하루 한 번, 끝 시각은 기본(10:00)', () async {
      SharedPreferences.setMockInitialValues({
        PracticeReminder.enabledKey: true,
        PracticeReminder.hourKey: 21,
        PracticeReminder.minuteKey: 30,
      });
      final s = await PracticeReminder.load();
      expect(s.enabled, isTrue);
      expect(s.hour, 21);
      expect(s.minute, 30);
      expect(s.intervalMinutes, 0);
      expect(s.repeats, isFalse);
      expect(s.endHour, PracticeReminder.defaultEndHour);
      expect(s.endMinute, 0);
    });

    test('언제 받는지 한 줄로 말한다', () {
      const once = PracticeReminderSettings(enabled: true, hour: 20, minute: 0);
      expect(once.whenLabel, '매일 오후 8:00');
      expect(
          once.copyWith(hour: 9, intervalMinutes: 120, endHour: 22).whenLabel,
          '오전 9:00~오후 10:00, 2시간마다');
      expect(reminderTimeLabel(22, 0), '오후 10:00');
      expect(reminderTimeLabel(0, 5), '오전 12:05');
      // 폰을 24시간제로 쓰면 오전·오후 없이 적는다. 폰 시계는 '22:48'인데 앱만
      // '오후 10:48'이었다(손님 눈 목록 10 '느', 12-24 에뮬레이터).
      expect(reminderTimeLabel(22, 0, use24: true), '22:00');
      expect(reminderTimeLabel(0, 5, use24: true), '00:05');
      expect(reminderTimeLabel(9, 30, use24: true), '09:30');
      expect(reminderTimeLabel(12, 0, use24: true), '12:00');
      expect(once.whenLabelFor(use24: true), '매일 20:00');
      expect(
          once
              .copyWith(hour: 9, intervalMinutes: 120, endHour: 22)
              .whenLabelFor(use24: true),
          '09:00~22:00, 2시간마다');
      // 12시간제는 전과 같다.
      expect(once.whenLabelFor(use24: false), once.whenLabel);
      expect(once.labelFor(use24: false), once.label);
      expect(once.endLabelFor(use24: false), once.endLabel);
      expect(reminderIntervalLabel(0), '하루 한 번');
      expect(reminderIntervalLabel(1), '1분마다');
      expect(reminderIntervalLabel(30), '30분마다');
      expect(reminderIntervalLabel(90), '1시간 30분마다');
    });

    // 밤 10:48에 받던 사람이 '1시간마다'를 고르면 끝(밤 10시)이 시작보다
    // 앞선다. '오후 10:48~오후 10:00, 1시간마다'라 적고 하루 한 번만 왔다.
    test('간격이 들어갈 자리가 없으면 그날 끝까지로 늘린다', () {
      const late = PracticeReminderSettings(
          enabled: true, hour: 22, minute: 48, intervalMinutes: 60);
      expect(late.endsAfterStart, isFalse);
      expect(late.whenLabel, '매일 오후 10:48');
      expect(late.withRoomToRepeat.whenLabel, '오후 10:48~오후 11:59, 1시간마다');

      // 자리가 있거나 하루 한 번이면 고른 대로 둔다.
      final fine = late.copyWith(hour: 9);
      expect(fine.withRoomToRepeat, same(fine));
      final once = late.copyWith(intervalMinutes: 0);
      expect(once.withRoomToRepeat, same(once));
    });
  });

  group('알림에 쓸 문장 고르기', () {
    ReminderCandidate c(String id) => ReminderCandidate(id: id, text: id);
    final all = [c('a'), c('b'), c('c')];

    test('고른 것이 없으면 전부 쓴다', () {
      expect(chosenReminderCandidates(all, const {}), all);
    });

    test('고른 문장만 쓴다', () {
      expect(
          chosenReminderCandidates(all, {'a', 'c'}).map((e) => e.id).toList(),
          ['a', 'c']);
    });

    test('고른 문장이 모두 사라졌으면 전부 쓴다(알림이 멈추지 않게)', () {
      expect(chosenReminderCandidates(all, {'지워진-문장'}), all);
    });

    test('고른 문장 id를 저장하고 다시 읽는다', () async {
      expect(await PracticeReminder.loadChosen(), isEmpty);
      await PracticeReminder.saveChosen({'a', 'b'});
      expect(await PracticeReminder.loadChosen(), {'a', 'b'});
    });
  });

  group('문장 고르는 방식', () {
    ReminderCandidate c(String text, {int count = 0, DateTime? at}) =>
        ReminderCandidate(
            text: text, practiceCount: count, lastPracticedAt: at);

    final day = DateTime(2026, 11, 1);
    final candidates = [
      c('much', count: 5, at: day),
      c('never'),
      c('once-old', count: 1, at: day),
      c('once-new', count: 1, at: day.add(const Duration(days: 3))),
    ];

    test('순서대로는 저장한 차례 그대로', () {
      expect(orderReminderLines(candidates, ReminderPick.inOrder),
          ['much', 'never', 'once-old', 'once-new']);
    });

    test('덜 익숙한 순은 횟수 적은 순, 같으면 오래 안 한 순', () {
      expect(orderReminderLines(candidates, ReminderPick.leastPracticed),
          ['never', 'once-old', 'once-new', 'much']);
    });

    // 같은 횟수일 때 갈래(정리 잡 반복 536). 위 테스트는 횟수가 갈리거나 둘 다
    // 시각이 있는 때만 봤다.
    test('횟수가 같으면 한 시각이 없는 문장이 앞, 저장 차례와 상관없이', () {
      for (final input in [
        [c('timed', count: 2, at: day), c('untimed', count: 2)],
        [c('untimed', count: 2), c('timed', count: 2, at: day)],
      ]) {
        expect(orderReminderLines(input, ReminderPick.leastPracticed),
            ['untimed', 'timed']);
      }
    });

    test('횟수도 시각도 같으면 저장한 차례를 지킨다', () {
      expect(
          orderReminderLines([
            c('b', count: 1, at: day),
            c('a', count: 1, at: day),
            c('c', count: 1, at: day),
          ], ReminderPick.leastPracticed),
          ['b', 'a', 'c']);
      expect(
          orderReminderLines(
              [c('z'), c('y'), c('x')], ReminderPick.leastPracticed),
          ['z', 'y', 'x']);
    });

    // 문장이 많아도 같은 규칙이다(정리 잡 반복 809, `==`·`!=` 바꾸기). 위
    // 테스트들은 문장이 서넛이라 정렬이 한쪽 방향 비교만 해서
    // `at == null && bt != null`을 `bt == null`로 바꿔도 통과했다. 문장이
    // 33개를 넘으면 정렬 방식이 바뀌어 그 비교가 실제로 쓰이고, 뒤집히면 한
    // 문장과 안 한 문장이 뒤섞인다.
    test('문장이 많아도 횟수가 같으면 안 한 문장이 모두 앞, 저장 차례대로', () {
      final input = [
        for (var i = 0; i < 40; i++)
          i % 3 == 0 ? c('t$i', count: 1, at: day) : c('u$i', count: 1)
      ];
      expect(orderReminderLines(input, ReminderPick.leastPracticed), [
        for (var i = 0; i < 40; i++)
          if (i % 3 != 0) 'u$i',
        for (var i = 0; i < 40; i++)
          if (i % 3 == 0) 't$i',
      ]);
    });

    test('랜덤은 차례만 바꾸고 문장을 빠뜨리지 않는다', () {
      final shuffled = orderReminderLines(candidates, ReminderPick.random,
          random: Random(1));
      expect(shuffled..sort(), ['much', 'never', 'once-new', 'once-old']);
    });

    test('어느 방식이든 빈 문장은 빼고 앞뒤 공백을 지운다', () {
      for (final pick in ReminderPick.values) {
        expect(orderReminderLines([c('  a  '), c('   ')], pick), ['a'],
            reason: pick.key);
        expect(orderReminderLines(const [], pick), isEmpty, reason: pick.key);
      }
    });

    test('정한 차례대로 날짜 수만큼 돌려 쓴다', () {
      final ordered =
          orderReminderLines(candidates, ReminderPick.leastPracticed);
      expect(pickReminderLines(ordered, 6),
          ['never', 'once-old', 'once-new', 'much', 'never', 'once-old']);
    });
  });

  // 알림을 거는 쪽(local_notification_service)은 후보판을 쓴다. 전에는
  // 글판만 테스트했다(정리 잡 반복 301).
  group('후보판 날짜 수만큼 고르기(반복 301)', () {
    ReminderCandidate c(String text, [String id = '']) =>
        ReminderCandidate(text: text, id: id);

    test('id를 들고 돌려 쓰고 빈 문장은 뺀다', () {
      final picked =
          pickReminderCandidates([c('a', '1'), c('   ', '2'), c('b', '3')], 5);
      expect(picked.map((e) => e.id), ['1', '3', '1', '3', '1']);
    });

    test('없거나 0개면 빈 목록', () {
      expect(pickReminderCandidates(const [], 3), isEmpty);
      expect(pickReminderCandidates([c('   ')], 3), isEmpty);
      expect(pickReminderCandidates([c('a')], 0), isEmpty);
      expect(pickReminderCandidates([c('a')], -1), isEmpty);
    });

    test('글판과 같은 차례로 고른다', () {
      final inputs = [
        ['a', 'b', 'c'],
        ['  a ', '', 'b'],
        ['x'],
        <String>[],
      ];
      for (final texts in inputs) {
        for (final count in [0, 1, 4, 7]) {
          expect(
            pickReminderCandidates([for (final t in texts) c(t)], count)
                .map((e) => e.text.trim())
                .toList(),
            pickReminderLines(texts, count),
            reason: '$texts × $count',
          );
        }
      }
    });

    test('돌려 쓰는 줄은 한 곳뿐이다', () {
      final code = File('lib/core/content/practice_reminder.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect('% usable.length]'.allMatches(code).length, 1);
      expect('return _cycleTo(usable, count);'.allMatches(code).length, 2);
    });
  });

  // 흔들어도 칸마다 알림 하나(정리 잡 반복 904). 흔드는 폭은 간격의 반으로 묶여
  // 있어 새 시각이 앞 것과 같을 수 있는데, 그러면 흔들기 전 시각으로 되돌려 넣는다.
  // 그 비교의 '앞 것'을 목록의 처음(`times.first`)으로 바꿔도 다른 테스트는 통과했다 -
  // 그러면 같은 시각이 된 칸이 통째로 빠져 알림이 줄어든다. 간격 2분이면 폭이 ±1분이라
  // 같은 시각이 자주 나온다.
  test('여러 씨앗에서 칸마다 알림이 하나씩, 늘 앞 것보다 뒤에 온다', () {
    for (var seed = 0; seed < 200; seed++) {
      final times = reminderTimes(DateTime(2026, 11, 14, 8), 9, 0,
          days: 1,
          maxCount: 1000,
          intervalMinutes: 2,
          endHour: 10,
          jitterMinutes: 30,
          seed: seed);
      expect(times, hasLength(31), reason: 'seed $seed: 9:00~10:00, 2분마다');
      for (var i = 1; i < times.length; i++) {
        expect(times[i].isAfter(times[i - 1]), isTrue,
            reason: 'seed $seed: ${times[i - 1]} → ${times[i]}');
      }
    }
  });
}
