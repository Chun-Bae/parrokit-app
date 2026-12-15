import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:parrokit/core/content/spaced_review_book.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 익힌 기록을 서버에도 둔다(사용자 요청 2026-12-02).
///
/// 앵무새 XP·레벨, 연습 달력·목표, 단어 복습 진도, 문장 친밀도·메모·좋아요는
/// 모두 이 기기(SharedPreferences)에만 있었다. 그래서 **앱을 지우거나 폰을
/// 바꾸면** 백업 파일을 챙기지 않는 한 레벨과 기록이 처음부터였다.
///
/// 담는 키는 백업과 **같다**(`progress_transfer.dart`의 [progressKeyPrefixes]).
/// 값의 종류(int·double·글·목록)를 지키는 꺼내기·넣기도 백업 것을 그대로 쓴다.
///
/// - 어디에: `users/{uid}/progress/{기록 이름}` - 기록 하나에 문서 하나.
///   탈퇴하면 서버가 `users/{uid}`를 통째로 지우므로 함께 지워진다
/// - 언제 올리나: 기록이 바뀌면 [pushDelay] 모았다가 **바뀐 것만**. 앱이 뒤로
///   가면 바로
/// - 언제 받나: 로그인 직후. 받아서 이 기기 것과 [mergeProgressValue]로 합치고,
///   합친 것을 다시 올린다
/// - 로그인 안 한 사람(`guest`)은 지금처럼 기기에만 둔다
class ProgressCloudSync with WidgetsBindingObserver {
  ProgressCloudSync({
    FirebaseFirestore? firestore,
    Future<SharedPreferences> Function()? prefs,
  })  : _firestore = firestore,
        _prefs = prefs ?? SharedPreferences.getInstance;

  static final ProgressCloudSync instance = ProgressCloudSync();

  /// `users/{uid}` 아래 컬렉션 이름. 규칙(`firestore.rules`)과 같아야 한다.
  static const String collection = 'progress';

  /// 서버 문서의 값 칸. 규칙이 이 두 칸만 받는다.
  static const String valueField = 'value';
  static const String updatedAtField = 'updatedAt';

  /// 바뀐 뒤 올리기까지 기다리는 시간. 연습 한 번마다 쓰지 않으려고 모은다.
  static const Duration pushDelay = Duration(seconds: 5);

  /// Firestore 문서 한 개는 1MB까지다. 넘을 만큼 큰 기록은 올리지 않고 남긴다.
  static const int maxEncodedBytes = 900 * 1024;

  /// 쌓이기만 하는 수. 두 기기 값이 다르면 **큰 쪽**이 맞다.
  static const List<String> counterPrefixes = [
    'parrokit.parrot.xp.v2.',
    'parrokit.speaking.xp.v1.',
    'parrokit.practice.total.v1.',
  ];

  /// 안쪽 기록끼리 겹칠 때 '더 최근 것'을 가리는 칸.
  static const List<String> recencyFields = [
    'lastReviewedAt',
    'lastPracticedAt',
    'updatedAt',
  ];

  final FirebaseFirestore? _firestore;
  final Future<SharedPreferences> Function() _prefs;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  /// 지금 붙어 있는 계정. 없으면 아무것도 하지 않는다.
  String? _uid;
  Timer? _pushTimer;
  bool _listening = false;

  /// 마지막으로 올린(또는 받은) 값. 같으면 다시 쓰지 않는다.
  final Map<String, String> _lastSynced = {};

  /// 이 계정의 진도 키(접두 + uid).
  static List<String> keysFor(String uid) =>
      [for (final prefix in progressKeyPrefixes) '$prefix$uid'];

  /// 키 → 서버 문서 id. `parrokit.parrot.xp.v2.<uid>` → `parrot.xp.v2`.
  static String docIdFor(String prefix) {
    var id = prefix;
    if (id.startsWith('parrokit.')) id = id.substring('parrokit.'.length);
    if (id.endsWith('.')) id = id.substring(0, id.length - 1);
    return id;
  }

  CollectionReference<Map<String, dynamic>> _ref(String uid) =>
      _db.collection('users').doc(uid).collection(collection);

  /// 계정에 붙는다. 로그인할 때 받고 합치고 올린다. null이면 떨어진다.
  Future<void> attach(String? uid) async {
    if (uid == _uid) return;
    await flush();
    _uid = (uid != null && isCloudAccountId(uid)) ? uid : null;
    _lastSynced.clear();
    _listen(_uid != null);
    final current = _uid;
    if (current == null) return;
    try {
      await pull(current);
      if (_uid != current) return;
      await push(current);
    } catch (e) {
      // 받지 못해도 기기 기록은 그대로다. 다음에 바뀔 때 다시 올린다.
      AppLogger.w('[ProgressCloudSync] 로그인 동기화 실패: $e');
    }
  }

  void _listen(bool on) {
    if (on == _listening) return;
    _listening = on;
    final sources = <Listenable>[
      PracticeCalendar.revision,
      parrotXpRevision,
      SentenceActivityStore.activityRevision,
      SentenceActivityStore.revision,
      PracticeLogStore.revision,
      // 단어 복습을 적으면 이것이 오른다(WordReviewStore.record).
      MyWordStore.revision,
    ];
    for (final source in sources) {
      if (on) {
        source.addListener(_schedulePush);
      } else {
        source.removeListener(_schedulePush);
      }
    }
    final binding = WidgetsBinding.instance;
    if (on) {
      binding.addObserver(this);
    } else {
      binding.removeObserver(this);
    }
  }

  void _schedulePush() {
    if (_uid == null) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(pushDelay, () => unawaited(flush()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(flush());
    }
  }

  /// 기다리던 올리기를 지금 한다.
  Future<void> flush() async {
    _pushTimer?.cancel();
    _pushTimer = null;
    final uid = _uid;
    if (uid == null) return;
    try {
      await push(uid);
    } catch (e) {
      AppLogger.w('[ProgressCloudSync] 올리기 실패: $e');
    }
  }

  /// 이 기기의 기록 중 **바뀐 것만** 올린다. 올린 문서 수를 돌려준다.
  Future<int> push(String uid) async {
    if (!isCloudAccountId(uid)) return 0;
    final prefs = await _prefs();
    final batch = _db.batch();
    var count = 0;
    for (final prefix in progressKeyPrefixes) {
      final key = '$prefix$uid';
      final encoded = encodeProgressValue(prefs.get(key));
      if (encoded == null) continue;
      final text = jsonEncode(encoded);
      if (text.length > maxEncodedBytes) {
        AppLogger.w('[ProgressCloudSync] 너무 커서 올리지 않는다: $prefix');
        continue;
      }
      final docId = docIdFor(prefix);
      if (_lastSynced[docId] == text) continue;
      batch.set(_ref(uid).doc(docId), {
        valueField: encoded,
        updatedAtField: FieldValue.serverTimestamp(),
      });
      _lastSynced[docId] = text;
      count++;
    }
    if (count > 0) await batch.commit();
    return count;
  }

  /// 서버 기록을 받아 이 기기 것과 합친다. 바꾼 칸 수를 돌려준다.
  Future<int> pull(String uid) async {
    if (!isCloudAccountId(uid)) return 0;
    final snapshot = await _ref(uid).get();
    final byDoc = {for (final doc in snapshot.docs) doc.id: doc.data()};
    final prefs = await _prefs();
    var written = 0;
    for (final prefix in progressKeyPrefixes) {
      final docId = docIdFor(prefix);
      final data = byDoc[docId];
      if (data == null) continue;
      final server = decodeProgressValue(data[valueField]);
      if (server == null) continue;
      final key = '$prefix$uid';
      final local = prefs.get(key);
      final merged = mergeProgressValue(key, local, server);
      if (merged == null) continue;
      final mergedText = jsonEncode(encodeProgressValue(merged));
      // 서버와 같아진 값은 다시 올릴 까닭이 없다.
      if (mergedText == jsonEncode(encodeProgressValue(server))) {
        _lastSynced[docId] = mergedText;
      }
      if (_same(local, merged)) continue;
      if (await writeProgressValue(prefs, key, merged)) written++;
    }
    if (written > 0) {
      // 화면이 다시 읽게 알린다.
      PracticeCalendar.revision.value++;
      parrotXpRevision.value++;
      SentenceActivityStore.activityRevision.value++;
      MyWordStore.revision.value++;
    }
    return written;
  }

  static bool _same(Object? a, Object? b) =>
      jsonEncode(encodeProgressValue(a)) == jsonEncode(encodeProgressValue(b));
}

/// 두 기기의 같은 기록을 합친다. [key]로 무엇을 합치는지 가린다.
///
/// - 한쪽에만 있으면 그대로
/// - 쌓이기만 하는 수(XP·누적)는 **큰 쪽**
/// - JSON 사전(`날짜→수`, `id→기록`)은 둘을 합친다. 같은 자리가 겹치면 수는 큰
///   쪽, 기록은 **더 최근에 한 쪽**(`lastReviewedAt` 등), 못 가리면 이 기기 것
/// - JSON 목록(연습 로그)은 이 기기 것에 서버에만 있는 것을 덧붙인다
/// - 그 밖(목표 같은 설정)은 **이 기기 것**
Object? mergeProgressValue(String key, Object? local, Object? server) {
  if (local == null) return server;
  if (server == null) return local;

  final isCounter =
      ProgressCloudSync.counterPrefixes.any((prefix) => key.startsWith(prefix));
  if (isCounter && local is num && server is num) {
    final bigger = local >= server ? local : server;
    return local is int ? bigger.round() : bigger.toDouble();
  }

  if (local is String && server is String) {
    final Object? l;
    final Object? s;
    try {
      l = jsonDecode(local);
      s = jsonDecode(server);
    } catch (_) {
      return local;
    }
    if (l is Map && s is Map) {
      final merged = <String, Object?>{
        for (final e in s.entries) '${e.key}': e.value,
      };
      for (final e in l.entries) {
        final k = '${e.key}';
        merged[k] =
            merged.containsKey(k) ? _pickInner(e.value, merged[k]) : e.value;
      }
      return jsonEncode(merged);
    }
    if (l is List && s is List) {
      final seen = {for (final one in l) jsonEncode(one)};
      return jsonEncode([
        ...l,
        for (final one in s)
          if (seen.add(jsonEncode(one))) one,
      ]);
    }
  }
  return local;
}

/// 사전 안 같은 자리가 겹칠 때. [local]이 이 기기 것.
Object? _pickInner(Object? local, Object? server) {
  if (local is num && server is num) return local >= server ? local : server;
  if (local is Map && server is Map) {
    return _withGamePlays(_newerRecord(local, server), local, server);
  }
  return local;
}

/// 두 기록 가운데 더 최근에 한 쪽. 못 가리면 이 기기 것([local]).
Map _newerRecord(Map local, Map server) {
  for (final field in ProgressCloudSync.recencyFields) {
    final l = local[field];
    final s = server[field];
    if (l is num && s is num) return s > l ? server : local;
    if (l is String && s is String) return s.compareTo(l) > 0 ? server : local;
    if (l == null && s != null) return server;
    if (l != null && s == null) return local;
  }
  return local;
}

/// 고른 기록 [picked]에 **게임별 푼 횟수를 두 쪽에서 모아** 넣는다(2026-12-12).
///
/// 푼 횟수는 쌓이기만 하는 수라 게임마다 큰 쪽이 맞다(XP와 같은 까닭). 게임은
/// `lastReviewedAt`을 바꾸지 않으므로, '더 최근에 복습한 쪽'만 남기면 다른
/// 쪽에서 한 게임이 통째로 사라진다 - 폰에서 게임을 하고 태블릿에서 복습하면
/// 폰의 푼 횟수가 없어졌다. 두 쪽 다 그 칸이 없으면 [picked] 그대로다.
Map _withGamePlays(Map picked, Map local, Map server) {
  const field = SpacedReviewBook.gamePlaysField;
  final plays = <String, num>{};
  for (final side in [server[field], local[field]]) {
    if (side is! Map) continue;
    for (final entry in side.entries) {
      final count = entry.value;
      if (count is! num) continue;
      final had = plays['${entry.key}'];
      if (had == null || count > had) plays['${entry.key}'] = count;
    }
  }
  if (plays.isEmpty) return picked;
  return {...picked, field: plays};
}
