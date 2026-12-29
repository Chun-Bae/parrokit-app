// lib/core/theme/components/app_dialog_theme.dart
//
// Dialog 테마 - AlertDialog, SimpleDialog 등 스타일 통합

import 'package:flutter/material.dart';
import '../typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';

/// Dialog 테마
DialogThemeData appDialogTheme(ColorScheme cs, {required bool isDark}) {
  return DialogThemeData(
    // 다크에서는 화면 바탕(surfaceDark)과 같은 색이라 대화상자 가장자리가 보이지
    // 않았다(5차). 한 단계 밝은 면으로 띄운다. 라이트는 그대로.
    backgroundColor: isDark ? AppColors.surfaceContainerDark : cs.surface,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    // 넓은 화면에서 창이 화면 폭까지 늘어나지 않게 한다. 아이패드에서 두 줄짜리
    // 안내 창이 화면 끝에서 끝까지 벌어졌다(12-29 시뮬레이터). 560은 바닥 창
    // 대신 뜨는 가운데 카드(centeredSheetWidth)와 같은 폭이다.
    constraints: const BoxConstraints(minWidth: 280, maxWidth: 560),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    // 글꼴 이름을 적는다. AppTextScale에는 글꼴이 없어, 창의 제목과 본문이
    // 기기 기본 글꼴로 그려지고 단추만 앱 글꼴이었다(사용자 결정 2026-12-14).
    titleTextStyle: AppTextScale.titleLarge
        .copyWith(fontFamily: 'IBMPlexSansKR', color: cs.onSurface),
    contentTextStyle: AppTextScale.bodyMedium.copyWith(
        fontFamily: 'IBMPlexSansKR',
        color: cs.onSurface.withValues(alpha: 0.8),
        height: 1.5),
    actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
  );
}
