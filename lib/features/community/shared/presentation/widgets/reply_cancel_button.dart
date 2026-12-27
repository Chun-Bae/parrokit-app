import 'package:flutter/material.dart';

/// 답글 쓰기를 그만두는 X. 게시판·질문·투표의 댓글 칸 위 줄에 똑같이 놓인다.
///
/// 전에는 그림만 있고 이름이 없어, 화면 읽기로는 무엇을 하는 단추인지 알 수
/// 없었다. 누를 자리도 그림 크기(16~18)뿐이었다(손님 눈 목록 31 '므2', 12-26).
class ReplyCancelButton extends StatelessWidget {
  const ReplyCancelButton(
      {super.key, required this.onTap, this.color, this.height = 32});

  final VoidCallback onTap;
  final Color? color;

  /// 줄 높이가 전과 같게, 부르는 쪽이 위아래 여백을 이만큼 줄여 놓는다.
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        button: true,
        label: '답글 그만 쓰기',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: height,
            child: Icon(Icons.close, size: 18, color: color),
          ),
        ),
      );
}
