// 앱에서 여는 약관·개인정보 처리방침 주소. 한 군데에만 둔다(2026-12-15).
//
// 더보기의 두 칸, 로그인·가입 화면의 동의 안내, 커뮤니티 약속 창이 같은 글을
// 열어야 한다. 전에는 더보기만 Notion 현행판을, 커뮤니티 창은 지원 사이트를
// 따로 적고 있어서 사이트가 배포되기 전에는 서로 다른 판이 열렸다.
//
// 2026-12-18부터 Notion 대신 지원 사이트(/terms·/privacy)를 연다. 사이트의
// 현행판 시행일이 아래 [appTermsVersion]과 같다(2026-12-01).

/// 지금 약관·개인정보 처리방침의 판(시행일). 가입할 때 사람 문서에 함께 적는다.
/// 약관을 새 판으로 바꾸면 이 값도 바꾼다.
const String appTermsVersion = '2026-12-01';

/// 이용 약관(현행판).
const String appTermsUrl = 'https://parrokit-support.vercel.app/terms';

/// 개인정보 처리방침(현행판).
const String appPrivacyUrl = 'https://parrokit-support.vercel.app/privacy';

/// 자주 묻는 질문과 문의 메일.
const String appSupportUrl = 'https://parrokit-support.vercel.app/support';
