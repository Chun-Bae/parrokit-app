// 학습 진도를 백업에 담고 되돌리는 길(5차 566).
//
// 백업 zip은 클립 DB·영상과 문장·단어 글만 담았다. 친밀도, 캐릭터 XP,
// 단어 복습 진도, 연습 달력은 모두 SharedPreferences에 있는데 그것은
// `Library/Preferences`에 있고 백업은 `Documents`만 훑는다. 그래서
// 기기를 바꿔 복원하면 **문장은 돌아오고 익힌 기록은 처음부터**였다.
//
// 담는 것은 진도뿐이다. 알림 시각이나 재생 속도 같은 기기 설정은
// 새 기기에서 그 기기대로 두는 편이 낫고, 구글 드라이브 폴더 id처럼
// 계정에 매인 값은 옮기면 오히려 엉킨다.
//
// 키에는 계정 id가 박혀 있다(`...v1.<uid>`). 전에는 그대로 적어서, 다른
// 계정(탈퇴 뒤 새로 가입, 다른 로그인 방식)으로 복원하면 '친밀도와 연습
// 기록'을 담았다면서 하나도 안 보였다. 지금 계정 몫으로 옮겨 적는다(손님 눈
// 목록 29 '루2', 12-26). 안에 적힌 문장·단어 id도 새로 들어온 것의 id로
// 바꾼다 - 서버에 다시 넣으면 id가 새로 생긴다.

import 'dart:convert';

import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/data/models/user.dart' show isCloudAccountId;
import 'package:shared_preferences/shared_preferences.dart';

/// 백업 zip 안 진도 파일 이름.
const String progressDataFileName = 'progress.json';

/// 문장과 함께 담을 키 앞머리.
///
/// 하나하나 적는다. `parrokit.` 전부를 담으면 알림 설정과 본 적 있는
/// 안내 표시까지 따라가, 새 기기에서 끈 알림이 되살아난다.
const List<String> sentenceProgressPrefixes = [
  // 문장별 친밀도·연습·듣기·메모·좋아요
  'parrokit.sentence_activity.v1.',
  // 문장 간격 반복 복습 진도(2026-12-02)
  'parrokit.sentence_reviews.v1.',
  // 캐릭터 XP와 레벨 보따리
  'parrokit.parrot.xp.v2.',
  'parrokit.parrot.xp_day.v1.',
  'parrokit.parrot.level_rewards.v1.',
  // 옛 XP. 연습 달력이 '예전 누적 문장 수'로도 읽는다.
  'parrokit.speaking.xp.v1.',
  // 연습 기록과 달력
  'parrokit.practice_log.v1.',
  'parrokit.practice.daily_goal.v1.',
  'parrokit.practice.goals.v1.',
  'parrokit.practice.history.v1.',
  'parrokit.practice.total.v1.',
  // 크래커 하루·주·달 상한을 센 장부. 안 담으면 복원한 기기에서
  // 오늘 몫이 비어 상한을 한 번 더 받는다.
  'parrokit.practice_reward.ledger.v1.',
];

/// 단어와 함께 담을 키 앞머리.
const List<String> wordProgressPrefixes = [
  // 간격 반복 복습 진도
  'parrokit.word_reviews.v1.',
  // 달력의 단어 기록
  'parrokit.practice.word_history.v1.',
];

/// **다른 계정으로는 옮기지 않는** 키 앞머리. 레벨과 크래커 장부다.
///
/// 레벨 보따리는 계정마다 한 번 주는 것이라, 백업 파일 하나를 새 계정마다
/// 불러오면 그때마다 크래커를 받게 된다.
const List<String> accountBoundPrefixes = [
  'parrokit.parrot.xp.v2.',
  'parrokit.parrot.xp_day.v1.',
  'parrokit.parrot.level_rewards.v1.',
  // 새 XP가 없으면 이것에서 레벨을 셈한다(`loadParrotXp`).
  'parrokit.speaking.xp.v1.',
  'parrokit.practice_reward.ledger.v1.',
];

/// 문장·단어 id로 적힌 키 앞머리. id가 바뀌면 함께 옮긴다.
const List<String> _keyedByIdPrefixes = [
  'parrokit.sentence_activity.v1.',
  'parrokit.sentence_reviews.v1.',
  'parrokit.word_reviews.v1.',
];
const String _practiceLogPrefix = 'parrokit.practice_log.v1.';

/// 담을 수 있는 모든 키 앞머리.
List<String> get progressKeyPrefixes =>
    [...sentenceProgressPrefixes, ...wordProgressPrefixes];

/// 이 키를 백업에 담는지. 고른 갈래에 든 것만 담는다.
bool isProgressKey(String key, {bool sentences = true, bool words = true}) {
  bool matches(List<String> prefixes) =>
      prefixes.any((prefix) => key.startsWith(prefix));
  if (sentences && matches(sentenceProgressPrefixes)) return true;
  if (words && matches(wordProgressPrefixes)) return true;
  return false;
}

/// 값에 종류를 붙여 적는다.
///
/// JSON만으로는 3과 3.0을 가릴 수 없다. 되돌릴 때 int가 double로
/// 바뀌면 SharedPreferences가 다른 칸에 넣어 읽을 수 없게 된다.
Map<String, Object?>? encodeProgressValue(Object? value) {
  if (value is bool) return {'t': 'bool', 'v': value};
  if (value is int) return {'t': 'int', 'v': value};
  if (value is double) return {'t': 'double', 'v': value};
  if (value is String) return {'t': 'string', 'v': value};
  if (value is List<String>) return {'t': 'strings', 'v': value};
  // 모르는 종류는 담지 않는다. 되돌릴 수 없는 것을 담으면 복원이 넘어진다.
  return null;
}

/// [value]를 그 종류의 칸에 적는다. 모르는 종류면 적지 않고 false.
///
/// [encodeProgressValue]가 담는 다섯 종류와 짝이다. 백업 되돌리기
/// ([importProgress])와 서버에서 받기(`ProgressCloudSync.pull`)가 같이 쓴다 -
/// 전에는 두 곳이 저마다 적어서, 종류를 하나 더하면 한쪽만 고칠 수 있었다
/// (정리 잡 반복 179).
Future<bool> writeProgressValue(
  SharedPreferences prefs,
  String key,
  Object? value,
) async =>
    switch (value) {
      final bool v => await prefs.setBool(key, v),
      final int v => await prefs.setInt(key, v),
      final double v => await prefs.setDouble(key, v),
      final String v => await prefs.setString(key, v),
      final List<String> v => await prefs.setStringList(key, v),
      _ => false,
    };

/// [encodeProgressValue]가 적은 것을 되돌린다. 못 읽으면 null.
Object? decodeProgressValue(Object? entry) {
  if (entry is! Map) return null;
  final value = entry['v'];
  switch (entry['t']) {
    case 'bool':
      return value is bool ? value : null;
    case 'int':
      return value is num ? value.toInt() : null;
    case 'double':
      return value is num ? value.toDouble() : null;
    case 'string':
      return value is String ? value : null;
    case 'strings':
      if (value is! List) return null;
      return [
        for (final one in value)
          if (one is String) one
      ];
    default:
      return null;
  }
}

/// 키를 앞머리와 계정 id로 가른다. 진도 키가 아니면 null.
({String prefix, String account})? _splitKey(String key) {
  for (final prefix in progressKeyPrefixes) {
    if (key.startsWith(prefix)) {
      return (prefix: prefix, account: key.substring(prefix.length));
    }
  }
  return null;
}

/// [value] 안의 문장·단어 id를 [ids]대로 바꾼다. 바꿀 것이 없으면 그대로.
Object? _moveIds(String key, Object? value, Map<String, String> ids) {
  if (ids.isEmpty || value is! String) return value;
  final Object? decoded;
  try {
    decoded = jsonDecode(value);
  } catch (_) {
    return value;
  }
  if (decoded is Map && _keyedByIdPrefixes.any(key.startsWith)) {
    final kept = <String, Object?>{};
    final moved = <String, Object?>{};
    for (final e in decoded.entries) {
      final to = ids['${e.key}'];
      to == null ? kept['${e.key}'] = e.value : moved[to] = e.value;
    }
    if (moved.isEmpty) return value;
    // 옮겨 갈 자리에 이미 새 기록이 있으면 둘을 합친다.
    return mergeProgressValue(key, jsonEncode(kept), jsonEncode(moved));
  }
  if (decoded is List && key.startsWith(_practiceLogPrefix)) {
    return jsonEncode([
      for (final one in decoded)
        if (one case {'sentenceId': final String id} when ids[id] != null)
          {...one, 'sentenceId': ids[id]}
        else
          one,
    ]);
  }
  return value;
}

/// 백업이 누구 것인지. 못 가리면 null.
///
/// 예전 백업에는 적혀 있지 않고 그 기기의 모든 계정 것이 함께 담겼다. 지금
/// 계정 것이 있으면 그것, 아니면 하나뿐인 로그인 계정 것으로 본다.
String? _ownerOf(Map<dynamic, dynamic> file, String accountId) {
  if (file['account'] case final String owner when owner.isNotEmpty) {
    return owner;
  }
  final values = file['values'];
  if (values is! Map) return null;
  final owners = {
    for (final key in values.keys)
      if (_splitKey('$key') case (prefix: _, :final account)) account,
  };
  if (owners.contains(accountId)) return accountId;
  final signedIn = owners.where(isCloudAccountId).toList();
  if (signedIn.length == 1) return signedIn.single;
  return owners.length == 1 ? owners.single : null;
}

/// 이 백업을 [accountId]로 불러오면 레벨이 안 따라오는지(다른 계정의 백업).
bool progressLeavesLevel(String raw, String accountId) {
  try {
    final file = jsonDecode(raw);
    if (file is! Map) return false;
    final owner = _ownerOf(file, accountId);
    final values = file['values'];
    return owner != null &&
        owner != accountId &&
        values is Map &&
        (values.containsKey('parrokit.parrot.xp.v2.$owner') ||
            values.containsKey('parrokit.speaking.xp.v1.$owner'));
  } catch (_) {
    return false;
  }
}

/// 지금 기기의 진도를 글로 만든다. 담을 것이 없으면 null.
///
/// [accountId]를 주면 그 계정 것만 담는다. 전에는 이 폰을 함께 쓴 다른 사람의
/// 연습 기록까지 내 백업 파일에 들어갔다.
Future<String?> exportProgress({
  SharedPreferences? prefs,
  bool sentences = true,
  bool words = true,
  String? accountId,
}) async {
  final SharedPreferences store;
  try {
    store = prefs ?? await SharedPreferences.getInstance();
  } catch (_) {
    return null;
  }
  final values = <String, Object?>{};
  for (final key in store.getKeys()) {
    if (!isProgressKey(key, sentences: sentences, words: words)) continue;
    if (accountId != null && _splitKey(key)?.account != accountId) continue;
    final encoded = encodeProgressValue(store.get(key));
    if (encoded != null) values[key] = encoded;
  }
  if (values.isEmpty) return null;
  return jsonEncode({
    'version': 1,
    if (accountId != null) 'account': accountId,
    'values': values,
  });
}

/// 백업에서 읽은 진도를 이 기기에 적는다. 적은 칸 수를 돌려준다.
///
/// 백업에 없는 키는 **지우지 않고**, 있는 키는 지금 것과 **합친다**
/// ([mergeProgressValue] - 두 기기의 기록을 합치는 것과 같은 규칙). 전에는
/// 백업 때의 것으로 덮어써서, 새 폰에 로그인해 서버에서 받은 최근 기록이 한 달
/// 전 백업으로 되돌아가고 그것이 다시 서버에 올라갔다(손님 눈 목록 29 '루2').
///
/// [accountId]를 주면 다른 계정의 백업도 그 계정 몫으로 적는다. 레벨은 두고
/// 온다([accountBoundPrefixes]). [idMap]은 백업의 문장·단어 id를 지금 id로
/// 바꾸는 표다(`studyIdMap`).
Future<int> importProgress(
  String raw, {
  SharedPreferences? prefs,
  bool sentences = true,
  bool words = true,
  String? accountId,
  Map<String, String> idMap = const {},
}) async {
  final Map<String, dynamic> values;
  final String? owner;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return 0;
    final body = decoded['values'];
    if (body is! Map) return 0;
    values = Map<String, dynamic>.from(body);
    owner = accountId == null ? null : _ownerOf(decoded, accountId);
  } catch (_) {
    return 0;
  }

  final SharedPreferences store;
  try {
    store = prefs ?? await SharedPreferences.getInstance();
  } catch (_) {
    return 0;
  }

  var written = 0;
  for (final entry in values.entries) {
    if (!isProgressKey(entry.key, sentences: sentences, words: words)) {
      continue;
    }
    final value = decodeProgressValue(entry.value);
    if (value == null) continue;
    var key = entry.key;
    final (:prefix, :account) = _splitKey(key)!;
    final mine = owner != null && account == owner;
    if (mine && owner != accountId) {
      if (accountBoundPrefixes.contains(prefix)) continue;
      key = '$prefix$accountId';
    }
    try {
      final now = store.get(key);
      final merged = mine
          ? mergeProgressValue(
              key, _moveIds(key, now, idMap), _moveIds(key, value, idMap))
          : mergeProgressValue(key, now, value);
      if (merged == now) continue;
      if (await writeProgressValue(store, key, merged)) written++;
    } catch (_) {
      // 한 칸을 못 적어도 나머지는 되돌린다.
    }
  }
  // 화면이 다시 읽고 서버에도 올라가게 알린다. 전에는 앱을 다시 켜야 보였다.
  if (written > 0) ProgressCloudSync.notifyScreens();
  return written;
}
