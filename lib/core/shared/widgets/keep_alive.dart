// 탭을 옮겨도 그 화면을 살려 둔다(5차 466).
//
// TabBarView는 화면 밖으로 넘긴 탭을 버리고, 돌아오면 처음부터 다시
// 만든다. 그러면 목록을 다시 읽느라 탭을 옮길 때마다 빈 화면이 잠깐
// 보이고 스크롤 위치도 맨 위로 돌아간다.
//
// 보관함이 쓰던 것을 꺼내 커뮤니티에서도 쓴다.

import 'package:flutter/material.dart';

class TabKeepAlive extends StatefulWidget {
  const TabKeepAlive({super.key, required this.child});

  final Widget child;

  @override
  State<TabKeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<TabKeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// 탭을 눌러 넘어가는 사이(약 0.3초)에는 본문 누름을 받지 않는다.
///
/// 위 탭을 누르자마자 본문을 한 번 더 누르면 넘어가던 페이지가 그 자리에서
/// 멈추고 옛 탭으로 되돌아가는데, 탭 표시는 새 탭에 남아 탭과 본문이
/// 어긋난 채로 굳었다(보관함 '단어' 표시에 클립 본문, 아이폰 시뮬레이터에서
/// 봄 — 안드로이드 점검 179). 넘어가는 동안만 막고, 손가락으로 쓸어 넘기는
/// 것은 그대로 둔다.
class TabSwitchGuard extends StatefulWidget {
  const TabSwitchGuard({
    super.key,
    required this.controller,
    required this.child,
  });

  final TabController controller;
  final Widget child;

  @override
  State<TabSwitchGuard> createState() => _TabSwitchGuardState();
}

class _TabSwitchGuardState extends State<TabSwitchGuard> {
  /// 마지막으로 본 탭. `late` 초기값으로 두면 처음 읽는 때(탭이 이미 바뀐 뒤)에
  /// 정해져 바뀐 것을 못 알아챈다 — 시작할 때 적어 둔다.
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.controller.index;
    widget.controller.addListener(_onTab);
  }

  @override
  void didUpdateWidget(TabSwitchGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTab);
      widget.controller.addListener(_onTab);
      _index = widget.controller.index;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTab);
    super.dispose();
  }

  /// 탭이 바뀌면 본문 안에 남은 자판 초점을 놓는다.
  ///
  /// 본문 탭들은 가려져도 살아 있다([TabKeepAlive]). 문장 줄에 초점을 둔 채
  /// 손가락으로 '단어' 탭을 열면 초점이 가려진 문장 탭에 남아, Tab을 눌러도 보이는
  /// 곳에는 아무 표시가 없고 보이는 목록만 수백 줄씩 건너뛰었다 — 그대로 Enter를
  /// 누르면 안 보이는 줄의 단추가 눌린다(손님 눈 목록 14 '리', 12-24 에뮬레이터).
  /// 탭 줄처럼 본문 밖에 있는 초점은 건드리지 않는다 — 자판으로 탭을 고른 사람은
  /// 그 단추에서 이어서 내려간다.
  void _onTab() {
    final index = widget.controller.index;
    if (index == _index) return;
    _index = index;
    final focus = FocusManager.instance.primaryFocus;
    final focused = focus?.context;
    if (focus == null || focused == null) return;
    if (focused.findAncestorStateOfType<_TabSwitchGuardState>() == this) {
      focus.unfocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, child) => IgnorePointer(
        ignoring: widget.controller.indexIsChanging,
        child: child,
      ),
      child: widget.child,
    );
  }
}
