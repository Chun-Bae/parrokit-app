import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/sheet_scroll_body.dart';

/// 적는 칸이 있는 시트의 머리·가운데·바닥.
///
/// 보통은 머리와 바닥(저장 단추)을 붙박고 가운데만 구른다. 가로로 눕힌 폰에서
/// 자판이 올라오면 남는 높이가 200dp뿐이라, 붙박은 둘이 자리를 다 쓰고 **적는 칸이
/// 하나도 안 보였다**(손님 눈 목록 20 '져', 12-25). 그때는 셋이 함께 구른다.
///
/// 두 경우의 위젯 자리는 같게 둔다. [body]의 자리가 바뀌면 칸이 새로 만들어져
/// 초점을 잃고, 자판이 내려갔다 올라왔다를 되풀이한다. 그래서 가운데 둘에 키를
/// 준다 - 앞뒤 형제가 함께 바뀌면 키 없는 자식은 같은 자리여도 새로 만들어진다.
/// [header]와 [footer]는 자리가 옮겨지므로 상태를 갖지 않아야 한다.
class SheetFormLayout extends StatelessWidget {
  const SheetFormLayout({
    super.key,
    required this.header,
    required this.body,
    required this.footer,
  });

  final Widget header;
  final Widget body;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final pinned = !isTightForTyping(context);
    const nothing = SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        pinned ? header : nothing,
        Flexible(
          key: const ValueKey('sheet-form-scroll'),
          child: SheetScrollBody(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                pinned ? nothing : header,
                KeyedSubtree(
                    key: const ValueKey('sheet-form-body'), child: body),
                pinned ? nothing : footer,
              ],
            ),
          ),
        ),
        pinned ? footer : nothing,
      ],
    );
  }
}
