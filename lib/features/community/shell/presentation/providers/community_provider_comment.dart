part of 'community_provider.dart';

extension CommunityProviderComment on CommunityProvider {
  // 이미지 로직은 CommunityImageService로 이관됨

  // 특정 게시글의 댓글 목록 가져오기 (현재 로그인된 유저 ID도 받아와서 좋아요 상태 셋팅)
  //
  // [quiet]면 새것이 올 때까지 보던 댓글과 답글 표시를 둔다. 보고 있는 글의 알림을
  // 눌렀을 때처럼 사람이 이미 읽거나 쓰는 중일 때 쓴다.
  Future<void> fetchComments(
    String postId, {
    String? currentUserId,
    bool quiet = false,
  }) async {
    final open = _commentsIn(postId);
    // 같은 글을 두 번 부르면 댓글이 두 벌이 됐다(5차). 마지막 요청만 목록을 채운다.
    final request = ++open.request;
    bool stale() => request != open.request;

    // 가짜 글(개발 빌드 전용)은 서버를 부르지 않고 가짜 댓글을 보여준다.
    if (isFakePost(postId)) {
      open
        ..comments = [...fakeCommunityComments(postId)]
        ..replyingTo = null;
      _notifyListenersSafe();
      return;
    }

    _errorMessage = null;
    if (!quiet) {
      open
        ..failed = false
        ..comments = []
        ..replyingTo = null;
    }

    try {
      final comments = await _repository.getComments(postId);
      if (stale()) return;
      open
        ..failed = false
        ..comments = [...comments];

      await _fetchMissingUsers(
        comments.map((c) => c.authorId).whereType<String>(),
      );
      if (stale()) return;

      if (currentUserId != null) {
        final liked = await _repository.getLikedCommentIds(currentUserId);
        if (stale()) return;
        _likedCommentIds = liked;
      } else {
        _likedCommentIds.clear();
      }

      _notifyListenersSafe();
    } catch (e) {
      if (stale()) return;
      if (quiet && !open.failed) return;
      open.failed = true;
      _failedOffline = looksOffline(e);
      _errorMessage = communityErrorText(CommunityJob.load, e);
      _notifyListenersSafe();
    }
  }

  Future<bool> addComment(
    String postId,
    String content, {
    required String authorId,
    required String authorNickname,
    String? authorAvatarUrl,
  }) async {
    if (isFakePost(postId)) return false; // 가짜 글은 서버에 쓰지 않는다

    _errorMessage = null;
    final open = _commentsIn(postId);
    try {
      final postIndex = _posts.indexWhere((p) => p.id == postId);
      final postType =
          postIndex != -1 ? _posts[postIndex].postType : boardPostType;

      final createdComment = await addCommentUseCase.execute(
        postId,
        content,
        postType: postType,
        authorId: authorId,
        authorNickname: authorNickname,
        authorAvatarUrl: authorAvatarUrl,
        replyingTo: open.replyingTo,
      );

      open
        ..replyingTo = null
        ..comments = [...open.comments, createdComment];

      if (postIndex != -1) {
        final p = _posts[postIndex];
        _posts[postIndex] = p.copyWith(commentCount: p.commentCount + 1);
      }

      _notifyListenersSafe();
      // 앞 댓글을 못 불러온 채 내 댓글만 올라갔으면 이제 마저 부른다.
      if (open.failed) {
        unawaited(fetchComments(postId, currentUserId: authorId));
      }
      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.write, e);
      _notifyListenersSafe();
      return false;
    }
  }

  /// 내 댓글의 글을 고친다(6차 반복 75, 사용자 요청).
  ///
  /// 지운 댓글은 고칠 수 없다. 고치면 '삭제된 댓글입니다' 자리에 글이
  /// 되살아나는데, 규칙은 status를 되돌리는 것을 막지 않으므로 화면에서
  /// 막는다.
  Future<bool> updateComment(
    String postId,
    String commentId,
    String content,
  ) async {
    if (isFakePost(postId)) return false; // 가짜 글은 서버에 쓰지 않는다
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;

    // 지운 댓글은 고치지 않는다. 화면 셋이 옵션 시트를 열기 전에 막고 있지만,
    // 한 곳만 잊어도 '삭제된 댓글입니다' 자리에 글이 되살아난다. 규칙은
    // status를 되돌리는 것을 막지 않는다.
    final open = _commentsIn(postId);
    final found = open.comments.indexWhere((c) => c.id == commentId);
    if (found != -1 && open.comments[found].isDeleted) {
      return false;
    }

    _errorMessage = null;
    try {
      await updateCommentUseCase.execute(postId, commentId, trimmed);

      final index = open.comments.indexWhere((c) => c.id == commentId);
      if (index != -1) {
        open.comments = List.from(open.comments)
          ..[index] = open.comments[index].copyWith(content: trimmed);
      }

      _notifyListenersSafe();
      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.edit, e);
      _notifyListenersSafe();
      return false;
    }
  }

  Future<bool> deleteComment(String postId, String commentId) async {
    if (isFakePost(postId)) return false; // 가짜 글은 서버에 쓰지 않는다

    _errorMessage = null;
    final open = _commentsIn(postId);
    try {
      await deleteCommentUseCase.execute(postId, commentId);

      final index = open.comments.indexWhere((c) => c.id == commentId);
      if (index != -1) {
        final deletedComment = open.comments[index].copyWith(
          status: deletedCommentStatus,
          content: deletedCommentContent,
        );
        open.comments = List.from(open.comments)..[index] = deletedComment;
      }

      _notifyListenersSafe();
      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.delete, e);
      _notifyListenersSafe();
      return false;
    }
  }

  Future<void> toggleCommentLike(
      String postId, String commentId, String userId) async {
    if (isFakePost(postId)) return; // 가짜 글은 서버에 쓰지 않는다

    _errorMessage = null;
    final open = _commentsIn(postId);
    final isLiked = _likedCommentIds.contains(commentId);
    final targetState = !isLiked;

    if (targetState) {
      _likedCommentIds.add(commentId);
    } else {
      _likedCommentIds.remove(commentId);
    }

    final commentIndex = open.comments.indexWhere((c) => c.id == commentId);
    if (commentIndex != -1) {
      final c = open.comments[commentIndex];
      open.comments[commentIndex] =
          c.copyWith(likeCount: c.likeCount + (targetState ? 1 : -1));
    }
    _notifyListenersSafe();

    try {
      await toggleCommentLikeUseCase.execute(
          postId, commentId, userId, targetState);
    } catch (e) {
      if (!targetState) {
        _likedCommentIds.add(commentId);
      } else {
        _likedCommentIds.remove(commentId);
      }
      // await 사이에 fetchComments·addComment·deleteComment가 목록을 갈아끼울 수
      // 있다. 위에서 잡아 둔 commentIndex를 그대로 쓰면 되돌리기가 엉뚱한 댓글의
      // 좋아요 수를 건드린다. 다시 찾는다.
      final rollbackIndex = open.comments.indexWhere((c) => c.id == commentId);
      if (rollbackIndex != -1) {
        final c = open.comments[rollbackIndex];
        open.comments[rollbackIndex] =
            c.copyWith(likeCount: c.likeCount + (!targetState ? 1 : -1));
      }
      _errorMessage = communityErrorText(CommunityJob.like, e);
      // 되돌리기만 하면 하트가 슬쩍 돌아갈 뿐이라 까닭을 알 수 없었다.
      // 글 공감과 같게 여기서 한 번 알린다(5차 383).
      showToast(_errorMessage!);
      _notifyListenersSafe();
    }
  }
}
