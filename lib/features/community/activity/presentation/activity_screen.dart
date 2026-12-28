import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/features/community/menu/data/factories/community_menu_section_factory.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/core/shared/widgets/load_failed_state.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'providers/activity_provider.dart';
import 'widgets/activity_card.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 화면 위에서 고르는 게시판과 그 이름. 커뮤니티 탭 이름과 같다.
const Map<String, String> activityBoardNames = {
  boardPostType: '게시판',
  questionPostType: '질문',
  votePostType: '투표',
};

/// 내 활동 목록.
///
/// 메뉴에는 활동마다 한 줄만 있고, 게시판·질문·투표는 여기서 고른다(사용자 요청
/// 12-28). '참여한 투표'만 투표에 있는 것이라 고르는 칸이 없다.
class CommunityActivityScreen extends StatefulWidget {
  const CommunityActivityScreen({
    super.key,
    required this.boardType,
    required this.activityType,
    this.activityProviderFactory,
  });

  final String boardType;
  final String activityType;
  final ActivityProvider Function()? activityProviderFactory;

  @override
  State<CommunityActivityScreen> createState() =>
      _CommunityActivityScreenState();
}

class _CommunityActivityScreenState extends State<CommunityActivityScreen> {
  late String _boardType = activityBoardNames.containsKey(widget.boardType)
      ? widget.boardType
      : boardPostType;

  /// 활동이 있는 게시판을 찾는 중인지. 전에는 늘 '게시판'으로 열려서, 질문만 쓴
  /// 사람은 '아직 작성한 글이 없어요.'를 보고 옆 칸을 눌러 봐야 했다(12-29).
  late bool _looking = !_votedOnly && _boardType == boardPostType;

  /// '참여한 투표'로 들어왔는지. 저장소는 투표의 `written`을 그 뜻으로 읽는다.
  bool get _votedOnly =>
      widget.boardType == votePostType &&
      widget.activityType == writtenActivity;

  /// 고른 게시판에서 물을 활동. '작성한 글'만 투표에서 값이 다르다.
  String get _activityType {
    if (_votedOnly) return writtenActivity;
    final written = widget.activityType == writtenActivity ||
        widget.activityType == writtenPostedActivity;
    if (!written) return widget.activityType;
    return _boardType == votePostType ? writtenPostedActivity : writtenActivity;
  }

  /// 화면 이름. 메뉴에서 누른 줄과 같다.
  String get _title =>
      communityActivityTitle(
          _votedOnly ? votePostType : boardPostType,
          widget.activityType == writtenPostedActivity
              ? writtenActivity
              : widget.activityType) ??
      '나의 활동';

  /// 빈 화면에 적을 말. 고른 게시판의 말을 쓴다.
  String _emptyText() {
    final title = communityActivityTitle(_boardType, _activityType);
    if (title == null || title.isEmpty) return '아직 활동이 없어요.';
    return '아직 ${iGa(title)} 없어요.';
  }

  /// 내가 쓴 것을 보는 중이면 글쓰기 화면 경로. 그 밖에는 null(버튼을 두지
  /// 않는다). '참여한 투표'는 내가 쓴 투표가 아니라 참여한 것이라 뺀다.
  String? _writePath() {
    if (_votedOnly) return null;
    return switch ((_boardType, _activityType)) {
      (boardPostType, writtenActivity) => AppRoutes.communityBoardWritePath,
      (questionPostType, writtenActivity) =>
        AppRoutes.communityQuestionWritePath,
      (votePostType, writtenPostedActivity) => AppRoutes.communityVoteWritePath,
      _ => null,
    };
  }

  String _writeLabel() => switch (_boardType) {
        questionPostType => '질문하기',
        votePostType => '투표 만들기',
        _ => '글쓰기',
      };

  void _fetch(ActivityProvider provider) => provider.fetchActivities(
        userId: context.read<UserProvider>().currentUser?.id ?? '',
        boardType: _boardType,
        activityType: _activityType,
      );

  /// [from]이 비었으니 다음 게시판을 읽는다. 셋 다 비었으면 처음 칸으로 돌아간다.
  void _lookNext(ActivityProvider provider, String from) {
    // 같은 칸을 두 번 그렸으면 한 번만 넘어간다. 그새 손으로 골랐으면 그만둔다.
    if (!mounted || !_looking || _boardType != from) return;
    final boards = activityBoardNames.keys.toList();
    final next = boards.indexOf(from) + 1;
    setState(() {
      _looking = next < boards.length;
      _boardType = boards[_looking ? next : 0];
    });
    if (_looking) _fetch(provider);
  }

  String? _resolveDetailPath(String boardType, String postId) {
    if (postId.isEmpty) return null;
    switch (boardType) {
      case questionPostType:
        return AppRoutes.communityQuestionViewPathOf(postId);
      case votePostType:
        return AppRoutes.communityVoteViewPathOf(postId);
      case boardPostType:
      default:
        return AppRoutes.communityBoardViewPathOf(postId);
    }
  }

  /// 더 있을 때 끝에 두는 도는 표시. 보이면 이어 읽는다.
  ///
  /// 전에는 끝까지 밀어야 읽었다. 공감·스크랩은 한 번에 스무 개를 받아 고른
  /// 게시판 것만 남기므로 몇 줄만 남을 때가 있는데, 그러면 밀 것이 없어 도는
  /// 표시만 남았고 하나도 안 남으면 '없어요'라고 했다(12-28).
  Widget _loadingMore(ActivityProvider provider) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && provider.error == null) provider.loadMore();
    });
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final provider =
            widget.activityProviderFactory?.call() ?? ActivityProvider();
        _fetch(provider);
        return provider;
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_title, style: context.texts.titleLarge),
          centerTitle: true,
        ),
        body: Consumer<ActivityProvider>(
          builder: (context, provider, child) => Column(
            children: [
              if (!_votedOnly)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                  child: AppSegmentedTabs(
                    segments: [
                      for (final name in activityBoardNames.values)
                        AppSegment(label: name),
                    ],
                    selectedIndex:
                        activityBoardNames.keys.toList().indexOf(_boardType),
                    onChanged: (index) {
                      final board = activityBoardNames.keys.elementAt(index);
                      _looking = false;
                      if (board == _boardType) return;
                      setState(() => _boardType = board);
                      _fetch(provider);
                    },
                  ),
                ),
              Expanded(child: _list(provider)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(ActivityProvider provider) {
    if (provider.activities.isEmpty) {
      if (provider.error != null) {
        // 내부 오류 글을 그대로 보여 주지 않는다(5차, 다른 화면과 같게).
        // 전에는 '잠시 뒤 다시 열어 주세요.'라고만 했다. 화면을 닫았다
        // 다시 여는 수밖에 없었다. 그 자리에서 다시 읽는다(5차 407).
        return LoadFailedState(
          key: const ValueKey('activity-retry'),
          offline: provider.error == offlineMessage,
          onRetry: provider.refresh,
        );
      }
      if (provider.isLoading || provider.hasMore) {
        return Center(child: _loadingMore(provider));
      }
      if (_looking) {
        final from = _boardType;
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _lookNext(provider, from));
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      }
      // 앱의 다른 빈 화면과 같은 모양으로(AppEmptyState). 무엇이
      // 없는지 말하고, 쓰기 활동이면 바로 쓰러 갈 길을 둔다(5차).
      // 전에는 글자 한 줄뿐이라 여기서 할 수 있는 일이 없었다.
      final writePath = _writePath();
      return AppEmptyState(
        icon: Icons.inbox_rounded,
        title: _emptyText(),
        actionLabel: writePath == null ? null : _writeLabel(),
        onAction: writePath == null
            ? null
            : () async {
                await context.push(writePath);
                // 쓰고 돌아왔는데 '없어요'가 그대로 남아 있었다(12-29).
                if (mounted) _fetch(provider);
              },
      );
    }
    _looking = false;

    // 위에 있던 '총 글 N개'는 뺐다(12-28). 받은 만큼만 세어, 더 있으면 스무 개로
    // 보이다가 밀 때마다 늘었다.
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        // 아래 탭 바·시스템 줄 밑으로 마지막 글이 깔리지 않게 그만큼 비운다.
        // 0으로 두면 ListView가 스스로 비우는 것도 꺼져 끝 글이 가렸다(안드로이드
        // 점검 174).
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        itemCount: provider.activities.length + (provider.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= provider.activities.length) {
            // 이어 읽다 끊겼으면 저절로 다시 부르지 않는다. 누르면 부른다.
            if (provider.error != null) {
              return LoadFailedState(
                compact: true,
                offline: provider.error == offlineMessage,
                onRetry: provider.loadMore,
              );
            }
            return _loadingMore(provider);
          }

          final item = provider.activities[index];
          return ActivityCard(
            item: item,
            onTap: () async {
              final path =
                  _resolveDetailPath(item.boardType, item.sourcePostId);
              if (path == null) return;
              final community = context.read<CommunityProvider?>();
              await context.push(path);
              final postId = item.sourcePostId;
              provider.syncPost(
                postId,
                post: community?.posts.where((p) => p.id == postId).firstOrNull,
                deleted: community?.isPostDeleted(postId) ?? false,
              );
            },
          );
        },
      ),
    );
  }
}
