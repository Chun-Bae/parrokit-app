import 'package:flutter/material.dart';

/// 안의 글을 길게 눌러 고르고 복사할 수 있게 한다.
///
/// 문장·단어 상세의 글은 길게 눌러도 아무 일이 없어, 문장만 번역기나 채팅에
/// 붙여 넣으려면 다시 쳐야 했다. 공유로 복사하면 뜻과 앱 이름까지 함께 간다
/// (손님 눈 목록 43 '퍼3', 12-27).
///
/// 글 하나마다 따로 감싼다. 문장과 뜻을 함께 감싸면 '전체 선택'이 둘을 줄바꿈 없이
/// 붙여 복사한다.
class CopyableArea extends StatefulWidget {
  const CopyableArea({super.key, required this.child});

  final Widget child;

  @override
  State<CopyableArea> createState() => _CopyableAreaState();
}

class _CopyableAreaState extends State<CopyableArea> {
  // 자판의 Tab으로 옮겨 다닐 때 보이지 않는 자리에 서지 않게 한다.
  final _focus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionArea(focusNode: _focus, child: widget.child);
}
