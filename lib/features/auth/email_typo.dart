// 이메일 뒷자리를 잘못 친 것을 알아본다(손님 눈 목록 33 '기2', 12-26).
//
// 가입할 때 'gmial.com'이라고 치면 인증 메일도, 나중의 비밀번호 재설정 메일도
// 영영 오지 않는다. 비밀번호 재설정에서 잘못 치면 서버가 '없는 이메일'이라고
// 알려 주지 않아(계정이 있는지 숨기는 설정) 보냈다는 말만 보고 기다린다.

/// 사람들이 많이 쓰는 메일 주소의 뒷자리.
const _common = [
  'gmail.com',
  'naver.com',
  'hanmail.net',
  'daum.net',
  'kakao.com',
  'nate.com',
  'icloud.com',
  'outlook.com',
  'hotmail.com',
  'yahoo.com',
];

/// 위의 것과 한 글자 차이지만 진짜 있는 메일.
const _real = {'mail.com', 'email.com', 'ymail.com'};

/// 한 글자보다 더 다르지만 자주 헷갈리는 것.
const _mixedUp = {
  'hanmail.com': 'hanmail.net',
  'daum.com': 'daum.net',
  'gmail.net': 'gmail.com',
  'naver.net': 'naver.com',
  'gmail.co.kr': 'gmail.com',
  'naver.co.kr': 'naver.com',
};

/// [email]의 뒷자리가 잘못 친 것으로 보이면 고친 뒷자리, 아니면 null.
///
/// [typing]이면 'gmail.co'처럼 아직 치는 중일 수 있는 것은 두고 본다.
String? emailDomainFix(String email, {bool typing = false}) {
  final at = email.trim().split('@');
  if (at.length != 2 || at.first.isEmpty) return null;
  final domain = at.last.toLowerCase();
  if (_common.contains(domain) || _real.contains(domain)) return null;
  if (_mixedUp[domain] case final fixed?) return fixed;
  for (final known in _common) {
    if (typing && known.startsWith(domain)) return null;
    if (_oneSlip(domain, known)) return known;
  }
  return null;
}

/// [email]의 뒷자리를 [domain]으로 바꾼다.
String withEmailDomain(String email, String domain) =>
    '${email.trim().split('@').first}@$domain';

/// 한 글자를 빠뜨리거나, 더 치거나, 틀리거나, 옆 글자와 바꿔 친 것인지.
bool _oneSlip(String a, String b) {
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final left = a.substring(start, endA), right = b.substring(start, endB);
  if (left.length <= 1 && right.length <= 1) return true;
  return left.length == 2 &&
      right.length == 2 &&
      left[0] == right[1] &&
      left[1] == right[0];
}
