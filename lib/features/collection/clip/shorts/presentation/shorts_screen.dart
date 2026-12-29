// lib/features/shorts/presentation/shorts_screen.dart
// ============================================================================
//
// [역할]
// 쇼츠 화면 (TikTok/Reels 스타일).
// 세로 스와이프로 클립을 넘기며 학습.
//
// [레이어]
// Presentation Layer > Screen
//
// [구성 요소]
// - ShortsPage: 개별 클립 페이지
// - ProgressBar: 상단 진행 바
// - ActionRail: 우측 액션 버튼들
// - Badge: 태그 배지
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'dart:async';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'shorts_texts.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/ad_provider.dart';
import 'package:parrokit/core/state/provider/clip_activity_provider.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/providers/shorts_provider.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';

import 'widgets/shorts_page.dart';
import 'widgets/action_rail.dart';
import 'widgets/shorts_top_overlay.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/shell_cover.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/shorts_progress.dart';

/// 쇼츠 상태 줄: 검은 바탕 위 밝은 아이콘(안드로이드 점검 45번, 12-21). 전에는
/// 앞 화면(밝은 앱 바)의 검은 아이콘이 남아 시계·배터리가 안 보였다. 아래
/// 내비게이션 줄도 검은 바탕에 맞춘다(81번 — 비워 두면 앞 화면 값이 남았다).
final SystemUiOverlayStyle shortsStatusBarStyle =
    appSystemBarsStyle(Brightness.dark, navigationBarColor: Colors.black);

/// 쇼츠를 멈춰 두는 까닭. 하나라도 있으면 멈춘다.
enum _Hold {
  /// 전면 광고가 떠 있다.
  ad,

  /// '연습'으로 플레이어를 열었다.
  practice,

  /// 앱 화면 위에 창이 떠 있다(공유로 받은 글의 문장 추가 등).
  covered,
}

/// [역할]
/// 쇼츠(Shorts) 기능을 제공하는 메인 화면.
///
/// TikTok이나 Reels와 유사한 세로 스크롤 UX를 제공합니다.
/// - [PageView]를 사용하여 수직 스크롤 구현
/// - [ShortsProvider]를 통해 데이터 로드 및 상태 관리
/// - [AdProvider]를 통해 스와이프 횟수에 따른 광고 노출 제어
/// - [ActionRail], [ProgressBar], [Badge] 등 하위 위젯 배치 및 상호작용

class ShortsScreen extends StatefulWidget {
  const ShortsScreen({super.key});

  @override
  State<ShortsScreen> createState() => _ShortsScreenScreenState();
}

class _ShortsScreenScreenState extends State<ShortsScreen> {
  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────
  /// 목록이 처음 찰 때 만든다. 떠날 때 보던 클립에서 열려면 그때 안다.
  PageController? _pageController;

  /// 목록을 열기 전에는 지난번 목록이 남아 있다. 그 사이 계정이 바뀌었을 수도 있어
  /// 그리지 않는다.
  bool _opened = false;

  /// 처음 보이는 클립을 틀기 시작할 자리.
  Duration _startAt = Duration.zero;
  final ValueNotifier<bool> _pauseSignal = ValueNotifier<bool>(false);
  int _currentIndex = 0; // 현재 보는 클립 인덱스

  /// 지금 클립에서 보고 있는 자막 줄 번호.
  final _line = ValueNotifier<int>(0);
  bool _showSubtitle = true;
  bool _initialized = false;
  int? _loggedClipId; // 최근 본 클립으로 이미 남긴 클립
  final Set<int> _failedClips = {}; // 마지막으로 튼 클립 뒤에 못 튼 클립

  final Set<_Hold> _holds = {};

  /// 까닭이 겹칠 수 있다. 광고가 떠 있는 사이 창이 닫혔다고 다시 틀면 안 되므로,
  /// 남은 까닭이 없을 때만 푼다.
  void _hold(_Hold reason, bool on) {
    on ? _holds.add(reason) : _holds.remove(reason);
    _pauseSignal.value = _holds.isNotEmpty;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 다른 앱에서 공유한 글이 오면 문장 추가 창이 쇼츠 위에 뜬다. 전에는 그 뒤에서
    // 소리가 나고 다음 클립으로 넘어갔다(손님 눈 목록 18 '고', 12-25 에뮬레이터).
    final covered = ShellCover.of(context);
    if (covered == _holds.contains(_Hold.covered)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hold(_Hold.covered, ShellCover.of(context));
    });
  }

  @override
  void initState() {
    super.initState();
    _showSubtitle = AppConfig.shortsShowSubtitles;
    // 쇼츠가 바로 재생되므로 이어 듣던 클립은 멈춘다(5차, 사용자 요청).
    unawaited(AudioFocus.instance.claim());
    // 전면 광고는 여기서만 나온다. 구독자는 볼 일이 없으니 부르지 않는다.
    if (!context.read<AdProvider>().premium) AdService().loadInterstitialAd();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() => _opened = true);
      context.read<ShortsProvider>().setAutoNext(AppConfig.autoNext);
      context.read<ShortsProvider>().open();
    });
  }

  /// 페이지 이동 시 광고 노출 여부를 체크하고 실행하는 메소드.
  ///
  /// [oldIndex]와 [newIndex]의 차이를 계산하여 앞으로 이동한 경우([delta] > 0)에만 카운트합니다.
  /// [AdProvider.incrementBy]가 true를 반환하면 광고를 노출합니다.
  /// 광고 노출 전후로 [_pauseSignal]을 통해 비디오 재생을 일시 정지/재개합니다.
  void _maybeShowAdOnAdvance(BuildContext context, int oldIndex, int newIndex) {
    // 뒤로/같은 페이지는 무시, 앞으로 N칸 이동만 카운트
    final delta = newIndex - oldIndex;
    if (delta <= 0) return;

    final ad = context.read<AdProvider>();
    final shouldShow = ad.incrementBy(delta); // 내부에서 premium/모듈연산/저장 처리

    if (shouldShow) {
      _hold(_Hold.ad, true);
      // 광고가 닫힌 뒤에 다시 튼다. 전에는 바로 다음 줄에서 풀어서, 광고를
      // 보는 내내 뒤에서 영상 소리가 났다(5차 372).
      // premium이면 incrementBy가 false를 반환해 여기 오지 않는다.
      final shown = AdService().showInterstitialAd(onClosed: () {
        if (!mounted) return;
        _hold(_Hold.ad, false);
      });
      // 아직 준비가 안 돼 못 띄웠으면 쉬기(2분)를 시작하지 않는다. 전에는 느린
      // 망에서 광고 없이 쉬기만 해서 다음 차례까지 건너뛰었다(점검 220번).
      if (shown) ad.recordAdShown();
    }
  }

  void _goNext(int index, int count) {
    if (!context.read<ShortsProvider>().autoNext || index >= count - 1) return;
    final pages = _pageController;
    if (pages != null && pages.hasClients && pages.page?.round() == index) {
      pages.nextPage(
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutQuart,
      );
    }
  }

  /// 지금 보고 있는 클립 하나만 '최근 본 클립'에 남긴다.
  ///
  /// 전에는 itemBuilder 안에서 기록해서, PageView가 미리 만들어 두는 양옆
  /// 페이지와 다시 그릴 때마다 DB에 썼다. 그래서 보지도 않은 클립이 최근
  /// 목록에 올라왔다(5차).
  void _logCurrentClip(int clipId) {
    if (_loggedClipId == clipId) return;
    _loggedClipId = clipId;
    context.read<ClipActivityProvider>().logRecent(clipId);
  }

  @override
  void dispose() {
    _pauseSignal.dispose();
    _line.dispose();
    _pageController?.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Consumer<ShortsProvider>(
      builder: (_, shorts, __) {
        if (!_opened || shorts.shorts.isEmpty) {
          // 아래 탭 막대가 쇼츠에서는 늘 어둡다. 여기만 흰 화면이라 처음 온 사람은
          // 흰 바탕에 검은 막대를 봤다. 같은 어두운 색으로 맞춘다(12-29).
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: shortsStatusBarStyle,
            child: Theme(
              data: AppTheme.dark,
              child: Scaffold(
                backgroundColor: Colors.black,
                body: !_opened || shorts.loading
                    ? const Center(child: CircularProgressIndicator())
                    : const _NoShorts(),
              ),
            ),
          );
        }

        if (_pageController == null) {
          _currentIndex = shorts.at;
          _startAt = shorts.leftAt;
        }
        final pages =
            _pageController ??= PageController(initialPage: _currentIndex);

        // removeItems로 목록이 줄어든 프레임에서 _currentIndex가 범위를
        // 넘을 수 있다. 아래에서 그대로 쓰므로 먼저 맞춘다.
        final current = _currentIndex.clamp(0, shorts.shorts.length - 1);
        final railLiesDown = shortsRailLiesDown(context);
        // 클립은 지금 잡아 둔다. 콜백에서 목록을 다시 읽으면 그 사이 목록이
        // 비었을 때(새로고침·지우기) 빈 목록의 [0]을 읽어 넘어졌다(점검 175).
        final currentClipId = shorts.shorts[current].clip.id;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _logCurrentClip(currentClipId);
        });

        // 바탕이 늘 검다. 상태 줄 아이콘을 밝게 한다. 전에는 앞 화면(밝은 앱
        // 바)의 검은 아이콘이 그대로 남아 시계·배터리가 안 보였다(안드로이드
        // 점검 45번, 12-21). 아래 내비게이션 줄은 건드리지 않는다.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: shortsStatusBarStyle,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              children: [
                PageView.builder(
                  controller: pages,
                  scrollDirection: Axis.vertical,
                  itemCount: shorts.shorts.length,
                  onPageChanged: (i) {
                    _line.value = 0; // 새 클립은 첫 줄부터
                    _startAt = Duration.zero;
                    // 초기 호출 한 번은 무시
                    if (!_initialized) {
                      _initialized = true;
                    } else {
                      _maybeShowAdOnAdvance(context, _currentIndex, i);
                    }

                    unawaited(
                      context.read<ShortsProvider>().prefetchNextBatch(i),
                    );

                    // 2. 10번째(인덱스 10) 이상으로 넘어갔을 때 → Cycle Refresh
                    // 0~9(10개)가 지나고 10(11번째, 다음 배치의 첫 번째)에 도달하면
                    // 앞의 10개를 지우고 인덱스를 0으로 점프시킴.
                    const batchSize = ShortsProvider.pageSize;
                    if (i >= batchSize) {
                      // (1) 데이터 정리: 앞의 10개 삭제
                      shorts.removeItems(batchSize);

                      // (2) 화면 점프: 현재 i에서 10을 뺀 위치로 이동 (i=10 -> 0)
                      // jumpToPage는 즉시 반영되므로 끊김 없이 보임
                      final newIndex = i - batchSize;
                      pages.jumpToPage(newIndex);

                      // (3) 상태 업데이트
                      setState(() => _currentIndex = newIndex);
                    } else {
                      // 평범한 이동
                      setState(() => _currentIndex = i);
                    }
                  },
                  itemBuilder: (context, index) {
                    final item = shorts.shorts[index];
                    return ShortsPage(
                      key: ValueKey(item.clip.id),
                      isActive: index == current,
                      clipId: item.clip.id,
                      filePath: item.clip.filePath,
                      durationMs: item.clip.durationMs,
                      // 클립이 하나뿐이면 넘길 곳이 없어 한 번 틀고 멈췄다.
                      // 되풀이해 튼다(손님 눈 목록 29 '수2', 12-26).
                      autoNextEnabled:
                          shorts.autoNext && shorts.shorts.length > 1,
                      segments: item.segments,
                      pauseSignal: _pauseSignal,
                      line: _line,
                      startAt: index == current ? _startAt : Duration.zero,
                      onLeave: (at) => shorts.leftAt = at,
                      showSubtilte: _showSubtitle,
                      onEnded: () {
                        _failedClips.clear();
                        _goNext(index, shorts.shorts.length);
                      },
                      onFailed: () {
                        _failedClips.add(item.clip.id);
                        // 다 못 트는 때(망이 끊겼는데 서버 클립뿐)는 선다.
                        // 오류만 보이며 끝없이 넘어가지 않게.
                        if (shorts.shorts
                            .every((s) => _failedClips.contains(s.clip.id))) {
                          return;
                        }
                        _goNext(index, shorts.shorts.length);
                      },
                    );
                  },
                ),
                // 위쪽 겹침 줄: 진행 띠 → 클립 이름 → 태그.
                Positioned(
                  top: railLiesDown ? 0 : 60,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Builder(builder: (_) {
                      // 클립이 묶음(10개)보다 적으면 그만큼만 그린다. 전에는
                      // 늘 10칸이라 두 개뿐이어도 여덟 개가 남은 듯 보였다(5차).
                      // 피드에 실린 수를 세면 같은 클립을 또 실을 때마다 칸이
                      // 늘어 같은 결함이 돌아왔다(5차 491). 서로 다른 클립을 센다.
                      final bar = shortsProgress(
                        currentIndex: current,
                        clipIds: [for (final s in shorts.shorts) s.clip.id],
                        pageSize: ShortsProvider.pageSize,
                      );
                      final item = shorts.shorts[current];
                      return ShortsTopOverlay(
                        index: bar.index,
                        total: bar.total,
                        title: item.clip.title,
                        tagNames: [for (final tag in item.tags) tag.name],
                        endInset: railLiesDown ? shortsActionRailWidth * 3 : 0,
                      );
                    }),
                  ),
                ),
                // Right action rail
                Positioned(
                  // 자막이 비워 두는 자리와 같은 값을 쓴다(5차 492).
                  right: shortsActionRailRight,
                  // 탐색 줄·자막과 같이 탭 바 위로 올린다. 낮은 화면에서는 진행 띠
                  // 바로 아래에 눕는다.
                  top: railLiesDown
                      ? MediaQuery.paddingOf(context).top + 20
                      : null,
                  bottom: railLiesDown
                      ? null
                      : MediaQuery.paddingOf(context).bottom + 120,
                  child: ActionRail(
                    autoNextEnabled: shorts.autoNext,
                    // Provider 상태
                    onAutoNextChanged: shorts.shorts.length > 1
                        ? (enabled) {
                            shorts.setAutoNext(enabled);
                            AppConfig.autoNext = enabled;
                            AppConfig.saveToPrefs();
                          }
                        : null,
                    onOpenExternalPlayer: () {
                      final item = shorts.shorts[current];
                      final clipId = item.clip.id;

                      _hold(_Hold.practice, true); // 모두 멈춰/해제

                      context.pushNamed(
                        AppRoutes.clipsPlay,
                        queryParameters: {
                          AppRoutes.clipIdQuery: clipId.toString(),
                          // 보던 줄에서 연다. 전에는 늘 맨 처음이 열려, 모르는
                          // 말이 나와 '연습'을 누르면 그 줄을 다시 찾아야 했다
                          // (손님 눈 목록 35 '키2', 12-26).
                          AppRoutes.segmentQuery: '${_line.value}',
                        },
                      ).then((_) {
                        // 플레이어를 보는 사이 쇼츠 탭을 떠났으면 해제된
                        // notifier에 쓰게 된다(5차, 같은 종류 여러 번 고침).
                        if (!mounted) return;
                        _hold(_Hold.practice, false);
                      });
                    },
                    showSubtitle: _showSubtitle,
                    onSubtitleChanged: (enabled) {
                      setState(() {
                        _showSubtitle = enabled;
                      });
                      AppConfig.shortsShowSubtitles = enabled;
                      AppConfig.saveToPrefs();
                      // 자막이 없는 영상에서 켜면 아무 일도 안 일어나 고장처럼
                      // 보였다. 왜 안 보이는지 알린다(5차 354).
                      if (enabled && shorts.shorts[current].segments.isEmpty) {
                        showToast(shortsNoSubtitleHint);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 볼 클립이 하나도 없을 때. 새 폰이 서버 클립을 받는 동안이면 없다고 하지 않고
/// 기다렸다가, 다 받으면 바로 튼다. 전에는 쇼츠를 나갔다 와야 나왔다(손님 눈
/// 목록 38 '테2', 12-26).
class _NoShorts extends StatefulWidget {
  const _NoShorts();

  @override
  State<_NoShorts> createState() => _NoShortsState();
}

class _NoShortsState extends State<_NoShorts> {
  late final ClipProvider _clips = context.read<ClipProvider>();
  late ServerClipsPull _pull = _clips.serverClipsPull;

  /// Google Drive에만 남은 클립이 있는지. 쇼츠는 기기·서버 클립만 읽어서
  /// (ShortsRepository), 그런 사람에게만 왜 안 나오는지 한 줄로 알린다. 전에는
  /// 클립이 아예 없는 사람에게도 그 줄이 보였다(12-28).
  bool _hasDriveOnly = false;

  @override
  void initState() {
    super.initState();
    _clips.addListener(_onClips);
    unawaited(_lookForDriveClips());
  }

  Future<void> _lookForDriveClips() async {
    try {
      final left = await _clips.fetchClipItemsByStorageMode(
          ClipStorageConstants.storageModeGoogleDrive);
      if (!mounted || left.isEmpty) return;
      setState(() => _hasDriveOnly = true);
    } catch (_) {
      // 못 읽으면 그 줄 없이 둔다.
    }
  }

  @override
  void dispose() {
    _clips.removeListener(_onClips);
    super.dispose();
  }

  void _onClips() {
    final before = _pull;
    final now = _clips.serverClipsPull;
    if (now == before) return;
    setState(() => _pull = now);
    if (now == ServerClipsPull.done) {
      unawaited(context.read<ShortsProvider>().refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_pull == ServerClipsPull.receiving) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_pull == ServerClipsPull.failed) {
      return AppEmptyState(
        icon: Icons.cloud_off_rounded,
        title: '백업한 클립을 아직 못 받았어요',
        description: '인터넷을 확인하고 다시 해 주세요.',
        actionLabel: '다시 받기',
        onAction: () => _clips.pullRemoteServerClips().catchError((_) => 0),
      );
    }
    return AppEmptyState(
      icon: Icons.video_library_outlined,
      title: '쇼츠로 볼 클립이 없어요',
      description: _hasDriveOnly ? '기기나 서버에 저장한 클립만 나와요' : null,
      // 보관함의 '클립 추가'와 같은 곳이라 같은 이름으로 적는다.
      actionLabel: '클립 추가',
      onAction: () async {
        await context.pushNamed(AppRoutes.clipsCreate);
        if (!context.mounted) return;
        await context.read<ShortsProvider>().refresh();
      },
    );
  }
}
