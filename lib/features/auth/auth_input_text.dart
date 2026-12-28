// 로그인·가입·비밀번호 찾기의 입력 안내(5차 415).
//
// 세 화면이 같은 말을 각자 적고 있었다. 그래서 같은 화면 안에서도
// 서버 응답을 옮긴 글은 '이메일 형식이 올바르지 않아요.'인데 입력칸
// 아래에는 '올바른 이메일 형식이 아닙니다.'가 떴다. '입력해 주세요'도
// 앱의 다른 곳('적어 주세요', nickname_rule)과 달랐다.

/// 이메일을 비워 두고 눌렀을 때.
const String emailNeededMessage = '이메일을 적어 주세요.';

/// 이메일 모양이 아닐 때. 서버 오류를 옮길 때도 같은 말을 쓴다.
const String emailInvalidMessage = '이메일 형식이 올바르지 않아요.';

/// 비밀번호를 비워 두고 눌렀을 때.
const String passwordNeededMessage = '비밀번호를 적어 주세요.';

/// 비밀번호 최소 길이. 서버(Firebase Auth)도 6자 아래를 거절한다
/// (`weak-password`).
const int passwordMinLength = 6;

/// 비밀번호가 너무 짧을 때.
///
/// 글자 수를 손으로 적지 않고 [passwordMinLength]에서 만든다. 전에는 검사가
/// `value.length < 6`이고 말이 '6자 이상'이라, 최소 길이를 바꾸면 **말만 옛
/// 숫자로 남을 판**이었다(5차 434가 자막 길이에서 같은 꼴로 났다).
const String passwordShortMessage = '비밀번호는 $passwordMinLength자 이상이어야 해요.';

/// 비밀번호 찾기 화면의 안내.
const String findPasswordGuide = '가입한 이메일을 적으면 비밀번호를 다시 정하는 링크를 보내 드려요.';

/// 이메일 칸을 검사한다. 쓸 수 있으면 null(정리 잡 반복 113).
///
/// 전에는 이 여섯 줄이 **세 화면에 글자까지 같게** 있었다(로그인·가입·
/// 비밀번호 찾기). 한 곳만 다듬으면 그 화면만 다른 말로 막는다 — 5차 415가
/// 바로 그 결함이었다(같은 화면 안에서도 서버 응답을 옮긴 말과 칸 아래 말이
/// 달랐다).
///
/// 비어 있는지는 `trim()`으로 보지만 `@`는 **다듬지 않은 값**에서 본다. 지금
/// 동작을 그대로 옮긴 것이다.
String? emailFieldError(String? value) {
  if (value == null || value.trim().isEmpty) {
    return emailNeededMessage;
  }
  if (!value.contains('@')) return emailInvalidMessage;
  return null;
}

/// 비밀번호 칸을 검사한다. 쓸 수 있으면 null.
///
/// 로그인·가입 두 화면이 같게 들고 있었다. 비어 있는지는 `trim()`을 쓰지
/// 않는다(공백도 비밀번호의 일부다). 지금 동작을 그대로 옮긴 것이다.
String? passwordFieldError(String? value) {
  if (value == null || value.isEmpty) return passwordNeededMessage;
  if (value.length < passwordMinLength) return passwordShortMessage;
  return null;
}
