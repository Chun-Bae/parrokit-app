import 'package:parrokit/features/community/shell/data/community_collections.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';

part '../../../board/data/repositories/community_repository_post.dart';
part 'community_repository_comment.dart';
part 'community_repository_user_action.dart';
part '../../../question/data/repositories/community_repository_question.dart';
part '../../../vote/data/repositories/community_repository_vote.dart';

class CommunityRepository
    with
        CommunityRepositoryPost,
        CommunityRepositoryComment,
        CommunityRepositoryUserAction,
        CommunityRepositoryQuestion,
        CommunityRepositoryVote {
  /// 테스트에서 가짜 Firestore를 끼울 수 있게 받는다. 안 주면 평소대로
  /// FirebaseFirestore.instance를 쓴다.
  CommunityRepository({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _functionsOverride = functions;

  @override
  final FirebaseFirestore _firestore;
  final FirebaseFunctions? _functionsOverride;

  /// 질문 등록·답변 채택은 크래커가 오가서 서버 함수로 한다.
  /// Firestore만 넣어 만드는 테스트에서 Functions를 미리 잡지 않도록 늦게 연다.
  @override
  FirebaseFunctions get _functions =>
      _functionsOverride ?? FirebaseFunctions.instance;
  final Map<String, String> _authorNicknameCache = {};

  /// 글쓴이들의 지금 닉네임. 공개 프로필(`profiles/{uid}`)에서 읽는다.
  ///
  /// 전에는 `users`를 whereIn으로 읽었다(2026-12-15에 바꿨다). 그 문서는 이제
  /// 주인만 읽어서(email·fcmTokens가 있다), 남이 한 명이라도 섞이면 **조회가
  /// 통째로 거절되고 글·댓글 목록이 안 뜬다.**
  @override
  Future<Map<String, String>> _getAuthorNicknames(Set<String> authorIds) async {
    final nicknames = <String, String>{};
    if (authorIds.isEmpty) return nicknames;

    for (final authorId in authorIds) {
      final cachedNickname = _authorNicknameCache[authorId];
      if (cachedNickname != null && cachedNickname.isNotEmpty) {
        nicknames[authorId] = cachedNickname;
      }
    }

    final missingAuthorIds = authorIds
        .where((authorId) => !_authorNicknameCache.containsKey(authorId))
        .toList();

    if (missingAuthorIds.isEmpty) {
      return nicknames;
    }

    final idsList = missingAuthorIds;
    for (var i = 0; i < idsList.length; i += 10) {
      final end = i + 10 > idsList.length ? idsList.length : i + 10;
      final chunk = idsList.sublist(i, end);
      final QuerySnapshot<Map<String, dynamic>> snap;
      try {
        snap = await _firestore
            .collection(publicProfilesCollection)
            .where(FieldPath.documentId, whereIn: chunk)
            .get();
      } catch (e) {
        // 지금 이름 붙이기는 덤이다. 못 읽어도 글에 박힌 이름으로 목록은
        // 띄운다 - 공개 프로필 규칙이 아직 안 나갔거나 잠깐 끊겼을 때 글·댓글
        // 목록이 통째로 안 뜨면 안 된다. 담아 두지 않아서 다음에 다시 묻는다.
        AppLogger.w('[CommunityRepository] 글쓴이 이름을 읽지 못함: $e');
        continue;
      }

      for (final doc in snap.docs) {
        final displayName = doc.data()[displayNameField] as String?;
        if (displayName != null && displayName.isNotEmpty) {
          _authorNicknameCache[doc.id] = displayName;
          nicknames[doc.id] = displayName;
        } else {
          _authorNicknameCache[doc.id] = '';
        }
      }
    }

    return nicknames;
  }
}
