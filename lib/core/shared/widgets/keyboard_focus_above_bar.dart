import 'package:flutter/material.dart';

/// 자판(Tab)으로 옮긴 초점이 아래 막대 뒤에 가리면, 가린 만큼 목록을 올린다.
///
/// 탭 화면의 목록은 떠 있는 아래 막대 밑으로 지나간다. Tab으로 초점을 내리면
/// Flutter는 그 줄을 목록 끝에 맞춰 보여 주는데, 그 끝이 막대 뒤라서 초점 받은
/// 줄이 막대에 가렸다 — 어느 줄에 있는지, 그 줄의 밀기 단추가 무엇인지 안 보인
/// 채 Enter를 누르게 됐다(손님 눈 목록 13 '디', 12-24 에뮬레이터, 보관함 클립
/// 탭의 셋째 줄). 손가락으로 쓸 때는 아무 일도 하지 않는다.
///
/// `Scaffold(extendBody: true)`의 본문 안에 둔다. 그 자리의
/// `MediaQuery.padding.bottom`이 아래 막대의 높이다.
class KeyboardFocusAboveBar extends StatefulWidget {
  const KeyboardFocusAboveBar({
    super.key,
    required this.child,
    this.clearance = 8,
  });

  final Widget child;

  /// 막대 위로 얼마나 띄울지. 막대 바로 위에 떠 있는 단추가 있는 화면은 그 높이를
  /// 넘겨야 초점 받은 줄이 단추에 가리지 않는다.
  final double clearance;

  @override
  State<KeyboardFocusAboveBar> createState() => _KeyboardFocusAboveBarState();
}

/// 탭 화면에서 막대 위로 띄울 높이. 막대 바로 위에 떠 있는 단추들보다 조금 높다.
const double keyboardFocusFloatingClearance = 104;

/// 초점 받은 것의 아래 끝이 막대 위 끝보다 얼마나 내려가 있는지. 안 가렸으면 0.
///
/// [focusBottom]·[viewBottom]은 화면 좌표, [bar]는 아래 막대의 높이다. 아래 끝이
/// 막대에서 [gap]만큼 위에 오도록 올린다 — 그보다 위에 있으면 그대로 둔다.
double keyboardFocusLift({
  required double focusBottom,
  required double viewBottom,
  required double bar,
  double gap = 8,
}) {
  if (bar <= 0) return 0;
  final over = focusBottom - (viewBottom - bar - gap);
  return over <= 0 ? 0 : over;
}

class _KeyboardFocusAboveBarState extends State<KeyboardFocusAboveBar> {
  /// 다음 프레임에 잴 일이 이미 걸려 있는지.
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onFocusChanged() {
    if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
      return;
    }
    // 초점이 옮겨 가면 목록이 먼저 그 줄을 끝에 맞춰 보여 준다. 그 자리가 잡힌
    // 다음 프레임에 잰다.
    //
    // 한 프레임에 한 번만 잰다. 초점 알림은 한 번 옮길 때도 여러 번 오는데,
    // 올린 뒤 자리를 다시 잡기 전에 또 재면 같은 만큼을 한 번 더 올린다
    // (에뮬레이터에서 두 배가 올라갔다, 12-24).
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      _lift();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _lift() {
    if (!mounted) return;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted) return;
    // 이 본문 안의 것만 본다. 시트·대화 상자는 막대 위에 뜬다.
    if (focused.findAncestorStateOfType<_KeyboardFocusAboveBarState>() !=
        this) {
      return;
    }
    final target = focused.findRenderObject();
    final view = context.findRenderObject();
    if (target is! RenderBox || !target.attached || !target.hasSize) return;
    if (view is! RenderBox || !view.attached || !view.hasSize) return;

    var left = keyboardFocusLift(
      focusBottom: target.localToGlobal(Offset(0, target.size.height)).dy,
      viewBottom: view.localToGlobal(Offset(0, view.size.height)).dy,
      bar: MediaQuery.paddingOf(context).bottom,
      gap: widget.clearance,
    );
    // 바깥 세로 목록부터 올리고, 끝까지 가서 모자라면 안쪽 목록을 올린다.
    // 머리줄이 접히는 화면(보관함·커뮤니티)은 안쪽 목록을 먼저 움직이면 머리줄이
    // 통째로 접힌 뒤에야 움직여서, 가린 것보다 훨씬 많이 올라갔다(에뮬레이터에서
    // 35dp면 될 것이 172dp, 12-24).
    final scrollables = <ScrollableState>[];
    for (var s = Scrollable.maybeOf(focused, axis: Axis.vertical);
        s != null;
        s = Scrollable.maybeOf(s.context, axis: Axis.vertical)) {
      scrollables.add(s);
    }
    for (final scrollable in scrollables.reversed) {
      if (left <= 0.5) break;
      final position = scrollable.position;
      final down = scrollable.axisDirection == AxisDirection.down;
      final wanted = down ? position.pixels + left : position.pixels - left;
      final to =
          wanted.clamp(position.minScrollExtent, position.maxScrollExtent);
      final moved = (to - position.pixels).abs();
      if (moved > 0.5) {
        position.jumpTo(to);
        left -= moved;
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
