// 질문 화면이 쓰는 말. '답변'과 '답글'을 섞어 써서 정리한 것(5차).
//
// 질문에 바로 달리는 글은 **답변**이다(채택·보상·커뮤니티 메뉴가 그렇게
// 부른다). 그 답변에 달리는 글이 **답글**이다. 전에는 머리말이 '답글 3',
// 빈 상태는 '아직 답변이 없습니다', 메뉴는 '작성한 답변'·'작성한 답글'로
// 제각각이었다.

/// 머리말. 질문에 바로 달린 답변 수만 센다(답글은 각 답변 아래 붙는다).
String questionAnswerCountLabel(int answerCount) => '답변 $answerCount';

/// 차단한 사람의 답변 자리.
const String questionBlockedAnswerMessage = '차단한 사람의 답변이에요.';

/// 질문 머리의 버튼. 질문에 바로 답을 다는 자리다.
const String questionWriteAnswerLabel = '답변 쓰기';

/// 입력칸 안내. 답글을 쓰는 중이면 '답글', 아니면 '답변'.
String questionInputHint({required bool replying}) =>
    replying ? '답글을 남겨 보세요' : '답변을 남겨 보세요';

/// 빈 채로 보내려 할 때 알리는 말(2026-12-04, 사용자 요청).
///
/// 전에는 질문 화면만 말없이 아무 일도 없었다. 게시판·투표는
/// `commentBlockedReason`으로 까닭을 알린다. 질문 화면은 질문에 바로 다는
/// 글을 '답변'이라 부르므로 그 말로 맞춘다.
String questionBlockedReason({required bool replying}) =>
    replying ? '답글을 적어야 보낼 수 있어요.' : '답변을 적어야 보낼 수 있어요.';

/// 채택 확인 창.
const String questionAcceptTitle = '답변 채택';

String questionAcceptMessage(int rewardCrackers) =>
    '이 답변을 채택할까요?\n채택하면 크래커 $rewardCrackers개를 보내요.';
