import 'package:parrokit/features/community/shared/presentation/comment_list_scroll.dart';
import 'package:parrokit/features/community/shared/presentation/comment_submit.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_action_tile.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comment_input_bar.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_meta_row.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_author_row.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_post_content_section.dart';
import 'package:parrokit/features/community/board/presentation/sections/board_comments_section.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/features/community/shell/presentation/missing_post_view.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comment_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_action_taps.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';

class BoardViewScreen extends StatefulWidget {
  final String postId;

  const BoardViewScreen({super.key, required this.postId});

  @override
  State<BoardViewScreen> createState() => _BoardViewScreenState();
}

class _BoardViewScreenState extends State<BoardViewScreen>
    with CommentListScroll<BoardViewScreen>, CommentSubmit<BoardViewScreen> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();

  bool get _canSubmitComment => _commentController.text.trim().isNotEmpty;

  bool _isFetchingDetails = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = context.read<UserProvider>().currentUser;
      final provider = context.read<CommunityProvider>();

      await Future.wait([
        provider.fetchPostDetails(widget.postId),
        provider.fetchComments(widget.postId, currentUserId: user?.id),
        provider.loadUserActions(widget.postId, userId: user?.id),
      ]);

      provider.incrementViewCount(widget.postId, userId: user?.id);

      if (mounted) {
        setState(() {
          _isFetchingDetails = false;
        });
      }
    });
  }

  void _focusCommentInput() {
    FocusScope.of(context).requestFocus(_commentFocusNode);
    Future<void>.delayed(const Duration(milliseconds: 20), () {
      if (!mounted) return;
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  /// 보내는 일은 질문·투표와 같은 곳에서 한다([CommentSubmit], 반복 363).
  void _submitComment() {
    submitComment(
      postId: widget.postId,
      controller: _commentController,
      focusNode: _commentFocusNode,
    );
  }

  /// 댓글 옵션. 투표·질문과 **같은 시트**를 쓴다(6차 반복 93).
  ///
  /// 전에는 게시판만 제 핸들러에 따로 두었다(반복 96에 지웠다). 셋이 같은 다섯 가지를
  /// 저마다 들고 있어서, 하나만 빠뜨리면 그 화면에서만 안 됐다(5차 399·400,
  /// 6차 반복 75·80).
  ///
  /// 보고에 넘기는 글 id도 `widget.postId` 하나로 맞췄다. 전에는 지우기·고치기는
  /// `widget.postId`, 신고는 `comment.postId`를 썼다. 지금 댓글은 둘이 같지만
  /// (`AddCommentUseCase`가 `postId`를 넣는다), **그 칸이 생기기 전에 쓴 옛
  /// 댓글은 빈 값**이라 신고가 글을 못 가리켰다.
  void _showCommentOptionsSheet(Comment comment) {
    showCommentOptionsSheet(
      context: context,
      postId: widget.postId,
      comment: comment,
    );
  }

  /// 글 옵션. 투표·질문과 **같은 시트**를 쓴다(6차 반복 95).
  ///
  /// 전에는 게시판만 제 핸들러에 따로 두었다(반복 96에 지웠다). 셋이 같은 네 가지를 저마다
  /// 들고 있어서, 지우기 확인이 게시판에만 있던 일이 생겼다(5차 400).
  void _showPostOptionsSheet(Post post) {
    showPostOptionsSheet(context: context, post: post, kind: '글');
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    disposeScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = colorScheme.surface;
    final likeAccent = context.tokens.primary; // blue[600] 느낌
    const scrapAccent = AppColors.communityScrapAccent; // 부드러운 노랑 느낌
    final sendAccent = context.tokens.primary;

    final provider = context.watch<CommunityProvider>();
    final liked = provider.isPostLiked(widget.postId);
    final scrapped = provider.isPostScrapped(widget.postId);

    // 지워졌거나 못 여는 글은 가짜 글로 그리지 않는다(5차). 전에는 제목이
    // 없는 글을 글처럼 보여 줘서 공감·스크랩·댓글칸이
    // 그대로 살아 있었다.
    final found = provider.posts.where((p) => p.id == widget.postId).toList();
    final post = found.isEmpty ? null : found.first;

    final comments = provider.commentsOf(widget.postId);
    if (_isFetchingDetails) {
      return Scaffold(
        backgroundColor: backgroundColor,
        body: Center(
          child: CircularProgressIndicator(color: likeAccent),
        ),
      );
    }

    if (post == null) {
      return MissingPostView(
        boardType: boardPostType,
        appBarTitle: '게시판',
        blocked: provider.isPostByBlocked(widget.postId),
        onRetry: provider.postFailed
            ? () => provider.retryPost(widget.postId,
                userId: context.read<UserProvider>().currentUser?.id)
            : null,
      );
    }

    final currentUser = context.watch<UserProvider>().currentUser;
    final isMe = currentUser != null && post.authorId == currentUser.id;
    final cachedAuthor = provider.getCachedUser(post.authorId);

    // 가로로 눕힌 폰에서 답글을 적을 때 머리줄·답글 줄·적는 칸이 자판 위에 다
    // 들어가게 머리줄을 낮춘다(12-25).
    final short = isShortScreen(context);
    final density = short ? VisualDensity.compact : null;
    // 댓글을 적다 뒤로를 누르면 버릴지 묻는다(안드로이드 점검 139).
    final page = Scaffold(
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, short ? 0 : 10, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '뒤로',
                    visualDensity: density,
                    onPressed: () => Navigator.maybePop(context),
                    icon:
                        const Icon(Icons.arrow_back_ios_new_rounded, size: 24),
                  ),
                  // 질문('질문')·투표('투표') 상세에는 제목이 있는데 여기만
                  // 없었다. 스크롤을 내리면 어느 탭의 글을 보는 중인지 알 수
                  // 없었다(5차).
                  Text(
                    '게시판',
                    style: context.texts.titleMedium.copyWith(
                        color: Theme.of(context).colorScheme.onSurface),
                  ),
                  const Spacer(),
                  // 글별 알림 끄기 버튼은 뺐다(5차). 기능이 없어 흐린 종 아이콘만
                  // 있었고, 글자도 없어 무엇인지 알 수 없었다(원칙 3·5).
                  IconButton(
                    tooltip: '글 옵션',
                    visualDensity: density,
                    onPressed: () => _showPostOptionsSheet(post),
                    icon: const Icon(Icons.more_vert_rounded, size: 24),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 28),
                    BoardPostMetaRow(post: post),
                    const SizedBox(height: 26),
                    BoardPostAuthorRow(
                      post: post,
                      currentUser: currentUser,
                      cachedAuthor: cachedAuthor,
                      isMe: isMe,
                      timeAgoText: boardPostTimeLabel(post),
                    ),
                    const SizedBox(height: 28),
                    BoardPostContentSection(post: post),
                    const SizedBox(height: 44),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        BoardActionTile(
                          icon:
                              liked ? Icons.thumb_up : Icons.thumb_up_outlined,
                          label: '공감',
                          count: post.likeCount,
                          selected: liked,
                          accentColor: likeAccent,
                          onTap: () => togglePostLike(context, widget.postId),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        BoardActionTile(
                          icon: scrapped
                              ? Icons.bookmark
                              : Icons.bookmark_outline,
                          label: '스크랩',
                          selected: scrapped,
                          accentColor: scrapAccent,
                          onTap: () => togglePostScrap(context, widget.postId),
                        ),
                      ],
                    ),
                    BoardCommentsSection(
                      comments: comments,
                      postAuthorId: post.authorId,
                      postId: widget.postId,
                      onFocusCommentInput: _focusCommentInput,
                      onCommentMore: _showCommentOptionsSheet,
                      formatTimeAgo: formatCommunityTimeAgo,
                    ),
                    const SizedBox(height: 280),
                  ],
                ),
              ),
            ),
            BoardCommentInputBar(
              replyingTo: provider.replyingToIn(widget.postId),
              onCancelReply: () => provider.setReplyingTo(widget.postId, null),
              controller: _commentController,
              focusNode: _commentFocusNode,
              onFocusInput: _focusCommentInput,
              onChanged: (_) => setState(() {}),
              onSubmit: _submitComment,
              onBlocked: () => showToast(commentBlockedReason(
                    hasText: _canSubmitComment,
                    replying: provider.replyingToIn(widget.postId) != null,
                  ) ??
                  ''),
              canSubmit: _canSubmitComment,
              sendAccent: sendAccent,
              backgroundColor: backgroundColor,
            ),
          ],
        ),
      ),
    );
    return DraftFieldPopScope(controller: _commentController, child: page);
  }
}

/// 글 머리의 시각 줄. 고친 적이 있으면 '(수정됨)'을 붙인다.
///
/// 화면 안 한 줄이던 것을 그대로 뗐다(정리 잡 반복 911) - 화면을 띄우지 않고
/// 표시를 볼 수 있게. 투표·질문 화면은 이 표시를 쓰지 않는다.
String boardPostTimeLabel(Post post, {DateTime? now}) =>
    '${formatCommunityTimeAgo(post.createdAt, now: now)}'
    '${post.editHistory.isNotEmpty ? ' (수정됨)' : ''}';
