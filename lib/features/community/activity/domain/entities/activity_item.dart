import 'package:parrokit/data/models/post.dart';

/// 내 활동 종류 값(정리 잡 반복 170).
///
/// 메뉴가 경로(`/community/activity?activityType=`)로 넘기고, 활동 저장소가 이
/// 값으로 **무엇을 읽을지** 가른다. 전에는 양쪽이 글자를 손으로 적었다 - 메뉴
/// 쪽만 틀리면 저장소의 어느 갈래에도 안 걸려 **목록이 조용히 빈다**(제목은
/// 메뉴에서 꺼내므로 멀쩡해 보인다).
const String writtenActivity = 'written';

/// 투표 게시판의 '작성한 글'과 따로 둔 '올린 투표'.
const String writtenPostedActivity = 'written_posted';
const String commentedActivity = 'commented';

/// 질문 게시판의 '작성한 답글'.
const String commentedReplyActivity = 'commented_reply';

/// 글에 누른 공감(엄지).
const String likedActivity = 'liked';

/// 댓글에 누른 좋아요(하트).
const String likedCommentActivity = 'liked_comment';
const String scrapedActivity = 'scraped';

/// 저장소가 다루는 활동 종류 모두.
const List<String> activityTypes = [
  writtenActivity,
  writtenPostedActivity,
  commentedActivity,
  commentedReplyActivity,
  likedActivity,
  likedCommentActivity,
  scrapedActivity,
];

class ActivityItem {
  final String id;
  final String sourcePostId;
  final String title;
  final String content;
  final DateTime createdAt;

  /// 게시판 종류. `boardPostType`·`questionPostType`·`votePostType` 중 하나
  /// (`lib/data/models/post.dart`). 전에는 줄 끝 주석에 글자를 적어 두었는데,
  /// 값이 바뀌어도 주석은 안 따라온다.
  final String boardType;

  /// 활동 종류. 위의 [activityTypes] 중 하나.
  final String activityType;
  final int likeCount;
  final int commentCount;
  final int viewCount;

  const ActivityItem({
    required this.id,
    required this.sourcePostId,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.boardType,
    required this.activityType,
    this.likeCount = 0,
    this.commentCount = 0,
    this.viewCount = 0,
  });

  /// 댓글로 남긴 활동은 글이 아니라 댓글을 적은 줄이라 그대로 둔다.
  ActivityItem withPost(Post post) => id != post.id
      ? this
      : ActivityItem(
          id: id,
          sourcePostId: sourcePostId,
          title: post.title,
          content: post.content,
          createdAt: createdAt,
          boardType: boardType,
          activityType: activityType,
          likeCount: post.likeCount,
          commentCount: post.commentCount,
          viewCount: post.viewCount,
        );
}
