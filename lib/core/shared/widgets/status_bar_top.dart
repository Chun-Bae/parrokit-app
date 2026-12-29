// 아이폰에서 화면 맨 위(시계)를 누르면 보던 목록이 맨 위로 간다.
//
// 아이폰 앱은 다 그런데 이 앱은 안 그랬다. `Scaffold`가 하는 것은 손잡이를 따로 둔
// 목록(홈·더보기·커뮤니티)을 못 찾고, 접히는 머리줄이 있는 보관함에서는 머리줄만
// 조금 움직이고 말았다(12-29 시뮬레이터).
//
// 화면마다 넣지 않고 앱 맨 위에 하나만 둔다. 누르는 순간 화면 가운데에 보이는 목록을
// 찾으므로 창이 떠 있으면 창의 목록이 간다.

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 테스트에서 바꿔 끼우는 시계.
@visibleForTesting
DateTime Function() statusBarClock = DateTime.now;

/// 기기는 '맨 위로'를 화면 왼쪽 위 모서리(0,0)를 **누른 척해서** 알려 준다. 손가락이
/// 딱 그 점을 누르는 일은 없다(모서리가 둥글다).
///
/// 이 가짜 눌림은 여기서 다 받고 아래로 보내지 않는다. 아이패드(26.1부터)는 시계
/// 자리가 64까지 넓어져, 머리줄 단추의 위쪽을 눌러도 가짜 눌림이 따라온다. 그것이
/// 방금 뜬 창의 바깥에 떨어져 창이 바로 닫혔다 - 보관함 '+'를 눌러도 아무 일이
/// 없는 것처럼 보였다(12-29 시뮬레이터, Flutter 이슈 177992, Flutter 3.41에서
/// 고쳐짐). 아이폰에서도 시계를 누르면 떠 있던 창이 닫혔다.
class StatusBarTop extends StatefulWidget {
  const StatusBarTop({super.key, required this.child});

  final Widget child;

  @override
  State<StatusBarTop> createState() => _StatusBarTopState();
}

class _StatusBarTopState extends State<StatusBarTop> {
  /// 화면 속을 진짜로 만진 마지막 때.
  DateTime? _touched;

  static const _echo = Duration(milliseconds: 500);

  void _onTouch(PointerEvent event) {
    if (event.position == Offset.zero ||
        event.position.dy < MediaQuery.viewPaddingOf(context).top) {
      return;
    }
    _touched = statusBarClock();
  }

  void _toTopIfAsked() {
    final touched = _touched;
    // 방금 만진 것에 따라온 신호다. 그 단추가 할 일은 이미 했다.
    if (touched != null && statusBarClock().difference(touched) < _echo) return;
    _listInView(context)?.animateTo(0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.viewPaddingOf(context).top;
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return Listener(
      onPointerDown: ios ? _onTouch : null,
      onPointerUp: ios ? _onTouch : null,
      child: Stack(children: [
        Positioned.fill(child: widget.child),
        if (ios)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: height > 0 ? height : 1,
            child: _OnlyWhen(
              (position) =>
                  position == Offset.zero || _listInView(context) != null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true, // 화면 읽기는 시계에 제 손짓이 있다.
                onTap: _toTopIfAsked,
              ),
            ),
          ),
      ]),
    );
  }
}

/// 화면 가운데에 보이는, 내려가 있는 세로 목록. 없으면 null.
ScrollPosition? _listInView(BuildContext context) {
  final view = View.of(context);
  final screen = view.physicalSize / view.devicePixelRatio;
  for (final height in const [0.5, 0.3, 0.7]) {
    final hit = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
        hit, Offset(screen.width / 2, screen.height * height), view.viewId);
    final touched = {for (final entry in hit.path) entry.target};
    ScrollPosition? found;
    void look(Element element) {
      if (found != null) return;
      if (element is StatefulElement) {
        final state = element.state;
        if (state is ScrollableState &&
            state.position.axis == Axis.vertical &&
            touched.contains(element.renderObject)) {
          found = _toTop(state);
        }
      }
      element.visitChildElements(look);
    }

    context.visitChildElements(look);
    if (found != null) return found;
  }
  return null;
}

/// [list]를 맨 위로 올리는 손잡이. 이미 맨 위면 null.
ScrollPosition? _toTop(ScrollableState list) {
  final position = list.position;
  // 한 장씩 넘기는 것(쇼츠)과 시각을 고르는 바퀴는 목록이 아니다. 보던 영상이
  // 첫 영상으로, 고른 시각이 0시로 돌아가면 안 된다.
  if (position is PageMetrics || position is FixedExtentMetrics) return null;
  if (!position.hasPixels || position.pixels <= position.minScrollExtent) {
    return null;
  }
  // 접히는 머리줄 아래의 목록은 머리줄의 손잡이로 올려야 머리줄까지 다 펴진다.
  final header = list.context
      .findAncestorStateOfType<NestedScrollViewState>()
      ?.outerController;
  return header != null && header.hasClients ? header.position : position;
}

/// [when]일 때만 손을 받는다. 올릴 목록이 없으면 그 아래 것이 그대로 눌린다.
class _OnlyWhen extends SingleChildRenderObjectWidget {
  const _OnlyWhen(this.when, {required super.child});

  final bool Function(Offset position) when;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWhen(when);

  @override
  void updateRenderObject(BuildContext context, _RenderWhen renderObject) =>
      renderObject.when = when;
}

class _RenderWhen extends RenderProxyBox {
  _RenderWhen(this.when);

  bool Function(Offset position) when;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) &&
      when(position) &&
      super.hitTest(result, position: position);
}
