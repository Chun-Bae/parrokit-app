// 뒤로를 스스로 받는 화면의 [PopScope]. 아이폰에서 왼쪽 가장자리를 쓸어도 받는다.
//
// 보통 화면은 시스템 모양의 화면 넘김이 쓸어 뒤로 가기를 해 준다. 그런데 뒤로 가기
// 전에 할 일이 있는 화면(쓰던 글이 있을 때, 만들기, 클립 편집, 폴더 안)은 `canPop`을
// 꺼 두고, 그러면 그 손짓도 꺼진다. 쓸어도 아무 일이 없거나 옆 탭으로 넘어갔다
// (폴더 안에서 쓸면 '단어' 탭, 음성 만들기에서 쓸면 '새 클립' - 12-29 시뮬레이터).
//
// 안드로이드는 시스템 뒤로가 있어 [PopScope]와 똑같다.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class SwipePopScope extends StatefulWidget {
  const SwipePopScope({
    super.key,
    required this.canPop,
    required this.onPopInvokedWithResult,
    required this.child,
  });

  final bool canPop;
  final PopInvokedWithResultCallback<Object?> onPopInvokedWithResult;
  final Widget child;

  @override
  State<SwipePopScope> createState() => _SwipePopScopeState();
}

class _SwipePopScopeState extends State<SwipePopScope> {
  /// 시스템 손짓과 같은 너비(`cupertino/route.dart`).
  static const _edge = 20.0;

  double _moved = 0;

  void _end(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final far = _moved > MediaQuery.sizeOf(context).width / 3;
    if (speed > 300 || (far && speed > -300)) Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: widget.canPop,
        onPopInvokedWithResult: widget.onPopInvokedWithResult,
        child: defaultTargetPlatform == TargetPlatform.iOS
            ? _withEdge(context)
            : widget.child,
      );

  Widget _withEdge(BuildContext context) =>
      Stack(fit: StackFit.passthrough, children: [
        widget.child,
        // 바닥 창은 아래로 끌어 닫으니 화면일 때만.
        if (!widget.canPop && ModalRoute.of(context) is PageRoute)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: _edge,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent, // 누르기는 아래로 보낸다.
              excludeFromSemantics: true,
              onHorizontalDragStart: (_) => _moved = 0,
              onHorizontalDragUpdate: (d) => _moved += d.primaryDelta ?? 0,
              onHorizontalDragEnd: _end,
            ),
          ),
      ]);
}
