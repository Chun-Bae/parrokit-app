import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 게시판·질문·투표 목록의 다음 페이지 읽기.
///
/// 전에는 세 목록 모두 최신 20개에서 끝났다. 스크롤이 끝에 가까워지면
/// 자동으로 이어 읽고, 목록 맨 아래에는 [PostListFooter]를 둔다.
/// 걸러 보는 목록(질문의 "답변 대기", 게시판 카테고리)은 한 페이지에
/// 맞는 글이 적어서 스크롤할 거리가 없을 수 있다. 그래서 자동 읽기만
/// 두지 않고 직접 누르는 버튼도 둔다.

/// 끝에서 이만큼 남으면 다음 페이지를 읽기 시작한다.
const double _loadMoreThreshold = 600;

/// 다음 페이지를 읽는다. 이미 읽는 중이거나 더 없으면 아무것도 하지 않는다.
///
/// [after]는 새 글이 붙은 뒤 화면이 따로 할 일(투표 상태 맞추기 등)이다.
Future<void> loadMorePostsFrom(
  BuildContext context, {
  Future<void> Function()? after,
}) async {
  final provider = context.read<CommunityProvider>();
  if (provider.isLoading || !provider.hasMorePosts) return;
  await provider.loadMorePosts();
  if (after != null) await after();
}

/// 감싼 목록이 끝에 가까워지면 다음 페이지를 읽는다.
class PostListPaging extends StatelessWidget {
  const PostListPaging({super.key, required this.child, this.onLoadedMore});

  final Widget child;
  final Future<void> Function()? onLoadedMore;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        // 목록 안의 가로 스크롤(사진 등)이나 더 안쪽 스크롤은 무시한다.
        if (notification.depth != 0 ||
            notification.metrics.axis != Axis.vertical) {
          return false;
        }
        if (notification.metrics.extentAfter < _loadMoreThreshold) {
          loadMorePostsFrom(context, after: onLoadedMore);
        }
        return false;
      },
      child: child,
    );
  }
}

/// 목록 맨 아래. 읽는 중이면 작은 로딩, 더 있으면 버튼, 끝이면 아무것도 없다.
class PostListFooter extends StatelessWidget {
  const PostListFooter({super.key, this.onLoadedMore});

  final Future<void> Function()? onLoadedMore;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    if (!provider.hasMorePosts) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Center(
        child: provider.isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton(
                onPressed: () =>
                    loadMorePostsFrom(context, after: onLoadedMore),
                child: const Text(loadOlderPostsLabel),
              ),
      ),
    );
  }
}

/// 걸러 본 목록이 비었을 때의 빈 화면(정리 잡 반복 370).
///
/// 게시판 갈래·질문 조건·투표 필터는 **읽어 온 페이지 안에서** 거른다. 그래서
/// 이 페이지에 맞는 글이 없어도 더 오래된 쪽에는 있을 수 있다. 남아 있으면
/// 이어 읽는 단추를 단다. 읽는 중에는 단추를 숨긴다.
///
/// 전에는 이 판단('더 있고 지금 읽는 중이 아니면')과 단추를 게시판·질문·투표
/// 목록이 저마다 적고 있었다. 무어라 말할지([title]·[description])는 화면마다
/// 달라 그대로 받는다.
class PostListEmptyState extends StatelessWidget {
  const PostListEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.onLoadedMore,
  });

  final IconData icon;
  final String title;

  /// 제목만으로 모자랄 때만 적는다. '첫 글을 남겨 보세요.'처럼 바로 옆 단추가
  /// 하는 말은 두지 않는다(12-28).
  final String? description;

  /// 새 글이 붙은 뒤 화면이 따로 할 일([loadMorePostsFrom]의 `after`).
  final Future<void> Function()? onLoadedMore;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    if (provider.listFailed) {
      return LoadFailedState(
        offline: provider.failedOffline,
        onRetry: () async {
          await provider.fetchPosts(
              postType: provider.currentPostType, refresh: true);
          await onLoadedMore?.call();
        },
      );
    }
    final canLoadMore = provider.hasMorePosts && !provider.isLoading;
    return AppEmptyState(
      icon: icon,
      title: title,
      description: description,
      actionLabel: canLoadMore ? loadOlderPostsLabel : null,
      onAction: canLoadMore
          ? () => loadMorePostsFrom(context, after: onLoadedMore)
          : null,
    );
  }
}

/// 목록 맨 아래 '더 보기' 단추와 빈 화면의 같은 단추가 쓰는 이름(5차 416).
///
/// 게시판·질문·투표 화면과 이 위젯이 각자 '이전 글 더 보기'라고 적고 있었다.
const String loadOlderPostsLabel = '이전 글 더 보기';
