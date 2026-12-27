import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/widgets.dart';
import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/core/content/spaced_review_book.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/progress_transfer.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart' show WordReview;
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
///   가면 바로. 그 사이 다른 기기가 올린 것이 있으면 덮지 않고 합쳐서 올리고,
///   합친 것을 이 기기에도 적는다
/// - 언제 받나: 로그인 직후와 한참 떠났다 돌아왔을 때([refresh]). 받아서 이 기기
///   것과 [mergeProgressValue]로 합치고, 합친 것을 다시 올린다. **받기 전에는
///   올리지 않는다** - 못 받았으면 다음에 올릴 때나 앱으로 돌아왔을 때 받기부터
///   다시 한다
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

  /// 이 계정의 서버 기록을 받아 합쳤는지.
  ///
  /// 새 폰에서 로그인한 순간 망이 흔들려 못 받으면, 그 뒤 연습 한 번이 거의 빈
  /// 기록으로 서버의 XP·달력·복습을 덮었다(안드로이드 점검 208번).
  bool _pulled = false;

  /// 서버 기록을 아직 못 받은 계정. 다 받으면 null.
  ///
  /// 이 폰에 기록이 하나도 없는데 이것이 켜져 있으면 '모른다'이지 '없다'가
  /// 아니다. 새 폰에서 Lv.9인 사람이 'Lv.1', '0 / 5번'을 봤다(손님 눈 목록 38
  /// '테2', 12-26 에뮬레이터).
  final ValueNotifier<String?> waiting = ValueNotifier(null);

  /// 못 받았을 때 서버가 다시 닿는지 지켜본다.
  StreamSubscription<Object?>? _serverBack;
  int _serverBackTries = 0;

  /// 이 기기가 아는 서버 값(기기 키마다 그 글). 이 기기 값이 이것과 같으면 올릴
  /// 것이 없고, 서버 값이 이것과 다르면 그 사이 **다른 기기가 올린 것**이다.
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
    final next = (uid != null && isCloudAccountId(uid)) ? uid : null;
    waiting.value = next;
    await flush();
    _uid = next;
    unawaited(_serverBack?.cancel());
    _serverBack = null;
    _serverBackTries = 0;
    _lastSynced.clear();
    _pulled = false;
    _listen(_uid != null);
    final current = _uid;
    if (current == null) return;
    try {
      await _sync(current);
    } catch (e) {
      // 받지 못해도 기기 기록은 그대로다. 다음에 바뀔 때 받기부터 다시 한다.
      AppLogger.w('[ProgressCloudSync] 로그인 동기화 실패: $e');
      _retryWhenServerIsBack(current);
    }
  }

  /// 서버 것을 다시 받는다. 앱을 한참 떠났다 돌아왔을 때 부른다.
  ///
  /// 전에는 로그인할 때(앱을 켤 때) 한 번만 받았다. 앱을 끄지 않고 며칠 쓰는
  /// 사람이 태블릿에서 오늘 목표를 다 채워도 폰의 홈은 '0 / 5번'이었다(손님 눈
  /// 목록 39 '바3', 12-26).
  Future<void> refresh() async {
    if (_uid == null) return;
    _pulled = false;
    _serverBackTries = 0;
    await flush();
  }

  /// 아직 못 받았으면 받아서 합치고, 그다음에 올린다.
  Future<void> _sync(String uid) async {
    if (!_pulled) {
      await pull(uid);
      if (_uid != uid) return;
      _pulled = true;
      if (waiting.value == uid) waiting.value = null;
    }
    await push(uid);
  }

  void _listen(bool on) {
    if (on == _listening) return;
    _listening = on;
    final sources = <Listenable>[
      PracticeCalendar.revision,
      parrotXpRevision,
      SentenceActivityStore.activityRevision,
      SentenceActivityStore.revision,
      SentenceReviewStore.revision,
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
    } else if (state == AppLifecycleState.resumed && !_pulled) {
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
      await _sync(uid);
    } catch (e) {
      AppLogger.w('[ProgressCloudSync] 올리기 실패: $e');
      _retryWhenServerIsBack(uid);
    }
  }

  /// 인터넷이 돌아오면 바로 다시 받는다. 전에는 다음 연습이나 앱으로 돌아올
  /// 때까지 기다려서, 화면을 보고 있는 사람에게는 끝내 안 왔다.
  void _retryWhenServerIsBack(String uid) {
    if (_pulled || _uid != uid || _serverBack != null) return;
    // 인터넷 말고 다른 까닭으로 못 받는 것이면 끝없이 되풀이하지 않는다.
    if (_serverBackTries++ >= 5) return;
    _serverBack = _ref(uid)
        .limit(1)
        .snapshots(includeMetadataChanges: true)
        .listen((snapshot) {
      if (snapshot.metadata.isFromCache) return;
      unawaited(_serverBack?.cancel());
      _serverBack = null;
      if (_uid == uid && !_pulled) unawaited(flush());
    }, onError: (_) {});
  }

  /// 이 기기의 기록 중 **바뀐 것만** 올린다. 올린 문서 수를 돌려준다.
  ///
  /// 읽고-합치고-쓰기를 한 거래(transaction)로 한다. 전에는 서버를 안 보고
  /// 덮어써서, 같은 계정을 두 기기에서 켜 두면 뒤에 올린 쪽이 앞 기기의 XP와
  /// 달력을 지웠다. 망이 없을 때 쌓아 둔 쓰기가 나중에 나가면서 덮기도 했는데,
  /// 거래는 망이 없으면 그냥 실패한다(안드로이드 점검 211번).
  Future<int> push(String uid) async {
    if (!isCloudAccountId(uid)) return 0;
    final prefs = await _prefs();
    final changed = <String, Object>{
      for (final prefix in progressKeyPrefixes)
        if (prefs.get('$prefix$uid') case final Object local
            when _fits(prefix, _textOf(local)) &&
                _textOf(local) != _lastSynced['$prefix$uid'])
          prefix: local,
    };
    if (changed.isEmpty) return 0;

    var count = 0;
    final settled = await _db.runTransaction((tx) async {
      count = 0;
      final docs = {
        for (final prefix in changed.keys)
          prefix: await tx.get(_ref(uid).doc(docIdFor(prefix))),
      };
      final result = <String, Object>{};
      for (final MapEntry(key: prefix, value: local) in changed.entries) {
        final key = '$prefix$uid';
        final server = decodeProgressValue(docs[prefix]!.data()?[valueField]);
        final value = mergeProgressValue(key, local, server,
            base: _valueOf(_lastSynced[key]))!;
        if (!_fits(prefix, _textOf(value))) continue;
        result[key] = value;
        if (_textOf(value) == _textOf(server)) continue;
        tx.set(_ref(uid).doc(docIdFor(prefix)), {
          valueField: encodeProgressValue(value),
          updatedAtField: FieldValue.serverTimestamp(),
        });
        count++;
      }
      return result;
    });

    var adopted = false;
    for (final MapEntry(:key, :value) in settled.entries) {
      _lastSynced[key] = _textOf(value)!;
      final sent = changed[key.substring(0, key.length - uid.length)];
      // 다른 기기 것이 안 섞였으면 이 기기에 적을 것이 없다.
      if (_same(sent, value)) continue;
      // 올리는 사이에 더 연습했으면 그것도 지킨다.
      final now = prefs.get(key);
      final merged = mergeProgressValue(key, now, value, base: sent);
      if (_same(now, merged)) continue;
      if (await writeProgressValue(prefs, key, merged)) adopted = true;
    }
    if (adopted) notifyScreens();
    return count;
  }

  /// 서버 기록을 받아 이 기기 것과 합친다. 바꾼 칸 수를 돌려준다.
  ///
  /// 서버에서만 읽는다. 망이 없으면 Firestore는 목록 읽기에 오류 대신 빈 결과를
  /// 주는데, 그러면 '서버에 기록이 없다'로 알고 빈 기록을 올리게 된다.
  Future<int> pull(String uid) async {
    if (!isCloudAccountId(uid)) return 0;
    final snapshot =
        await _ref(uid).get(const GetOptions(source: Source.server));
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
      // 처음 받는 것이 아니면 마지막으로 맞춘 값을 안다. 한쪽만 바꾼 것은 바꾼
      // 쪽을 따른다(올릴 때와 같다).
      final merged = mergeProgressValue(key, local, server,
          base: _valueOf(_lastSynced[key]));
      if (merged == null) continue;
      // 합친 값이 이것과 다르면(이 기기가 더 많이 했으면) 다음 올리기가 올린다.
      _lastSynced[key] = _textOf(server)!;
      if (_same(local, merged)) continue;
      if (await writeProgressValue(prefs, key, merged)) written++;
    }
    if (written > 0) notifyScreens();
    return written;
  }

  /// 다른 기기의 기록이 들어왔다. 화면이 다시 읽게 알린다.
  static void notifyScreens() {
    PracticeCalendar.revision.value++;
    parrotXpRevision.value++;
    SentenceActivityStore.activityRevision.value++;
    SentenceReviewStore.revision.value++;
    PracticeLogStore.revision.value++;
    MyWordStore.revision.value++;
  }

  /// 서버에 적는 꼴의 글. 두 값이 같은지, 얼마나 큰지 이것으로 본다. 올릴 수
  /// 없는 종류면 null.
  static String? _textOf(Object? value) {
    final encoded = encodeProgressValue(value);
    return encoded == null ? null : jsonEncode(encoded);
  }

  static Object? _valueOf(String? text) =>
      text == null ? null : decodeProgressValue(jsonDecode(text));

  static bool _same(Object? a, Object? b) => _textOf(a) == _textOf(b);

  /// 한 문서에 들어가는 크기인지. Firestore는 글자 수가 아니라 바이트로 센다
  /// (한글 한 자가 3바이트).
  static bool _fits(String prefix, String? text) {
    if (text == null) return false;
    if (utf8.encode(text).length <= maxEncodedBytes) return true;
    AppLogger.w('[ProgressCloudSync] 너무 커서 올리지 않는다: $prefix');
    return false;
  }
}

/// 두 기기의 같은 기록을 합친다. [key]로 무엇을 합치는지 가린다.
///
/// [base]는 둘이 갈라지기 전의 값이다(모르면 null). 알면 **한쪽만 바꾼 것은 바꾼
/// 쪽**을 따른다. 둘 다 바꿨거나 모르면:
///
/// - 한쪽에만 있으면 그대로. 기록은 지우는 일이 없으므로 '없다'는 '아직 못
///   봤다'다
/// - 쌓이기만 하는 수(XP·누적)는 **큰 쪽**
/// - JSON 사전(`날짜→수`, `id→기록`)은 둘을 합친다. 같은 자리가 겹치면 수는 큰
///   쪽, 기록은 **더 최근에 한 쪽**(`lastReviewedAt` 등), 못 가리면 이 기기 것
/// - 하루치 장부(`day` 칸이 있는 것)는 섞지 않고 더 늦은 날 것
/// - JSON 목록(연습 로그)은 이 기기 것에 서버에만 있는 것을 더해 시각 차례로
/// - 그 밖(목표 같은 설정)은 **이 기기 것**
Object? mergeProgressValue(
  String key,
  Object? local,
  Object? server, {
  Object? base,
}) {
  if (local == null) return server;
  if (server == null) return local;
  if (base != null) {
    if (ProgressCloudSync._same(local, base)) return server;
    if (ProgressCloudSync._same(server, base)) return local;
  }

  final isCounter =
      ProgressCloudSync.counterPrefixes.any((prefix) => key.startsWith(prefix));
  if (isCounter && local is num && server is num) {
    final bigger = local >= server ? local : server;
    return local is int ? bigger.round() : bigger.toDouble();
  }

  if (local is String && server is String) {
    final Object? l;
    final Object? s;
    final Object? b;
    try {
      l = jsonDecode(local);
      s = jsonDecode(server);
      b = base is String ? jsonDecode(base) : null;
    } catch (_) {
      return local;
    }
    if (l is Map && s is Map) {
      if ((l['day'], s['day']) case (final String ld, final String sd)
          when ld != sd) {
        return isLaterKstDay(ld, sd) ? local : server;
      }
      final merged = <String, Object?>{
        for (final e in s.entries) '${e.key}': e.value,
      };
      for (final e in l.entries) {
        final k = '${e.key}';
        merged[k] = merged.containsKey(k)
            ? _pickInner(key, e.value, merged[k], b is Map ? b[k] : null)
            : e.value;
      }
      return jsonEncode(merged);
    }
    if (l is List && s is List) {
      final seen = {for (final one in l) jsonEncode(one)};
      return jsonEncode(_inTimeOrder([
        ...l,
        for (final one in s)
          if (seen.add(jsonEncode(one))) one,
      ]));
    }
  }
  return local;
}

/// 시각(`at`)이 있는 기록이면 옛것부터 둔다. 연습 로그는 넘치면 앞에서부터
/// 버리므로, 뒤섞여 있으면 새 기록이 버려진다.
List<Object?> _inTimeOrder(List<Object?> all) {
  num? at(Object? one) => switch (one) {
        {'at': final num at} => at,
        _ => null,
      };
  if (all.any((one) => at(one) == null)) return all;
  // 시각이 같으면 글로 정한다. 어느 기기에서 합쳐도 같은 차례가 된다.
  return all
    ..sort((a, b) {
      final byTime = at(a)!.compareTo(at(b)!);
      return byTime != 0 ? byTime : jsonEncode(a).compareTo(jsonEncode(b));
    });
}

/// 사전 안 같은 자리가 겹칠 때. [local]이 이 기기 것, [base]는 갈라지기 전 것.
Object? _pickInner(String key, Object? local, Object? server, Object? base) {
  final (localText, serverText) = (jsonEncode(local), jsonEncode(server));
  if (localText == serverText) return server;
  if (base != null) {
    final before = jsonEncode(base);
    if (localText == before) return server;
    if (serverText == before) return local;
  }
  if (local is num && server is num) return local >= server ? local : server;
  if (local is Map && server is Map) {
    final picked = _newerRecord(local, server);
    return key.startsWith(SentenceActivityStore.keyPrefix)
        ? _withActivity(picked, local, server, base)
        : _withResting(_withGamePlays(picked, local, server), local, server);
  }
  return local;
}

/// 고른 문장 기록 [picked]에 다른 쪽에서 쌓은 수와 메모를 지켜 넣는다.
///
/// 전에는 '더 최근에 연습한 쪽'만 통째로 남겨, 폰에서 20번 연습한 문장을
/// 태블릿에서 한 번 하면 친밀도가 1번짜리가 되고 폰에서 쓴 메모가 사라졌다
/// (안드로이드 점검 211번). 쌓이는 수는 큰 쪽, 메모·좋아요·루틴은 [base]를 알면
/// 바꾼 쪽이다. 메모는 모를 때도 빈 쪽이 지우지 않는다.
Map _withActivity(Map picked, Map local, Map server, Object? base) {
  SentenceActivity read(Object? raw) => SentenceActivity.fromJson(
      raw is Map ? Map<String, dynamic>.from(raw) : null);
  final (l, s, p) = (read(local), read(server), read(picked));
  final b = base is Map ? read(base) : null;

  T changed<T>(T Function(SentenceActivity a) field) {
    if (b == null) return field(p);
    if (field(l) == field(b)) return field(s);
    if (field(s) == field(b)) return field(l);
    return field(p);
  }

  int? larger(int? one, int? other) => switch ((one, other)) {
        (final int one, final int other) => math.max(one, other),
        _ => one ?? other,
      };

  final memo = changed((a) => a.memo);
  return p
      .copyWith(
        parrotSpeakCount: math.max(l.parrotSpeakCount, s.parrotSpeakCount),
        practiceCount: math.max(l.practiceCount, s.practiceCount),
        // 옛 기록에는 점수 칸이 없고 횟수로 읽는다. 둘 다 없으면 없는 채로 둔다.
        practicePoints: l.practicePoints == null && s.practicePoints == null
            ? null
            : math.max(l.practiceScore, s.practiceScore),
        listenCount: math.max(l.listenCount, s.listenCount),
        listenPoints: l.listenPoints == null && s.listenPoints == null
            ? null
            : math.max(l.listenScore, s.listenScore),
        topLevel: larger(l.topLevel, s.topLevel),
        liked: changed((a) => a.liked),
        routineEnabled: changed((a) => a.routineEnabled),
        memo: b == null && memo.isEmpty
            ? (l.memo.isEmpty ? s.memo : l.memo)
            : memo,
      )
      .toJson();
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

/// 고른 기록 [picked]에, 복습에서 뺐는지를 **나중에 바꾼 쪽**의 것으로 넣는다
/// (손님 눈 목록 46 '무3', 12-27). 빼고 넣는 것도 게임처럼 `lastReviewedAt`을 바꾸지
/// 않아, 그대로 두면 폰에서 뺀 단어가 태블릿의 기록에 덮여 다시 나온다.
Map _withResting(Map picked, Map local, Map server) {
  const resting = SpacedReviewBook.restingField;
  const changedAt = SpacedReviewBook.restChangedField;
  num at(Map side) => side[changedAt] is num ? side[changedAt] as num : 0;
  final later = at(server) > at(local) ? server : local;
  if (at(later) == at(picked)) return picked;
  return {
    for (final entry in picked.entries)
      if (entry.key != resting) entry.key: entry.value,
    if (later[resting] == true) resting: true,
    changedAt: later[changedAt],
  };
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
  // 게임에서 더 많이 틀린 쪽을 골랐으면 그 뒤에 맞힌 횟수도 그쪽 것이다.
  int misses(Map side) => switch (side[field]) {
        {WordReview.gameMissKey: final int count} => count,
        _ => 0,
      };
  final behind = [local, server].where((side) => misses(side) > misses(picked));
  final rights = behind.isEmpty
      ? picked[SpacedReviewBook.rightsField]
      : behind.first[SpacedReviewBook.rightsField];
  return {
    ...picked,
    field: plays,
    if (rights != null) SpacedReviewBook.rightsField: rights,
  };
}
