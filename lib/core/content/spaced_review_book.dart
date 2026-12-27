// 간격 반복 기록 한 권(사용자 요청 2026-12-02: "문장도 단어처럼 복습").
//
// 단어 복습(`WordReviewStore`)이 쓰던 기록 읽기·쓰기를 떼어 냈다. 간격 계산(SM-2)은
// 그대로 `WordReviewStore`의 함수들을 쓴다 - 문장과 단어가 **같은 규칙**으로 벌어진다.
// 권마다 키 앞머리와 '바뀌었다' 알림만 다르다.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/word_review_store.dart';

class SpacedReviewBook {
  SpacedReviewBook({required this.keyPrefix, required this.revision});

  /// 기기 저장소 키의 앞머리. 뒤에 계정 id가 붙는다.
  final String keyPrefix;

  /// 기록이 바뀔 때마다 올린다. 목록·카드가 듣고 다시 센다.
  final ValueNotifier<int> revision;

  String keyFor(String accountId) => '$keyPrefix$accountId';

  Future<Map<String, WordReview>> loadAll(String accountId) async {
    final prefs = await SharedPreferences.getInstance();
    return _decode(prefs.getString(keyFor(accountId)));
  }

  /// 저장된 글을 기록으로 읽는다. 없거나 깨졌으면 빈 기록.
  static Map<String, WordReview> _decode(String? raw) {
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final entry in decoded.entries)
          if (entry.key is String && entry.value is Map)
            entry.key as String: _fromJson(entry.value as Map),
      };
    } catch (_) {
      return {};
    }
  }

  static WordReview _fromJson(Map json) {
    DateTime? time(String key) => json[key] is int
        ? DateTime.fromMillisecondsSinceEpoch(json[key] as int)
        : null;
    // 칸이 생기기 전 기록에는 없다. 없거나 이상하면 0.
    int count(String key) =>
        json[key] is int && (json[key] as int) > 0 ? json[key] as int : 0;
    return WordReview(
      step: json['step'] is int ? json['step'] as int : 0,
      dueAt: time('dueAt'),
      lastReviewedAt: time('lastReviewedAt'),
      // 숫자가 아니면 없는 것으로 친다. 여기서 터지면 기록 전체가 빈 것으로
      // 읽히고, 그 뒤의 저장 한 번이 나머지 기록을 모두 지운다(2026-12-11).
      ease: json['ease'] is num ? (json['ease'] as num).toDouble() : null,
      intervalDays: json['intervalDays'] is num
          ? (json['intervalDays'] as num).toInt()
          : null,
      againCount: count('againCount'),
      knownCount: count('knownCount'),
      easyCount: count('easyCount'),
      gamePlays: _gamePlaysOf(json[gamePlaysField]),
      resting: json[restingField] == true,
      restChangedAt: time(restChangedField),
      rightsSinceMiss:
          json[rightsField] is int ? json[rightsField] as int : null,
    );
  }

  /// 저장된 기록에서 복습에서 뺐는지와, 그것을 바꾼 때가 든 칸의 이름. 두 기기의
  /// 기록을 합치는 쪽도 이 이름을 쓴다.
  static const String restingField = 'resting';
  static const String restChangedField = 'restChangedAt';

  /// 저장된 기록에서 [WordReview.rightsSinceMiss]가 든 칸의 이름.
  static const String rightsField = 'rightsSinceMiss';

  /// 저장된 기록에서 게임별 푼 횟수가 든 칸의 이름. 두 기기의 기록을 합치는
  /// 쪽(`progress_cloud_sync.dart`)도 이 이름으로 그 칸을 찾는다.
  static const String gamePlaysField = 'games';

  /// 게임별 푼 횟수. 칸이 생기기 전 기록에는 없다. 이상한 값은 버린다.
  static Map<String, int> _gamePlaysOf(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is int && entry.value > 0)
          entry.key as String: entry.value as int,
    };
  }

  /// 복습 결과를 남긴다. 간격과 쉬움 계수를 함께 갱신한다.
  /// [onBefore]는 답하기 전의 기록을 받는다. 되돌릴 때([restore]) 쓴다.
  Future<WordReview> record(
    String accountId,
    String itemId, {
    required ReviewRating rating,
    DateTime? now,
    bool notify = true,
    void Function(WordReview? before)? onBefore,
  }) async {
    final next = await _change(accountId, itemId, (current) {
      onBefore?.call(current);
      return _rated(
          current ?? const WordReview(), rating, now ?? DateTime.now());
    }, notify: notify);
    return next!;
  }

  /// 복습에서 빼거나([resting]) 다시 넣는다. 기한·단계는 그대로다.
  Future<void> setResting(
    String accountId,
    String itemId,
    bool resting, {
    DateTime? now,
    bool notify = true,
    void Function(WordReview? before)? onBefore,
  }) =>
      _change(accountId, itemId, (current) {
        onBefore?.call(current);
        return _copy(current ?? const WordReview(),
            resting: resting, restChangedAt: now ?? DateTime.now());
      }, notify: notify);

  /// 잘못 누른 답을 없던 일로 한다(손님 눈 목록 46 '부3', 12-27): 답하기 전의
  /// 기록 [before]를 도로 넣는다. 처음 본 것이었으면(null) 기록을 지운다.
  Future<void> restore(
    String accountId,
    String itemId,
    WordReview? before, {
    bool notify = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = keyFor(accountId);
    final all = _decode(prefs.getString(key));
    if (before == null) {
      all.remove(itemId);
    } else {
      all[itemId] = before;
    }
    await prefs.setString(key, _encode(all));
    if (notify) revision.value++;
  }

  /// [rating]으로 답한 뒤의 기록.
  static WordReview _rated(
      WordReview current, ReviewRating rating, DateTime at) {
    final rights = current.rightsSinceMiss;
    final ease = WordReviewStore.nextEase(current.easeOrDefault, rating);
    final interval = WordReviewStore.nextInterval(
      interval: current.intervalOrFromStep,
      step: current.step,
      ease: ease,
      rating: rating,
    );
    return WordReview(
      // '다시'면 단계가 처음으로 돌아간다. 화면의 점도 비워진다.
      step: rating == ReviewRating.again ? 0 : current.step + 1,
      dueAt: rating == ReviewRating.again
          ? at
          : WordReviewStore.dueDayAfter(at, interval),
      lastReviewedAt: at,
      ease: ease,
      intervalDays: interval,
      againCount: current.againCount + (rating == ReviewRating.again ? 1 : 0),
      knownCount: current.knownCount + (rating == ReviewRating.known ? 1 : 0),
      easyCount: current.easyCount + (rating == ReviewRating.easy ? 1 : 0),
      gamePlays: current.gamePlays,
      resting: current.resting,
      restChangedAt: current.restChangedAt,
      // '다시'면 단계와 함께 0이다. 따로 적지 않는다.
      rightsSinceMiss:
          rating == ReviewRating.again || rights == null ? null : rights + 1,
    );
  }

  /// [itemId]의 기록을 [change]가 돌려준 것으로 바꿔 저장한다. [change]가
  /// null을 돌려주면 아무것도 쓰지 않는다. 바꾼 기록(안 바꿨으면 null)을
  /// 돌려준다.
  ///
  /// **읽고-고치고-쓰기 사이에 기다림이 없다.** 저장소는 쓰라고 부르는
  /// 순간 기억해 둔 값을 바로 바꾸므로, 여러 쓰기를 한꺼번에 불러도 뒤의
  /// 것이 앞의 것을 읽고 이어 쓴다. 전에는 읽은 뒤 쓰기까지 두 번을 기다려,
  /// 짝 맞추기에서 두 단어를 한꺼번에 당기면 먼저 쓴 것이 덮여 사라졌다
  /// (2026-12-10).
  ///
  /// [notify]가 false면 [revision]을 올리지 않는다. 듣는 쪽(단어 탭, 홈, 서버
  /// 올리기)은 알림마다 전부 다시 읽으므로, 잇달아 여러 번 쓰는 쪽은 꺼 두고
  /// 다 쓴 뒤 [notifyChanged]를 한 번 부른다.
  Future<WordReview?> _change(
    String accountId,
    String itemId,
    WordReview? Function(WordReview? current) change, {
    bool notify = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = keyFor(accountId);
    final all = _decode(prefs.getString(key));
    final next = change(all[itemId]);
    if (next == null) return null;
    all[itemId] = next;
    final written = prefs.setString(key, _encode(all));
    await written;
    if (notify) revision.value++;
    return next;
  }

  /// 기록이 바뀌었다고 알린다. 알림 없이([_change]의 `notify: false`) 쓴 것을
  /// 모아서 한 번에 알릴 때 쓴다.
  void notifyChanged() => revision.value++;

  /// 아직 기한이 안 된 것을 오늘 복습할 것으로 당긴다(2026-12-10, 사용자 결정:
  /// 단어 게임에서 틀린 단어를 오늘 복습에 올린다).
  ///
  /// **기한만** [now]로 당긴다. 단계·간격·쉬움 계수·답 횟수는 그대로 둔다 —
  /// 복습에서 '다시'를 고른 것과 달리 등급이 내려가지 않는다. 복습 창에서
  /// 그 단어를 다시 보고 고른 답이 그 뒤를 정한다.
  ///
  /// 이미 기한이 됐거나 복습한 적이 없으면(둘 다 이미 오늘 볼 것이다) 아무것도
  /// 하지 않고 false를 돌려준다. 복습에서 뺀 것이면 다시 넣는다 - 틀렸으니 다
  /// 외운 것이 아니다.
  Future<bool> bringForward(
    String accountId,
    String itemId, {
    DateTime? now,
    bool notify = true,
  }) async {
    final at = now ?? DateTime.now();
    try {
      final changed = await _change(accountId, itemId, (current) {
        if (current == null || WordReview.isDue(current, at)) return null;
        return current.resting
            ? _copy(current, dueAt: at, resting: false, restChangedAt: at)
            : _copy(current, dueAt: at);
      }, notify: notify);
      return changed != null;
    } catch (_) {
      // 적지 못해도 게임은 이어진다. 게임은 이 일이 끝나기를 기다리지 않아,
      // 여기서 받지 않으면 오류를 받을 곳이 없다. 당기지 못한 것으로 친다.
      return false;
    }
  }

  /// 게임 [game]에서 이것을 한 번 푼 것으로 센다(2026-12-10, 사용자 요청).
  /// 기한·단계·간격은 그대로 둔다. 복습한 적 없는 것은 횟수만 든 기록이
  /// 생긴다 — 기한이 없으므로 여전히 '처음 보는 것'이다.
  ///
  /// 틀렸던 것이면 [WordReview.rightsSinceMiss]가 하나 는다. 이 판에서 틀렸으면
  /// [right]를 false로 준다. 답을 매기자마자 불러 아직 모르면 그냥 두고, 이어서
  /// [countGameMiss]를 부르면 0으로 돌아간다.
  ///
  /// 썼으면 true. 적지 못했으면 false다.
  Future<bool> countGamePlay(
    String accountId,
    String itemId, {
    required String game,
    bool right = true,
    bool notify = true,
  }) async {
    try {
      await _change(accountId, itemId, (current) {
        final record = current ?? const WordReview();
        return _copy(record,
            gamePlays: {
              ...record.gamePlays,
              game: record.gamePlayCount(game) + 1,
            },
            rightsSinceMiss: record.missCount == 0 || !right
                ? null
                : (record.rightsSinceMiss ?? record.step) + 1);
      }, notify: notify);
      return true;
    } catch (_) {
      // 적지 못해도 게임은 이어진다(위 [bringForward]와 같은 까닭).
      return false;
    }
  }

  /// 게임에서 이것을 틀린 것으로 센다. 기한과 단계는 그대로다. 썼으면 true.
  Future<bool> countGameMiss(String accountId, String itemId,
      {bool notify = true}) async {
    try {
      await _change(accountId, itemId, (current) {
        final record = current ?? const WordReview();
        return _copy(record,
            gamePlays: {
              ...record.gamePlays,
              WordReview.gameMissKey: record.gameMissCount + 1,
            },
            rightsSinceMiss: 0);
      }, notify: notify);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// [current]에서 기한, 게임 횟수, 복습에서 뺐는지만 바꾼 기록.
  static WordReview _copy(
    WordReview current, {
    DateTime? dueAt,
    Map<String, int>? gamePlays,
    bool? resting,
    DateTime? restChangedAt,
    int? rightsSinceMiss,
  }) =>
      WordReview(
        step: current.step,
        dueAt: dueAt ?? current.dueAt,
        lastReviewedAt: current.lastReviewedAt,
        ease: current.ease,
        intervalDays: current.intervalDays,
        againCount: current.againCount,
        knownCount: current.knownCount,
        easyCount: current.easyCount,
        gamePlays: gamePlays ?? current.gamePlays,
        resting: resting ?? current.resting,
        restChangedAt: restChangedAt ?? current.restChangedAt,
        rightsSinceMiss: rightsSinceMiss ?? current.rightsSinceMiss,
      );

  /// 기록을 저장할 글로 바꾼다.
  static String _encode(Map<String, WordReview> all) => jsonEncode({
        for (final e in all.entries)
          e.key: {
            'step': e.value.step,
            if (e.value.ease != null) 'ease': e.value.ease,
            if (e.value.intervalDays != null)
              'intervalDays': e.value.intervalDays,
            if (e.value.dueAt != null)
              'dueAt': e.value.dueAt!.millisecondsSinceEpoch,
            if (e.value.lastReviewedAt != null)
              'lastReviewedAt': e.value.lastReviewedAt!.millisecondsSinceEpoch,
            if (e.value.againCount > 0) 'againCount': e.value.againCount,
            if (e.value.knownCount > 0) 'knownCount': e.value.knownCount,
            if (e.value.easyCount > 0) 'easyCount': e.value.easyCount,
            if (e.value.gamePlays.isNotEmpty) gamePlaysField: e.value.gamePlays,
            if (e.value.resting) restingField: true,
            if (e.value.restChangedAt != null)
              restChangedField: e.value.restChangedAt!.millisecondsSinceEpoch,
            if (e.value.rightsSinceMiss != null)
              rightsField: e.value.rightsSinceMiss,
          },
      });

  /// [now] 기준으로 복습할 것. 기한이 지난 것부터, 처음 보는 것은 뒤에.
  static List<T> dueOf<T>(
    List<T> items,
    String Function(T) idOf,
    Map<String, WordReview> reviews,
    DateTime now,
  ) {
    final due = items
        .where((item) => WordReview.isDue(reviews[idOf(item)], now))
        .toList();
    due.sort((a, b) {
      final da = reviews[idOf(a)]?.dueAt, db = reviews[idOf(b)]?.dueAt;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return due;
  }
}
