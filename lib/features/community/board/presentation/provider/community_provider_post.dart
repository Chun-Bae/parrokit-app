part of '../../../shell/presentation/providers/community_provider.dart';

extension CommunityProviderPost on CommunityProvider {
  List<Post> getBoardPostsByFilter(String selectedFilter) {
    final boardPosts = _posts.where((post) => post.postType == boardPostType);
    if (selectedFilter == '전체') {
      return boardPosts.toList();
    }
    return boardPosts.where((post) => post.category == selectedFilter).toList();
  }

  /// [quiet]면 새 목록이 올 때까지 보던 목록을 둔다. 못 받으면 그대로 남는다.
  /// 사람이 부탁하지 않은 새로고침(앱으로 돌아왔을 때)이 쓴다.
  Future<void> fetchPosts({
    String? postType,
    bool refresh = false,
    bool quiet = false,
  }) async {
    final request = postType == null ? _postTypeRequest : ++_postTypeRequest;
    if (_isLoading) {
      // 한 탭 목록을 읽는 중에 다른 탭(게시판·질문·투표)으로 바꾸면 예전엔
      // 이 요청을 버려서, 새 탭에 이전 탭 글만 남아 '글이 없다'로 보였다(5차).
      // 다른 종류를 부탁받았으면 지금 읽기가 끝나길 기다렸다가 읽고, 그 사이
      // 더 새 요청이 오면 이 요청은 그만둔다.
      if (postType == null || postType == _currentPostType) return;
      while (_isLoading) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        if (request != _postTypeRequest) return;
      }
    }
    if (postType != null && request != _postTypeRequest) return;

    if (postType != null) {
      _currentPostType = postType;
    }

    final keepUntilLoaded = refresh && quiet;
    if (refresh && !quiet) {
      _lastDocument = null;
      _hasMorePosts = true;
      _posts.clear();
      _userCache.clear();
    }

    // 개발 빌드에서 가짜 커뮤니티를 켰으면 서버 대신 가짜 글을 보여준다.
    if (kFakeCommunity) {
      _posts = fakeCommunityPosts(_currentPostType);
      _hasMorePosts = false;
      _isLoading = false;
      _notifyListenersSafe();
      return;
    }

    _isLoading = true;
    _listFailed = false;
    _errorMessage = null;
    _notifyListenersSafe();

    try {
      final page = await _repository.getPosts(
        postType: _currentPostType,
        limit: CommunityProvider.postsPageSize,
        startAfter: keepUntilLoaded ? null : _lastDocument,
      );
      if (keepUntilLoaded) {
        _posts.clear();
        _userCache.clear();
      }

      // 전에는 커서를 받아 둘 곳이 없어서 _lastDocument가 끝까지 null이었다.
      // 그래서 startAfter도 늘 null이고, 최신 20개를 넘어가는 글은 볼
      // 방법이 없었다. 더 읽으려고 refresh 없이 다시 불러도 같은 20개가
      // 한 번 더 쌓였다.
      _lastDocument = page.lastDocument ?? _lastDocument;
      _hasMorePosts = page.hasMore;

      final visiblePosts = page.posts
          .where((post) => !_blockedUserIds.contains(post.authorId))
          .toList();
      // 알림이나 활동에서 먼저 연 글이 이 페이지에 또 있으면 두 번 보인다.
      final arrived = {for (final post in visiblePosts) post.id};
      _posts = [
        ..._posts.where((post) => !arrived.contains(post.id)),
        ...visiblePosts,
      ];

      await _fetchMissingUsers(
        visiblePosts.map((p) => p.authorId).whereType<String>(),
      );
    } catch (e) {
      if (keepUntilLoaded) {
        AppLogger.w('[Community] 돌아온 뒤 목록을 다시 받지 못했어요: $e');
      } else {
        _listFailed = true;
        _failedOffline = looksOffline(e);
        _errorMessage = communityErrorText(CommunityJob.load, e);
      }
    } finally {
      _isLoading = false;
      _notifyListenersSafe();
    }
  }

  /// 다음 페이지를 이어 읽는다. 더 없으면 아무것도 하지 않는다.
  ///
  /// 게시판·질문·투표 목록이 post_list_paging.dart를 통해 부른다.
  Future<void> loadMorePosts() async {
    if (_isLoading || !_hasMorePosts) return;
    await fetchPosts();
  }

  /// 못 연 글을 다시 부른다. 상세 화면이 처음 열 때 부르는 것과 같다.
  Future<void> retryPost(String postId, {String? userId}) async {
    await fetchPostDetails(postId);
    await Future.wait([
      fetchComments(postId, currentUserId: userId),
      loadUserActions(postId, userId: userId),
      if (userId != null) fetchMyVotes(userId),
    ]);
    _notifyListenersSafe();
  }

  /// 이미 받아 둔 글을 새것으로 바꾼다. 알림을 눌러 들어온 사람은 방금 달린 댓글과
  /// 끝난 투표를 보러 온 것이라, 아까 받아 둔 글을 그대로 보여 주지 않는다. 새것이
  /// 올 때까지 보던 것을 두고, 못 받으면 그대로 둔다. 안 받아 둔 글이면 아무것도 하지
  /// 않는다(화면이 스스로 받는다).
  Future<void> refreshPostIfLoaded(String postId) async {
    if (isFakePost(postId) || !_posts.any((p) => p.id == postId)) return;
    try {
      final post = await _repository.getPostById(postId);
      final gone = post == null || _isBlockedAuthor(post.authorId);
      if (post != null && gone) _noteBlockedPost(post);
      _posts = [
        for (final p in _posts)
          if (p.id != postId) p else if (!gone) post,
      ];
      _notifyListenersSafe();
    } catch (e) {
      AppLogger.w('[Community] 알림으로 연 글을 다시 받지 못했어요: $e');
    }
  }

  Future<void> fetchPostDetails(String postId) async {
    _postFailed = false;
    if (_posts.any((p) => p.id == postId)) return;

    try {
      final post = await _repository.getPostById(postId);
      if (post != null && _isBlockedAuthor(post.authorId)) {
        _noteBlockedPost(post);
        _notifyListenersSafe();
      } else if (post != null) {
        _posts = List.from(_posts)..add(post);

        await _fetchMissingUsers([post.authorId]);

        _notifyListenersSafe();
      }
    } catch (e) {
      _postFailed = true;
      _failedOffline = looksOffline(e);
      _errorMessage = communityErrorText(CommunityJob.load, e);
    }
  }

  Future<bool> addPost(
    String title,
    String content,
    String category, {
    String postType = boardPostType,
    required String authorId,
    required String authorNickname,
    String? authorAvatarUrl,
    List<String> tags = const [],
    List<File> imageFiles = const [],
    List<VoteOption>? voteOptions,
    DateTime? voteEndTime,
    void Function(int current, int total, double progress)? onImageProgress,
    String? postId,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _notifyListenersSafe();

    try {
      await addPostUseCase.execute(
        title: title,
        content: content,
        category: category,
        postType: postType,
        authorId: authorId,
        authorNickname: authorNickname,
        authorAvatarUrl: authorAvatarUrl,
        tags: tags,
        imageFiles: imageFiles,
        voteOptions: voteOptions,
        voteEndTime: voteEndTime,
        onImageProgress: onImageProgress,
        postId: postId,
      );

      _isLoading = false;
      await fetchPosts(refresh: true);

      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.write, e);
      _isLoading = false;
      _notifyListenersSafe();
      return false;
    }
  }

  Future<bool> editPost(
    String postId, {
    required String title,
    required String content,
    required String category,
    required List<String> tags,
    required List<String> existingImageUrls,
    required List<File> newImageFiles,
    required String authorId,
    void Function(int current, int total, double progress)? onImageProgress,
  }) async {
    if (isFakePost(postId)) return false; // 가짜 글은 서버에 쓰지 않는다

    _isLoading = true;
    _errorMessage = null;
    _notifyListenersSafe();

    try {
      // firstWhere를 orElse 없이 쓰고 있었다. 목록에 없으면 StateError가 나고,
      // 그게 그대로 _errorMessage에 담겨 "Bad state: No element"가 토스트로
      // 떴다. 글 목록은 최신 20개만 들고 있어서 못 찾는 경우가 생긴다.
      final matched = _posts.where((p) => p.id == postId);
      if (matched.isEmpty) {
        _errorMessage = '수정할 글을 찾지 못했어요. 목록을 새로고침한 뒤 다시 시도해 주세요.';
        _isLoading = false;
        _notifyListenersSafe();
        return false;
      }
      final postToEdit = matched.first;

      final edited = await editPostUseCase.execute(
        existingPost: postToEdit,
        title: title,
        content: content,
        category: category,
        tags: tags,
        existingImageUrls: existingImageUrls,
        newImageFiles: newImageFiles,
        authorId: authorId,
        onImageProgress: onImageProgress,
      );

      // 전에는 목록을 처음부터 다시 받았다. 최신 20개 밖의 글이나, 내 활동에서
      // 연 다른 종류의 글은 그 목록에 없어서, 고치고 나면 '지워졌거나 비공개로
      // 바뀌었어요'가 떴다(손님 눈 목록 32 '브2').
      _posts = [
        for (final p in _posts)
          if (p.id != postId)
            p
          else
            p.copyWith(
              title: edited.title,
              content: edited.content,
              category: edited.category,
              tags: List.of(edited.tags),
              hasImage: edited.hasImage,
              imageUrls: edited.imageUrls,
              snippet: edited.snippet,
              updatedAt: edited.updatedAt,
              editHistory: edited.editHistory,
            ),
      ];
      _isLoading = false;
      _notifyListenersSafe();

      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.edit, e);
      _isLoading = false;
      _notifyListenersSafe();
      return false;
    }
  }

  Future<bool> deletePost(String postId) async {
    if (isFakePost(postId)) return false; // 가짜 글은 서버에 쓰지 않는다

    _isLoading = true;
    _errorMessage = null;
    _notifyListenersSafe();

    try {
      // editPost와 같은 이유로 orElse 없는 firstWhere를 쓰지 않는다.
      final matched = _posts.where((p) => p.id == postId);
      if (matched.isEmpty) {
        _errorMessage = '지울 글을 찾지 못했어요. 목록을 새로고침한 뒤 다시 시도해 주세요.';
        _isLoading = false;
        _notifyListenersSafe();
        return false;
      }
      await deletePostUseCase.execute(matched.first);

      _posts.removeWhere((post) => post.id == postId);
      _deletedPostIds.add(postId);

      _isLoading = false;
      _notifyListenersSafe();
      return true;
    } catch (e) {
      _errorMessage = communityErrorText(CommunityJob.delete, e);
      _isLoading = false;
      _notifyListenersSafe();
      return false;
    }
  }
}
