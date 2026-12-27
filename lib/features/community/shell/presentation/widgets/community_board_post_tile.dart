import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/shared/widgets/wrapping_header.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

class CommunityBoardPostTile extends StatelessWidget {
  final Post post;

  /// 글마다 붙는 분류 칩. 분류를 골라 거른 목록에서는 모든 글이 같은 분류라
  /// 같은 칩이 줄마다 반복된다. 그때는 숨긴다.
  final bool showCategory;

  const CommunityBoardPostTile({
    super.key,
    required this.post,
    this.showCategory = true,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    final userProvider = context.watch<UserProvider>();
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final authorName = resolveCommunityAuthorName(
      post: post,
      provider: provider,
      userProvider: userProvider,
    );

    return Semantics(
        button: true,
        child: InkWell(
          onTap: () =>
              context.push(AppRoutes.communityBoardViewPathOf(post.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showCategory) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: Text(
                      post.category,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  post.title,
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  post.snippet,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                // 이름이 길거나 조회가 다섯 자리면 공감·댓글 수가 화면 밖으로
                // 밀렸다(손님 눈 목록 26 고2, 12-25). 모자라면 수를 아랫줄로 내린다.
                WrappingHeader(
                  spacing: 12,
                  runSpacing: 6,
                  leading: [
                    Flexible(
                      child: Text(
                        '$authorName · ${formatCommunityTimeAgo(post.createdAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  trailing: [
                    _Metric(
                        name: '조회',
                        icon: Icons.remove_red_eye,
                        value: post.viewCount),
                    const SizedBox(width: 12),
                    _Metric(
                        name: '공감',
                        icon: Icons.thumb_up,
                        value: post.likeCount),
                    const SizedBox(width: 12),
                    _Metric(
                        name: '댓글',
                        icon: Icons.chat_bubble,
                        value: post.commentCount),
                  ],
                ),
              ],
            ),
          ),
        ));
  }
}

class _Metric extends StatelessWidget {
  final IconData icon;
  final int value;

  /// 화면 읽기에 쓸 이름. 아이콘만 있으면 '14 2 6'으로만 읽혔다(5차).
  final String name;

  const _Metric({
    required this.icon,
    required this.value,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: '$name $value',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorScheme.outline),
          const SizedBox(width: 4),
          Text(
            '$value',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
