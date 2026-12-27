import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/time_ago_label.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 글·댓글 시각. 일주일이 넘으면 '120일 전'처럼 세기 어려운 숫자 대신 날짜로
/// 보인다(5차). 올해가 아니면 연도도 붙인다.
String formatCommunityTimeAgo(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  return timeAgoLabel(time, now ?? serverNow());
}

/// 글·댓글 쓴 사람의 **지금** 이름과 사진(6차 반복 402에서 한 곳으로 모았다).
///
/// 내 것이면 내 계정, 남의 것이면 읽어 둔 그 사람 계정([cached]) 값을 쓰고,
/// 그 값이 없으면 글·댓글에 박힌 값으로 돌아간다(아직 못 읽었거나 떠난 사람).
/// 둘 다 보이는 글자가 없으면 '알 수 없음'이다 - 빈칸으로 두면 시간만 떠 있다.
///
/// 이 식이 게시판 글·게시판 댓글·질문·답변·투표 댓글에 저마다 손으로 적혀
/// 있었다. 투표 댓글만 이것을 빠뜨려서, 이름이나 사진을 바꿔도 옛 것이
/// 남았다(6차 반복 80).
({String name, String? photoUrl}) liveCommunityAuthor({
  required bool isMine,
  required AppUser? currentUser,
  required AppUser? cached,
  required String storedName,
  required String? storedPhotoUrl,
}) {
  final live = isMine ? currentUser : cached;
  return (
    name: shownName(
        live?.displayName, shownName(storedName, commentUnknownNickname)),
    photoUrl: live?.photoUrl ?? storedPhotoUrl,
  );
}

({String name, String? photoUrl}) _postAuthor(
  Post post,
  CommunityProvider provider,
  UserProvider userProvider,
) {
  final currentUser = userProvider.currentUser;
  return liveCommunityAuthor(
    isMine: currentUser != null && post.authorId == currentUser.id,
    currentUser: currentUser,
    cached: provider.getCachedUser(post.authorId),
    storedName: post.authorNickname,
    storedPhotoUrl: post.authorAvatarUrl,
  );
}

String resolveCommunityAuthorName({
  required Post post,
  required CommunityProvider provider,
  required UserProvider userProvider,
}) =>
    _postAuthor(post, provider, userProvider).name;

String? resolveCommunityAuthorAvatarUrl({
  required Post post,
  required CommunityProvider provider,
  required UserProvider userProvider,
}) =>
    _postAuthor(post, provider, userProvider).photoUrl;
