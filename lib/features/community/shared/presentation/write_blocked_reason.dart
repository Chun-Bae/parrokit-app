// 글쓰기 화면에서 '올리기'가 꺼져 있는 까닭.
//
// 게시판·질문·투표가 저마다 조건을 따로 적어 두고, 셋 다 꺼진 단추를 눌러도
// 아무 일이 없었다. 무엇이 빠졌는지 한 곳에서 정해 같은 말로 알린다(5차).

/// 올릴 때 쓰는 글귀. 꺼진 단추 아래 안내와 올리기 검사가 **같은 말**을
/// 쓰도록 여기 모은다(5차 433). 전에는 단추 아래는 '게시판을 골라 주세요',
/// 올리면 '주제를 골라 주세요'였다. 화면의 드롭다운과 고르기 시트는 둘 다
/// '주제'라고 부른다.
const String writeNeedsTitleMessage = '제목을 적어 주세요.';
const String writeNeedsContentMessage = '내용을 적어 주세요.';
const String writeNeedsTopicMessage = '주제를 골라 주세요.';

/// 투표에 넣을 수 있는 항목 수. 화면이 손으로 '5개'라고 적지 않게 여기 둔다
/// (5차 434).
const int maxVoteOptions = 5;

/// 투표에 꼭 있어야 하는 항목 수(6차 반복 86).
///
/// 이 숫자도 세 자리에 손으로 적혀 있었다 - 막는 검사(`optionCount < 2`),
/// 아래 글귀, 그리고 화면의 '항목 빼기' 단추(`length > 2`). 한쪽만 고치면
/// **'2개 이상'이라 적어 두고 하나만 남을 때까지 뺄 수 있거나**, 반대로
/// 빼기 단추가 먼저 사라져 적힌 수까지 줄일 수 없다.
const int minVoteOptions = 2;

/// 투표 항목 수. 조건은 2개 미만이면 막는 것이라 '2개 이상'이 맞다.
/// 전에는 '2개 넘게'라 적어 3개부터인 것처럼 읽혔다(5차 433).
///
/// 이름은 화면을 따라 '항목'이라 부른다('투표 대상 항목', '항목 추가하기').
/// 전에는 여기서만 '보기'라고 했다(5차 434).
const String writeNeedsTwoOptionsMessage = '항목을 $minVoteOptions개 이상 적어 주세요.';
const String writeNeedsFilledOptionsMessage = '빈 항목 칸을 채워 주세요.';

/// 같은 항목이 둘이면 고르는 사람이 둘을 가릴 수 없고 표가 갈린다. 올린 투표는
/// 고칠 수 없어 올리기 전에 막는다(손님 눈 목록 42 '머3', 12-27).
const String writeSameOptionsMessage = '같은 항목이 있어요. 하나를 바꿔 주세요.';

/// 빈칸과 대소문자만 다른 것도 같은 항목으로 본다. 빈 칸은 세지 않는다.
bool hasSameVoteOptions(Iterable<String> options) {
  final seen = <String>{};
  return options
      .map((option) => option.trim().replaceAll(RegExp(r'\s+'), ' '))
      .where((option) => option.isNotEmpty)
      .any((option) => !seen.add(option.toLowerCase()));
}

/// 항목을 더 넣을 수 없을 때.
String voteTooManyOptionsMessage(int max) => '항목은 $max개까지 넣을 수 있어요.';

/// 태그 수·길이 제한을 넘겼을 때.
/// 태그 수 한도 안내. 글쓰기 화면의 토스트와 저장 검사가 같은 말을 쓴다
/// (2026-12-04 사용자 결정: '붙일'로 맞춘다 - 태그는 붙이는 것이다).
String writeTooManyTagsMessage(int max) => '태그는 $max개까지 붙일 수 있어요.';

/// 올릴 수 없는 까닭. 올릴 수 있으면 null.
///
/// [optionCount]·[filledOptionCount]는 투표에만 쓴다(없으면 따지지 않는다).
/// 묻는 차례는 **화면에 놓인 차례**다(5차 495). 게시판 글쓰기는 위에서부터
/// 주제·제목·내용인데 제목부터 물어서, 아무것도 안 적은 화면이 맨 위의 빈
/// 주제를 건너뛰고 '제목을 적어 주세요'라고 했다. 제목과 내용을 먼저 쓴
/// 사람은 다 쓰고 나서야 맨 위로 돌아가라는 말을 들었다.
String? writeBlockedReason({
  required bool hasTitle,
  required bool hasContent,
  bool hasTopic = true,
  int? optionCount,
  int? filledOptionCount,
  bool hasSameOptions = false,
}) {
  if (!hasTopic) return writeNeedsTopicMessage;
  if (!hasTitle) return writeNeedsTitleMessage;
  if (!hasContent) return writeNeedsContentMessage;
  if (optionCount != null) {
    if (optionCount < minVoteOptions) return writeNeedsTwoOptionsMessage;
    if ((filledOptionCount ?? optionCount) < optionCount) {
      return writeNeedsFilledOptionsMessage;
    }
    if (hasSameOptions) return writeSameOptionsMessage;
  }
  return null;
}

/// 제목 칸에 적어 두는 힌트. 게시판과 질문 두 화면이 같은 말을 쓴다(5차 436).
const String writeTitleHint = '제목을 적어 주세요';

/// 투표는 무엇의 제목인지 밝힌다.
const String voteTitleHint = '투표 제목을 적어 주세요';
