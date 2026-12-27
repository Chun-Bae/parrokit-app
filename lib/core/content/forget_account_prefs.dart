import 'dart:convert';

import 'package:parrokit/data/models/user.dart' show isCloudAccountId;
import 'package:shared_preferences/shared_preferences.dart';

/// 탈퇴한 계정이 이 폰에 적어 둔 것(문장·단어·학습 기록·쓰던 글·설정)을 지운다.
///
/// 탈퇴 창은 '지워지고 되돌릴 수 없다'고 하는데 서버 것만 지워져, 이 폰에는
/// 그 사람의 문장과 기록이 계속 남아 있었다. 다시 가입해도 계정 번호가 새것이라
/// 아무도 못 보고 아무도 못 지운다(손님 눈 목록 34 '비2', 12-26).
///
/// 키 이름에 계정 번호가 한 마디로 든 것을 모두 지운다. 키 목록을 따로 적으면
/// 새 키가 생길 때마다 빠뜨린다. 로그인 안 한 사람(`guest`)의 것은 건드리지 않는다.
Future<int> forgetAccountPrefs(String accountId) async {
  if (!isCloudAccountId(accountId)) return 0;
  final prefs = await SharedPreferences.getInstance();
  final mine = [
    for (final key in prefs.getKeys())
      if (isAccountKey(key, accountId) || _isDraftOf(prefs, key, accountId)) key
  ];
  for (final key in mine) {
    await prefs.remove(key);
  }
  return mine.length;
}

/// [key]에 [accountId]가 한 마디로 들었는지. 마디는 `.` `:` `_`로 나뉜다
/// (`parrokit.my_words.v1.<계정>`, `word_match_best:<계정>:en:6`,
/// `viewed_<계정>_<글>`).
bool isAccountKey(String key, String accountId) => RegExp(
      '(^|[.:_])${RegExp.escape(accountId)}(\$|[.:_])',
    ).hasMatch(key);

/// 커뮤니티에 쓰던 글. 계정 번호가 키가 아니라 값에 있다(`WriteDraftKeeper`).
bool _isDraftOf(SharedPreferences prefs, String key, String accountId) {
  if (!key.startsWith('write_draft.')) return false;
  try {
    final saved = jsonDecode(prefs.get(key).toString());
    return saved is Map && saved['accountId'] == accountId;
  } on FormatException {
    return false;
  }
}
