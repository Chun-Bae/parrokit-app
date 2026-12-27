import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 글은 보이는데 댓글·답변을 못 불러왔을 때 그 자리에 둔다. 전에는 댓글이 여섯 개
/// 달린 글에도 '댓글 0 · 첫 댓글을 남겨 보세요'라고 했다(손님 눈 목록 28 '포2').
class CommentsLoadFailed extends StatelessWidget {
  const CommentsLoadFailed({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    return LoadFailedState(
      compact: true,
      offline: provider.failedOffline,
      onRetry: () => provider.fetchComments(postId,
          currentUserId: context.read<UserProvider>().currentUser?.id),
    );
  }
}
