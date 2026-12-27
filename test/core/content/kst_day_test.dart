// 한국 자정 기준 '하루' 열쇠를 한 곳에서(정리 잡 반복 323).
//
// XP 하루치·문장 활동 하루치·공유 한도 문서 id가 같은 두 줄을 따로 적었다.
// 공유 한도 id는 firestore.rules의 shareDayKey()와 글자까지 같아야 한다.
//
// 실행: flutter test test/core/content/kst_day_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';

void main() {
  test('한국 자정에 날이 바뀐다(UTC 15시)', () {
    expect(kstDayKey(DateTime.utc(2026, 12, 31, 14, 59)), '2026-12-31');
    expect(kstDayKey(DateTime.utc(2026, 12, 31, 15, 0)), '2027-1-1');
  });

  test('앞에 0을 붙이지 않는다(규칙·서버와 같은 꼴)', () {
    expect(kstDayKey(DateTime.utc(2026, 1, 5, 3)), '2026-1-5');
  });

  test('기기 시간대와 상관없이 UTC로 바꿔 센다', () {
    final at = DateTime.utc(2026, 6, 1, 16);
    expect(kstDayKey(at.toLocal()), kstDayKey(at));
  });

  test('XP·문장 활동 하루치가 같은 열쇠를 쓴다', () {
    for (final at in [
      DateTime.utc(2026, 12, 31, 14, 59),
      DateTime.utc(2026, 12, 31, 15),
      DateTime.utc(2026, 1, 5, 3),
    ]) {
      expect(parrotXpDay(at), kstDayKey(at));
      expect(sentenceDayKey(at), kstDayKey(at));
    }
  });

  test('공유 한도 문서 id는 규칙의 shareDayKey와 같은 꼴로 만든다', () {
    final rules = File('firestore.rules').readAsStringSync();
    expect(rules, contains("request.time + duration.value(9, 'h')"));
    expect(
        rules,
        contains(
            "string(t.year()) + '-' + string(t.month()) + '-' + string(t.day())"));
    final repo = File('lib/core/content/shared_sentence_repository.dart')
        .readAsStringSync();
    expect(repo, contains(".collection('share_quota')"));
    expect(repo, contains('.doc(kstDayKey(now))'));
  });

  // 목록은 이 글의 글자 차례로 줄을 선다(손님 눈 목록 32 '즈2', 12-26).
  test('커뮤니티 시각은 어느 나라에서 적어도 한국 시각 + 시간대다', () {
    final at = DateTime.utc(2026, 12, 26, 1, 2, 3, 45);
    expect(kstStamp(at), '2026-12-26T10:02:03.045+09:00');
    expect(kstStamp(at.toLocal()), kstStamp(at));
    // 전에 시간대 없이 적힌 글보다 나중이면 글자로도 뒤다.
    expect(kstStamp(at).compareTo('2026-12-26T10:02:02.999'), greaterThan(0));
    expect(kstStamp(at).compareTo('2026-12-26T10:02:03.046'), lessThan(0));
  });

  test('적은 시각은 그대로 읽히고, 시간대가 없는 옛 글은 한국 시각이다', () {
    final at = DateTime.utc(2026, 12, 26, 1, 2, 3, 45);
    for (final text in [
      kstStamp(at),
      '2026-12-26T10:02:03.045',
      '2026-12-26T01:02:03.045Z',
    ]) {
      final read = parseKstStamp(text)!;
      expect(read.toUtc(), at, reason: text);
      expect(read.isUtc, isFalse);
    }
    expect(parseKstStamp('어제'), isNull);
  });

  test('늦은 날은 글자가 아니라 날짜로 가린다', () {
    expect(isLaterKstDay('2026-12-10', '2026-12-9'), isTrue);
    expect(isLaterKstDay('2026-12-9', '2026-12-10'), isFalse);
    expect(isLaterKstDay('2026-10-1', '2026-9-30'), isTrue);
    expect(isLaterKstDay('2027-1-1', '2026-12-31'), isTrue);
    expect(isLaterKstDay('2026-12-9', '2026-12-9'), isFalse);
  });

  // 하루치 한도가 한국 자정에 돌아온다. 다른 나라에서는 그곳 시각으로 언제인지
  // 적어야 해서(손님 눈 목록 9 '추', 12-24) 그 셈을 여기 둔다.
  test('한국 자정이 다른 시간대에서 몇 시인지 센다', () {
    expect(kstMidnightAsLocalMinutes(const Duration(hours: 9)), 0);
    expect(kstMidnightAsLocalMinutes(const Duration(hours: -8)), 7 * 60);
    expect(kstMidnightAsLocalMinutes(Duration.zero), 15 * 60);
    expect(kstMidnightAsLocalMinutes(const Duration(hours: 5, minutes: 30)),
        20 * 60 + 30);
    expect(kstMidnightAsLocalMinutes(const Duration(hours: 13)), 4 * 60);
    expect(kstMidnightAsLocalMinutes(const Duration(hours: 14)), 5 * 60);
    expect(kstMidnightAsLocalMinutes(const Duration(hours: -12)), 3 * 60);
  });

  test('9시간을 따로 더하는 곳은 이 파일 하나뿐이다', () {
    final owners = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      if (file.readAsStringSync().contains('Duration(hours: 9)')) {
        owners.add(file.path);
      }
    }
    expect(owners, ['lib/core/content/kst_day.dart']);
  });
}
