import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';

/// 밀어서 여는 동작 한 칸의 너비(5차).
///
/// 문장·단어 목록이 쓰던 값이다. 클립 목록만 300을 써서 세 칸을 열면 줄을
/// 거의 다 덮었고, 그 안에 삭제가 있었다. 칸 수에 이 값을 곱해 쓴다.
const double swipeActionSlotWidth = 84;

class SwipeActionTile extends StatefulWidget {
  const SwipeActionTile({
    super.key,
    required this.child,
    required this.actions,
    this.actionWidth = 160,
    this.onOpenChanged,
    this.minHeight = 64,
  });

  final Widget child;
  final List<Widget> actions;
  final double actionWidth;
  final double minHeight;
  final ValueChanged<bool>? onOpenChanged;

  @override
  SwipeActionTileState createState() => SwipeActionTileState();
}

class SwipeActionTileState extends State<SwipeActionTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 180));
  late final Animation<double> _offset =
      Tween<double>(begin: 0, end: -widget.actionWidth).animate(_ctrl);

  bool _open = false;

  /// 동작 칸이 열려 있는지. 열린 줄을 누르면 닫기만 하려고 밖에서 본다.
  bool get isOpen => _open;

  /// 자판 초점이 숨은 단추로 와서 연 것인지. 그렇게 연 줄만 초점이 떠날 때 닫는다
  /// (손으로 밀어 연 줄은 그대로 둔다).
  bool _openedByFocus = false;

  /// 뒤에 숨은 단추에 자판 초점(Tab)이 오면 줄을 열어 보이고, 떠나면 닫는다.
  ///
  /// 숨은 단추들도 Tab이 들르는 자리라, 전에는 줄마다 초점이 화면에서 사라졌고
  /// 그 상태로 Enter를 누르면 보이지 않는 '지우기'·'공유'가 눌렸다(손님 눈 목록
  /// 11 '스', 12-24 에뮬레이터).
  void _onActionsFocus(bool focused) {
    if (focused && !_open) {
      _snap(true);
      _openedByFocus = true;
    } else if (!focused && _open && _openedByFocus) {
      _snap(false);
    }
  }

  void _snap(bool open) {
    _openedByFocus = false;
    setState(() => _open = open);
    if (open) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
    widget.onOpenChanged?.call(open);
  }

  void close() => _snap(false);

  void open() => _snap(true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// 자판 초점이 온 단추에 흰 띠를 두른다.
  ///
  /// 단추들은 색을 가득 칠한 칸이라 초점이 와도 달라 보이는 것이 없었다 — Tab으로
  /// '편집·백업·지우기'를 지나가도 셋이 똑같아, 무엇이 눌릴지 모른 채 Enter를
  /// 누르게 됐다(손님 눈 목록 13 '디', 12-24 에뮬레이터). 단추는 `Expanded`로
  /// 넘어오므로 그 안쪽을 감싼다.
  ///
  /// 아이폰의 화면 읽기에는 단추라고 알린다. 전에는 '지우기'를 글로만 읽어 누를
  /// 수 있는 줄 몰랐다(손님 눈 목록 43 '처3', 12-27).
  Widget _withFocusRing(Widget action) {
    if (action is! Expanded) return action;
    return Expanded(
      flex: action.flex,
      child: KeyboardFocusRing(
        color: Colors.white,
        width: 3,
        borderRadius: BorderRadius.zero,
        child: Semantics(button: true, child: action.child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      // 전체 폭 차지
      width: double.infinity,
      child: ClipRect(
        // 바깥으로 밀린 영역 잘라내기
        child: Stack(
          children: [
            // 뒤: 액션 바. 닫혀 있으면 그리지 않는다. 줄 높이가 화소에 딱 맞지
            // 않으면 빨간 '지우기'가 줄 사이로 가늘게 비쳤다. 자판 초점과 화면
            // 읽기는 그대로 닿는다.
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _offset,
                builder: (_, child) => Opacity(
                  opacity: _offset.value == 0 ? 0 : 1,
                  alwaysIncludeSemantics: true,
                  child: child,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      width: widget.actionWidth,
                      height: double.infinity,
                      // 스스로는 초점을 받지 않고, 안쪽 단추가 받았는지만 듣는다.
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onFocusChange: _onActionsFocus,
                        child: Row(
                          // mainAxisAlignment: MainAxisAlignment.spaceEvenly, // ❌ 제거
                          // ← Expanded들이 가득 채움
                          children: [
                            for (final action in widget.actions)
                              _withFocusRing(action),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 앞: 드래그로 움직이는 본문 (배경색 반드시 칠하기!)
            AnimatedBuilder(
              animation: _offset,
              builder: (_, __) => Transform.translate(
                offset: Offset(_offset.value, 0),
                // ⬇️ 이제 히트영역(탭/드래그)도 같이 이동함
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragUpdate: (d) {
                    final next = (_offset.value + d.delta.dx)
                        .clamp(-widget.actionWidth, 0.0);
                    _ctrl.value = (next / -widget.actionWidth).clamp(0.0, 1.0);
                  },
                  onHorizontalDragEnd: (d) {
                    final vx = d.primaryVelocity ?? 0;
                    if (vx < -300) return _snap(true);
                    if (vx > 300) return _snap(false);
                    _snap(_ctrl.value >= 0.5);
                  },
                  onTap: () {
                    if (_open) _snap(false);
                  },
                  child: Container(
                    color: cs.surface, // 배경 깔아 비침 방지
                    constraints: BoxConstraints(minHeight: widget.minHeight),
                    child: Material(
                      color: Colors.transparent,
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
