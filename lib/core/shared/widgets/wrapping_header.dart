import 'package:flutter/material.dart';

/// 제목과 그 오른쪽 것들(칩·단추)을 한 줄에 놓되, 다 안 들어가면 오른쪽 것들을
/// 아랫줄로 내리는 머리줄.
///
/// 전에는 `Row`였다. 화면 크기와 글씨를 모두 가장 크게 한 폰(너비 320dp, 글씨
/// 1.3배)에서 제목이 '학습 / 캘린 / 더'처럼 글자마다 꺾이거나, 오른쪽 단추가
/// 화면 밖으로 밀려나 누를 수 없었다(손님 눈 목록 10 '푸', 12-24 에뮬레이터).
/// 넓을 때 모양은 그대로다 - 제목은 왼쪽 끝, 나머지는 오른쪽 끝.
class WrappingHeader extends StatelessWidget {
  const WrappingHeader({
    super.key,
    required this.leading,
    required this.trailing,
    this.spacing = 8,
    this.runSpacing = 8,
  });

  /// 왼쪽 것들(제목과 그 옆의 수). 한 덩이로 움직인다.
  final List<Widget> leading;

  /// 오른쪽 것들. 한 덩이로 움직이고, 자리가 모자라면 아랫줄로 간다.
  final List<Widget> trailing;

  /// 한 줄에 있을 때 두 덩이 사이에 두는 가장 좁은 틈.
  final double spacing;

  /// 아랫줄로 내려갔을 때 줄 사이.
  final double runSpacing;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing,
          runSpacing: runSpacing,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: leading),
            Row(mainAxisSize: MainAxisSize.min, children: trailing),
          ],
        ),
      );
}
