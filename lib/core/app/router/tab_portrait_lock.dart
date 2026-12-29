import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/app/router/app_shell.dart';

/// 폰에서 이 경로를 세로로 묶을지. 탭 막대가 보이는 화면 가운데 쇼츠만 뺀다.
///
/// 눕히면 막대가 화면 높이의 5분의 1쯤을 가려 보관함 목록이 한두 줄만 보이고, 홈
/// 재생 단추는 내려야 나왔다. 클립 보기와 쇼츠는 가로에 맞춰져 있어 그대로 돌아간다
/// (사용자 결정 12-28).
bool tabStaysPortrait(String location) =>
    !appShellHidesNavBar(location) &&
    !location.startsWith(AppRoutes.explorePath);

/// 바깥 내비게이터에서 맨 위에 있는 **화면**. 시트와 대화상자는 화면으로 치지 않는다.
///
/// 탭 화면에서 시트를 열 때마다 묶음이 풀리면, 폰을 눕혀 든 사람은 시트를 여는 순간
/// 화면이 돌아간다. 그래서 `ModalRoute.isCurrent`로는 가르지 못한다.
class TopPageObserver extends NavigatorObserver {
  final _routes = <Route<dynamic>>[];
  final ValueNotifier<Route<dynamic>?> top = ValueNotifier(null);

  void _update() =>
      top.value = _routes.whereType<PageRoute<dynamic>>().lastOrNull;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final below = previousRoute == null ? -1 : _routes.indexOf(previousRoute);
    _routes.insert(below < 0 ? _routes.length : below + 1, route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      didRemove(route, previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (at >= 0) _routes.removeAt(at);
    if (newRoute != null) {
      _routes.insert(at < 0 ? _routes.length : at, newRoute);
    }
    _update();
  }
}

/// [portrait]인 동안 폰을 세로로 묶는다. 셸 위로 다른 화면이 올라오면 푼다.
/// 태블릿은 묶지 않는다.
class TabPortraitLock extends StatefulWidget {
  const TabPortraitLock({
    super.key,
    required this.portrait,
    required this.child,
    this.pages,
  });

  final bool portrait;
  final TopPageObserver? pages;
  final Widget child;

  @override
  State<TabPortraitLock> createState() => _TabPortraitLockState();
}

class _TabPortraitLockState extends State<TabPortraitLock> {
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    widget.pages?.top.addListener(_apply);
  }

  @override
  void didUpdateWidget(TabPortraitLock old) {
    super.didUpdateWidget(old);
    if (old.pages == widget.pages) return;
    old.pages?.top.removeListener(_apply);
    widget.pages?.top.addListener(_apply);
  }

  @override
  void dispose() {
    widget.pages?.top.removeListener(_apply);
    _lock(false);
    super.dispose();
  }

  ModalRoute<dynamic>? _own;
  bool _phone = false;

  void _apply() {
    final top = widget.pages?.top.value;
    _lock(widget.portrait && _phone && (top == null || top == _own));
  }

  void _lock(bool locked) {
    if (locked == _locked) return;
    _locked = locked;
    // 빈 목록은 앱이 정해 둔 방향(전부)으로 되돌린다.
    SystemChrome.setPreferredOrientations(
        locked ? const [DeviceOrientation.portraitUp] : const []);
  }

  @override
  Widget build(BuildContext context) {
    _own = ModalRoute.of(context);
    // 창을 줄인 아이패드도 폰이 아니다.
    _phone = !usesDrawnNavBar(MediaQuery.sizeOf(context)) && !onTablet(context);
    _apply();
    return widget.child;
  }
}
