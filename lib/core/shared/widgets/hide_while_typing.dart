import 'package:flutter/widgets.dart';

/// 자판이 올라온 동안 [child]를 숨긴다. 상태는 그대로 둔다.
///
/// 화면 아래에 떠 있는 것은 자판을 따라 올라와 적는 칸을 덮는다. 제작 화면의
/// 탭 바꾸개와 챗봇 단추가 자막 칸을 덮어 무엇을 치는지 안 보였다(손님 눈 목록
/// 34 '디2', 12-26 에뮬레이터).
///
/// Scaffold 안에서는 `MediaQuery`의 자판 높이가 늘 0이라 화면에 직접 묻는다.
class HideWhileTyping extends StatefulWidget {
  const HideWhileTyping({super.key, required this.child});

  final Widget child;

  @override
  State<HideWhileTyping> createState() => _HideWhileTypingState();
}

class _HideWhileTypingState extends State<HideWhileTyping>
    with WidgetsBindingObserver {
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _typing = View.of(context).viewInsets.bottom > 0;
  }

  @override
  void didChangeMetrics() {
    final typing = View.of(context).viewInsets.bottom > 0;
    if (typing != _typing) setState(() => _typing = typing);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Visibility(visible: !_typing, maintainState: true, child: widget.child);
}
