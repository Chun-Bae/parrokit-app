// ============================================================================
// lib/core/router/app_shell.dart
// ============================================================================
//
// [역할]
// 앱 메인 쉘 위젯.
// 바텀 네비게이션 바를 포함한 레이아웃 쉘.
// 특정 경로에서는 네비바 숨김.
//
// [레이어]
// Core Layer > Router
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/shared_text_opener.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_above_bar.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/listening_bar.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/app/router/tab_portrait_lock.dart';
import 'package:parrokit/core/app/router/tab_reselect.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/shell_cover.dart';

/// 앱 메인 쉘 위젯.
///
/// 바텀 네비게이션 바를 포함한 레이아웃.
/// 특정 경로(`/clips/...`, `/recents`)에서는 네비바 숨김.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.child, this.pages});

  final Widget child;

  /// 셸 위로 올라온 화면을 아는 관찰자. 세로 묶음을 풀 때를 안다.
  final TopPageObserver? pages;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    final currentIndex = appShellTabIndex(location);

    // 네비바 숨김 조건
    final hideNav = appShellHidesNavBar(location);
    // 플레이어 화면에서는 '듣는 중' 줄을 띄우지 않는다. 새 플레이어는 화면을
    // 나가도 살아 있어서, 돌아왔을 때 줄이 겹쳐 보였다(5차 4단계).
    final onPlayer = appShellHidesListeningBar(location);

    // 안드로이드 뒤로: 홈이 아닌 탭의 첫 화면에서 누르면 앱이 바로 꺼졌다(점검 2번,
    // 12-20) — 홈 탭으로 먼저 돌아가고, 홈에서 누를 때만 끈다. 탭 안에서 연 화면은
    // 안쪽 내비게이터가 먼저 닫으므로 여기까지 오지 않는다. 아이폰엔 뒤로 단추가 없다.
    return TabPortraitLock(
      portrait: tabStaysPortrait(location),
      pages: pages,
      child: AppShellBackGuard(
        backExits: appShellBackExits(location),
        onBack: () => context.go(AppRoutes.dashboardPath),
        child: Scaffold(
          extendBody: true,
          // 저장위치 이동 중 전체 화면 차단 오버레이는 app.dart에서 전역으로
          // 그려진다 (바텀 네비게이션 바까지 함께 막기 위해 Scaffold 바깥
          // 레벨에 위치).
          // 탭 화면의 기본 상태 줄 색. 앱 바가 없는 탭(보관함 등)은 스스로 정하지
          // 않아 앞 화면 것이 남았다 — 쇼츠(검은 바탕, 흰 아이콘)에서 넘어오면 흰
          // 바탕에 흰 아이콘이 됐다(안드로이드 점검 45번, 12-21). 앱 바·쇼츠처럼
          // 안쪽에서 정한 것이 먼저다. 아래 내비게이션 줄도 테마에 맞춘다 — 비워
          // 두면 앞 화면 값이 남아 세 단추 줄이 탭마다 희거나 검었다(81번).
          body: AnnotatedRegion<SystemUiOverlayStyle>(
            value: appSystemBarsStyle(
              Theme.of(context).brightness,
              navigationBarColor: Theme.of(context).scaffoldBackgroundColor,
            ),
            child: ShellCover(
              covered: !(ModalRoute.isCurrentOf(context) ?? true),
              // 자판으로 옮긴 초점이 아래 막대 뒤에 가리지 않게 한다. 막대 바로 위에
              // 떠 있는 단추(보관함 '오늘 다시 볼 문장' 카드 94dp, 커뮤니티 '글쓰기'
              // 72dp)도 넘긴다 — 막대 위에 딱 붙여 올리면 줄 오른쪽 끝의 '지우기'가
              // 그 카드 뒤에 가렸다(손님 눈 목록 14 '리', 12-24 에뮬레이터).
              child: KeyboardFocusAboveBar(
                clearance: keyboardFocusFloatingClearance,
                // 다른 앱에서 공유로 받은 글이 있으면 문장 추가 창을 연다.
                child: SharedTextOpener(child: child),
              ),
            ),
          ),
          // 모달 시트는 useRootNavigator로 띄워서 이 네비바 위를 덮는다.
          // 탭을 숨긴 화면(클립·제작)에서도 아래 시스템 줄(세 단추 48dp·홈 막대
          // 34pt) 자리를 남긴다. Scaffold는 bottomNavigationBar가 있으면 본문의
          // 아래 여백을 지우고 그 높이만 돌려주는데(extendBody), 듣는 중이 아닐 때
          // 그 높이가 0이라 이 화면들과 여기서 연 시트의 SafeArea가 아래를 못
          // 비웠다 — 제작 화면 아래 단추·고르기 시트 끝 줄이 시스템 줄 밑에
          // 깔렸다(안드로이드 점검 174). 탭 바는 스스로 SafeArea를 두른다.
          bottomNavigationBar: hideNav
              ? SafeArea(
                  top: false,
                  child: _listeningBar(context, onPlayer: onPlayer),
                )
              // 시트가 떠 있는 동안에는 숨긴다. 네이티브 탭 바가 자기 프레임
              // 위로 드리우는 그림자가 시트 위에 가로 띠로 비쳤다(5차).
              // 자리는 그대로 두어(maintainSize) 본문이 움찔거리지 않는다.
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  // 플레이어를 나와도 듣고 있으면 무엇이 울리는지 알린다(5차).
                  _listeningBar(context, onPlayer: onPlayer),
                  ValueListenableBuilder<int>(
                    valueListenable: openAppSheetCount,
                    builder: (context, sheets, child) => Visibility(
                      visible: sheets == 0,
                      maintainState: true,
                      maintainAnimation: true,
                      maintainSize: true,
                      maintainInteractivity: false,
                      child: child!,
                    ),
                    child: AppBottomNavBar(
                      currentIndex: currentIndex,
                      onTap: (i) => _onTabTap(context, i,
                          currentIndex: currentIndex,
                          currentPath: GoRouterState.of(context).uri.path),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }

  /// 듣는 중이면 줄을 그리고, 아니면 자리를 차지하지 않는다.
  Widget _listeningBar(BuildContext context, {bool onPlayer = false}) {
    // 새 플레이어로 듣는 중이면 그쪽을 보여 준다. 플레이어가 하나뿐이라
    // 넘기지 않고 그대로 돌고 있다(5차 4단계).
    final held = context.watch<ClipPlaybackHolder>();
    if (held.isActive && !onPlayer) {
      return _bar(
        context,
        playback: BackgroundPlayback(
          clipId: held.clipId!,
          title: held.title.isEmpty ? '클립' : held.title,
          playing: held.isPlaying,
        ),
        onTogglePlay: () => held.isPlaying ? held.pause() : held.resume(),
        onClose: held.stop,
      );
    }

    final playback = context.watch<BackgroundPlaybackProvider>();
    final current = playback.current;
    if (current == null) return const SizedBox.shrink();
    return _bar(
      context,
      playback: current,
      onTogglePlay: () =>
          current.playing ? playback.pause() : playback.resume(),
      onClose: playback.stop,
    );
  }

  Widget _bar(
    BuildContext context, {
    required BackgroundPlayback playback,
    required VoidCallback onTogglePlay,
    required VoidCallback onClose,
  }) {
    final current = playback;
    return SafeArea(
      top: false,
      bottom: false,
      child: ListeningBar(
        playback: current,
        onOpen: () => context.push(AppRoutes.clipsPlayPathOf(current.clipId)),
        onTogglePlay: onTogglePlay,
        onClose: onClose,
      ),
    );
  }

  /// 탭 선택 시 네비게이션.
  ///
  /// 이미 그 탭의 첫 화면에 있으면 화면을 다시 만들지 않고 [TabReselect]로
  /// 알려 맨 위로 스크롤하게 한다. 하위 화면이면 그 탭의 첫 화면으로 간다.
  void _onTabTap(BuildContext context, int index,
      {required int currentIndex, required String currentPath}) {
    final action = tabTapAction(
      index: index,
      currentIndex: currentIndex,
      currentPath: currentPath,
    );
    switch (action) {
      case TabTapAction.reselect:
        TabReselect.instance.fire(index);
      case TabTapAction.goToRoot:
        context.go(tabRootPath(index));
    }
  }
}

/// 탭의 첫 화면 경로. 번호는 AppShell·AppBottomNavBar와 같다
/// (0 쇼츠, 1 커뮤니티, 2 홈, 3 보관함, 4 더보기).
const tabRootPaths = [
  AppRoutes.explorePath,
  AppRoutes.communityPath,
  AppRoutes.dashboardPath,
  AppRoutes.collectionPath,
  AppRoutes.morePath,
];

/// 모르는 번호는 홈으로 둔다.
String tabRootPath(int index) => index >= 0 && index < tabRootPaths.length
    ? tabRootPaths[index]
    : AppRoutes.dashboardPath;

/// 탭을 눌렀을 때 할 일.
enum TabTapAction {
  /// 이미 그 탭의 첫 화면이다. 맨 위로 스크롤만 한다.
  reselect,

  /// 그 탭의 첫 화면으로 간다.
  goToRoot,
}

TabTapAction tabTapAction({
  required int index,
  required int currentIndex,
  required String currentPath,
}) =>
    index == currentIndex && currentPath == tabRootPath(index)
        ? TabTapAction.reselect
        : TabTapAction.goToRoot;

/// 지금 경로에서 아래 탭 바의 몇 번째 칸이 켜져 보일지.
///
/// 번호는 [BottomTab]에서 꺼낸다(정리 잡 반복 288·289). 전에는 여기에도
/// 1·0·3·4·2를 손으로 적어, [tabRootPaths]·하단 막대와 차례를 따로 맞췄다.
int appShellTabIndex(String location) {
  if (location.startsWith(AppRoutes.communityPath)) return BottomTab.community;
  if (location.startsWith(AppRoutes.explorePath)) return BottomTab.shorts;
  if (location.startsWith(AppRoutes.collectionPath)) {
    return BottomTab.collection;
  }
  if (location.startsWith(AppRoutes.morePath)) return BottomTab.more;
  return BottomTab.home;
}

/// 이 경로에서 뒤로를 누르면 앱을 끄는지(홈 탭 첫 화면일 때만). 아니면 홈으로 간다.
bool appShellBackExits(String location) =>
    Uri.parse(location).path == AppRoutes.dashboardPath;

/// 셸에서 안드로이드 뒤로를 받는다. [backExits]가 아니면 앱을 끄지 않고 [onBack]을 부른다.
class AppShellBackGuard extends StatelessWidget {
  const AppShellBackGuard({
    super.key,
    required this.backExits,
    required this.onBack,
    required this.child,
  });

  final bool backExits;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: backExits,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      // 안드로이드 16은 앱이 '뒤로를 받는다'고 알렸을 때만 뒤로를 넘긴다. 탭 안쪽
      // 내비게이터가 '못 받는다'고 올리면 바깥 내비게이터는 이 PopScope를 보지 않고
      // 그대로 올려 보내서 앱이 꺼졌다. 홈이 아니면 '받는다'로 바꿔 올린다.
      child: NotificationListener<NavigationNotification>(
        onNotification: (notification) {
          if (backExits || notification.canHandlePop) return false;
          const NavigationNotification(canHandlePop: true).dispatch(context);
          return true;
        },
        child: child,
      ),
    );
  }
}

/// 이 경로에서 '듣는 중' 줄을 숨기는지.
///
/// 새 플레이어는 화면을 나가도 살아 있어서, 플레이어와 편집 화면에서도 줄이
/// 떴다. 거기서는 영상이 눈앞에 있으니 줄이 필요 없다(5차 4단계).
bool appShellHidesListeningBar(String location) =>
    location.contains(AppRoutes.clipsPlayPath) ||
    location.contains('/${AppRoutes.clipsEditPath}');

/// 이 경로에서 아래 탭 바를 숨기는지. 바텀시트가 탭 바를 피해 뜨려면
/// (app_bottom_sheet.dart) 탭 바가 있는지 알아야 해서 따로 뺐다.
///
/// 클립 아래 화면(재생·만들기·고치기)은 `${AppRoutes.clipsPath}/`로 가른다 —
/// 전에는 그 길만 `'/clips/'` 글로 적혀 있었다(정리 잡 반복 322).
bool appShellHidesNavBar(String location) =>
    location.startsWith('${AppRoutes.clipsPath}/') ||
    location.startsWith('${AppRoutes.contentStudioBridgePath}/');
