// 접히는 머리줄 아래에 탭이 여럿일 때, 보이는 탭의 목록만 움직이게 한다.
//
// `NestedScrollView`는 본문의 목록을 모두 한 손잡이에 묶는다. 탭을 살려 두면
// (`TabKeepAlive`) 안 보이는 탭도 그 손잡이에 남아, 문장 탭을 내리면 단어 탭도 같이
// 내려갔다. 단어를 보다가 문장을 훑고 오면 보던 단어가 사라져 있었다(12-28).
//
// [TabPlace]를 주면 화면을 떠났다 와도 보던 자리로 돌아간다. 아래 탭은 화면을
// 새로 만들어서, 보관함을 한참 내려 보다가 홈에 갔다 오면 맨 위였다(12-28).

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' show TabController;
import 'package:flutter/widgets.dart';

/// 떠날 때 보던 자리. 앱이 켜져 있는 동안 들고 있으려고 화면 밖에 둔다.
class TabPlace {
  /// 목록과 머리줄이 내려간 만큼.
  double list = 0;
  double header = 0;

  /// 그때 보던 목록(언어나 칩). 다르면 다른 목록이라 자리를 쓰지 않는다.
  String view = '';

  void forget() => list = 0;
}

class TabScroll extends StatefulWidget {
  const TabScroll({
    super.key,
    required this.tabs,
    required this.index,
    required this.child,
    this.place,
    this.view,
    this.onReturned,
  });

  /// 이 목록이 [tabs]의 몇 번째 탭인지. 보이는지를 위젯 값으로 받지 않는다 -
  /// `TabBarView`는 넘어가는 동안(약 0.3초) 새 값을 안쪽에 넘기지 않는다.
  final TabController tabs;
  final int index;
  final Widget child;

  /// 비우면 떠날 때 자리를 잊는다.
  final TabPlace? place;

  /// 지금 보는 목록의 이름([TabPlace.view]).
  final String Function()? view;

  /// 보던 자리로 돌아온 뒤에 부른다.
  final VoidCallback? onReturned;

  @override
  State<TabScroll> createState() => _TabScrollState();
}

class _TabScrollState extends State<TabScroll> {
  _TabScrollController? _controller;
  NestedScrollViewState? _nested;

  /// 되돌아갈 자리를 기다리는 동안만 있다. 목록은 저장소에서 읽느라 늦게 찬다.
  Timer? _waiting;
  double _list = 0;
  double _header = 0;

  bool get _active => widget.tabs.index == widget.index;

  @override
  void initState() {
    super.initState();
    widget.tabs.addListener(_onTab);
    final place = widget.place;
    if (place == null || place.list <= 0 || place.view != _view) return;
    _list = place.list;
    _header = place.header;
    _waiting = Timer(const Duration(seconds: 3), _stopWaiting);
  }

  String get _view => widget.view?.call() ?? '';

  void _stopWaiting() {
    _waiting?.cancel();
    _waiting = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _nested = context.findAncestorStateOfType<NestedScrollViewState>();
    final shared = PrimaryScrollController.maybeOf(context);
    if (_controller?.shared == shared) return;
    _controller?.dispose();
    _controller = shared == null
        ? null
        : _TabScrollController(shared, active: _active, onLeave: _keep);
  }

  void _onTab() {
    _controller?.active = _active;
    if (_active && _waiting != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goBack());
    }
  }

  @override
  void dispose() {
    _stopWaiting();
    widget.tabs.removeListener(_onTab);
    _controller?.dispose();
    super.dispose();
  }

  void _keep(ScrollPosition position) {
    final place = widget.place;
    // 아직 되돌아가는 중에 떠나면 전에 적은 자리가 맞다.
    if (place == null || _waiting != null || !position.hasPixels) return;
    final header = _nested?.outerController;
    place
      ..list = position.pixels
      // 머리줄은 보이던 탭의 것이다. 뒤에 있던 탭은 다 편 채로 연다.
      ..header =
          _active && header != null && header.hasClients ? header.offset : 0
      ..view = _view;
  }

  /// 목록이 찬 만큼 내려간다. 그 자리까지 차면 머리줄도 그때처럼 두고 끝낸다.
  void _goBack() {
    final position = _controller?.positions.firstOrNull;
    if (_waiting == null ||
        !_active ||
        position == null ||
        !position.hasContentDimensions) {
      return;
    }
    if (_view != widget.place?.view) return _stopWaiting();
    final to = math.min(_list, position.maxScrollExtent);
    if (to > position.pixels) position.jumpTo(to);
    if (to < _list) return;
    _stopWaiting();
    final header = _nested?.outerController;
    if (header != null && header.hasClients) {
      // 목록을 내리면 머리줄은 다 접힌다. 목록은 두고 머리줄만 다시 편다.
      final open = _header - header.offset;
      if (open < 0) position.pointerScroll(open);
    }
    widget.onReturned?.call();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    return PrimaryScrollController(
      controller: controller,
      automaticallyInheritForPlatforms: TargetPlatform.values.toSet(),
      child: widget.place == null
          ? widget.child
          : Listener(
              // 손을 대면 그 사람이 가려는 데가 먼저다.
              onPointerDown: (_) => _stopWaiting(),
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (metrics) {
                  if (metrics.depth == 0) _goBack();
                  return false;
                },
                child: widget.child,
              ),
            ),
    );
  }
}

/// 머리줄과 묶인 손잡이([shared])에 [active]인 동안만 목록을 걸어 둔다. 목록의 자리는
/// 처음부터 [shared]가 만든 것이라, 다시 걸면 멈춘 자리에서 그대로 이어진다.
class _TabScrollController extends ScrollController {
  _TabScrollController(this.shared,
      {required bool active, required this.onLeave})
      : _active = active;

  final ScrollController shared;
  final void Function(ScrollPosition) onLeave;
  bool _active;

  set active(bool value) {
    if (value == _active) return;
    _active = value;
    for (final position in positions) {
      value ? shared.attach(position) : shared.detach(position);
    }
  }

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics,
          ScrollContext context, ScrollPosition? oldPosition) =>
      shared.createScrollPosition(physics, context, oldPosition);

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    if (_active) shared.attach(position);
  }

  @override
  void detach(ScrollPosition position) {
    onLeave(position);
    if (_active) shared.detach(position);
    super.detach(position);
  }
}
