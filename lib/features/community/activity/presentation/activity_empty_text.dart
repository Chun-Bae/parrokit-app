// 내 활동 화면의 글귀.
//
// 비었을 때 아래에 적던 한 줄("공감한 글이 여기에 모여요." 같은 것)은 12-28에
// 뺐다. 화면 이름 '게시판 - 공감한 글'과 '아직 공감한 글이 없어요.'가 이미 같은
// 말을 한다. 지금은 목록 위의 개수 줄만 여기서 만든다.

import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/data/models/post.dart';

/// 목록 맨 위에 적는 '총 ○○ N개'(5차 407).
///
/// 전에는 '좋아요한 댓글'에도 '총 공감 N개'라고 적었다. 글·질문은 엄지
/// '공감', 댓글·답변은 하트 '좋아요'로 나눠 부르기로 했는데(89d57b67)
/// 이 줄만 옛 이름이었다.
String activityCountLabel(String boardType, String activityType, int count) {
  final typeLabel = switch (activityType) {
    writtenActivity || writtenPostedActivity => switch (boardType) {
        votePostType => '투표',
        questionPostType => '질문',
        _ => '글',
      },
    commentedActivity => boardType == questionPostType ? '답변' : '댓글',
    commentedReplyActivity => '답글',
    likedActivity => '공감',
    likedCommentActivity => '좋아요',
    scrapedActivity => '스크랩',
    _ => '활동',
  };
  return '총 $typeLabel $count개';
}
