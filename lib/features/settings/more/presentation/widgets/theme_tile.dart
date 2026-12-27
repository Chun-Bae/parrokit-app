import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'leading_icon.dart';

/// 설정의 테마 고르기 줄.
///
/// 셋 중 하나를 고르는 것이라 앱 전역 세그먼트 컨트롤([AppSegmentedTabs])을 쓴다.
class ThemeTile extends StatelessWidget {
  const ThemeTile({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  static const _modes = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];
  static const _labels = ['시스템', '라이트', '다크'];

  /// 세 칸이 안 좁아 보이도록 오른쪽에 떼어 두는 너비.
  static const double _controlWidth = 240;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const LeadingIcon(icon: Icons.dark_mode_outlined),
        // 아이콘과 글자 사이는 같은 칸의 다른 줄과 같게 둔다(5차).
        const SizedBox(width: AppSpacing.md),
        Text(
          '테마',
          style: context.texts.bodyLarge.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: AppSpacing.md),
        // 글자 크기 줄과 같이 고르개가 남은 자리를 받는다. 전에는 고르개가 늘
        // 240을 차지해, 폭 360 폰에서 글자를 키우면 '테마'가 두 줄로 쪼개졌다
        // (안드로이드 점검 193번).
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _controlWidth),
              child: AppSegmentedTabs(
                semanticLabel: '테마',
                selectedIndex: _modes.indexOf(value),
                onChanged: (index) => onChanged(_modes[index]),
                segments: [
                  for (final label in _labels) AppSegment(label: label),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
