// lib/core/theme/components/app_list_tile_theme.dart
//
// ListTile 테마 - 목록 항목 스타일 통합

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import '../typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// ListTile 테마
ListTileThemeData appListTileTheme(ColorScheme cs, {required bool isDark}) {
  return ListTileThemeData(
    tileColor: Colors.transparent,
    selectedTileColor: cs.primary.withValues(alpha: 0.08),
    iconColor: cs.onSurface.withValues(alpha: 0.74),
    textColor: cs.onSurface,
    selectedColor: isDark ? AppColors.primaryDark : cs.primary,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    minVerticalPadding: 8,
    horizontalTitleGap: 12,
    minLeadingWidth: 24,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    enableFeedback: true,
    dense: false,
    visualDensity: VisualDensity.compact,
    // 글꼴 이름을 꼭 적는다. 목록 줄은 여기 준 글자 모양으로 통째로 바꿔 그려서,
    // 빠뜨리면 목록 줄만 폰 기본 글꼴로 나온다(보관함 검색 결과 등, 손님 눈 목록 17
    // '베', 12-25 에뮬레이터).
    titleTextStyle: AppTextScale.titleMedium
        .copyWith(fontFamily: 'IBMPlexSansKR', color: cs.onSurface),
    subtitleTextStyle: AppTextScale.labelMedium.copyWith(
        fontFamily: 'IBMPlexSansKR',
        color: cs.onSurface.withValues(alpha: 0.6)),
    leadingAndTrailingTextStyle: AppTextScale.bodyMedium.copyWith(
        fontFamily: 'IBMPlexSansKR',
        color: cs.onSurface.withValues(alpha: 0.74)),
  );
}
