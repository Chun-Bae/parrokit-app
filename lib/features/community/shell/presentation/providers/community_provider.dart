// lib/features/community/shell/providers/community_provider.dart
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/features/community/shell/data/debug_fake_community.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/data/services/community_image_service.dart';
import 'package:parrokit/features/community/shell/domain/community_deadline.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/add_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/edit_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/post/delete_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/comment/add_comment_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/comment/delete_comment_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/comment/update_comment_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/question/add_question_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/question/accept_answer_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/vote/vote_post_usecase.dart';
import 'package:parrokit/features/community/shell/domain/usecases/user_action/user_action_usecases.dart';
import 'dart:io';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';

part '../../../board/presentation/provider/community_provider_post.dart';
part '../../../vote/presentation/provider/community_provider_vote.dart';
part 'community_provider_comment.dart';
part 'community_provider_user_action.dart';
part '../../../question/presentation/provider/community_provider_question.dart';

/// 글 하나에 딸린 댓글과 답글 표시.
///
/// 글을 읽다가 알림을 눌러 다른 글을 열면 두 글이 함께 열려 있다. 전에는 한 자리를
/// 같이 써서, 뒤로 돌아오면 댓글 여섯 개짜리 글이 '댓글 0'이었다(손님 눈 목록 28
/// '호2').
class _PostComments {
  List<Comment> comments = [];

  /// 못 불러왔는지.
  bool failed = false;
  Comment? replyingTo;

  /// 부를 때마다 1씩 늘린다. 늦게 끝난 이전 요청이 목록을 채우지 않게 한다.
  int request = 0;
}

class CommunityProvider with ChangeNotifier {
  /// 셋 다 안 주면 평소처럼 실제 Firebase에 붙는 것을 만든다.
  ///
  /// 받게 바꾼 이유는 테스트다. 전에는 필드에서 바로 만들었고, 그 안에서
  /// FirebaseFirestore.instance를 즉시 읽어서 테스트에서 이 Provider를
  /// 만들기만 해도 `[core/no-app]`으로 터졌다. 그래서 낙관적 업데이트를
  /// 되돌리는 코드에 테스트를 붙일 수 없었다.
  CommunityProvider({
    CommunityRepository? repository,
    CommunityImageService? imageService,
    FirebaseUserService? userService,
  })  : _repository = repository ?? CommunityRepository(),
        _imageService = imageService ?? CommunityImageService(),
        _userService = userService ?? FirebaseUserService();

  final CommunityRepository _repository;
  final CommunityImageService _imageService;
  final FirebaseUserService _userService;

  late final AddPostUseCase addPostUseCase =
      AddPostUseCase(_repository, _imageService);
  late final EditPostUseCase editPostUseCase =
      EditPostUseCase(_repository, _imageService);
  late final DeletePostUseCase deletePostUseCase =
      DeletePostUseCase(_repository, _imageService);
  late final AddCommentUseCase addCommentUseCase =
      AddCommentUseCase(_repository);
  late final DeleteCommentUseCase deleteCommentUseCase =
      DeleteCommentUseCase(_repository);
  late final UpdateCommentUseCase updateCommentUseCase =
      UpdateCommentUseCase(_repository);
  late final AddQuestionUseCase addQuestionUseCase =
      AddQuestionUseCase(_repository, _imageService);
  late final AcceptAnswerUseCase acceptAnswerUseCase =
      AcceptAnswerUseCase(_repository);
  late final VotePostUseCase votePostUseCase = VotePostUseCase(_repository);
  late final ToggleLikeUseCase toggleLikeUseCase =
      ToggleLikeUseCase(_repository);
  late final ToggleScrapUseCase toggleScrapUseCase =
      ToggleScrapUseCase(_repository);
  late final ToggleCommentLikeUseCase toggleCommentLikeUseCase =
      ToggleCommentLikeUseCase(_repository);
  late final LoadUserActionsUseCase loadUserActionsUseCase =
      LoadUserActionsUseCase(_repository);
  late final IncrementViewCountUseCase incrementViewCountUseCase =
      IncrementViewCountUseCase(_repository);

  /// 앱을 켠 뒤 내가 지운 글. 내 활동 목록이 돌아왔을 때 그 줄을 뺀다.
  final Set<String> _deletedPostIds = {};

  bool isPostDeleted(String postId) => _deletedPostIds.contains(postId);

  final Map<String, AppUser> _userCache = {};
  Set<String> _blockedUserIds = {};

  void setBlockedUserIds(Iterable<String> blockedUserIds) {
    final nextBlockedUserIds =
        blockedUserIds.where((id) => id.isNotEmpty).toSet();
    if (setEquals(_blockedUserIds, nextBlockedUserIds)) {
      return;
    }

    _blockedUserIds = nextBlockedUserIds;
    for (final post in _posts) {
      if (_isBlockedAuthor(post.authorId)) _noteBlockedPost(post);
    }
    _posts = _posts.where((post) => !_isBlockedAuthor(post.authorId)).toList();
    // 댓글은 빼지 않는다. 화면이 '차단한 사용자 / 차단한 사람의 댓글이에요.'로
    // 가린다. 빼면 그 댓글에 달린 **남의 답글까지** 사라졌다가 글을 다시 열면
    // 돌아왔다(손님 눈 목록 40 '차3').
    Future.microtask(notifyListeners);
  }

  /// 차단한 사람이 쓴 글이라 안 보여 준 글(글 id → 글쓴이). 스크랩한 글이나 알림에서
  /// 열었을 때 '지워졌거나 비공개'라고 하지 않으려고 적어 둔다.
  final Map<String, String> _blockedPostAuthors = {};

  void _noteBlockedPost(Post post) =>
      _blockedPostAuthors[post.id] = post.authorId;

  /// [postId]가 차단한 사람이 쓴 글이라 못 여는 것인지.
  bool isPostByBlocked(String postId) =>
      _blockedUserIds.contains(_blockedPostAuthors[postId]);

  bool isAuthorBlocked(String authorId) => _blockedUserIds.contains(authorId);

  bool _isBlockedAuthor(String authorId) => _blockedUserIds.contains(authorId);

  AppUser? getCachedUser(String uid) => _userCache[uid];

  /// 글쓴이의 지금 이름·사진을 읽어 둔다.
  ///
  /// 공개 프로필(`profiles/{uid}`)을 읽는다(2026-12-15). 남의 `users/{uid}`는
  /// 이제 주인만 읽어서, 전처럼 읽으면 모두 실패해 늘 글에 박힌 옛 이름이 보인다.
  /// 프로필이 없으면 계정을 지운 사람이다('알 수 없음').
  Future<void> _fetchMissingUsers(Iterable<String> uids) async {
    final missingUids = uids
        .where((uid) => !_userCache.containsKey(uid) && uid.isNotEmpty)
        .toSet();
    if (missingUids.isEmpty) return;

    await Future.wait(missingUids.map((uid) async {
      try {
        final user = await _userService.loadPublicProfile(uid: uid);
        if (user != null) {
          _userCache[uid] = user;
        } else {
          _userCache[uid] = AppUser(id: uid, displayName: '알 수 없음', email: '');
        }
      } catch (e) {
        // 캐시에 아무것도 넣지 않으므로 다음 렌더에서 이 uid를 다시 불러온다.
        // 일시적인 오류(오프라인 등)에는 그게 맞지만, 계속 실패하면 목록이
        // 다시 그려질 때마다 Firestore를 읽는다. 조용히 넘기지는 않는다.
        AppLogger.w('[CommunityProvider] 작성자 정보 불러오기 실패 uid=$uid: $e');
      }
    }));
  }

  List<Post> _posts = [];
  List<Post> get posts => _posts;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// 글 목록을 못 불러왔는지. 이때 빈 화면은 '없어요'가 아니라 못 불러온 것이다.
  bool _listFailed = false;
  bool get listFailed => _listFailed;

  /// [postId] 글의 댓글을 못 불러왔는지.
  bool commentsFailedIn(String postId) => _comments[postId]?.failed ?? false;

  /// 연 글을 못 불러왔는지. 지워진 글과 다르다.
  bool _postFailed = false;
  bool get postFailed => _postFailed;

  /// 목록이나 댓글을 못 불러온 까닭이 인터넷이 끊겨서였는지.
  bool _failedOffline = false;
  bool get failedOffline => _failedOffline;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// 한 번에 읽어 오는 글 수.
  static const int postsPageSize = 20;

  DocumentSnapshot? _lastDocument;

  bool _hasMorePosts = true;

  /// 다음 페이지가 남아 있는지. 마지막 페이지를 읽으면 false가 된다.
  bool get hasMorePosts => _hasMorePosts;

  final Map<String, _PostComments> _comments = {};
  _PostComments _commentsIn(String postId) =>
      _comments.putIfAbsent(postId, _PostComments.new);

  /// [postId] 글의 댓글.
  List<Comment> commentsOf(String postId) =>
      _comments[postId]?.comments ?? const [];

  Set<String> _likedCommentIds = {};
  Set<String> get likedCommentIds => _likedCommentIds;

  Map<String, int> myVotes = {};

  /// [postId] 글에서 답글을 다는 중인 댓글.
  Comment? replyingToIn(String postId) => _comments[postId]?.replyingTo;

  void setReplyingTo(String postId, Comment? comment) {
    _commentsIn(postId).replyingTo = comment;
    notifyListeners();
  }

  final Map<String, bool> _postLikedStates = {};
  final Map<String, bool> _postScrappedStates = {};

  String _currentPostType = boardPostType;

  /// 지금 [posts]가 담고 있는 글의 종류(게시판·질문·투표). 탭들이 한 목록을
  /// 같이 쓰므로, 돌아온 탭이 제 글인지 보는 데 쓴다(2026-12-03).
  String get currentPostType => _currentPostType;

  /// 종류(게시판·질문·투표)를 정해 부른 fetchPosts마다 1씩 늘린다. 다른 종류를
  /// 읽는 중에 기다리던 요청이 그 사이 더 새 요청이 왔는지 보는 데 쓴다.
  int _postTypeRequest = 0;

  /// 이름에 Safe가 붙어 있지만 여기서는 아무것도 막지 않는다. 그냥
  /// notifyListeners()다. 커뮤니티 기능 전체에서 쉰 곳 넘게 부른다.
  ///
  /// 같은 이름의 메서드가 CommunityNotificationProvider에도 있고 그쪽은
  /// `if (_isActive && hasListeners)`로 실제로 막는다. 이름이 같아서
  /// 이쪽도 막아 준다고 읽기 쉬우니 적어 둔다.
  ///
  /// 지금은 CommunityProvider가 앱 루트에 한 번 만들어지는 Provider라
  /// dispose 뒤에 불릴 일이 사실상 없어서 그대로 뒀다. 화면마다 만드는
  /// 구조로 바뀌면 여기에 실제 가드가 필요하다.
  void _notifyListenersSafe() {
    notifyListeners();
  }

  void clear() {
    _posts.clear();
    _isLoading = false;
    _errorMessage = null;
    _lastDocument = null;
    _hasMorePosts = true;
    _comments.clear();
    _likedCommentIds.clear();
    _postLikedStates.clear();
    _postScrappedStates.clear();
    myVotes.clear();
    notifyListeners();
  }
}
