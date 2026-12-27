import 'package:parrokit/core/content/kst_day.dart';
import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';
import 'package:parrokit/core/shared/utils/firestore_write_now.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/list_query.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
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

  /// 글·댓글을 서버에 바로 적는다. 닿지 못하면 실패로 끝난다.
  ///
  /// `set`·`update`·배치는 인터넷이 없으면 기기에 쌓아 두고, 다시 이어질 때까지
  /// 끝나지 않는다. 그래서 끊긴 채 글을 올리면 '글을 올리는 중이에요…' 창이 닫을
  /// 길 없이 떠 있었고, 앱을 끄고 다시 쓴 글이 두 번 올라갈 수 있었다(손님 눈
  /// 목록 30 '푸2', 12-26). 트랜잭션은 쌓아 두지 않는다.
  ///
  /// [on]은 있어야 하는 문서다. 그 사이 지워졌으면 적지 않고 던진다.
  @override
  Future<void> _writeNow(
    void Function(Transaction transaction) write, {
    DocumentReference? on,
  }) =>
      _firestore.transactNow((transaction) async {
        if (on != null && !(await transaction.get(on)).exists) {
          throw StateError('${on.path} 문서가 없습니다.');
        }
        write(transaction);
      });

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
