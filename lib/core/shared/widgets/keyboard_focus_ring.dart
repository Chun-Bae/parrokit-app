import 'package:flutter/material.dart';

/// 자판(Tab)으로 초점이 왔을 때만 둘레에 띠를 그린다.
///
/// 아래 탭과 홈의 재생 단추는 Tab으로 초점이 가고 Enter로 눌리는데, 초점이
/// 어디 있는지 화면에 아무 표시가 없었다(손님 눈 목록 10 '그', 12-24
/// 에뮬레이터). 손가락으로 쓸 때는 그리지 않는다 - 자판을 쓸 때만이다.
class KeyboardFocusRing extends StatefulWidget {
  const KeyboardFocusRing({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.color,
    this.width = 2,
    this.outset = 0,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// 띠의 색. 비우면 테마의 주 색이다. 주 색으로 칠한 것 위에서는 띠가 안
  /// 보이므로(고른 칩, 색 칠한 밀기 단추) 그런 곳은 따로 준다.
  final Color? color;

  /// 띠의 굵기.
  final double width;

  /// 띠를 안쪽 것의 가장자리에서 얼마나 바깥에 그릴지. 여백 없이 글자와 그림만
  /// 있는 작은 단추(댓글의 좋아요·답글 쓰기)는 0이면 띠가 글자 위에 겹친다
  /// (손님 눈 목록 16 '레', 12-24 에뮬레이터). 자리는 차지하지 않는다.
  final double outset;

  @override
  State<KeyboardFocusRing> createState() => _KeyboardFocusRingState();
}

class _KeyboardFocusRingState extends State<KeyboardFocusRing> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  void _onMode(FocusHighlightMode mode) {
    if (mounted && _focused) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final show = _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final decoration = show
        ? BoxDecoration(
            borderRadius: widget.borderRadius,
            border: Border.all(
                color: widget.color ?? Theme.of(context).colorScheme.primary,
                width: widget.width),
          )
        : const BoxDecoration();
    return Focus(
      // 스스로는 초점을 받지 않고, 안쪽 것이 받았는지만 듣는다.
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) {
        if (value != _focused) setState(() => _focused = value);
      },
      // 띠가 있든 없든 같은 자리에 같은 위젯을 둔다. 열쇠나 모양을 바꾸면 안쪽
      // 단추가 새로 만들어져 방금 받은 초점을 잃는다(처음에 그렇게 썼다가
      // Tab이 단추에 닿지 못했다).
      child: widget.outset == 0
          ? DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: decoration,
              child: widget.child,
            )
          : Stack(
              clipBehavior: Clip.none,
              fit: StackFit.passthrough,
              children: [
                widget.child,
                Positioned(
                  left: -widget.outset,
                  top: -widget.outset,
                  right: -widget.outset,
                  bottom: -widget.outset,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: decoration,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
