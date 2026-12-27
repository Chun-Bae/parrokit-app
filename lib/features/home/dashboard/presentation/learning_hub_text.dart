// 학습하기 화면의 글귀(5차 462).
//
// 화면 제목이 '학습 시작하기'인데 눌러서 들어온 버튼은 '학습하기'였다.
// 436에서 글쓰기 화면 셋을 고친 것과 같은 결함이라, 들어온 버튼 이름에
// 맞춰 한 곳에서 꺼내 쓴다.
//
// 한 화면 안에서 '학습 방법'과 '공부할 영상 찾기'로 '학습'과 '공부'가
// 섞이기도 했다. 앱의 다른 곳(학습 캘린더·학습 언어)이 '학습'을 쓰므로
// 그쪽으로 모은다.

/// 홈의 버튼 이름이자 그 화면의 제목.
const String learningHubTitle = '학습하기';

/// 화면 머리말.
const String learningHubHeadline = '오늘은 어떻게\n학습해 볼까요?';

/// 섹션 제목 셋. 위의 '오늘 할 것'에도 '따라 말하기'가 있어, 아래 카드는 영상으로
/// 하는 것임을 제목에 적는다(12-27).
const String learningHubTodayTitle = '오늘 할 것';
const String learningHubMethodTitle = '영상으로 학습';
const String learningHubFindVideoTitle = '학습할 영상 찾기';
