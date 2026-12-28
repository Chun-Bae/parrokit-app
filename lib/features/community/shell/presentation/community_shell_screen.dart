import 'dart:async';

import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/core/app/router/tab_reselect.dart';
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/board/presentation/board_screen.dart';
import 'package:parrokit/features/community/notification/presentation/utils/notification_text.dart';
import 'package:parrokit/features/community/question/presentation/question_screen.dart';
import 'package:parrokit/features/community/vote/presentation/vote_screen.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/share_my_sentence_sheet.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';
import 'package:parrokit/features/community/shell/presentation/sections/community_shell_filters_section.dart';
import 'package:parrokit/core/shared/widgets/tiered_header.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/widgets/expandable_action_fab.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/keep_alive.dart';
import 'package:parrokit/core/shared/widgets/tab_scroll.dart';

class CommunityShellScreen extends StatefulWidget {
  const CommunityShellScreen({super.key});

  /// 커뮤니티 탭 차례. 0 게시판, 1 문장, 2 질문, 3 투표.
  static const int boardTab = 0;
  static const int sentenceTab = 1;
  static const int questionTab = 2;
  static const int voteTab = 3;

  /// 다른 화면에서 커뮤니티의 특정 탭을 열어 달라고 할 때 쓴다(5차 340).
  /// 보관함·홈의 '전체 보기'가 문장 탭으로 바로 온다.
  static final ValueNotifier<int?> requestedTab = ValueNotifier<int?>(null);

  static void openTab(int tab) {
    _CommunityShellScreenState._lastTab = tab;
    requestedTab.value = null;
    requestedTab.value = tab;
  }

  /// 기억해 둔 탭과 갈래·거르개를 잊는다. 테스트가 서로 물들지 않게 하려고 쓴다.
  @visibleForTesting
  static void forgetChoices() {
    requestedTab.value = null;
    _CommunityShellScreenState._lastTab = boardTab;
    _CommunityShellScreenState._lastBoardFilter = CommunityFilters.defaultBoard;
    _CommunityShellScreenState._lastQuestionStatus =
        CommunityFilters.defaultQuestionStatus;
    _CommunityShellScreenState._lastQuestionSort =
        CommunityFilters.defaultQuestionSort;
    _CommunityShellScreenState._lastVoteFilter = CommunityFilters.defaultVote;
  }

  @override
  State<CommunityShellScreen> createState() => _CommunityShellScreenState();
}

class _CommunityShellScreenState extends State<CommunityShellScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _outerScrollController = ScrollController();
  final _scrollKey = GlobalKey<NestedScrollViewState>();

  /// 머리줄에서 제목 줄과 탭 줄의 높이.
  static const _titleHeight = 56.0;
  static const _tabRowHeight = 48.0;

  /// 마지막에 본 탭과 고른 갈래·거르개. 앱이 켜져 있는 동안 기억한다.
  ///
  /// 전에는 다른 아래 탭에 갔다 오면 늘 게시판 '전체'로 돌아가 있었다. 질문이나
  /// 투표를 보던 사람이 올 때마다 탭과 칩을 다시 눌러야 했다(12-28). 보관함은
  /// 마지막에 본 탭을 기억한다. 앱을 껐다 켜면 게시판 '전체'부터다.
  static int _lastTab = CommunityShellScreen.boardTab;
  static String _lastBoardFilter = CommunityFilters.defaultBoard;
  static String _lastQuestionStatus = CommunityFilters.defaultQuestionStatus;
  static String _lastQuestionSort = CommunityFilters.defaultQuestionSort;
  static String _lastVoteFilter = CommunityFilters.defaultVote;

  String _selectedBoardFilter = _lastBoardFilter;
  String _selectedQuestionStatus = _lastQuestionStatus;
  String _selectedQuestionSort = _lastQuestionSort;
  String _selectedVoteFilter = _lastVoteFilter;

  int _currentIndex = _lastTab;
  bool _isFabExtended = true;
  bool _headerVisible = true;

  String _normalizedVoteFilter(String value) {
    if (value == '랜덤 보기') return CommunityFilters.vote[0];
    return CommunityFilters.vote.contains(value)
        ? value
        : CommunityFilters.defaultVote;
  }

  @override
  void initState() {
    super.initState();
    // 다른 화면이 열어 달라고 한 탭도 [_lastTab]에 적혀 온다(openTab).
    _tabController =
        TabController(length: 4, vsync: this, initialIndex: _lastTab)
          ..addListener(_onTabChanged);
    CommunityShellScreen.requestedTab.addListener(_handleTabRequest);
    _visitedTabs.add(_tabController.index);
    _outerScrollController.addListener(_checkHeaderVisibility);
    TabReselect.instance.addListener(_onTabReselected);
    // 글의 '몇 분 전'과 투표 마감을 폰 시계가 틀려도 맞게 보이려고 미리 잰다.
    unawaited(syncServerClock());
  }

  /// 커뮤니티에서 커뮤니티 탭을 다시 누르면 위 머리 부분이 다시 보이게 올린다.
  void _onTabReselected() {
    if (TabReselect.instance.lastIndex != BottomTab.community) return;
    if (!_outerScrollController.hasClients) return;
    _outerScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleTabRequest() {
    final tab = CommunityShellScreen.requestedTab.value;
    if (tab == null || !mounted || tab == _tabController.index) return;
    _tabController.animateTo(tab);
  }

  void _onTabChanged() {
    if (_currentIndex == _tabController.index) return;
    _lastTab = _tabController.index;
    setState(() => _currentIndex = _tabController.index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scroll = _scrollKey.currentState;
      if (!mounted || scroll == null) return;
      keepTabRowVisible(scroll, above: _titleHeight, row: _tabRowHeight);
    });
    _reloadSharedListIfNeeded(_tabController.index);
  }

  /// 한 번이라도 열어 본 탭. 처음 여는 탭은 제 화면이 스스로 읽는다.
  /// 처음 보이는 탭은 initState에서 넣는다(탭이 바뀐 뒤에 채우면 새 탭이
  /// 이미 본 탭으로 잡힌다).
  final Set<int> _visitedTabs = {};

  /// 글 목록 탭(게시판·질문·투표)이 읽는 글의 종류. 문장 탭은 따로 읽는다.
  static String? _postTypeOfTab(int index) => switch (index) {
        0 => boardPostType,
        2 => questionPostType,
        3 => votePostType,
        _ => null,
      };

  /// 탭들은 살려 두지만(5차 466) 글 목록은 `CommunityProvider`의 한 목록을
  /// 같이 쓴다. 다른 탭이 제 글을 읽으면 그 목록이 그 종류로 바뀌어, 돌아온
  /// 탭이 비어 보이고 다시 읽지 않았다(반복 371에서 찾음, 2026-12-03 고침).
  /// 다시 연 탭의 종류와 목록이 다르면 그 탭의 글을 새로 읽는다.
  void _reloadSharedListIfNeeded(int index) {
    final firstVisit = _visitedTabs.add(index);
    final postType = _postTypeOfTab(index);
    if (firstVisit || postType == null) return;
    final provider = context.read<CommunityProvider>();
    if (provider.currentPostType == postType) return;
    provider.fetchPosts(postType: postType, refresh: true);
  }

  void _checkHeaderVisibility() {
    final fullyVisible = _outerScrollController.offset <= 1.0;
    if (_headerVisible == fullyVisible) return;
    setState(() {
      _headerVisible = fullyVisible;
      _isFabExtended = fullyVisible;
    });
  }

  @override
  void dispose() {
    CommunityShellScreen.requestedTab.removeListener(_handleTabRequest);
    TabReselect.instance.removeListener(_onTabReselected);
    _tabController.removeListener(_onTabChanged);
    _outerScrollController.removeListener(_checkHeaderVisibility);
    _outerScrollController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      // Scaffold.floatingActionButton은 body와 별개 레이어라서 스크롤뷰의
      // 오버스크롤 효과와 겹치는 문제 자체가 생기지 않습니다. 대시보드와
      // 동일하게 세이프에어리어(bottomInset)만큼만 띄웁니다.
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        // 질문·투표 탭에서는 고르는 시트 없이 그 글쓰기로 바로 간다. 질문
        // 탭에 와서 '글쓰기'를 누르면 게시판·질문·투표를 다시 골라야 했다.
        // 게시판 탭은 지금처럼 시트를 연다(5차 결정).
        child: ExpandableActionFab(
          // 화면을 위아래로 나누면 글자까지 펼친 단추가 '아직 질문이 없어요'를
          // 덮는다(손님 눈 목록 28 '구2', 12-26). 낮고 좁으면 동그라미로 둔다.
          isExtended: _isFabExtended &&
              (!isShortScreen(context) || isSideBySide(context, scrolls: true)),
          icon: Icons.add,
          label: switch (_currentIndex) {
            CommunityShellScreen.sentenceTab => '문장 공유하기',
            CommunityShellScreen.questionTab => '질문하기',
            CommunityShellScreen.voteTab => '투표 만들기',
            _ => '글쓰기',
          },
          onTap: () => switch (_currentIndex) {
            // 문장 탭에서는 내 문장을 골라 둘러보기에 올린다(5차 340).
            CommunityShellScreen.sentenceTab =>
              showShareMySentenceSheet(context),
            CommunityShellScreen.questionTab =>
              context.push(AppRoutes.communityQuestionWritePath),
            CommunityShellScreen.voteTab =>
              context.push(AppRoutes.communityVoteWritePath),
            // 게시판 탭도 다른 탭처럼 바로 쓰러 간다. 전에는 '글쓰기'를 누르면
            // '무엇을 올릴까요?' 창이 떠서 그 안의 '글쓰기'를 한 번 더 눌러야
            // 했다. 창의 나머지 셋(문장 공유하기·질문하기·투표 만들기)은 제
            // 탭의 단추와 같은 길이었다(12-28).
            _ => context.push(AppRoutes.communityBoardWritePath),
          },
          backgroundColor: AppColors.communityBoardAccent,
          foregroundColor: colorScheme.onPrimary,
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: 0.22),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
          iconSize: 24,
        ),
      ),
      body: SafeArea(
        child: NestedScrollView(
          key: _scrollKey,
          controller: _outerScrollController,
          floatHeaderSlivers: true,
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverPersistentHeader(
                floating: true,
                // 보관함과 같은 n단 머리줄 모듈을 쓴다(5차 335).
                delegate: TieredHeaderDelegate(
                  tiers: [
                    HeaderTier(
                        height: _titleHeight, child: _buildTitleBar(context)),
                    // 탭 줄은 맨 위에 붙어 버틴다. 어느 탭인지 계속 보여야 한다.
                    HeaderTier(
                      height: _tabRowHeight,
                      sticky: true,
                      child: _buildTabBar(context),
                    ),
                    // 게시판은 가로 스크롤 칩 줄, 질문·투표는 세그먼트 컨트롤이라
                    // 필요한 높이가 다르다. 게시판은 위 여백 12 + 칩 44 +
                    // 아래 여백 11 + 구분선 1 = 68이다.
                    HeaderTier(
                      height: switch (_tabController.index) {
                        CommunityShellScreen.boardTab => 68,
                        // 문장 탭은 제 화면 안에 언어·주제 줄이 있어서
                        // 머리줄에는 구분선만 둔다(5차 340).
                        CommunityShellScreen.sentenceTab => 13,
                        _ => 72,
                      },
                      child: _buildFilterSection(),
                    ),
                  ],
                ),
              ),
            ];
          },
          body: TabSwitchGuard(
            // 탭을 누르고 넘어가는 사이 본문을 누르면 탭과 본문이 어긋났다(점검 179).
            controller: _tabController,
            child: TabBarView(
              controller: _tabController,
              physics: _headerVisible
                  ? const AlwaysScrollableScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              children: [
                // 네 탭 모두 살려 둔다(5차 466). 전에는 탭을 옮길 때마다
                // 목록을 처음부터 다시 읽어 빈 화면이 잠깐 보이고 스크롤도
                // 맨 위로 돌아갔다.
                _tab(
                  CommunityShellScreen.boardTab,
                  BoardScreen(selectedFilter: _selectedBoardFilter),
                ),
                // 공유된 문장 둘러보기(5차 340, 사용자 요청). 언어·주제 줄은
                // 이 화면이 제 안에 들고 있어서 머리줄 필터 자리는 비워 둔다.
                _tab(
                  CommunityShellScreen.sentenceTab,
                  const SentenceCollectionPreview(exploreOnly: true),
                ),
                _tab(
                  CommunityShellScreen.questionTab,
                  QuestionScreen(
                    selectedStatus: _selectedQuestionStatus,
                    selectedSort: _selectedQuestionSort,
                  ),
                ),
                _tab(
                  CommunityShellScreen.voteTab,
                  VoteScreen(
                    selectedFilter: _normalizedVoteFilter(_selectedVoteFilter),
                    swipeEnabled: !_headerVisible,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 살려 두되 보이는 동안만 머리줄과 함께 움직이는 탭.
  Widget _tab(int index, Widget child) => TabKeepAlive(
        child: TabScroll(tabs: _tabController, index: index, child: child),
      );

  Widget _buildTitleBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 4.0, 4.0, 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '커뮤니티',
            style: context.texts.headlineMedium
                .copyWith(color: colorScheme.onSurface),
          ),
          Row(
            children: [
              // 검색 버튼은 뺐다(5차). 검색 화면이 아직 없어 흐린 아이콘만 있었고,
              // 눌러도 아무 일이 없어 고장 난 것처럼 보였다(원칙 5 "안 되는 건
              // 보이지 않게"). 검색을 만들면 여기에 다시 둔다.
              Consumer<UserProvider>(
                builder: (context, userProvider, _) {
                  final unreadCount = userProvider.unreadNotificationCount;

                  // 종의 이름에 안 읽은 수를 붙이고('알림, 읽지 않은 알림 3개'),
                  // 숫자만 그린 딱지는 화면 읽기에서 뺀다.
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        tooltip: communityBellLabel(unreadCount),
                        icon: Icon(Icons.notifications_none,
                            color: colorScheme.onSurface),
                        onPressed: () =>
                            context.push(AppRoutes.communityNotificationPath),
                      ),
                      if (unreadCount > 0)
                        Positioned(
                          right: 1,
                          bottom: 1,
                          child: ExcludeSemantics(
                            child: Container(
                              constraints: const BoxConstraints(
                                  minWidth: 20, minHeight: 20),
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: colorScheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: colorScheme.surface, width: 2),
                              ),
                              child: Text(
                                unreadCount > 99
                                    ? '99+'
                                    : unreadCount.toString(),
                                textAlign: TextAlign.center,
                                style: context.texts.labelSmall
                                    .copyWith(color: Colors.white, height: 1),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              IconButton(
                tooltip: '커뮤니티 메뉴',
                icon: Icon(Icons.menu, color: colorScheme.onSurface),
                onPressed: () => context.push(AppRoutes.communityMenuPath),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // 머리줄이 바탕색을 칠해서, 탭의 초점 덮개가 그 밑에 깔려 안 보였다 — Tab으로
    // 탭을 옮겨 다녀도 어느 탭에 있는지 표시가 없었다(손님 눈 목록 13 '디', 12-24
    // 에뮬레이터). 탭 줄에 제 잉크 바탕을 주고 초점일 때만 덮개를 그린다.
    // 손가락으로 누를 때는 전처럼 물결이 없다.
    return Material(
      type: MaterialType.transparency,
      child: TabBar(
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.focused)
                ? colorScheme.onSurface.withValues(alpha: 0.12)
                : Colors.transparent),
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        labelColor: colorScheme.onSurface,
        labelStyle: context.texts.titleLarge,
        unselectedLabelColor: colorScheme.onSurfaceVariant,
        unselectedLabelStyle: context.texts.titleLarge,
        indicatorColor: colorScheme.onSurface,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        padding: EdgeInsets.zero,
        labelPadding: const EdgeInsets.symmetric(horizontal: 16.0),
        tabs: const [
          Tab(text: '게시판'),
          // 공유된 문장 둘러보기가 여기로 들어왔다(5차 340, 사용자 요청).
          Tab(text: '문장'),
          Tab(text: '질문'),
          Tab(text: '투표'),
        ],
      ),
    );
  }

  Widget _buildFilterSection() {
    // 문장 탭은 거르는 줄이 그 화면 안에 있다(언어·주제).
    if (_tabController.index == CommunityShellScreen.sentenceTab) {
      return Column(children: [
        const SizedBox(height: 12),
        Divider(color: context.tokens.disabled, height: 1),
      ]);
    }
    return Column(
      children: [
        const SizedBox(height: 12),
        CommunityShellFiltersSection(
          // 거르는 줄은 게시판·질문·투표 셋만 안다(5차 340). 탭 이름으로
          // 고른다(정리 잡 반복 287) — 전에는 '1을 뺀다'로 차례를 맞췄다.
          row: filterRowForTab(_tabController.index),
          selectedBoardFilter: _selectedBoardFilter,
          selectedQuestionStatus: _selectedQuestionStatus,
          selectedQuestionSort: _selectedQuestionSort,
          selectedVoteFilter: _selectedVoteFilter,
          onBoardFilterSelected: (value) =>
              setState(() => _selectedBoardFilter = _lastBoardFilter = value),
          onQuestionStatusSelected: (value) => setState(
              () => _selectedQuestionStatus = _lastQuestionStatus = value),
          onQuestionSortSelected: (value) =>
              setState(() => _selectedQuestionSort = _lastQuestionSort = value),
          onVoteFilterSelected: (value) => setState(() => _selectedVoteFilter =
              _lastVoteFilter = _normalizedVoteFilter(value)),
        ),
        const SizedBox(height: 11),
        Divider(color: context.tokens.disabled, height: 1),
      ],
    );
  }
}
