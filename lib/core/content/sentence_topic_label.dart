// 공유 문장 카드에 붙는 주제 이름(5차 337·338, 사용자 신고).
//
// 문장을 직접 적어 저장하면 주제가 '내 문장'으로 들어간다(기본값). 그 문장을
// 둘러보기에 공개하면 다른 사람 화면에도 '내 문장'이라고 떠서, 남이 올린 글이
// 자기 것처럼 보였다("Where were we?가 내 문장이라고 뜬다").
//
// 338에서 두 번 더 고쳤다. 먼저 '직접 쓴 문장'이라 적었더니 보는 사람이 쓴
// 것처럼 읽혔다. 그래서 칩을 아예 뺐더니 이번에는 남의 문장 카드만 칩이 없어
// 어색했다(사용자). 그래서 '공유 문장'이라 적는다. 내 것은 '내 문장' 그대로라
// 두 말이 짝을 이룬다.
//
// 주제 값 자체는 바꾸지 않는다(이미 올라간 문장들이 그 값을 들고 있다).
// 보여 줄 때만 보는 사람에 따라 고른다.

import 'package:parrokit/core/content/word_review_store.dart'
    show reviewRestingLabel;

/// 직접 적은 문장에 기본으로 붙는 주제. 저장할 때 쓰는 값이다.
const String myOwnSentenceTopic = '내 문장';

/// 주제를 고르지 않은 단어에 저장하는 값. 문장의 [myOwnSentenceTopic]과 같다.
const String myOwnWordTopic = '내 단어';

/// 남이 올린, 주제를 고르지 않은 문장에 붙이는 말.
const String sharedSentenceTopic = '공유 문장';

/// [topic]을 화면에 보여 줄 말.
///
/// [mine]은 보는 사람이 그 문장을 올린 사람인지. 일상·여행처럼 고른 주제는
/// 누가 보든 그대로 보여 준다. 고른 주제가 없으면 내 것은 '내 문장',
/// 남의 것은 '공유 문장'이다.
String sentenceTopicLabel(String topic, {required bool mine}) {
  final value = topic.trim();
  if (value.isEmpty || value == myOwnSentenceTopic) {
    return mine ? myOwnSentenceTopic : sharedSentenceTopic;
  }
  return value;
}

/// 주제를 고르지 않은 상태. 칩 목록의 첫 칸이고, 거르지 않는다는 뜻이다.
const String allSentenceTopics = '전체';

/// 메모를 적은 내 문장만 보는 칩. 그런 문장이 있을 때만 나온다.
///
/// 메모는 문장 상세를 열어야만 보여서, 어느 문장에 적었는지 잊으면 하나씩 열어
/// 보는 수밖에 없었다(손님 눈 목록 44 '로3', 12-27).
const String memoSentenceChip = '메모';

/// 하트를 누른 문장만 보는 칩. 내 문장과 둘러보기를 함께 거른다.
///
/// 하트는 줄 끝에 표시만 되고 모아 볼 곳이 없었다. 둘러보기에서 남의 문장에
/// 누른 하트는 다시 찾을 길이 아예 없었다(손님 눈 목록 44 '소3', 12-27).
const String likedSentenceChip = '좋아요';

/// 마지막으로 따라 말한 점수가 통과선 아래인 문장만 보는 칩.
///
/// 점수는 기록에 남는데, 홈 기록의 최근 세 줄에서 최고 점수만 볼 수 있었다. 잘
/// 안 된 문장을 다시 하려면 외워 두는 수밖에 없었다(손님 눈 목록 47 '추3', 12-27).
const String lowScoreSentenceChip = '80점 아래';

/// 주제가 아니라 내가 남긴 표시로 거르는 칩인지.
bool isMarkChip(String chip) =>
    chip == likedSentenceChip ||
    chip == memoSentenceChip ||
    chip == lowScoreSentenceChip ||
    chip == reviewRestingLabel;

/// 문장에 붙일 수 있는 주제. 목록 위의 칩도 이 차례로 보인다.
const List<String> pickableSentenceTopics = [
  '일상',
  '여행',
  '카페',
  '감정',
  '회사',
  '학교',
];

/// 새 문장에 미리 골라 둘 주제. [shown]은 목록에서 보던 칩이다.
String topicForNewSentence(String shown) =>
    pickableSentenceTopics.contains(shown) ? shown : myOwnSentenceTopic;

/// 새 단어에 미리 골라 둘 주제. [from]은 목록에서 보던 칩이거나, 단어를 고른
/// 문장의 주제다.
String topicForNewWord(String from) =>
    pickableSentenceTopics.contains(from) ? from : myOwnWordTopic;

/// 주제가 [topic]인 문장을 담은 뒤 둘 칩. 보던 칩에 안 보이는 문장이면 전체로
/// 돌린다. 그대로 두면 방금 담은 문장이 목록에 없다.
String chipShowing(String shown, String topic) =>
    shown == topic ? shown : allSentenceTopics;

/// 고른 칩의 내 문장이 없을 때.
String noSentenceInTopicMessage(String chip) => switch (chip) {
      memoSentenceChip => '메모를 적은 문장이 없어요',
      reviewRestingLabel => '복습에서 뺀 문장이 없어요',
      likedSentenceChip => '좋아요를 누른 문장이 없어요',
      lowScoreSentenceChip => '$lowScoreSentenceChip인 문장이 없어요',
      _ => "아직 '$chip' 문장이 없어요",
    };

/// 주제를 거르지 않았는데도 공유된 문장이 하나도 없을 때.
const String noSharedSentenceMessage = '아직 공유된 문장이 없어요. 내 문장을 공유해 보세요.';

/// 고른 주제로 걸러 비었을 때 되돌아가는 길.
const String showAllSentenceTopicsLabel = '모든 주제 보기';

/// [chip]으로 걸러 비었을 때 되돌아가는 단추.
String showAllSentencesLabel(String chip) =>
    isMarkChip(chip) ? '전체 보기' : showAllSentenceTopicsLabel;

/// 공유 문장이 하나도 안 보일 때 할 말.
///
/// [category]는 고른 주제 칩, [anyShared]는 주제를 떠나 공유된 문장이 하나라도
/// 있는지다.
///
/// 전에는 걸러서 빈 것과 정말 하나도 없는 것을 가리지 않고 둘 다 '아직 공유된
/// 문장이 없어요. 내 문장을 공유해 보세요.'라고 했다. '일상'을 고르면 다른
/// 주제에는 문장이 있는데도 아무도 공유하지 않은 것처럼 읽혔고, 갈 길도 직접
/// 공유하라는 것 하나뿐이라 주제를 되돌리면 된다는 걸 알려 주지 않았다(5차 500).
String sharedSentencesEmptyMessage({
  required String category,
  required bool anyShared,
}) {
  final topic = category.trim();
  if (!anyShared || topic.isEmpty || topic == allSentenceTopics) {
    return noSharedSentenceMessage;
  }
  if (topic == likedSentenceChip) return '좋아요를 누른 공유 문장이 없어요.';
  return "'$topic' 주제에 공유된 문장이 아직 없어요.";
}
