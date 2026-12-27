// lib/core/theme/components/app_snackbar_theme.dart
//
// SnackBar 테마 - 토스트/스낵바 메시지 스타일 통합

import 'package:flutter/material.dart';
import '../../app_colors.dart';
import '../typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// SnackBar 테마
SnackBarThemeData appSnackBarTheme(ColorScheme cs, {required bool isDark}) {
  return SnackBarThemeData(
    backgroundColor:
        isDark ? AppColors.snackbarSurfaceDark : AppColors.snackbarSurface,
    contentTextStyle: AppTextScale.bodyMedium
        .copyWith(fontFamily: 'IBMPlexSansKR', color: Colors.white),
    // 알림 바탕은 밝은 화면에서도 어둡다. 앱 파랑으로 적으면 2.6이라 안 읽힌다.
    actionTextColor: AppColors.primaryDark,
    actionBackgroundColor: Colors.transparent,
    closeIconColor: Colors.white70,
    elevation: 0,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    showCloseIcon: false,
    dismissDirection: DismissDirection.horizontal,
  );
}
