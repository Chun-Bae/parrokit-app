import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

PracticeAttempt attempt(
  String id, {
  DateTime? at,
  double? score,
  bool success = false,
  bool manual = false,
  int durationMs = 1000,
}) =>
    PracticeAttempt(
      at: at ?? DateTime.now(),
      sentenceId: id,
      score: score,
      success: success,
      manual: manual,
      durationMs: durationMs,
      heard: 'x',
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('시도를 저장하고 다시 읽는다', () async {
    final before = PracticeLogStore.revision.value;
    await PracticeLogStore.add('u', attempt('a', score: 0.9, success: true));
    final log = await PracticeLogStore.load('u');
    expect(log, hasLength(1));
    expect(log.single.sentenceId, 'a');
    expect(log.single.score, 0.9);
    expect(log.single.success, isTrue);
    expect(log.single.heard, 'x');
    expect(PracticeLogStore.revision.value, before + 1);
  });

  // 180일 지난 것을 버리던 때에는, 반년 쉬다 온 사람이 한 번 따라 말하면 다른
  // 문장의 최고 점수가 모두 사라졌다(손님 눈 목록 26 '로2', 12-25).
  test('오래 쉬다 와서 한 번 말해도 예전 기록이 남는다', () async {
    await PracticeLogStore.add(
        'u',
        attempt('old',
            score: 0.94,
            success: true,
            at: DateTime.now().subtract(const Duration(days: 400))));
    await PracticeLogStore.add('u', attempt('new', score: 0.6));
    final log = await PracticeLogStore.load('u');
    expect(log.map((a) => a.sentenceId), ['old', 'new']);
    expect(PracticeLogSummary.build(log).bestScores['old'], 0.94);
  });

  // 용량은 개수로만 막는다. 깨지면 기기 저장이 끝없이
  // 커지거나, 거꾸로 방금 한 시도가 잘려 기록에 안 남는다.
  //
  // 넘친 만큼 버리던 때에는, 한 문장을 하루 백 번씩 되풀이하는 사람은 스무 날이면
  // 다른 문장의 최고 점수가 사라지고 시도 수와 연습 시간이 멈췄다(손님 눈 목록 32
  // '스2', 12-26).
  group('최대 개수를 넘으면', () {
    final start = DateTime(2026, 6, 1);

    /// 옛 문장 'old'를 한 번(94점) 하고, 그 뒤로 'one'만 [repeats]번 되풀이한 기록.
    List<PracticeAttempt> oneSentence(int repeats) => [
          attempt('old', at: start, score: 0.94, success: true),
          for (var i = 0; i < repeats; i++)
            attempt('one',
                at: start.add(Duration(minutes: i + 1)),
                score: i.isEven ? 0.5 : 0.8,
                success: i.isOdd),
        ];

    test('문장마다 한 줄로 합쳐, 최고 점수도 합계도 그대로다', () async {
      final full = oneSentence(PracticeLogStore.maxEntries - 1);
      SharedPreferences.setMockInitialValues({
        '${PracticeLogStore.keyPrefix}u':
            jsonEncode([for (final a in full) a.toJson()])
      });
      final now = start.add(const Duration(days: 30));
      final before = PracticeLogSummary.build(full);

      await PracticeLogStore.add('u', attempt('one', at: now, score: 0.6));

      final log = await PracticeLogStore.load('u');
      expect(log.length, lessThan(PracticeLogStore.maxEntries));
      expect(log.last.at, now, reason: '방금 한 것이 남는다');
      final after = PracticeLogSummary.build(log);
      expect(after.bestScores, {'old': 0.94, 'one': 0.8});
      expect(after.attempts, before.attempts + 1);
      expect(after.successes, before.successes);
      expect(after.totalDuration,
          before.totalDuration + const Duration(seconds: 1));
      // 한 언어의 문장만 골라 셀 때도 맞다.
      expect(PracticeLogSummary.build(log, sentenceIds: {'old'}).attempts, 1);
    });

    test('여러 번 합쳐도 합계가 맞다', () {
      var log = <PracticeAttempt>[];
      final all = [
        ...oneSentence(4998),
        attempt('one', at: start.add(const Duration(days: 9)), manual: true),
      ];
      for (final a in all) {
        log = PracticeLogStore.foldOld([...log, a]);
        expect(log.length, lessThanOrEqualTo(PracticeLogStore.maxEntries));
      }
      final sum = PracticeLogSummary.build(log);
      expect(sum.attempts, 4999);
      expect(sum.manualCount, 1);
      expect(sum.totalDuration, const Duration(seconds: 5000));
      expect(sum.bestScores, {'old': 0.94, 'one': 0.8});
    });

    test('아직 안 합친 다른 기기의 기록과 섞여도 두 번 세지 않는다', () {
      final all = oneSentence(PracticeLogStore.maxEntries);
      final folded = PracticeLogStore.foldOld(all);
      final mixed = [
        for (final a in [...all, ...folded])
          PracticeAttempt.fromJson(
              jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>)!
      ];
      final seen = <String>{};
      mixed.removeWhere((a) => !seen.add(jsonEncode(a.toJson())));
      expect(mixed.length, greaterThan(PracticeLogStore.maxEntries));

      final sum = PracticeLogSummary.build(mixed);
      expect(sum.attempts, all.length);
      expect(sum.bestScores['old'], 0.94);
      // 다시 합쳐도 같다.
      expect(PracticeLogSummary.build(PracticeLogStore.foldOld(mixed)).attempts,
          all.length);
    });

    test('문장이 최대 개수보다 많으면 오래된 문장부터 버린다', () {
      final many = [
        for (var i = 0; i < PracticeLogStore.maxEntries * 2; i++)
          attempt('e$i', at: start.add(Duration(minutes: i))),
      ];
      final log = PracticeLogStore.foldOld(many);
      expect(log, hasLength(PracticeLogStore.maxEntries));
      expect(log.last.sentenceId, many.last.sentenceId);
    });
  });

  test('성공률, 최고·최근 점수, 연습 시간을 계산한다', () {
    final t = DateTime(2026, 1, 1);
    final summary = PracticeLogSummary.build([
      attempt('a', at: t, score: 0.5, durationMs: 2000),
      attempt('a',
          at: t.add(const Duration(minutes: 1)),
          score: 0.9,
          success: true,
          durationMs: 3000),
      attempt('a', at: t.add(const Duration(minutes: 2)), score: 0.6),
      attempt('b', at: t, success: true, manual: true, durationMs: 0),
    ]);
    expect(summary.attempts, 3);
    expect(summary.successes, 1);
    expect(summary.manualCount, 1);
    expect(summary.successRate, closeTo(1 / 3, 0.001));
    expect(summary.bestScores['a'], 0.9);
    expect(summary.lastScores['a'], 0.6);
    expect(summary.totalDuration, const Duration(seconds: 6));
  });

  // 손님 눈 목록 47 '추3'(12-27).
  test('마지막 점수가 80점 아래인 문장만 모은다', () {
    final t = DateTime(2026, 1, 1);
    DateTime later(int minutes) => t.add(Duration(minutes: minutes));
    final low = PracticeLogSummary.build([
      attempt('나아짐', at: t, score: 0.5),
      attempt('나아짐', at: later(1), score: 0.8, success: true),
      attempt('다시 못함', at: t, score: 0.9, success: true),
      attempt('다시 못함', at: later(1), score: 0.62),
      attempt('직접 넘김', at: t, score: 0.4),
      attempt('직접 넘김', at: later(1), score: 0.4, manual: true, success: true),
      attempt('아슬아슬', at: t, score: 0.798),
      attempt('체크만', at: t, manual: true, success: true),
      // 말하지 않고 마이크만 켰다 껐다.
      PracticeAttempt(
          at: t, sentenceId: '안 말함', score: 0, success: false, durationMs: 900),
      // 합친 줄에는 최고 점수뿐이다.
      for (final (id, best) in [('옛 못함', 0.7), ('옛 잘함', 0.9)])
        PracticeAttempt(
            at: t,
            sentenceId: id,
            score: best,
            success: best > 0.8,
            durationMs: 900,
            folded:
                const PracticeFold(attempts: 3, successes: 0, manualCount: 0)),
    ]).lowScores;
    expect(low, {'다시 못함': 62, '직접 넘김': 40, '아슬아슬': 79, '옛 못함': 70});
  });

  test('문장 id로 걸러서 계산한다', () {
    final summary = PracticeLogSummary.build(
      [
        attempt('a', score: 1, success: true),
        attempt('b', score: 1, success: true)
      ],
      sentenceIds: {'a'},
    );
    expect(summary.attempts, 1);
  });

  test('손상된 기록은 건너뛴다', () {
    expect(PracticeAttempt.fromJson({'at': 'bad'}), isNull);
    expect(PracticeAttempt.fromJson(null), isNull);
  });

  // 읽어 온 점수·걸린 시간의 범위(정리 잡 반복 907). 정상 값만 넣는 테스트뿐이라
  // `fromJson`의 두 `clamp`를 빼도 통과했다 - 그러면 깨진 기록의 1을 넘는 점수나
  // 음수 시간이 그대로 들어와 요약(`PracticeLogSummary.build`)의 최고·최근 점수와 합친
  // 연습 시간이 어긋난다.
  test('읽어 온 점수는 0~1, 걸린 시간은 0 이상으로 묶는다', () {
    final high = PracticeAttempt.fromJson(const <String, dynamic>{
      'at': 0,
      'sentenceId': 's',
      'score': 1.7,
      'durationMs': -500,
    })!;
    expect([high.score, high.durationMs], [1.0, 0]);
    final low = PracticeAttempt.fromJson(
        const <String, dynamic>{'at': 0, 'sentenceId': 's', 'score': -0.2})!;
    expect(low.score, 0.0);
  });
}
