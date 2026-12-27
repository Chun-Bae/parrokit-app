import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

/// 찾는 창의 틀: 위에 제목([head])과 검색 칸([field]), 아래에 찾은 것([results]).
///
/// 자판이 뜨면 그만큼 위로 줄어들어, 찾은 것이 자판 뒤에 깔리지 않는다.
/// 가로로 눕힌 폰은 자판이 뜨면 120dp쯤만 남아서, 위아래로 쌓으면 검색 칸 하나로
/// 다 차고 찾은 것이 안 보인다(손님 눈 목록 20 '며', 12-25). 그때는 검색 칸을
/// 왼쪽, 찾은 것을 오른쪽에 둔다. 자판이 아니라 화면 높이로 정한다 - 자판이
/// 오르내릴 때 칸이 새로 만들어지면 초점을 잃는다.
class SheetSearchLayout extends StatelessWidget {
  const SheetSearchLayout({
    super.key,
    this.head,
    required this.field,
    required this.results,
    this.footer,
    this.headGap = AppSpacing.md,
    this.fill = true,
  });

  final Widget? head;
  final Widget field;

  /// 스스로 구르는 목록이나 짧은 안내.
  final Widget results;

  /// 찾은 것 말고 고를 단추. 세로는 맨 아래, 가로는 검색 칸 밑에 둔다.
  final Widget? footer;

  /// 제목과 검색 칸 사이.
  final double headGap;

  /// 찾은 것이 적어도 창을 끝까지 채울지. 끄면 [results]의 높이만큼만 뜬다.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final top = [
      if (head case final head?) ...[head, SizedBox(height: headGap)],
      field,
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: isSideBySide(context)
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...top,
                        if (footer case final footer?) ...[
                          const SizedBox(height: AppSpacing.md),
                          footer,
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: results),
              ],
            )
          : Column(
              mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...top,
                const SizedBox(height: AppSpacing.md),
                fill ? Expanded(child: results) : Flexible(child: results),
                if (footer case final footer?) ...[
                  const SizedBox(height: AppSpacing.md),
                  footer,
                ],
              ],
            ),
    );
  }
}
