import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/starter_sentences_sheet.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/tab_reselect.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/state/parrot_level_grant.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';
import 'package:parrokit/features/collection/shell/presentation/open_shared_sentences.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/core/shared/widgets/tip_dialog.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'widgets/study_garden_preview.dart';
import 'widgets/study_trend_chart.dart';
import 'widgets/other_language_reviews.dart';
import 'widgets/sentence_history_dashboard.dart';
import 'widgets/word_history_dashboard.dart';
import 'widgets/daily_goal_sheet.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'widgets/today_start_bar.dart';
import 'widgets/trending_sentences_preview.dart';
import 'stage_preview_screen.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/practice_reward_grant.dart';

/// 앱 홈 화면. 앵무새 무대([StagePreviewScreen])를 맨 위에 품고,
/// 연습 기록과 추천 문장, 학습 잔디를 함께 보여준다.
/// 연습 횟수와 하루 목표는 기기에 저장한다.
/// 홈을 두 칸으로 나누는 화면 폭(논리 픽셀). 아이패드 11인치 세로(834)부터
/// 두 칸이고, 아이패드 미니 세로(744)와 아이폰은 한 줄이다.
const double wideDashboardMinWidth = 800;

/// 홈을 두 칸(무대 | 기록)으로 그릴 화면인지.
bool usesWideDashboard(Size screen) => screen.width >= wideDashboardMinWidth;

/// 두 칸일 때 왼쪽(무대) 칸의 폭. 아이폰 폭쯤(380~480)으로 묶는다.
double wideDashboardStageWidth(double screenWidth) =>
    (screenWidth * 0.44).clamp(380.0, 480.0);

class CharacterDashboardScreen extends StatefulWidget {
  const CharacterDashboardScreen({super.key});

  @override
  State<CharacterDashboardScreen> createState() =>
      _CharacterDashboardScreenState();
}

class _CharacterDashboardScreenState extends State<CharacterDashboardScreen>
    with NewDayOnResume {
  late final ScrollController scrollController;

  /// 폰을 눕히면 한 줄 화면이 두 칸으로 바뀌며 무대가 다른 자리로 간다. 같은 열쇠로
  /// 옮겨야 켜 둔 따라 말하기·듣기가 꺼지지 않는다(손님 눈 목록 49 '스3', 12-27).
  /// 계정이 바뀌면 무대를 새로 만든다.
  GlobalKey _stageKey = GlobalKey();
  String? _stageAccount;
  GlobalKey _stageKeyFor(String accountId) {
    if (_stageAccount != accountId) {
      if (_stageAccount != null) _stageKey = GlobalKey();
      _stageAccount = accountId;
    }
    return _stageKey;
  }

  // 마지막으로 고른 언어로 연다(탭을 옮겼다 와도 이어진다, 12-20).
  String language = AppConfig.homeLanguage;
  bool showScrollToTop = false;

  /// 아래 기록 카드가 문장·단어를 새로 읽을 때마다 오른다.
  final _recordsLoaded = ValueNotifier(0);
  String? loadedAccountId;
  int dailyGoal = 5;
  int totalPracticed = 0;
  Map<String, int> practiceCounts = {};
  Map<String, int> wordReviewCounts = {};
  Map<String, int> practiceGoals = {};

  @override
  void initState() {
    super.initState();
    scrollController = ScrollController()..addListener(handleScroll);
    TabReselect.instance.addListener(_onTabReselected);
    // 보관함 문장 창에서 따라 말해도 캘린더가 바로 따라오게 한다(5차 351).
    PracticeCalendar.revision.addListener(_reloadPracticeStats);
    ProgressCloudSync.instance.waiting.addListener(_reloadPracticeStats);
  }

  /// 첫 문장 고르기를 이번에 켠 동안 띄웠는지. 띄웠으면 이용 안내는 다음에 켤 때로
  /// 미룬다 - 처음 온 사람에게 창 둘을 잇달아 띄우지 않으려는 것이다.
  static bool _starterShown = false;

  /// 홈에 처음 온 계정을 맞는다. 담은 문장이 하나도 없으면 첫 문장을 고르게 하고
  /// (사용자 요청 2026-12-25), 아니면 전처럼 이용 안내를 한 번 보여 준다.
  Future<void> _welcome(String accountId) async {
    if (accountId != guestAccountId) {
      final picked = await offerStarterSentences(context,
          accountId: accountId, language: language);
      if (picked != null) {
        _starterShown = true;
        if (mounted && picked != language) _changeLanguage(picked);
        return;
      }
    }
    if (mounted && !_starterShown) await showTipDialog(context);
  }

  void _changeLanguage(String value) {
    setState(() => language = value);
    AppConfig.homeLanguage = value;
    unawaited(AppConfig.saveToPrefs());
  }

  bool _pickingLanguage = false;

  /// 이 폰에서 언어를 고른 적이 없으면 담아 둔 것이 가장 많은 언어로 연다.
  Future<void> _openLearnedLanguage(String accountId) async {
    if (AppConfig.homeLanguageChosen || _pickingLanguage) return;
    _pickingLanguage = true;
    try {
      final most = mostSavedLanguage([
        for (final s in await MySentenceStore.loadCached(accountId)) s.language,
        for (final w in await MyWordStore.loadInSteps(accountId).last)
          w.language,
      ], now: language);
      if (!mounted ||
          most == null ||
          accountId != loadedAccountId ||
          AppConfig.homeLanguageChosen) {
        return;
      }
      _changeLanguage(most);
    } catch (_) {
      // 못 세면 다음에 읽을 때 다시 본다.
    } finally {
      _pickingLanguage = false;
    }
  }

  void _reloadPracticeStats() {
    final accountId = loadedAccountId;
    if (accountId == null || !mounted) return;
    unawaited(loadPracticeStats(accountId));
  }

  void handleScroll() {
    final next = scrollController.hasClients && scrollController.offset > 360;
    if (next != showScrollToTop) setState(() => showScrollToTop = next);
  }

  /// 홈에서 홈 탭을 다시 누르면 맨 위로.
  void _onTabReselected() {
    if (TabReselect.instance.lastIndex == 2) scrollToTop();
  }

  /// 올릴 때마다 무대가 따라 말하기를 켠다.
  final _followRequests = ValueNotifier<int>(0);

  /// 학습하기 화면을 연다. 거기서 '따라 말하기'를 골랐으면 무대에서 바로 시작한다.
  Future<void> _openLearningHub() async {
    final follow = await context.push<bool>(AppRoutes.learningHubPath);
    if (!mounted) return;
    // 거기서 다른 언어의 첫 문장을 담았으면 홈도 그 언어로 바꾼다.
    if (AppConfig.homeLanguage != language) {
      setState(() => language = AppConfig.homeLanguage);
      // 무대가 새 언어를 받은 뒤에 켠다. 먼저 켜면 앞 언어의 문장을 찾는다.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    if (follow == true) _followRequests.value++;
  }

  Future<void> scrollToTop() async {
    if (!scrollController.hasClients) return;
    await scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  String dateKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  void ensureStatsLoaded(String accountId) {
    if (loadedAccountId == accountId) return;
    loadedAccountId = accountId;
    unawaited(loadPracticeStats(accountId));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_welcome(accountId));
    });
  }

  Future<void> loadPracticeStats(String accountId) async {
    try {
      // 읽는 곳도 적는 곳과 같은 PracticeCalendar를 쓴다(5차 351). 전에는
      // 홈이 따로 해독해서, 목표 키가 어긋나도 모르고 지냈다.
      final data = await PracticeCalendar.load(accountId);
      if (!mounted || loadedAccountId != accountId) return;
      setState(() {
        dailyGoal = data.dailyGoal;
        practiceCounts = data.counts;
        practiceGoals = data.goals;
        wordReviewCounts = data.wordCounts;
        totalPracticed = data.total;
      });
    } catch (_) {
      // 기록을 읽지 못해도 현재 화면에서는 기본 목표로 계속 연습할 수 있다.
    }
  }

  Future<void> recordCompletedSentence() async {
    final accountId = loadedAccountId ?? 'guest';
    // 적는 것과 숫자 올리는 것을 **먼저** 한다(5차).
    //
    // 전에는 크래커 뽑기(서버)를 먼저 기다렸다. 서버가 쉬다 깨면 그 한
    // 번이 15초 타임아웃까지 가고, 레벨 보따리까지 또 기다린 뒤에야
    // setState가 돌았다. 기기에는 이미 적혔는데 '오늘 목표'는 30초쯤
    // 0/5에 머물러서, 방금 한 연습이 안 세어진 것처럼 보였다.
    // 보상은 곁다리다. 숫자를 붙들고 있을 까닭이 없다.
    //
    // 적는 곳은 공용이다. 보관함 문장 창에서 따라 말해도 같은 자리에
    // 쌓인다(5차).
    final data = await PracticeCalendar.recordOne(accountId);
    if (!mounted) return;
    setState(() {
      practiceCounts = data.counts;
      practiceGoals = data.goals;
      wordReviewCounts = data.wordCounts;
      totalPracticed = data.total;
    });
    // 오늘 목표를 처음 채웠으면 성취 XP를 준다(5차 566). 하루에 한 번만
    // 센다. 반복은 크래커가 맡고 XP는 성취에만 붙는다.
    final goalXp = await grantDailyGoalXp(accountId, data);
    if (goalXp > 0) {
      final level =
          levelReached(total: await loadParrotXp(accountId), gain: goalXp);
      showToast(
          [
            '$dailyGoalDoneText · +$goalXp XP',
            if (level != null) parrotLevelUpText(level),
          ].join(' · '),
          hold: true);
    }
    // 서버에서 받는 것은 기다리지 않는다. 무대는 이 함수가 끝나야 다음 문장으로
    // 넘어가서, 완료를 눌러도 서버가 두 번 답할 때까지(느리면 4초 넘게, 끊기면
    // 10초 넘게) 같은 문장에 서 있었다(12-26 에뮬레이터).
    unawaited(_receiveRewards(accountId));
  }

  /// 따라 말하기 한 번의 크래커와 밀린 레벨 보따리를 서버에서 받아 알린다.
  Future<void> _receiveRewards(String accountId) async {
    if (!mounted) return;
    // 보관함 문장 창과 같은 장부를 쓰므로 상한도 함께 센다(5차 505).
    final reward = await grantPracticeReward(context, accountId);
    if (!mounted) return;
    if (!reward.isEmpty) {
      _rewardMissTold = false;
    } else if (reward.failed && !_rewardMissTold) {
      // 보따리까지 기다리면 끊긴 채로는 10초가 더 걸린다. 여기서 말한다.
      _rewardMissTold = true;
      showToast(practiceRewardMissedMessage(some: false));
    }
    // 레벨이 올라 밀린 보따리가 있으면 잔액에 더한다.
    final bundle = await grantLevelRewards(context, accountId);
    if (!mounted) return;
    // 하나로 묶어 말한다. 따로 띄우면 뒤의 것이 앞의 것을 바로 지워 마지막
    // 하나만 보였다(12-26).
    final told = [
      if (bundle > 0) levelBundleEarned(bundle),
      if (!reward.isEmpty) practiceRewardEarned(reward.crackers),
    ];
    if (told.isNotEmpty) showToast(told.join(' · '));
  }

  /// 크래커를 못 받았다고 이미 말했는지. 인터넷이 끊긴 채 따라 말하면 전에는 아무
  /// 말이 없었다. 문장마다 되풀이하지는 않고, 다시 받으면 푼다(손님 눈 목록 22
  /// '자2', 12-25).
  bool _rewardMissTold = false;

  Future<void> editDailyGoal() async {
    // 숫자 칸 하나짜리 대화상자에서 바텀시트로(2026-12-02, daily_goal_sheet.dart).
    final next = await showAppSheet<int>(
      context: context,
      scrolls: true,
      builder: (_) => DailyGoalSheet(
        initialGoal: dailyGoal,
        completedToday: practiceCounts[dateKey(DateTime.now())] ?? 0,
      ),
    );
    if (!mounted || next == null || next == dailyGoal) return;
    final accountId = loadedAccountId ?? 'guest';
    // 적는 자리는 PracticeCalendar 한 곳이다(5차 352).
    final data = await PracticeCalendar.setDailyGoal(accountId, next);
    if (!mounted) return;
    setState(() {
      dailyGoal = data.dailyGoal;
      practiceGoals = data.goals;
    });
  }

  @override
  void dispose() {
    _recordsLoaded.dispose();
    _followRequests.dispose();
    PracticeCalendar.revision.removeListener(_reloadPracticeStats);
    ProgressCloudSync.instance.waiting.removeListener(_reloadPracticeStats);
    TabReselect.instance.removeListener(_onTabReselected);
    scrollController
      ..removeListener(handleScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<UserProvider?>()?.currentUser;
    final accountId = user?.id ?? 'guest';
    ensureStatsLoaded(accountId);
    final isDark = HomeTokens.isDark(context);
    final palette = HomeTokens.of(context);
    final background = palette.background;
    // 앱 테마를 통째로 갈아끼우지 않고 파생시킨다. 테마를 새로 만들면
    // AppTheme이 정의한 컴포넌트 테마(버튼·다이얼로그·입력 등)와 색 토큰이
    // 이 화면 안에서 전부 사라진다.
    final appTheme = Theme.of(context);
    final localTheme = appTheme.copyWith(
      scaffoldBackgroundColor: background,
      colorScheme: appTheme.colorScheme.copyWith(
        surface: palette.surface,
        primary: palette.primary,
        onSurface: palette.ink,
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // 아래 내비게이션 줄도 바탕에 맞춘다(안드로이드 점검 81번 — 전 상수는
      // 아래 줄을 검게 정해 세 단추 줄이 밝은 홈 아래에 검게 깔렸다).
      value: appSystemBarsStyle(
        isDark ? Brightness.dark : Brightness.light,
        navigationBarColor: background,
      ),
      child: Theme(
        data: localTheme,
        child: Scaffold(
          backgroundColor: background,
          body: Stack(children: [
            SafeArea(
              top: false,
              bottom: false,
              child: Builder(builder: (context) {
                final screen = MediaQuery.sizeOf(context);
                final bottomSpace = MediaQuery.paddingOf(context).bottom + 120;
                Widget padded(Widget child) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: child);
                final stage = StagePreviewScreen(
                    key: _stageKeyFor(accountId),
                    embedded: true,
                    language: language,
                    nickname: user?.displayName ?? '나',
                    accountId: accountId,
                    followRequests: _followRequests,
                    onLanguagePicked: _changeLanguage,
                    onPracticeCompleted: recordCompletedSentence);
                // 오늘 목표와 학습 시작을 무대 바로 아래에(4차).
                final startBar = TodayStartBar(
                  // 새 폰이 서버 기록을 아직 못 받았으면 0이 아니라 모르는 것이다.
                  completed: totalPracticed == 0 &&
                          practiceCounts.isEmpty &&
                          ProgressCloudSync.instance.waiting.value == accountId
                      ? null
                      : practiceCounts[dateKey(DateTime.now())] ?? 0,
                  goal: dailyGoal,
                  onStart: _openLearningHub,
                  onEditGoal: editDailyGoal,
                );
                final languageRow = Wrap(spacing: 8, runSpacing: 8, children: [
                  LearningLanguagePicker(
                    value: language,
                    compact: true,
                    onChanged: _changeLanguage,
                  ),
                  OtherLanguageReviews(
                    accountId: accountId,
                    language: language,
                    onPick: _changeLanguage,
                    refresh: _recordsLoaded,
                  ),
                  // 예전엔 오른쪽에 '누적 N문장'이 있었다. 모든 언어 합계인데 언어
                  // 고르기 옆이라 고른 언어의 숫자처럼 보였고, 아래 학습 기록에도
                  // 같은 숫자가 있어 뺐다(5차).
                ]);
                final records = <Widget>[
                  SentenceHistoryDashboard(
                    accountId: accountId,
                    language: language,
                    refreshToken: totalPracticed,
                    compact: true,
                    onLoaded: () {
                      _recordsLoaded.value++;
                      unawaited(_openLearnedLanguage(accountId));
                    },
                    // 문장 기록이라 보관함 문장 탭을 연다(마지막에 본 탭이 아니라, 5차).
                    onViewAll: () {
                      CollectionShellScreen.openTab(
                          CollectionShellScreen.sentenceTab);
                      context.go(AppRoutes.collectionPath);
                    },
                  ),
                  // 단어도 한눈에(사용자 요청 2026-12-02). 문장 카드와 같은 언어를 본다.
                  const SizedBox(height: 16),
                  WordHistoryDashboard(
                    accountId: accountId,
                    language: language,
                    onLoaded: () => _recordsLoaded.value++,
                    onViewAll: () {
                      CollectionShellScreen.openTab(
                          CollectionShellScreen.wordTab);
                      context.go(AppRoutes.collectionPath);
                    },
                  ),
                  const SizedBox(height: 30),
                  TrendingSentencesPreview(
                    language: language,
                    onViewAll: () => openSharedSentences(context),
                    onOpenLibrary: () {
                      CollectionShellScreen.openTab(
                          CollectionShellScreen.sentenceTab);
                      context.go(AppRoutes.collectionPath);
                    },
                  ),
                ];
                final garden = StudyGardenPreview(
                  accountId: accountId,
                  practiceCounts: practiceCounts,
                  practiceGoals: practiceGoals,
                  wordReviewCounts: wordReviewCounts,
                  dailyGoal: dailyGoal,
                );
                // 캘린더는 '어느 날 했는지', 그래프는 '얼마나 했는지'를
                // 보여 준다. 같은 기록을 읽으므로 수가 어긋나지 않는다.
                final trendChart = StudyTrendChart(
                  practiceCounts: practiceCounts,
                  wordReviewCounts: wordReviewCounts,
                );

                if (!usesWideDashboard(screen)) {
                  return ListView(
                    controller: scrollController,
                    padding: EdgeInsets.only(bottom: bottomSpace),
                    children: [
                      stage,
                      padded(startBar),
                      const SizedBox(height: 20),
                      padded(languageRow),
                      const SizedBox(height: 16),
                      ...records.map(padded),
                      const SizedBox(height: 30),
                      padded(garden),
                      const SizedBox(height: 30),
                      padded(trendChart),
                    ],
                  );
                }

                // 아이패드처럼 넓은 화면은 두 칸으로 나눈다(2026-12-09, 사용자
                // 요청). 왼쪽은 앵무새 무대·오늘 목표 아래에 학습 캘린더와 그래프,
                // 오른쪽은 기록(문장·단어·공유 문장)이다. 전에는
                // 아이폰 한 줄 화면을 가로로 늘려서 카드마다 화면 폭을 다 썼다.
                // 왼쪽은 아이폰 폭쯤으로 두어 무대가 익숙한 모양으로 보이고,
                // 기록을 내려 보는 동안에도 무대와 '학습하기'가 자리를 지킨다.
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      key: const ValueKey('dashboard-stage-pane'),
                      width: wideDashboardStageWidth(screen.width),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.only(bottom: bottomSpace),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            stage,
                            padded(startBar),
                            const SizedBox(height: 20),
                            padded(languageRow),
                            const SizedBox(height: 20),
                            padded(garden),
                            const SizedBox(height: 30),
                            padded(trendChart),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      key: const ValueKey('dashboard-records-pane'),
                      child: ListView(
                        controller: scrollController,
                        padding: EdgeInsets.fromLTRB(
                          8,
                          MediaQuery.paddingOf(context).top + 24,
                          24,
                          bottomSpace,
                        ),
                        children: records,
                      ),
                    ),
                  ],
                );
              }),
            ),
            Positioned(
                right: 16,
                bottom: MediaQuery.paddingOf(context).bottom + 92,
                child: IgnorePointer(
                    ignoring: !showScrollToTop,
                    child: AnimatedSlide(
                        offset: showScrollToTop
                            ? Offset.zero
                            : const Offset(0, 1.5),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                            opacity: showScrollToTop ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            // 자판(Tab) 차례에서는 뺀다. 떠 있는 단추라 목록이 움직일
                            // 때마다 차례 속 자리가 바뀌어, 한 바퀴 도는 동안 세 번이나
                            // 초점을 받았다 — 숨어 있을 때도 받았다(손님 눈 목록 15
                            // '피', 12-24 에뮬레이터). 손가락·화면 읽기로는 그대로 쓴다.
                            child: ExcludeFocus(
                                child: FloatingActionButton.small(
                                    heroTag: 'dashboard-scroll-to-top',
                                    tooltip: '맨 위로',
                                    elevation: 3,
                                    backgroundColor: palette.surface,
                                    foregroundColor: palette.primary,
                                    onPressed: scrollToTop,
                                    child: const Icon(
                                        Icons.keyboard_arrow_up_rounded))))))),
          ]),
        ),
      ),
    );
  }
}
