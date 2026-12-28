import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/features/community/menu/domain/entities/community_menu_entry.dart';
import 'package:parrokit/data/models/post.dart';

/// 커뮤니티 메뉴에 뜨는 줄.
///
/// '나의 활동'은 전에 게시판 5줄·질문 6줄·투표 6줄, 모두 17줄이었다. 같은 활동이
/// 게시판마다 되풀이돼 한 줄씩으로 묶었다(사용자 요청 12-28). 게시판·질문·투표는
/// 연 화면 위에서 고른다.
///
/// `boardType`은 **게시판 종류 값**이다 - 경로(`/community/activity?boardType=`)로
/// 넘어가 활동 목록의 **조회**(`where(postTypeField, isEqualTo: ...)`)에 그대로
/// 들어간다. 그래서 공용 값을 쓴다(정리 잡 반복 146).
class CommunityMenuSectionFactory {
  const CommunityMenuSectionFactory();

  List<CommunityMenuSectionEntry> build() => const [
        CommunityMenuSectionEntry(
          title: '나의 활동',
          items: [
            CommunityMenuEntry(
                title: '작성한 글',
                iconKey: 'article',
                colorKey: menuColorActivity,
                boardType: boardPostType,
                activityType: writtenActivity),
            CommunityMenuEntry(
                title: '작성한 댓글',
                iconKey: 'chat_bubble',
                colorKey: menuColorActivity,
                boardType: boardPostType,
                activityType: commentedActivity),
            CommunityMenuEntry(
                title: '공감한 글',
                iconKey: 'thumb_up',
                colorKey: menuColorActivity,
                boardType: boardPostType,
                activityType: likedActivity),
            CommunityMenuEntry(
                title: '좋아요한 댓글',
                iconKey: 'favorite',
                colorKey: menuColorActivity,
                boardType: boardPostType,
                activityType: likedCommentActivity),
            CommunityMenuEntry(
                title: '스크랩',
                iconKey: 'bookmark',
                colorKey: menuColorActivity,
                boardType: boardPostType,
                activityType: scrapedActivity),
            CommunityMenuEntry(
                title: '참여한 투표',
                iconKey: 'how_to_vote',
                colorKey: menuColorActivity,
                boardType: votePostType,
                activityType: writtenActivity),
          ],
        ),
        CommunityMenuSectionEntry(
          title: '커뮤니티 설정',
          items: [
            // 알림 설정 화면을 만들어 다시 넣었다(5차, 사용자 요청). 전에는
            // 갈 화면이 없어 눌러도 아무 일이 없었다.
            CommunityMenuEntry(
              title: '알림 설정',
              iconKey: 'notifications',
              colorKey: menuColorSettings,
              routePath: AppRoutes.communityNotificationSettingsPath,
            ),
            CommunityMenuEntry(
              title: blockedUsersTitle,
              iconKey: 'shield',
              colorKey: menuColorSettings,
              routePath: AppRoutes.communityBlockedUsersPath,
            ),
          ],
        ),
      ];
}

/// 그 게시판에서 그 활동을 부르는 이름. 모르는 값이면 null.
///
/// 글·질문·투표는 엄지 '공감', 댓글·답변은 하트 '좋아요'다(89d57b67).
String? communityActivityTitle(String boardType, String activityType) =>
    switch ((boardType, activityType)) {
      (boardPostType, writtenActivity) => '작성한 글',
      (questionPostType, writtenActivity) => '작성한 질문',
      (votePostType, writtenActivity) => '참여한 투표',
      (votePostType, writtenPostedActivity) => '게시한 투표',
      (questionPostType, commentedActivity) => '작성한 답변·답글',
      (boardPostType || votePostType, commentedActivity) => '작성한 댓글',
      (boardPostType, likedActivity) => '공감한 글',
      (questionPostType, likedActivity) => '공감한 질문',
      (votePostType, likedActivity) => '공감한 투표',
      (questionPostType, likedCommentActivity) => '좋아요한 답변·답글',
      (boardPostType || votePostType, likedCommentActivity) => '좋아요한 댓글',
      (boardPostType || questionPostType || votePostType, scrapedActivity) =>
        '스크랩',
      _ => null,
    };
