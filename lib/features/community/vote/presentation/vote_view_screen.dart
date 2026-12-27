// ============================================================================
// lib/features/community/presentation/vote_view_screen.dart
// ============================================================================
//
// [역할]
// 투표 상세 보기 및 토론 피드 화면.
// 상단에 투표 카드(VoteCard)를 그대로 노출하여 직관성을 유지하고,
// 하단에 해당 주제에 대한 의견/토론 댓글 리스트와 스티키 입력 창을 배치.
//
// [레이어]
// Presentation Layer > Screens
import 'package:parrokit/features/community/shared/presentation/widgets/community_avatar.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/reply_cancel_button.dart';
import 'package:parrokit/features/community/shared/presentation/comment_list_scroll.dart';
import 'package:parrokit/features/community/shared/presentation/comment_submit.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/features/community/shared/presentation/comment_threads.dart';
import 'package:parrokit/features/community/vote/presentation/vote_confirm_text.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/comment.dart';
import 'vote_screen.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_action_taps.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_reply_button.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_row.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comments_load_failed.dart';
import 'package:parrokit/features/community/shared/presentation/community_delete_text.dart';

class VoteViewScreen extends StatefulWidget {
  final String voteId;

  const VoteViewScreen({super.key, required this.voteId});

  @override
  State<VoteViewScreen> createState() => _VoteViewScreenState();
}

class _VoteViewScreenState extends State<VoteViewScreen>
    with CommentListScroll<VoteViewScreen>, CommentSubmit<VoteViewScreen> {
  // ─────────────────────────────────────────────────────────────────
  // 상태 & 데이터
  // ─────────────────────────────────────────────────────────────────
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  bool _isFetchingDetails = true;

  bool get _canSubmitComment => _commentController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = context.read<UserProvider>().currentUser;
      final provider = context.read<CommunityProvider>();

      await provider.fetchPostDetails(widget.voteId);

      final futures = <Future<void>>[
        provider.fetchComments(widget.voteId, currentUserId: user?.id),
        provider.loadUserActions(widget.voteId, userId: user?.id),
      ];
      if (user != null) {
        futures.add(provider.fetchMyVotes(user.id));
      }

      await Future.wait(futures);
      provider.incrementViewCount(widget.voteId, userId: user?.id);

      if (mounted) {
        setState(() {
          _isFetchingDetails = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    disposeScroll();
    super.dispose();
  }

  void _focusCommentInput() {
    FocusScope.of(context).requestFocus(_commentFocusNode);
  }

  /// 보내는 일은 게시판·질문과 같은 곳에서 한다([CommentSubmit], 반복 363).
  void _submitComment() {
    submitComment(
      postId: widget.voteId,
      controller: _commentController,
      focusNode: _commentFocusNode,
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final provider = context.watch<CommunityProvider>();
    // 사람이 바뀌면 이 화면을 다시 그려야 한다 - 댓글 줄이 **지금** 이름과
    // 사진을 보여 주기 때문이다(6차 반복 80). 값은 여기서 쓰지 않지만 이
    // watch를 지우면 그 고침이 조용히 풀린다(반복 97에 하마터면 지웠다).
    context.watch<UserProvider>();
    final voteItem =
        provider.posts.where((p) => p.id == widget.voteId).firstOrNull;

    if (_isFetchingDetails) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (voteItem == null) {
      // 전에는 글자 한 줄만 있고 위 바가 없어 뒤로 갈 길도 없었다(5차).
      return MissingPostView(
        boardType: votePostType,
        appBarTitle: '투표',
        blocked: provider.isPostByBlocked(widget.voteId),
        onRetry: provider.postFailed
            ? () => provider.retryPost(widget.voteId,
                userId: context.read<UserProvider>().currentUser?.id)
            : null,
      );
    }

    // 댓글을 적다 뒤로를 누르면 버릴지 묻는다(안드로이드 점검 139).
    final page = Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: '뒤로',
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: colorScheme.onSurface, size: 20),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          // 예전 '투표 상세 토론'. 게시판·질문 상세와 같이 짧게(5차).
          '투표',
          style:
              context.texts.titleMedium.copyWith(color: colorScheme.onSurface),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child:
              Container(color: context.tokens.surfaceContainerHigh, height: 1),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: scrollController,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 투표 카드 표시
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: VoteCard(
                      item: voteItem,
                      selectedOption: provider.myVotes[voteItem.id],
                      showResult: false,
                      showToggleResultButton: false,
                      enablePostActions: true,
                      isPostLiked: provider.isPostLiked(widget.voteId),
                      isPostScrapped: provider.isPostScrapped(widget.voteId),
                      onTogglePostLike: () =>
                          togglePostLike(context, voteItem.id),
                      onTogglePostScrap: () =>
                          togglePostScrap(context, voteItem.id),
                      onMorePressed: () => _showVoteOptionsSheet(voteItem),
                      onSelect: (idx) async {
                        final user = signedInUserOrNotify(context);
                        if (user == null) return;
                        // 실패하면 고른 것이 조용히 되돌아갔다. 까닭을 알린다(5차 381).
                        final ok =
                            await provider.votePost(voteItem.id, idx, user.id);
                        if (!ok) {
                          showToast(provider.errorMessage ?? voteFailedText);
                        }
                      },
                      onToggleResult: () {},
                    ),
                  ),

                  // Divider
                  Container(
                    height: 8,
                    color: colorScheme.onSurface.withValues(alpha: 0.08),
                  ),

                  // Comments section header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                    child: Text(
                      // 게시판 상세와 같은 말('댓글 3'). 예전 '토론 & 의견 (3)'.
                      provider.commentsFailedIn(widget.voteId)
                          ? '댓글'
                          : '댓글 ${provider.commentsOf(widget.voteId).length}',
                      style: context.texts.titleMedium
                          .copyWith(color: colorScheme.onSurface),
                    ),
                  ),

                  // List of comments
                  if (provider.commentsFailedIn(widget.voteId))
                    CommentsLoadFailed(postId: widget.voteId)
                  else if (provider.commentsOf(widget.voteId).isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40.0),
                      child: Center(
                        child: Text(
                          '첫 댓글을 남겨 보세요.',
                          style: context.texts.bodyMedium
                              .copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  else
                    ..._buildStructuredComments(
                        provider.commentsOf(widget.voteId), voteItem.authorId),
                ],
              ),
            ),
          ),

          // Sticky Reply Input Bar
          _buildStickyReplyBar(),
        ],
      ),
    );
    return DraftFieldPopScope(controller: _commentController, child: page);
  }

  List<Widget> _buildStructuredComments(
      List<Comment> allComments, String postAuthorId) {
    final colorScheme = Theme.of(context).colorScheme;
    final threads = threadComments(allComments);

    final List<Widget> widgets = [];
    for (var i = 0; i < threads.length; i++) {
      final thread = threads[i];
      widgets
          .add(_buildCommentItem(thread.parent, postAuthorId, isReply: false));

      for (final reply in thread.replies) {
        widgets.add(_buildCommentItem(reply, postAuthorId, isReply: true));
      }

      if (i < threads.length - 1) {
        widgets.add(Divider(
            color: colorScheme.onSurface.withValues(alpha: 0.06), height: 1));
      }
    }
    return widgets;
  }

  Widget _buildCommentItem(Comment comment, String postAuthorId,
      {required bool isReply}) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUser = context.read<UserProvider>().currentUser;
    final isDeleted = comment.isDeleted;
    final provider = context.watch<CommunityProvider>();
    final isLiked = provider.likedCommentIds.contains(comment.id);
    final isBlocked = provider.isAuthorBlocked(comment.authorId);

    // 지금 이름과 사진을 보여 준다(6차 반복 80). 게시판·질문은 처음부터
    // 이렇게 했고 **투표만 댓글에 박힌 값(authorAvatarUrl·authorNickname)을
    // 그대로 썼다.** 그래서 이름이나 사진을 바꿔도 투표 댓글에는 옛 것이
    // 남았다. 게다가 프사를 바꾸면 옛 파일을 지우므로, 박힌 주소는 404가 되고
    // 그 자리는 **빈 원**이 됐다.
    //
    // 박힌 값은 폴백으로 둔다 - 아직 못 읽었거나 떠난 사람의 몫이다.
    final cached = provider.getCachedUser(comment.authorId);
    final isMine = currentUser != null && comment.authorId == currentUser.id;
    final author = liveCommunityAuthor(
      isMine: isMine,
      currentUser: currentUser,
      cached: cached,
      storedName: comment.authorNickname,
      storedPhotoUrl: comment.authorAvatarUrl,
    );
    final authorPhotoUrl = isBlocked ? null : author.photoUrl;
    final authorNickname = isBlocked ? blockedAuthorName : author.name;

    return GestureDetector(
      onLongPress: () => _showCommentOptionsSheet(comment),
      behavior: HitTestBehavior.opaque,
      child: CommentRow(
        isReply: isReply,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CommunityAvatar(
              photoUrl: isDeleted ? null : authorPhotoUrl,
              radius: 18,
              backgroundColor: context.tokens.surfaceContainerHigh,
              icon: isBlocked ? Icons.block_rounded : Icons.person,
              iconSize: 20,
              iconColor: context.tokens.textDisabled,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // 긴 이름이 시간·메뉴를 화면 밖으로 밀지 않게 줄인다.
                      // 질문 답변과 같은 꼴이다(손님 눈 목록 31 '느2').
                      Expanded(
                        child: Row(
                          children: [
                            // 지운 댓글에는 이름을 적지 않는다(5차 403).
                            if (!isDeleted)
                              Flexible(
                                child: Text(
                                  authorNickname,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.texts.bodyMedium
                                      .copyWith(color: colorScheme.onSurface),
                                ),
                              ),
                            if (comment.authorId == postAuthorId &&
                                !isDeleted &&
                                !isBlocked) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: context.tokens.primarySoft,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xs),
                                ),
                                child: Text(
                                  '작성자',
                                  style: context.texts.labelSmall
                                      .copyWith(color: context.tokens.primary),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // 지운 댓글에는 시간도 적지 않는다. 게시판은 숨기는데
                      // 투표만 남아서, 이름 없는 줄에 시간만 떠 있었다(5차 406).
                      if (comment.createdAt != null && !isBlocked && !isDeleted)
                        Text(
                          formatCommunityTimeAgo(comment.createdAt),
                          style: context.texts.bodySmall
                              .copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      // 지운 댓글의 옵션 시트는 열리지 않는다(가드가 있다).
                      // 눌러도 아무 일도 없는 단추를 보여 주지 않는다(5차 406).
                      if (!isBlocked && !isDeleted) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: '댓글 옵션',
                          icon: const Icon(Icons.more_vert_rounded, size: 18),
                          color: colorScheme.onSurfaceVariant,
                          onPressed: () => _showCommentOptionsSheet(comment),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (isReply &&
                      comment.replyToNickname != null &&
                      !isDeleted &&
                      !isBlocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '@${comment.replyToNickname}',
                        style: context.texts.labelMedium
                            .copyWith(color: context.tokens.primary),
                      ),
                    ),
                  Text(
                    isDeleted
                        ? deletedCommentText
                        : isBlocked
                            ? blockedCommentText
                            : comment.content,
                    // 게시판 댓글과 같은 크기·굵기로(5차).
                    style: context.texts.bodyReading.copyWith(
                        color: isDeleted
                            ? context.tokens.textDisabled
                            : colorScheme.onSurface,
                        height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  if (!isDeleted && !isBlocked)
                    Row(
                      children: [
                        Semantics(
                            container: true,
                            button: true,
                            selected: isLiked,
                            label: '좋아요',
                            child: GestureDetector(
                              // 전에는 로그인하지 않았으면 말없이 돌아섰다(반복 360).
                              onTap: () {
                                final user = signedInUserOrNotify(context);
                                if (user == null) return;
                                provider.toggleCommentLike(
                                    widget.voteId, comment.id, user.id);
                              },
                              child: Row(
                                children: [
                                  Icon(
                                    isLiked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    size: 15,
                                    color: isLiked
                                        ? context.tokens.danger
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${comment.likeCount}',
                                    style: context.texts.bodySmall.copyWith(
                                        color: isLiked
                                            ? context.tokens.danger
                                            : colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            )),
                        const SizedBox(width: 16),
                        CommentReplyButton(
                          onTap: () {
                            provider.setReplyingTo(widget.voteId, comment);
                            _focusCommentInput();
                          },
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 댓글 옵션. 게시판·질문과 **같은 시트**를 쓴다(6차 반복 92).
  /// 전에는 셋이 같은 다섯 가지를 저마다 적어 두어, 하나만 빠뜨리면 그
  /// 화면에서만 안 됐다.
  void _showCommentOptionsSheet(Comment comment) {
    showCommentOptionsSheet(
      context: context,
      postId: widget.voteId,
      comment: comment,
    );
  }

  /// 투표 옵션. 게시판·질문과 **같은 시트**를 쓴다(6차 반복 94).
  Future<void> _showVoteOptionsSheet(Post vote) =>
      showPostOptionsSheet(context: context, post: vote, kind: '투표');

  Widget _buildStickyReplyBar() {
    final colorScheme = Theme.of(context).colorScheme;
    final provider = context.watch<CommunityProvider>();
    final currentUser = context.watch<UserProvider>().currentUser;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (provider.replyingToIn(widget.voteId) != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 1),
            color: context.tokens.surfaceContainer,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    replyingToLabel(
                        provider.replyingToIn(widget.voteId)?.authorNickname ??
                            ''),
                    style: context.texts.labelMedium
                        .copyWith(color: context.tokens.textSecondary),
                  ),
                ),
                ReplyCancelButton(
                    onTap: () => provider.setReplyingTo(widget.voteId, null),
                    color: context.tokens.textTertiary),
              ],
            ),
          ),
        Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            boxShadow: [
              BoxShadow(
                color: colorScheme.shadow.withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, -4),
              ),
            ],
            border: Border(
              top: BorderSide(
                  color: context.tokens.surfaceContainerHigh, width: 1),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: SafeArea(
            child: Row(
              children: [
                CommunityAvatar(
                  photoUrl: currentUser?.photoUrl,
                  radius: 16,
                  backgroundColor: context.tokens.surfaceContainerHigh,
                  iconSize: 18,
                  iconColor: context.tokens.textDisabled,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: colorScheme.surface, width: 1),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: TextField(
                      controller: _commentController,
                      focusNode: _commentFocusNode,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submitComment(),
                      decoration: InputDecoration(
                        hintText: commentInputHint(
                            replying:
                                provider.replyingToIn(widget.voteId) != null),
                        fillColor: colorScheme.surfaceContainerHigh,
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8.0),
                      ),
                      style: context.texts.bodyMedium
                          .copyWith(color: colorScheme.onSurface),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: commentSendTooltip(
                      replying: provider.replyingToIn(widget.voteId) != null),
                  icon: Icon(
                    Icons.send_rounded,
                    color: _canSubmitComment
                        ? context.tokens.primary
                        : colorScheme.onSurfaceVariant,
                    size: 22,
                  ),
                  // 꺼진 단추를 눌러도 아무 일이 없던 자리에서 까닭을 말한다(5차).
                  onPressed: _canSubmitComment
                      ? _submitComment
                      : () => showToast(commentBlockedReason(
                            hasText: _canSubmitComment,
                            replying:
                                provider.replyingToIn(widget.voteId) != null,
                          )!),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
