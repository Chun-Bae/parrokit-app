import 'package:parrokit/features/community/shared/presentation/widgets/post_action_taps.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comment_item.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_comments_empty_state.dart';
import 'package:parrokit/features/community/shared/presentation/comment_threads.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/comments_load_failed.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

class BoardCommentsSection extends StatelessWidget {
  const BoardCommentsSection({
    super.key,
    required this.comments,
    required this.postAuthorId,
    required this.postId,
    required this.onFocusCommentInput,
    required this.onCommentMore,
    required this.formatTimeAgo,
  });

  final List<Comment> comments;
  final String postAuthorId;
  final String postId;
  final VoidCallback onFocusCommentInput;
  final void Function(Comment) onCommentMore;
  final String Function(DateTime?) formatTimeAgo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final failed = context
        .select<CommunityProvider, bool>((p) => p.commentsFailedIn(postId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 40),
        Divider(
            height: 1, thickness: 5, color: colorScheme.surfaceContainerHigh),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 28, 0),
          child: Text(
            failed ? '댓글' : '댓글 ${comments.length}',
            style: context.texts.titleLarge
                .copyWith(color: context.tokens.textTertiary),
          ),
        ),
        if (failed) ...[
          CommentsLoadFailed(postId: postId),
        ] else if (comments.isEmpty) ...[
          BoardCommentsEmptyState(onTap: onFocusCommentInput),
        ] else ...[
          const SizedBox(height: 8),
          ..._buildStructuredComments(context),
        ],
      ],
    );
  }

  List<Widget> _buildStructuredComments(BuildContext context) {
    final widgets = <Widget>[];
    for (final thread in threadComments(comments)) {
      widgets.add(_buildCommentItem(context, thread.parent, isReply: false));
      for (final reply in thread.replies) {
        widgets.add(_buildCommentItem(context, reply, isReply: true));
      }
    }
    return widgets;
  }

  Widget _buildCommentItem(BuildContext context, Comment comment,
      {required bool isReply}) {
    final currentUser = context.read<UserProvider>().currentUser;
    final isMyComment =
        currentUser != null && comment.authorId == currentUser.id;
    final provider = context.watch<CommunityProvider>();
    final isLiked = provider.likedCommentIds.contains(comment.id);

    return BoardCommentItem(
      comment: comment,
      isReply: isReply,
      isAuthor: comment.authorId == postAuthorId,
      isBlocked: provider.isAuthorBlocked(comment.authorId),
      isMyComment: isMyComment,
      isLiked: isLiked,
      currentUser: currentUser,
      cachedUser: provider.getCachedUser(comment.authorId),
      onLike: () {
        // 전에는 로그인하지 않았으면 말없이 돌아섰다. 질문 화면처럼 알린다
        // (반복 360에서 찾음, 2026-12-03 고침).
        final user = signedInUserOrNotify(context);
        if (user == null) return;
        context
            .read<CommunityProvider>()
            .toggleCommentLike(postId, comment.id, user.id);
      },
      onReply: () {
        context.read<CommunityProvider>().setReplyingTo(postId, comment);
        onFocusCommentInput();
      },
      onMore: () => onCommentMore(comment),
      formatTimeAgo: formatTimeAgo,
    );
  }
}
