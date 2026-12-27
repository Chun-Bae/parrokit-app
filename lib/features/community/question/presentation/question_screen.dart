import 'package:flutter/material.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_avatar.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'question_filter.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shell/presentation/utils/community_post_ui_utils.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

class QuestionScreen extends StatefulWidget {
  /// 거르기(전체·답변 대기·채택 완료)와 정렬(최신·공감·오래된)을 따로 받는다.
  final String selectedStatus;
  final String selectedSort;

  const QuestionScreen({
    super.key,
    required this.selectedStatus,
    required this.selectedSort,
  });

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> with RefreshAfterAway {
  bool _isInitialLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadInitialQuestions();
      if (!mounted) return;
      setState(() {
        _isInitialLoading = false;
      });
    });
  }

  Future<void> _loadInitialQuestions() async {
    final provider = context.read<CommunityProvider>();

    // 다른 탭 로딩과 경합 중이면 질문 fetch가 _isLoading guard로 스킵될 수 있어
    // 질문 초기화 전용 로딩은 반드시 실제 fetch가 수행된 뒤 끝낸다.
    while (mounted && provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    if (!mounted) return;
    await provider.fetchPosts(
      postType: questionPostType,
      refresh: true,
    );
  }

  @override
  void refreshAfterAway() {
    // 세 탭이 한 목록을 같이 쓴다. 지금 이 탭의 글일 때만 받는다.
    final provider = context.read<CommunityProvider>();
    if (provider.currentPostType != questionPostType) return;
    provider.fetchPosts(postType: questionPostType, refresh: true, quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunityProvider>();

    if (_isInitialLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.isLoading && provider.posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 질문만 골라 필터에 맞게 거르고 정렬한다(question_filter.dart).
    final questionPosts = questionsFor(provider.posts,
        status: widget.selectedStatus, sort: widget.selectedSort);

    if (questionPosts.isEmpty) {
      // "답변 대기"·"채택 완료"는 읽어 온 페이지에서 거른 것이라, 이 페이지에
      // 맞는 질문이 없어도 더 오래된 질문에는 있을 수 있다. 남아 있으면 이어
      // 읽는 단추는 PostListEmptyState가 단다.
      return PostListEmptyState(
        icon: Icons.live_help_outlined,
        // 거르개가 '전체'인데 "다른 조건을 골라 보라"고 하면 할 수 있는 일이
        // 아니다. 조건을 골라 둔 사람에게만 그 말을 한다(5차).
        title: widget.selectedStatus == '전체'
            ? '아직 질문이 없어요.'
            : '고른 조건에 맞는 질문이 없어요.',
        description: widget.selectedStatus == '전체'
            ? '첫 질문을 올려 보세요.'
            : '다른 조건을 골라 보거나 직접 질문해 보세요.',
      );
    }

    return RefreshIndicator(
      onRefresh: () => context
          .read<CommunityProvider>()
          .fetchPosts(postType: questionPostType, refresh: true),
      child: PostListPaging(
        child: ListView.separated(
          padding: const EdgeInsets.only(bottom: 80), // Fab space
          itemCount: questionPosts.length + 1,
          separatorBuilder: (context, index) =>
              index == questionPosts.length - 1
                  ? const SizedBox.shrink()
                  : Divider(
                      color: context.tokens.disabled,
                      thickness: 8,
                    ),
          itemBuilder: (context, index) {
            if (index == questionPosts.length) return const PostListFooter();
            // 게시판 줄처럼 `InkWell`로 둔다. 전에는 `GestureDetector`라 자판 초점을
            // 받지 못해, Tab이 질문 줄을 건너뛰어 자판으로는 질문을 열 수 없었다
            // (손님 눈 목록 14 '미', 12-24 — 게시판 줄은 Tab이 서고 Enter로 열린다).
            return Semantics(
                button: true,
                child: InkWell(
                  onTap: () {
                    context.push(AppRoutes.communityQuestionViewPathOf(
                        questionPosts[index].id));
                  },
                  child: _buildFeedItem(questionPosts[index], provider),
                ));
          },
        ),
      ),
    );
  }

  Widget _buildFeedItem(Post question, CommunityProvider provider) {
    final colorScheme = Theme.of(context).colorScheme;
    final userProvider = context.watch<UserProvider>();
    final authorName = resolveCommunityAuthorName(
      post: question,
      provider: provider,
      userProvider: userProvider,
    );
    final avatarUrl = resolveCommunityAuthorAvatarUrl(
      post: question,
      provider: provider,
      userProvider: userProvider,
    );

    final isResolved = question.questionStatus == questionResolved;
    final isExpired = question.questionStatus == questionExpired;

    String statusText = '답변 대기';
    Color statusColor = context.tokens.primary;
    Color statusBgColor = context.tokens.primarySoft;

    if (isResolved) {
      statusText = '채택 완료';
      statusColor = colorScheme.onSurfaceVariant;
      statusBgColor = colorScheme.surfaceContainerHigh;
    } else if (isExpired) {
      statusText = '만료됨';
      statusColor = context.tokens.danger;
      statusBgColor = context.tokens.dangerSoft;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Avatar + Author + Time + Status
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    CommunityAvatar(
                      photoUrl: avatarUrl,
                      radius: 18,
                      backgroundColor: colorScheme.surfaceContainerHigh,
                      iconColor: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  authorName,
                                  style: context.texts.bodyLarge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            formatCommunityTimeAgo(question.createdAt),
                            style: context.texts.bodySmall
                                .copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Text(
                        statusText,
                        style: context.texts.bodySmall
                            .copyWith(color: statusColor),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Title & Content
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text(
                  question.title,
                  style: context.texts.titleMedium,
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text(
                  question.snippet,
                  style: context.texts.bodyMedium
                      .copyWith(color: colorScheme.onSurface),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 12),

              // Image Placeholder
              if (question.hasImage && question.imageUrls.isNotEmpty)
                Container(
                  width: double.infinity,
                  height: 250,
                  color: colorScheme.surfaceContainerHigh,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Image.network(
                    question.imageUrls.first,
                    fit: BoxFit.cover,
                    cacheWidth: 1080,
                    errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.image_not_supported,
                        color: colorScheme.onSurfaceVariant),
                  ),
                ),

              // Actions Row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Row(
                  children: [
                    // 글 공감은 엄지(커뮤니티 메뉴 규칙, 게시판과 같게).
                    // 아이콘만 있으면 화면 읽기로 숫자만 읽혀서 이름을
                    // 붙인다(5차, 게시판 목록과 같게).
                    Semantics(
                      label: '공감 ${question.likeCount}',
                      excludeSemantics: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.thumb_up_outlined,
                              size: 24, color: colorScheme.onSurface),
                          const SizedBox(width: 6),
                          Text(
                            '${question.likeCount}',
                            style: context.texts.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Semantics(
                      label: '댓글 ${question.commentCount}',
                      excludeSemantics: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.chat_bubble_outline,
                              size: 22, color: colorScheme.onSurface),
                          const SizedBox(width: 6),
                          Text(
                            '${question.commentCount}',
                            style: context.texts.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // 채택 보상은 답할 사람에게 가장 큰 이유다(design-research 5).
                    // 예전엔 닉네임 옆 작은 칩이라 잘 안 보였다. 행동 줄 오른쪽에
                    // "답하면 🍪 50"으로 크게 둔다. 채택이 끝났으면 흐리게.
                    if (question.rewardCrackers > 0)
                      Container(
                        key: ValueKey('question-reward-${question.id}'),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          color: isResolved
                              ? colorScheme.surfaceContainerHigh
                              : context.tokens.primarySoft,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: CurrencyAmount(
                          Currency.cracker,
                          question.rewardCrackers,
                          prefix: isResolved ? '채택 ' : '답하면 ',
                          iconSize: 18,
                          style: context.texts.labelLarge.copyWith(
                            fontWeight: FontWeight.w800,
                            color: isResolved
                                ? colorScheme.onSurfaceVariant
                                : context.tokens.primary,
                          ),
                        ),
                      ),
                    Icon(Icons.bookmark_border,
                        size: 24, color: colorScheme.onSurface),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
