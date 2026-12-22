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
class TabSwitchGuard extends StatelessWidget {
  const TabSwitchGuard({
    super.key,
    required this.controller,
    required this.child,
  });

  final TabController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) => IgnorePointer(
        ignoring: controller.indexIsChanging,
        child: child,
      ),
      child: child,
    );
  }
}
