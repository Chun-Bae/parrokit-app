import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';
import 'package:parrokit/features/community/shell/presentation/widgets/community_board_post_tile.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'package:parrokit/data/models/post.dart';

class BoardScreen extends StatefulWidget {
  final String selectedFilter;

  const BoardScreen({super.key, required this.selectedFilter});

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> with RefreshAfterAway {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<CommunityProvider>()
          .fetchPosts(postType: boardPostType, refresh: true);
    });
  }

  @override
  void refreshAfterAway() {
    // 세 탭이 한 목록을 같이 쓴다. 지금 이 탭의 글일 때만 받는다.
    final provider = context.read<CommunityProvider>();
    if (provider.currentPostType != boardPostType) return;
    provider.fetchPosts(postType: boardPostType, refresh: true, quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    if (provider.isLoading && provider.posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final filteredPosts = provider.getBoardPostsByFilter(widget.selectedFilter);

    if (filteredPosts.isEmpty) {
      // 카테고리로 거르면 읽어 온 페이지에 맞는 글이 없을 수 있다. 더 오래된
      // 글이 남아 있으면 이어 읽는 단추는 PostListEmptyState가 단다.
      // 갈래를 골라 둔 사람에게 '아직 올라온 글이 없어요'는 거짓이다.
      // 게시판에는 글이 있는데 그 갈래에만 없는 것이다. 질문·투표 탭은
      // 이미 조건을 골랐는지에 따라 갈라 말한다(5차 493).
      final filtered = widget.selectedFilter != CommunityFilters.defaultBoard;
      return PostListEmptyState(
        icon: Icons.forum_outlined,
        title: filtered ? '고른 갈래에 맞는 글이 없어요.' : '아직 올라온 글이 없어요.',
        description: filtered
            ? '다른 갈래를 골라 보거나 직접 글을 남겨 보세요.'
            : '첫 글을 남겨 보세요.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => context
          .read<CommunityProvider>()
          .fetchPosts(postType: boardPostType, refresh: true),
      child: PostListPaging(
        child: ListView.separated(
          padding: const EdgeInsets.only(bottom: 80),
          itemCount: filteredPosts.length + 1,
          separatorBuilder: (context, index) =>
              index == filteredPosts.length - 1
                  ? const SizedBox.shrink()
                  : Divider(color: colorScheme.outlineVariant, height: 1),
          itemBuilder: (context, index) {
            if (index == filteredPosts.length) return const PostListFooter();
            return CommunityBoardPostTile(
              post: filteredPosts[index],
              showCategory:
                  widget.selectedFilter == CommunityFilters.defaultBoard,
            );
          },
        ),
      ),
    );
  }
}
