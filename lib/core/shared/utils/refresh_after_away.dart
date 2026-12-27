import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';

/// [leftAt]에 떠난 앱이 한참([RefreshAfterAway.awayLimit]) 만에 돌아왔는지.
bool wasAwayLong(DateTime? leftAt) =>
    leftAt != null &&
    newDayClock().difference(leftAt) >= RefreshAfterAway.awayLimit;

/// 앱을 한참 떠났다 돌아오면 [refreshAfterAway]를 부른다.
///
/// 남이 올리는 목록(커뮤니티 글·공유 문장)은 한 번 받으면 당겨서 새로고침할
/// 때까지 그대로였다. 앱을 끄지 않고 몇 시간 뒤에 열면 새 글이 안 보이고,
/// '3분 전'이라고 적힌 글도 그대로 '3분 전'이었다(안드로이드 점검 202번,
/// 아이폰도 같다).
///
/// 위에 글을 열어 두었으면 닫고 돌아올 때까지 미룬다. 글을 보는 중에 목록을
/// 바꾸면 보던 글이 사라질 수 있다. 아래 탭은 옮길 때마다 화면을 새로 만들어
/// 그때 새로 받으므로, 이 일은 목록을 연 채 앱을 떠났을 때만 생긴다.
mixin RefreshAfterAway<T extends StatefulWidget> on State<T> {
  static const awayLimit = Duration(hours: 1);

  /// 위에 연 화면이 닫히는 움직임이 끝난 뒤에 받는다.
  static const settle = Duration(milliseconds: 400);

  late final AppLifecycleListener _awayLifecycle;
  DateTime? _leftAt;
  Timer? _awayTimer;
  bool _stale = false;
  bool _shown = true;

  @override
  void initState() {
    super.initState();
    _awayLifecycle = AppLifecycleListener(
      onHide: () => _leftAt = newDayClock(),
      onResume: _onReturn,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.of(context);
    _refreshIfShown();
  }

  @override
  void dispose() {
    _awayTimer?.cancel();
    _awayLifecycle.dispose();
    super.dispose();
  }

  void _onReturn() {
    final long = wasAwayLong(_leftAt);
    _leftAt = null;
    if (!long) return;
    _stale = true;
    _refreshIfShown();
  }

  void _refreshIfShown() {
    if (!_stale || !_shown) return;
    _awayTimer?.cancel();
    _awayTimer = Timer(settle, () {
      if (!mounted || !_shown) return;
      _stale = false;
      refreshAfterAway();
    });
  }

  void refreshAfterAway();
}
