import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/features/community/shared/presentation/comment_input_text.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_action_taps.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/community/shell/domain/community_deadline.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';

import 'package:provider/provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/community/vote/presentation/vote_confirm_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';

// ─── VoteScreen ────────────────────────────────────────────────────────────────
class VoteScreen extends StatefulWidget {
  final String selectedFilter;
  final bool swipeEnabled;
  const VoteScreen(
      {super.key, required this.selectedFilter, this.swipeEnabled = true});

  @override
  State<VoteScreen> createState() => _VoteScreenState();
}

class _VoteScreenState extends State<VoteScreen> with RefreshAfterAway {
  int _currentCardIndex = 0;
  final Map<String, bool> _showResultsByPostId = {};

  final Set<String> _votedOnlyPostIds = {};
  int _voteSyncToken = 0;
  bool _isVoteStateReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<CommunityProvider>();
      await provider.fetchPosts(postType: votePostType, refresh: true);
      await _syncVoteState(
          loadVotedPosts: widget.selectedFilter == CommunityFilters.vote[2]);
      if (!mounted) return;
      setState(() {
        _isVoteStateReady = true;
      });
    });
  }

  @override
  void didUpdateWidget(covariant VoteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedFilter != widget.selectedFilter) {
      setState(() {
        _currentCardIndex = 0;
        _showResultsByPostId.clear();
        _isVoteStateReady = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _syncVoteState(
            loadVotedPosts: widget.selectedFilter == CommunityFilters.vote[2]);
        if (!mounted) return;
        setState(() {
          _isVoteStateReady = true;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();
    if (!_isVoteStateReady) {
      return const Center(child: CircularProgressIndicator());
    }
    final posts = _visibleVotePosts(provider);

    if (provider.isLoading && posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (posts.isEmpty) {
      // 필터마다 비어 있는 이유가 다르다. 전에는 '참여함'·'마감'(예전 '완료'·'만료')에서도
      // "진행 중인 투표가 없습니다"가 나왔다.
      // 제목과 같은 말을 하던 설명 줄('투표에 참여하면 여기에서 다시 볼 수
      // 있어요.', '기간이 끝난 투표가 여기에 모여요.', '새 투표를 만들면 여기에
      // 올라와요.')은 뺐다(12-28). 어디로 가면 되는지 알려 주는 한 줄만 남겼다.
      final (String emptyTitle, String? emptyDescription) =
          switch (widget.selectedFilter) {
        final f when f == CommunityFilters.vote[2] => ('참여한 투표가 없어요.', null),
        final f when f == CommunityFilters.vote[3] => ('마감된 투표가 없어요.', null),
        // '랜덤'은 아직 참여하지 않은 것만 쌓아 두므로, 다 참여하면 진행
        // 중인 투표가 있는데도 빈다. 없다고 하면 거짓말이다(5차).
        final f
            when f == CommunityFilters.vote[0] && _hasOngoingVote(provider) =>
          (
            '참여할 투표를 다 했어요.',
            "진행 중인 투표는 '전체'에서 다시 볼 수 있어요.",
          ),
        _ => ('진행 중인 투표가 없어요.', null),
      };
      return PostListEmptyState(
        icon: Icons.how_to_vote_outlined,
        title: emptyTitle,
        description: emptyDescription,
        onLoadedMore: _syncAfterLoadMore,
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshVotes,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeOut,
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: widget.selectedFilter == CommunityFilters.vote[0]
            ? _buildRandomView(posts, key: const ValueKey('random'))
            : _buildListView(posts,
                key: ValueKey('list_${widget.selectedFilter}')),
      ),
    );
  }

  @override
  void refreshAfterAway() {
    // 세 탭이 한 목록을 같이 쓴다. 지금 이 탭의 글일 때만 받는다.
    if (context.read<CommunityProvider>().currentPostType != votePostType) {
      return;
    }
    _refreshVotes(quiet: true);
  }

  Future<void> _refreshVotes({bool quiet = false}) async {
    final provider = context.read<CommunityProvider>();
    await provider.fetchPosts(
        postType: votePostType, refresh: true, quiet: quiet);
    if (!mounted) return;
    setState(() {
      _currentCardIndex = 0;
      _showResultsByPostId.clear();
    });
    await _syncVoteState(
        loadVotedPosts: widget.selectedFilter == CommunityFilters.vote[2]);
  }

  /// 다음 페이지가 붙은 뒤 새 투표 글의 내 선택·추천·스크랩 상태를 맞춘다.
  /// 안 하면 이미 투표한 글이 안 한 것처럼 보인다.
  Future<void> _syncAfterLoadMore() => _syncVoteState(
      loadVotedPosts: widget.selectedFilter == CommunityFilters.vote[2]);

  Future<void> _syncVoteState({required bool loadVotedPosts}) async {
    if (!mounted) return;
    final token = ++_voteSyncToken;
    final user = context.read<UserProvider>().currentUser;
    if (user == null) {
      if (!mounted || token != _voteSyncToken) return;
      setState(() {
        _votedOnlyPostIds.clear();
      });
      return;
    }
    final provider = context.read<CommunityProvider>();
    final votedSet = await provider.getVotedPostIdSet(user.id);
    if (loadVotedPosts) {
      await provider.ensureVotedPostsLoaded(user.id);
    }
    await provider.fetchMyVotes(user.id);
    final votePostIds = provider.posts
        .where((p) => p.postType == votePostType)
        .map((p) => p.id)
        .toList();
    await provider.loadUserActionsForPosts(votePostIds, userId: user.id);
    if (!mounted || token != _voteSyncToken) return;
    setState(() {
      _votedOnlyPostIds
        ..clear()
        ..addAll(votedSet);
    });
  }

  // ── 랜덤 보기 (스와이프) ─────────────────────────────────────────────────────
  Widget _buildRandomView(List<Post> posts, {Key? key}) {
    final provider = context.watch<CommunityProvider>();
    if (_currentCardIndex >= posts.length) {
      return Center(
        key: key,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('🎉', style: context.texts.displaySmall),
            const SizedBox(height: 16),
            Text('모든 투표를 확인했어요!', style: context.texts.titleLarge),
            const SizedBox(height: 28),
            // 읽어 온 페이지를 다 넘겼을 뿐 더 오래된 투표가 남아 있을 수 있다.
            // 이어 읽으면 새 카드가 뒤에 붙으니 지금 자리에서 계속 넘기면 된다.
            if (provider.hasMorePosts) ...[
              FilledButton(
                onPressed: provider.isLoading
                    ? null
                    : () =>
                        loadMorePostsFrom(context, after: _syncAfterLoadMore),
                child: const Text('이전 투표 더 보기'),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton(
              onPressed: () => setState(() {
                _currentCardIndex = 0;
                _showResultsByPostId.clear();
              }),
              child: const Text('처음부터 다시 보기'),
            ),
          ],
        ),
      );
    }

    return Column(
      key: key,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Align(
                  alignment: Alignment.center,
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(maxHeight: constraints.maxHeight - 16),
                    child: _SwipeableCard(
                      key: ValueKey(posts[_currentCardIndex].id),
                      enabled: widget.swipeEnabled,
                      onDismiss: () => setState(() => _currentCardIndex++),
                      child: Semantics(
                          button: true,
                          child: GestureDetector(
                            onTap: () {
                              context.push(AppRoutes.communityVoteViewPathOf(
                                  posts[_currentCardIndex].id));
                            },
                            child: VoteCard(
                              item: posts[_currentCardIndex],
                              selectedOption: context
                                  .watch<CommunityProvider>()
                                  .myVotes[posts[_currentCardIndex].id],
                              showResult: _showResultsByPostId[
                                      posts[_currentCardIndex].id] ??
                                  false,
                              showToggleResultButton: false,
                              enablePostActions: true,
                              isPostLiked: provider
                                  .isPostLiked(posts[_currentCardIndex].id),
                              isPostScrapped: provider
                                  .isPostScrapped(posts[_currentCardIndex].id),
                              onTogglePostLike: () =>
                                  _toggleLike(posts[_currentCardIndex].id),
                              onTogglePostScrap: () =>
                                  _toggleScrap(posts[_currentCardIndex].id),
                              showMoreButton: false,
                              onSelect: (idx) {
                                _submitVote(
                                  postId: posts[_currentCardIndex].id,
                                  optionIndex: idx,
                                );
                              },
                              onToggleResult: () => setState(() {
                                final postId = posts[_currentCardIndex].id;
                                _showResultsByPostId[postId] =
                                    !(_showResultsByPostId[postId] ?? false);
                              }),
                            ),
                          )),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        // 넘기기 버튼은 왼쪽에 둔다. 가운데에 두면 오른쪽 아래 '투표 만들기'
        // 버튼이 다음(>) 버튼을 가렸다.
        Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              _NavButton(
                label: '이전 투표',
                icon: Icons.arrow_back_ios_new_rounded,
                enabled: _currentCardIndex > 0,
                onTap: _currentCardIndex > 0
                    ? () => setState(() => _currentCardIndex--)
                    : null,
              ),
              const SizedBox(width: 16),
              _NavButton(
                label: '다음 투표',
                icon: Icons.arrow_forward_ios_rounded,
                enabled: _currentCardIndex < posts.length,
                onTap: _currentCardIndex < posts.length
                    ? () => setState(() => _currentCardIndex++)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── 한눈에 보기 (리스트) ─────────────────────────────────────────────────────
  Widget _buildListView(List<Post> posts, {Key? key}) {
    final provider = context.watch<CommunityProvider>();
    return PostListPaging(
      key: key,
      onLoadedMore: _syncAfterLoadMore,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        itemCount: posts.length + 1,
        itemBuilder: (context, i) => i == posts.length
            ? PostListFooter(onLoadedMore: _syncAfterLoadMore)
            : Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                    button: true,
                    child: GestureDetector(
                      onTap: () {
                        context.push(
                            AppRoutes.communityVoteViewPathOf(posts[i].id));
                      },
                      child: VoteCard(
                        item: posts[i],
                        selectedOption: context
                            .watch<CommunityProvider>()
                            .myVotes[posts[i].id],
                        showResult: _showResultsByPostId[posts[i].id] ?? false,
                        showToggleResultButton: false,
                        enablePostActions: true,
                        isPostLiked: provider.isPostLiked(posts[i].id),
                        isPostScrapped: provider.isPostScrapped(posts[i].id),
                        onTogglePostLike: () => _toggleLike(posts[i].id),
                        onTogglePostScrap: () => _toggleScrap(posts[i].id),
                        showMoreButton: false,
                        onSelect: (idx) {
                          _submitVote(
                            postId: posts[i].id,
                            optionIndex: idx,
                          );
                        },
                        onToggleResult: () => setState(() {
                          final postId = posts[i].id;
                          _showResultsByPostId[postId] =
                              !(_showResultsByPostId[postId] ?? false);
                        }),
                      ),
                    )),
              ),
      ),
    );
  }

  /// 진행 중인 투표가 하나라도 있는지. 빈 화면에 무어라 적을지 가른다.
  bool _hasOngoingVote(CommunityProvider provider) {
    return provider.posts
        .any((post) => post.postType == votePostType && !isVoteClosed(post));
  }

  List<Post> _visibleVotePosts(CommunityProvider provider) {
    return provider.posts.where((post) {
      if (post.postType != votePostType) return false;
      final isExpired = isVoteClosed(post);
      if (widget.selectedFilter == CommunityFilters.vote[3]) {
        return isExpired;
      }
      if (widget.selectedFilter == CommunityFilters.vote[2]) {
        return _votedOnlyPostIds.contains(post.id);
      }
      if (isExpired) return false;
      // '전체'는 이름대로 진행 중인 투표를 다 보여 준다(5차). 참여한 것을
      // 빼는 바람에, 한 번 참여하면 아직 진행 중인 투표가 '전체'에서도
      // 사라져 '진행 중인 투표가 없어요'가 됐다. 참여한 것만 보는 자리는
      // '참여함'으로 따로 있다.
      if (widget.selectedFilter == CommunityFilters.vote[1]) return true;
      return !_votedOnlyPostIds.contains(post.id);
    }).toList();
  }

  /// 공감을 켜거나 끈다. 로그인하지 않았으면 '로그인하고 다시 해 주세요.'를
  /// 띄운다 — 글 보기 화면들과 같은 `togglePostLike`를 쓴다. 전에는 이 목록만
  /// 말없이 돌아섰다(반복 366에서 찾음, 2026-12-03 고침).
  void _toggleLike(String postId) => togglePostLike(context, postId);

  /// 스크랩을 켜거나 끈다. 가드는 [_toggleLike]와 같다.
  void _toggleScrap(String postId) => togglePostScrap(context, postId);

  Future<void> _submitVote({
    required String postId,
    required int optionIndex,
  }) async {
    // 확인 창에서 '투표하기'를 눌렀는데 아무 일도 없었다(반복 366에서 찾음).
    // 투표 보기 화면처럼 로그인하라고 알린다.
    final user = signedInUserOrNotify(context);
    if (user == null) return;

    final provider = context.read<CommunityProvider>();
    final success = await provider.votePost(postId, optionIndex, user.id);
    if (!mounted) return;
    if (!success) {
      // 투표가 막히면(이미 했거나 글이 지워졌거나) 고른 것이 조용히
      // 되돌아갔다. 까닭을 알린다(5차 381).
      showToast(provider.errorMessage ?? voteFailedText);
      return;
    }

    setState(() {
      _votedOnlyPostIds.add(postId);
    });
  }
}

class _SwipeableCard extends StatefulWidget {
  const _SwipeableCard({
    super.key,
    required this.child,
    required this.onDismiss,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onDismiss;
  final bool enabled;

  @override
  State<_SwipeableCard> createState() => _SwipeableCardState();
}

class _SwipeableCardState extends State<_SwipeableCard> {
  double _dx = 0;
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onHorizontalDragUpdate: widget.enabled
          ? (details) => setState(() => _dx += details.delta.dx)
          : null,
      onHorizontalDragEnd: widget.enabled
          ? (_) {
              if (_dx.abs() > 110) {
                setState(() => _dismissed = true);
                Future.delayed(const Duration(milliseconds: 180), () {
                  if (!mounted) return;
                  widget.onDismiss();
                });
              } else {
                setState(() => _dx = 0);
              }
            }
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.identity()
          ..translateByDouble(_dismissed ? (_dx.sign * 420) : _dx, 0, 0, 1)
          ..rotateZ((_dx / 1200).clamp(-0.08, 0.08)),
        child: widget.child,
      ),
    );
  }
}

// ─── 네비게이션 버튼 (원형) ──────────────────────────────────────────────────────
class _NavButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  /// 화면 읽기가 읽는 이름.
  final String label;

  const _NavButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
        container: true,
        button: true,
        enabled: enabled,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: enabled ? 1.0 : 0.3,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: enabled
                    ? context.tokens.textPrimary
                    : context.tokens.disabled,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 18,
                color: enabled
                    ? context.tokens.surface
                    : context.tokens.textDisabled,
              ),
            ),
          ),
        ));
  }
}

// ─── 투표 카드 (이미지 1:1 매치, 테두리 없음) ──────────────────────────────────
class VoteCard extends StatelessWidget {
  final Post item;
  final int? selectedOption;
  final bool showResult;
  final ValueChanged<int> onSelect;
  final VoidCallback onToggleResult;
  final bool showToggleResultButton;
  final bool enablePostActions;
  final bool isPostLiked;
  final bool isPostScrapped;
  final VoidCallback? onTogglePostLike;
  final VoidCallback? onTogglePostScrap;
  final VoidCallback? onMorePressed;
  final bool showMoreButton;

  const VoteCard({
    super.key,
    required this.item,
    required this.selectedOption,
    required this.showResult,
    required this.onSelect,
    required this.onToggleResult,
    this.showToggleResultButton = true,
    this.enablePostActions = false,
    this.isPostLiked = false,
    this.isPostScrapped = false,
    this.onTogglePostLike,
    this.onTogglePostScrap,
    this.onMorePressed,
    this.showMoreButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final int totalVotes =
        item.voteOptions?.fold(0, (sum, opt) => sum! + opt.count) ?? 0;

    // 남은 시간 계산
    final expiresInText = item.voteEndTime == null
        ? ''
        : voteRemainingLabel(item.voteEndTime!, serverNow());
    // 끝난 투표는 참여하지 않은 사람에게도 결과를 보여 준다. 전에는 '마감'에서도
    // 고르는 단추가 그대로 떠서 결과를 볼 길이 없고, 누르면 끝난 뒤에도 표가
    // 들어갔다(손님 눈 목록 40 '차3').
    final closed = isVoteClosed(item);

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? context.tokens.surfaceContainerHigh
            : context.tokens.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.18),
            blurRadius: 18,
            spreadRadius: 1,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── 타이머 + 메뉴 ──
            Row(
              children: [
                // 오른쪽 단추만큼 비워 마감 글이 카드 가운데에 오게 한다.
                if (showMoreButton) const SizedBox(width: 48),
                const Spacer(),
                Text(
                  expiresInText,
                  style: context.texts.labelMedium
                      .copyWith(color: context.tokens.primary),
                ),
                const Spacer(),
                if (showMoreButton)
                  IconButton(
                    tooltip: '투표 옵션',
                    icon: const Icon(Icons.more_vert_rounded, size: 22),
                    color: cs.onSurfaceVariant,
                    onPressed: onMorePressed,
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // ── 작성자 행 ──
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: cs.surfaceContainerHigh,
                  child: Icon(Icons.person, color: cs.onSurfaceVariant),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          shownName(
                              item.authorNickname, commentUnknownNickname),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.bodyLarge
                              .copyWith(color: cs.onSurface)),
                      Text(
                          item.createdAt != null
                              ? formatCommunityTimeAgo(item.createdAt!)
                              : '',
                          style: context.texts.bodySmall
                              .copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                Text(
                  '$totalVotes명 참여',
                  style: context.texts.labelMedium
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ── 제목 ──
            Text(
              item.title,
              style: context.texts.titleMedium
                  .copyWith(color: cs.onSurface, height: 1.3),
            ),
            const SizedBox(height: 6),

            // ── 설명 ──
            Text(
              item.content,
              // 투표 설명도 다른 긴 글과 같은 굵기로(5차).
              style: context.texts.bodyReading
                  .copyWith(color: cs.onSurface, height: 1.45),
            ),
            const SizedBox(height: 20),

            // ── 옵션 or 결과 ──
            !(showResult || closed || selectedOption != null)
                ? _buildOptions(context, cs)
                : _buildResults(context, cs, totalVotes),
            const SizedBox(height: 16),

            // ── 결과 보기 / 리셋 버튼 ──
            if (showToggleResultButton &&
                !closed &&
                selectedOption == null) ...[
              Center(
                child: SizedBox(
                  width: 180,
                  height: 46,
                  child: OutlinedButton(
                    onPressed: onToggleResult,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cs.onSurface,
                      side: BorderSide(
                          color: cs.onSurface.withValues(alpha: 0.55),
                          width: 1.2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                    ),
                    child: showResult
                        ? Icon(Icons.refresh_rounded,
                            color: cs.onSurface, size: 22)
                        : Text('결과 보기', style: context.texts.titleMedium),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // ── 좋아요 + 댓글 ──
            Row(
              children: [
                Semantics(
                    container: true,
                    button: true,
                    selected: isPostLiked,
                    label: '공감',
                    child: GestureDetector(
                      onTap: enablePostActions ? onTogglePostLike : null,
                      // 글 공감은 엄지·파랑(게시판과 같게). 하트는 댓글 좋아요에 쓴다.
                      child: Icon(
                        isPostLiked ? Icons.thumb_up : Icons.thumb_up_outlined,
                        size: 22,
                        color:
                            isPostLiked ? context.tokens.primary : cs.onSurface,
                      ),
                    )),
                const SizedBox(width: 6),
                // 게시판·질문 상세처럼 이름을 붙인다. 아이콘만 있으면 엄지가
                // '공감'인지 '좋아요'인지 알기 어려웠다(5차).
                Text('공감 ${item.likeCount}', style: context.texts.bodyMedium),
                if (enablePostActions) ...[
                  const SizedBox(width: 16),
                  Semantics(
                      container: true,
                      button: true,
                      selected: isPostScrapped,
                      label: '스크랩',
                      child: GestureDetector(
                        onTap: onTogglePostScrap,
                        child: Icon(
                          isPostScrapped
                              ? Icons.bookmark
                              : Icons.bookmark_outline,
                          size: 22,
                          color: isPostScrapped
                              ? context.tokens.primary
                              : cs.onSurface,
                        ),
                      )),
                ],
                const SizedBox(width: 16),
                // 공감은 옆에 '공감 N'으로 보이는데 댓글은 숫자뿐이라,
                // 화면 읽기에만 이름을 붙인다(5차).
                Semantics(
                  label: '댓글 ${item.commentCount}',
                  excludeSemantics: true,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.chat_bubble_outline,
                          size: 22, color: cs.onSurface),
                      const SizedBox(width: 6),
                      Text('${item.commentCount}',
                          style: context.texts.bodyMedium
                              .copyWith(color: cs.onSurface)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptions(BuildContext context, ColorScheme cs) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final options = item.voteOptions ?? [];
    return Column(
      children: List.generate(options.length, (i) {
        final isSelected = selectedOption == i;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Semantics(
              container: true,
              button: true,
              selected: isSelected,
              child: GestureDetector(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      // 다른 확인 창처럼 제목은 하는 일, 본문은 앱 말투로(5차).
                      // 예전: '투표 확인' / '…투표하시겠습니까? 수정할 수 없습니다.'
                      title: Text(voteConfirmTitle,
                          style: context.texts.titleLarge),
                      content: Text(voteConfirmMessage(options[i].text)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg)),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text('취소',
                              style: TextStyle(
                                  color: context.tokens.textTertiary)),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            onSelect(i);
                          },
                          child: Text('투표하기',
                              style: TextStyle(
                                  color: context.tokens.primary,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  );
                },
                child: Container(
                  width: double.infinity,
                  // 항목 글에는 길이 제한이 없다. 높이를 52로 묶어 두면 두 줄이 넘는
                  // 글이 위아래로 잘렸다.
                  constraints: const BoxConstraints(minHeight: 52),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? cs.primary
                        : (isDark
                            ? cs.surfaceContainer
                            : cs.surfaceContainerHigh),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(
                    options[i].text,
                    textAlign: TextAlign.center,
                    style: context.texts.titleMedium.copyWith(
                        color: isSelected ? Colors.white : cs.onSurface),
                  ),
                ),
              )),
        );
      }),
    );
  }

  /// 막대 옆에 이름을 적을 때의 너비.
  static const _nameWidth = 72.0;

  Widget _buildResults(BuildContext context, ColorScheme cs, int totalVotes) {
    final options = item.voteOptions ?? [];
    // 이름이 한 줄에 안 들어가면 막대 위에 적는다. 전에는 늘 72칸 안에 넣어,
    // 긴 항목은 'Listenin/g to pod/casts'처럼 낱말이 끊기며 다섯 줄이 됐다
    // (손님 눈 목록 41 '더3', 12-27).
    final scaler = MediaQuery.textScalerOf(context);
    final nameStyle = DefaultTextStyle.of(context)
        .style
        .merge(AppTextScale.bodyMedium)
        .copyWith(fontWeight: FontWeight.bold);
    bool fits(String name) {
      final painter = TextPainter(
          text: TextSpan(text: name, style: nameStyle),
          textScaler: scaler,
          textDirection: TextDirection.ltr)
        ..layout();
      final width = painter.width;
      painter.dispose();
      return width <= _nameWidth;
    }

    final stacked = !options.every((option) => fits(option.text));
    return Column(
      children: List.generate(options.length, (i) {
        final pct = totalVotes == 0 ? 0.0 : options[i].count / totalVotes;
        final isSelected = selectedOption == i;
        final name = Text(
          options[i].text,
          style: AppTextScale.bodyMedium.copyWith(
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? context.tokens.primary : cs.onSurface),
        );
        final percent = SizedBox(
          // 큰 글씨에서 '67'과 '%'가 두 줄로 갈라지지 않게 글씨만큼 넓힌다.
          width: scaler.scale(40),
          child: Text(
            '${(pct * 100).round()}%',
            textAlign: TextAlign.right,
            softWrap: false,
            style: AppTextScale.bodyMedium.copyWith(
                color: isSelected
                    ? context.tokens.primary
                    : cs.onSurface.withValues(alpha: 0.5)),
          ),
        );
        final bar = Container(
          height: stacked ? 14 : 26,
          decoration: BoxDecoration(
            // 다크에서는 카드와 같은 색이라 빈 칸(트랙)이 안 보였다(5차).
            // 글자색을 옅게 깔아 두 테마 모두 막대 길이를 가늠하게 한다.
            color: cs.onSurface.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.hardEdge,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: pct,
            child: Container(
              decoration: BoxDecoration(
                color: isSelected
                    ? cs.primary
                    : cs.primary.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        );
        return Padding(
          padding: EdgeInsets.only(bottom: stacked ? 14 : 10),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: name),
                        const SizedBox(width: 8),
                        percent,
                      ],
                    ),
                    const SizedBox(height: 6),
                    bar,
                  ],
                )
              : Row(
                  children: [
                    SizedBox(width: _nameWidth, child: name),
                    const SizedBox(width: 8),
                    Expanded(child: bar),
                    const SizedBox(width: 8),
                    percent,
                  ],
                ),
        );
      }),
    );
  }
}

/// 투표 카드 머리의 남은 시간. 질문 상세와 같은 말을 쓴다(5차).
String voteRemainingLabel(DateTime end, DateTime now) =>
    communityDeadlineLabel(end, now);
