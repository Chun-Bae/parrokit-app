import 'package:parrokit/core/content/json_list_prefs.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/speech/speech_match.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 따라 말하기 한 번의 시도 기록.
class PracticeAttempt {
  const PracticeAttempt({
    required this.at,
    required this.sentenceId,
    required this.success,
    required this.durationMs,
    this.score,
    this.heard = '',
    this.manual = false,
    this.folded,
  });

  final DateTime at;
  final String sentenceId;

  /// 인식 일치율(0~1). 체크 버튼으로 직접 넘긴 경우 null.
  final double? score;

  /// 인식된 원문. 기준을 바꿔도 다시 계산할 수 있게 함께 남긴다.
  final String heard;
  final bool success;

  /// 음성 인식 없이 체크 버튼으로 완료한 시도.
  final bool manual;

  /// 마이크를 켠 채 연습한 시간.
  final int durationMs;

  /// 이 문장의 옛 시도 여럿을 합친 줄이면 그 수. 한 번의 시도면 null.
  ///
  /// 합친 줄에서 [at]은 합친 것 가운데 마지막 시각, [score]는 최고 점수,
  /// [durationMs]는 시간의 합이다. 이 칸을 모르는 옛 앱은 최고 점수 하나로 읽는다.
  final PracticeFold? folded;

  Map<String, Object> toJson() => {
        'at': at.millisecondsSinceEpoch,
        'sentenceId': sentenceId,
        if (score != null) 'score': score!,
        if (heard.isNotEmpty) 'heard': heard,
        'success': success,
        if (manual) 'manual': true,
        'durationMs': durationMs,
        if (folded != null) 'folded': folded!.toJson(),
      };

  static PracticeAttempt? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final at = value['at'];
    final sentenceId = value['sentenceId'];
    if (at is! num || sentenceId is! String) return null;
    return PracticeAttempt(
      at: DateTime.fromMillisecondsSinceEpoch(at.toInt()),
      sentenceId: sentenceId,
      score: (value['score'] as num?)?.toDouble().clamp(0.0, 1.0),
      heard: value['heard'] as String? ?? '',
      success: value['success'] as bool? ?? false,
      manual: value['manual'] as bool? ?? false,
      durationMs: (value['durationMs'] as num?)?.toInt().clamp(0, 1 << 31) ?? 0,
      folded: PracticeFold.fromJson(value['folded']),
    );
  }
}

/// 합친 줄에 들어 있는 시도 수.
class PracticeFold {
  const PracticeFold({
    required this.attempts,
    required this.successes,
    required this.manualCount,
  });

  final int attempts;
  final int successes;
  final int manualCount;

  Map<String, Object> toJson() => {
        'attempts': attempts,
        'successes': successes,
        'manual': manualCount,
      };

  static PracticeFold? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    int read(String field) => switch (value[field]) {
          final num n => n.toInt().clamp(0, 1 << 31),
          _ => 0,
        };
    return PracticeFold(
      attempts: read('attempts'),
      successes: read('successes'),
      manualCount: read('manual'),
    );
  }
}

/// 시도 기록을 계정별로 쌓는다. 횟수, 숙련도, 연속 학습일은 이 기록에서 계산할 수 있다.
class PracticeLogStore {
  PracticeLogStore._();

  /// 오래된 기록은 문장마다 한 줄로 합쳐([foldOld]) 저장 용량을 막는다.
  ///
  /// 개수로만 잰다. 전에는 180일 지난 것도 버려서, 반년 쉬다 온 사람이 한 번
  /// 따라 말하는 순간 다른 문장의 '최고 94%'가 모두 사라지고 오늘 점수가 최고가
  /// 됐다(손님 눈 목록 26 '로2', 12-25).
  static const maxEntries = 2000;

  /// 시도가 쌓일 때마다 오른다. 기록 화면이 실시간으로 갱신하는 데 쓴다.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 이 저장소 키의 앞머리(정리 잡 반복 127).
  ///
  /// `progress_transfer.dart`가 **백업에 담을 목록**에 같은 글을 손으로 적어
  /// 둔다. 앞머리를 열어 두면 **그 목록과 테스트로 묶을 수 있다** — 판을
  /// 올렸는데(`v1` → `v2`) 목록을 안 고치면 **이 기록만 백업·이어받기에서
  /// 조용히 빠진다**(5차 566이 그 꼴이었다).
  static const String keyPrefix = 'parrokit.practice_log.v1.';

  static String _key(String accountId) => '$keyPrefix$accountId';

  static Future<List<PracticeAttempt>> load(String accountId) =>
      // 읽는 머리는 json_list_prefs.dart 한 곳에 있다(반복 114).
      loadJsonListFromPrefs(_key(accountId), PracticeAttempt.fromJson);

  /// [all](옛것부터)이 [maxEntries]를 넘으면 옛 절반을 문장마다 한 줄로 합친다.
  ///
  /// 전에는 넘친 만큼 버렸다. 한 문장을 하루 백 번씩 되풀이하는 사람은 스무 날이면
  /// 넘쳐서, 다른 문장의 '최고 94%'가 사라지고 시도 수와 연습 시간이 멈췄다
  /// (손님 눈 목록 32 '스2', 12-26).
  static List<PracticeAttempt> foldOld(List<PracticeAttempt> all) {
    if (all.length <= maxEntries) return all;
    final cut = all.length - maxEntries ~/ 2;
    final old = <String, List<PracticeAttempt>>{};
    for (final a in all.take(cut)) {
      (old[a.sentenceId] ??= []).add(a);
    }
    final folds = <PracticeAttempt>[];
    for (final MapEntry(key: id, value: attempts) in old.entries) {
      final sum = PracticeLogSummary.build(attempts);
      folds.add(PracticeAttempt(
        at: attempts
            .map((a) => a.at)
            .reduce((one, other) => one.isAfter(other) ? one : other),
        sentenceId: id,
        score: sum.bestScores[id],
        success: sum.successes > 0,
        durationMs: sum.totalDuration.inMilliseconds,
        folded: PracticeFold(
          attempts: sum.attempts,
          successes: sum.successes,
          manualCount: sum.manualCount,
        ),
      ));
    }
    folds.sort((a, b) => a.at.compareTo(b.at));
    final kept = [...folds, ...all.skip(cut)];
    return kept.length > maxEntries
        ? kept.sublist(kept.length - maxEntries)
        : kept;
  }

  static Future<void> add(String accountId, PracticeAttempt attempt) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await load(accountId);
    all.add(attempt);
    await prefs.setString(
      _key(accountId),
      jsonEncode([for (final a in foldOld(all)) a.toJson()]),
    );
    AppLogger.d('[practice] ${attempt.sentenceId} '
        'score=${attempt.score?.toStringAsFixed(2) ?? '-'} '
        'success=${attempt.success} manual=${attempt.manual} '
        'duration=${attempt.durationMs}ms heard="${attempt.heard}"');
    revision.value++;
  }
}

/// [day]에 따라 말한 문장과 그날 가장 잘한 점수(0~1). 먼저 한 것부터.
///
/// 마이크만 켜고 아무 말도 안 한 것은 뺀다. 점수가 null인 것은 직접 완료했거나,
/// 옛 기록을 합쳐 그날 점수를 모르는 것이다.
Map<String, double?> practicedOn(List<PracticeAttempt> log, DateTime day) {
  final best = <String, double?>{};
  final sorted = [...log]..sort((a, b) => a.at.compareTo(b.at));
  for (final a in sorted) {
    if (a.at.year != day.year ||
        a.at.month != day.month ||
        a.at.day != day.day) {
      continue;
    }
    final score = a.folded == null ? a.score : null;
    if (a.folded == null &&
        !a.success &&
        (score ?? 0) <= 0 &&
        a.heard.trim().isEmpty) {
      continue;
    }
    final before = best[a.sentenceId];
    best[a.sentenceId] =
        score != null && score > (before ?? -1) ? score : before;
  }
  return best;
}

/// 시도 기록의 합계. 음성 인식으로 한 시도만 성공률에 넣고, 직접 넘긴 건 따로 센다.
class PracticeLogSummary {
  const PracticeLogSummary({
    required this.attempts,
    required this.successes,
    required this.manualCount,
    required this.totalDuration,
    required this.bestScores,
    required this.lastScores,
  });

  /// 음성 인식으로 한 시도 수와 그중 성공 수.
  final int attempts;
  final int successes;
  final int manualCount;
  final Duration totalDuration;
  final Map<String, double> bestScores;
  final Map<String, double> lastScores;

  /// 마지막으로 따라 말한 점수가 통과선([speechPassScore]) 아래인 문장과 그
  /// 점수(100점 만점). 다시 말해 통과하면 빠진다.
  ///
  /// 옛 기록을 합친 줄에는 마지막 점수가 없다. 최고 점수까지 통과선 아래면
  /// 그것으로 본다.
  Map<String, int> get lowScores {
    const pass = speechPassScore * 100;
    final low = <String, int>{};
    for (final MapEntry(key: id, value: best) in bestScores.entries) {
      final score = lastScores[id] ?? (best > 0 ? best : null);
      if (score == null || score >= speechPassScore) continue;
      // 79.6점을 반올림해 '80점'이라고 적으면 통과한 것처럼 보인다.
      low[id] = (score * 100).round().clamp(0, pass.round() - 1);
    }
    return low;
  }

  double? get successRate => attempts == 0 ? null : successes / attempts;
  bool get isEmpty => attempts == 0 && manualCount == 0;

  factory PracticeLogSummary.build(
    List<PracticeAttempt> log, {
    Set<String>? sentenceIds,
  }) {
    final sorted = log
        .where((a) => sentenceIds == null || sentenceIds.contains(a.sentenceId))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    var attempts = 0;
    var successes = 0;
    var manual = 0;
    var durationMs = 0;
    final best = <String, double>{};
    final last = <String, double>{};
    // 합친 줄보다 앞선 시도는 이미 그 줄에 들어 있다. 아직 안 합친 다른 기기의
    // 기록과 섞여도 두 번 세지 않는다. 최고 점수만 함께 본다.
    final folds = <String, PracticeAttempt>{
      for (final a in sorted)
        if (a.folded != null) a.sentenceId: a,
    };
    for (final a in sorted) {
      final score = a.score;
      if (score != null && score > (best[a.sentenceId] ?? -1)) {
        best[a.sentenceId] = score;
      }
      final fold = folds[a.sentenceId];
      if (identical(a, fold)) {
        durationMs += a.durationMs;
        attempts += a.folded!.attempts;
        successes += a.folded!.successes;
        manual += a.folded!.manualCount;
        continue;
      }
      if (fold != null && !a.at.isAfter(fold.at)) continue;
      durationMs += a.durationMs;
      if (a.manual) {
        manual++;
        continue;
      }
      attempts++;
      if (a.success) successes++;
      // 마이크만 켜고 아무 말도 안 한 시도는 못 말한 것이 아니다.
      if (score != null && (score > 0 || a.heard.trim().isNotEmpty)) {
        last[a.sentenceId] = score;
      }
    }
    return PracticeLogSummary(
      attempts: attempts,
      successes: successes,
      manualCount: manual,
      totalDuration: Duration(milliseconds: durationMs),
      bestScores: best,
      lastScores: last,
    );
  }
}
