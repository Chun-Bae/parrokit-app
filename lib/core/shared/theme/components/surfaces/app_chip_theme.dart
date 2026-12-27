// lib/theme/components/app_chip_theme.dart
import 'package:flutter/material.dart';

ChipThemeData appChipTheme(ColorScheme cs, {required bool isDark}) {
  return ChipThemeData(
    backgroundColor: cs.surface,
    side: BorderSide(color: cs.outlineVariant, width: 1),

    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),

    // 선택 시 은은한 primary 채움
    selectedColor: cs.primary.withValues(alpha: isDark ? 0.20 : 0.12),
    secondarySelectedColor: cs.primary.withValues(alpha: isDark ? 0.20 : 0.12),
    // 고른 칩의 바탕은 옅은 주 색이다. 전에는 체크가 흰색(onPrimary)이라 그 위에서
    // 안 보였다(보관함 검색의 '전체', 12-25 에뮬레이터).
    checkmarkColor: cs.primary,
  );
}
