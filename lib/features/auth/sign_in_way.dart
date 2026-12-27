import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 구글·카카오처럼 이메일·비밀번호가 아닌 길로 가입했으면 그 이름, 아니면 null.
///
/// 네이버는 우리 서버가 계정을 만들어(`naver:` 로 시작하는 uid) Firebase에는
/// 길이 안 적힌다.
String? socialAccountName(String uid, Iterable<String> providerIds) {
  if (uid.startsWith('naver:')) return '네이버';
  for (final id in providerIds) {
    final name = switch (id) {
      'google.com' => '구글',
      'apple.com' => '애플',
      'oidc.kakao' => '카카오',
      _ => null,
    };
    if (name != null) return name;
  }
  return null;
}

/// 지금 로그인한 사람의 [socialAccountName].
String? currentSocialName() {
  final user = FirebaseAuth.instance.currentUser;
  return user == null
      ? null
      : socialAccountName(
          user.uid, user.providerData.map((info) => info.providerId));
}

/// 이 폰에서 로그아웃한 사람이 들어왔던 길('이메일'·'카카오' 같은 이름).
///
/// 다시 들어올 때 다른 단추를 누르면 빈 계정이 새로 생겨 모아 둔 것이 다
/// 사라진 것처럼 보인다. 로그인 화면이 이 이름을 보여 준다(손님 눈 목록 37
/// '에2', 12-26).
const String _lastSignInWayKey = 'parrokit.auth.last_sign_in_way.v1';

Future<String?> loadLastSignInWay() async =>
    (await SharedPreferences.getInstance()).getString(_lastSignInWayKey);

Future<void> saveLastSignInWay(String way) async =>
    (await SharedPreferences.getInstance()).setString(_lastSignInWayKey, way);

/// 탈퇴한 뒤에는 그 길로 다시 들어가라고 하면 안 된다.
Future<void> forgetLastSignInWay() async =>
    (await SharedPreferences.getInstance()).remove(_lastSignInWayKey);
