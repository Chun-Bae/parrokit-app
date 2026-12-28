import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/currency_icon.dart';

class ContentStudioAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const ContentStudioAppBar({
    super.key,
    required this.title,
    this.coins,
    this.action,
    required this.onBack,
    this.backgroundColor,
    this.onToggleExpand,
    this.isExpanded = false,
  });

  final String title;

  /// 가진 패롯. 주지 않으면 안 보인다.
  final int? coins;

  /// 오른쪽 끝에 둘 단추.
  final Widget? action;
  final VoidCallback onBack;
  final Color? backgroundColor;
  final VoidCallback? onToggleExpand;
  final bool isExpanded;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = backgroundColor ?? theme.colorScheme.surface;
    final fg = theme.colorScheme.onSurface;

    return AppBar(
      // 자리가 모자라면 자르지 않고 줄인다. 너비 320dp에 큰 글씨면 뒤로 단추와
      // 패롯 칸 사이가 좁아 '음성 만…'으로 잘렸다(손님 눈 목록 14 '지', 12-24
      // 에뮬레이터).
      title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
      backgroundColor: bg,
      foregroundColor: fg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        tooltip: '뒤로',
        icon: const Icon(Icons.arrow_back_ios_new_rounded),
        onPressed: onBack,
      ),
      actions: [
        if (coins != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 10),
                // 남은 패롯. 예전엔 🦜 이모지라 앱의 패롯 그림과 달랐다.
                const CurrencyIcon(Currency.parrot, size: 22),
                const SizedBox(width: 5),
                Text(
                  '$coins',
                  style: theme.textTheme.bodyMedium,
                ),
                if (onToggleExpand != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    icon: Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: theme.colorScheme.onSurface,
                    ),
                    tooltip: isExpanded ? '옵션 닫기' : '옵션 열기',
                    onPressed: onToggleExpand,
                  ),
                ] else ...[
                  const SizedBox(width: 10),
                ],
              ],
            ),
          ),
        if (action case final action?)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: action,
          ),
      ],
    );
  }
}
