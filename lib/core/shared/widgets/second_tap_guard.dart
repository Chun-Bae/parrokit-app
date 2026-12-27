import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 화면이 바뀐 직후, 바꾼 손가락과 **같은 자리**를 또 누른 것은 버린다
/// (손님 눈 목록 24 '버2', 12-25).
///
/// 무엇이든 빠르게 두 번 누르는 사람이 있다. 첫 누름에 창이 뜨면 둘째 누름은 창 밖
/// 어두운 곳에 떨어져 창을 바로 닫았다 - '새 항목 추가'나 '단어 게임'을 두 번 누르면
/// 아무것도 안 열리는 것처럼 보였다. 복습에서는 '뜻 보기' 자리에 '알아요'가 들어서서,
/// 뜻을 보기도 전에 답이 적히고 다음 단어로 넘어갔다.
///
/// 다른 자리를 누르거나 [_window]가 지난 뒤에 누른 것은 그대로 듣는다. 화면이
/// 바뀌지 않은 때의 연달아 누르기(쇼츠 두 번 누르기, 게임)도 건드리지 않는다.
///
/// 창과 화면이 뜨고 닫히는 것은 [SecondTapObserver]가 알린다. 한 화면 안에서 단추
/// 자리가 바뀌는 곳은 [hold]를 직접 부른다.
class SecondTapGuard extends StatefulWidget {
  const SecondTapGuard({super.key, required this.child});

  final Widget child;

  /// 지금 자리가 바뀌었다. 방금 누른 자리를 잠깐 듣지 않는다.
  static void hold() => _SecondTapGuardState._active?._hold();

  @override
  State<SecondTapGuard> createState() => _SecondTapGuardState();
}

class _SecondTapGuardState extends State<SecondTapGuard> {
  static _SecondTapGuardState? _active;

  /// 두 번 누르기로 보는 사이. 창이 다 올라오는 시간(250ms)보다 조금 길다.
  static const _window = kDoubleTapTimeout;

  /// 같은 자리로 보는 거리. 손가락 하나 너비다.
  static const _near = 48.0;

  Offset? _lastDown;
  Offset? _held;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _active = this;
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (identical(_active, this)) _active = null;
    super.dispose();
  }

  void _hold() {
    if (_lastDown == null) return;
    _held = _lastDown;
    _timer?.cancel();
    _timer = Timer(_window, () => _held = null);
  }

  bool _swallows(Offset position) {
    final held = _held;
    return held != null && (position - held).distance <= _near;
  }

  @override
  Widget build(BuildContext context) => _GuardBox(
        swallows: _swallows,
        onDown: (position) => _lastDown = position,
        child: widget.child,
      );
}

class _GuardBox extends SingleChildRenderObjectWidget {
  const _GuardBox({
    required this.swallows,
    required this.onDown,
    required super.child,
  });

  final bool Function(Offset position) swallows;
  final ValueChanged<Offset> onDown;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGuard(swallows, onDown);

  @override
  void updateRenderObject(BuildContext context, _RenderGuard renderObject) {
    renderObject
      ..swallows = swallows
      ..onDown = onDown;
  }
}

class _RenderGuard extends RenderProxyBox {
  _RenderGuard(this.swallows, this.onDown);

  bool Function(Offset position) swallows;
  ValueChanged<Offset> onDown;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    // 아래로 내려보내지 않으면 창도 단추도 이 누름을 모른다.
    if (!swallows(position)) hitTestChildren(result, position: position);
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (event is PointerDownEvent) onDown(event.localPosition);
  }
}

/// 창과 화면이 뜨고 닫힐 때 [SecondTapGuard]에 알린다. 내비게이터마다 하나씩 둔다.
class SecondTapObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      SecondTapGuard.hold();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      SecondTapGuard.hold();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      SecondTapGuard.hold();
}
