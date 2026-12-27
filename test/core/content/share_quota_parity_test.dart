// 문장 공개 하루 한도를 앱과 firestore.rules가 같은 값으로 본다
// (6차 반복 77).
//
// **둘이 어긋나면 "처리하지 못했어요. 다시 시도해 주세요."가 된다.**
// 규칙이 더 작으면 앱은 통과시키고 서버가 permission-denied로 거절하는데,
// 그 예외는 ShareLimitReachedException이 아니라 generic catch로 떨어진다
// (share_my_sentence_sheet.dart와 sentence_collection_preview.dart 둘 다).
// 그 글귀는 다시 하라고 말하지만 **다시 해도 안 된다.** 몇 번째 공개부터
// 막히는지는 그날 쓴 수에 달려 있어서, 보이지도 않는다.
//
// 지금은 앱 10 / 규칙 10이고 주석만 "같은 한도가 firestore.rules에도 있다"고
// 적어 두었다. 주석은 어긋남을 막아 주지 않는다.
//
// 실행: flutter test test/core/content/share_quota_parity_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';

String squish(String path) =>
    File(path).readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');

void main() {
  late String rules;
  late String repo;

  setUp(() {
    rules = squish('firestore.rules');
    repo = squish('lib/core/content/shared_sentence_repository.dart');
  });

  test('하루 한도가 앱과 규칙에서 같다', () {
    expect(SharedSentenceRepository.dailyShareLimit, 10);
    // 규칙은 '올린 뒤 수가 한도를 넘지 않는다'로 적는다.
    expect(rules, contains('getAfter(shareQuotaPath(uid)).data.count <= 10'));
  });

  // 같은 수가 규칙에 **두 군데** 있다(6차 반복 82에서 알았다).
  // ① sentences의 공개 쓰기가 보는 `shareQuotaUsed`
  // ② share_quota/{day} 문서 자체의 쓰기 규칙
  // ②만 작으면 횟수 문서를 올리는 쓰기가 거절되고, 그 거절은
  // ShareLimitReachedException이 아니라 generic catch로 떨어져
  // '다시 시도해 주세요'가 된다. 다시 해도 안 된다.
  test('규칙 두 군데가 같은 수를 본다', () {
    final limit = SharedSentenceRepository.dailyShareLimit;
    final at = rules.indexOf('match /share_quota/{day}');
    expect(at, greaterThan(0), reason: 'share_quota 규칙을 찾지 못했다');
    final block = rules.substring(at, rules.indexOf('match /', at + 10));
    expect(block, contains('request.resource.data.count <= $limit'),
        reason: '횟수 문서 쓰기 규칙이 다른 수를 본다');

    // 규칙 전체에서 `count <= …`가 나오는 자리는 이 둘뿐이어야 한다.
    // 셋째가 생기면 여기서 걸린다.
    final counts = RegExp(r'count <= (\d+)').allMatches(rules);
    expect(counts.length, 2, reason: 'count 한도가 두 군데가 아니다');
    for (final m in counts) {
      expect(int.parse(m.group(1)!), limit);
    }
  });

  // 날짜 문서 id가 어긋나면 앱은 어제 칸을 올리고 규칙은 오늘 칸을 보므로,
  // 한도를 하나도 안 썼는데 거절된다. 둘 다 한국 시간(UTC+9)이고 0을 채우지
  // 않는 'y-m-d'다.
  // 반복 323부터 날짜 글은 kst_day.dart 한 곳에서 만든다(XP·문장 활동 하루치와
  // 같은 함수). 저장소는 그 함수를 부른다.
  test('날짜 칸을 같은 식으로 만든다', () {
    final day = squish('lib/core/content/kst_day.dart');
    expect(repo, contains('.doc(kstDayKey(now))'));
    // 9시간은 이름 붙인 값 하나로 두고 날짜 글이 그것을 더한다(12-24 — 한도가
    // 돌아오는 때를 다른 나라 시각으로 적는 셈도 같은 값을 쓴다).
    expect(day, contains('const Duration kstOffset = Duration(hours: 9);'));
    expect(day, contains('now.toUtc().add(kstOffset)'));
    expect(day, contains(r"'${kst.year}-${kst.month}-${kst.day}'"));

    expect(rules, contains("duration.value(9, 'h')"));
    expect(
        rules,
        contains(
            "string(t.year()) + '-' + string(t.month()) + '-' + string(t.day())"));
    // 둘 중 한쪽만 0을 채우면 '2026-1-5'와 '2026-01-05'로 갈린다.
    expect(repo, isNot(contains('padLeft')));
    expect(day, isNot(contains('padLeft')));
    expect(rules.contains('padStart'), isFalse);
  });

  // 앱이 쓰기 전에 막아야 전용 글귀(sentenceShareLimitMessage)가 뜬다.
  // 서버까지 가서 거절되면 generic catch로 떨어져 '다시 시도해 주세요'가 된다.
  test('앱이 쓰기 전에 한도를 센다', () {
    // 추상 선언이 먼저 나오므로 **구현**을 집는다. 선언만 보면 던지는 자리가
    // 없어서 이 테스트가 통과도 못 한다(처음에 그렇게 썼다).
    final at = repo.indexOf('@override Future<void> publish(');
    expect(at, greaterThan(0));
    final body =
        repo.substring(at, repo.indexOf('Future<void> unpublish(', at));
    final check = body.indexOf('ShareLimitReachedException()');
    // 칸 이름은 공용 값으로 꺼낸다(정리 잡 반복 157). 전에는 글자
    // `'visibility'`로 찾았다.
    final write =
        body.indexOf('tx.update(ref, { SentenceCloudStore.visibilityField');
    expect(check, greaterThan(0), reason: '한도를 던지는 자리가 없다');
    expect(write, greaterThan(0), reason: '공개로 바꾸는 자리가 없다');
    expect(check, lessThan(write), reason: '한도를 쓰기 뒤에 센다');
    expect(body, contains('used >= SharedSentenceRepository.dailyShareLimit'));
  });

  // 두 화면이 그 예외를 따로 받아 전용 글귀를 쓴다. 한 곳만 빠뜨리면 그
  // 화면에서는 '다시 시도해 주세요'가 뜬다.
  test('공개하는 두 화면이 한도 예외를 따로 받는다', () {
    for (final path in [
      'lib/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart',
      'lib/features/collection/shell/presentation/widgets/sentence_collection_preview.dart',
    ]) {
      final screen = squish(path);
      expect(screen, contains('on ShareLimitReachedException'), reason: path);
      expect(screen, contains('sentenceShareLimitMessage('), reason: path);
    }
  });
}
