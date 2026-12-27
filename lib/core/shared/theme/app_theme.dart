// lib/theme/app_theme.dart
import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_tokens.dart';
import 'han_shape.dart';

// Navigation
import 'components/navigation/app_appbar_theme.dart';
import 'components/navigation/app_tabbar_theme.dart';
import 'components/navigation/app_navigation_bar_theme.dart';

// Typography & Icons
import 'components/typography/app_texts_theme.dart';
import 'components/typography/app_icon_theme.dart';

// Buttons
import 'components/buttons/app_buttons_theme.dart';
import 'components/buttons/app_fab_theme.dart';

// Inputs
import 'components/inputs/app_input_theme.dart';
import 'components/inputs/app_switch_theme.dart';
import 'components/inputs/app_checkbox_theme.dart';
import 'components/inputs/app_slider_theme.dart';

// Surfaces & Containers
import 'components/surfaces/app_card_theme.dart';
import 'components/surfaces/app_chip_theme.dart';
import 'components/surfaces/app_dropdown_theme.dart';
import 'components/surfaces/app_popup_menu_theme.dart';
import 'components/surfaces/app_list_tile_theme.dart';
import 'components/surfaces/app_segmented_button_theme.dart';

// Feedback
import 'components/feedback/app_dialog_theme.dart';
import 'components/feedback/app_bottom_sheet_theme.dart';
import 'components/feedback/app_snackbar_theme.dart';
import 'components/feedback/app_progress_theme.dart';
import 'package:parrokit/features/collection/shared/collection_tokens.dart';

class AppTheme {
  // 직접 그리는 아래 탭 막대(iOS 26의 유리 막대를 못 쓰는 아이폰과 안드로이드,
  // 태블릿). 사용자 요청 2026-12-28: "글래스모픽 아닌 버전의 네비게이터 디자인좀
  // 이쁘고 심플하게". 전에는 뒤가 비치는 흐린 캡슐에, 고른 칸 전체를 덮는 큰 파란
  // 덩이였다. 이제 불투명한 흰 캡슐에 옅은 그림자, 고른 칸은 그림 뒤의 작은 알약과
  // 채운 그림·굵은 글씨다.
  static const bottomNavHeight = 56.0;
  static const bottomNavMargin = EdgeInsets.fromLTRB(16, 0, 16, 8);
  static const bottomNavPadding =
      EdgeInsets.symmetric(horizontal: 8, vertical: 4);
  static const bottomNavRadius = 32.0;
  static const bottomNavBorderOpacity = 0.5;
  static const bottomNavSelectionOpacity = 0.12;
  static const bottomNavAnimation = Duration(milliseconds: 180);
  static const bottomNavIconSize = 24.0;
  static const bottomNavLabelGap = 2.0;

  /// 고른 칸의 그림 뒤에 깔리는 알약.
  static const bottomNavPillSize = Size(52, 30);

  static ThemeData light = _buildTheme(Brightness.light);
  static ThemeData dark = _buildTheme(Brightness.dark);

  static final _learning = <(Brightness, String), ThemeData>{};

  /// 한자를 배우는 언어([languageCode])의 모양으로 그리는 테마([hanShapeStyle]).
  /// 앱이 다시 그려질 때마다 새로 만들지 않게 만들어 둔 것을 돌려준다.
  static ThemeData learning(Brightness brightness, String languageCode) =>
      _learning[(brightness, languageCode)] ??= themeWithHanShape(
          brightness == Brightness.dark ? dark : light, languageCode);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final cs = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.primarySoft,
      surface: isDark ? AppColors.surfaceDark : AppColors.surface,
      onSurface: isDark ? AppColors.textPrimaryDark : AppColors.textPrimary,
      surfaceTint: Colors.transparent,
      surfaceContainerHighest:
          isDark ? AppColors.surfaceContainerDark : AppColors.surfaceContainer,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: "IBMPlexSansKR",
      colorScheme: cs,
      scaffoldBackgroundColor: cs.surface,

      // ─────────────────────────────────────────────────────────────────
      // Navigation
      // ─────────────────────────────────────────────────────────────────
      appBarTheme: appAppBarTheme(cs, isDark: isDark),
      tabBarTheme: appTabBarTheme(cs, isDark: isDark),
      bottomNavigationBarTheme: appBottomNavigationBar(cs, isDark: isDark),
      navigationBarTheme: appNavigationBar(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Typography & Icons
      // ─────────────────────────────────────────────────────────────────
      textTheme: appTextTheme(cs, isDark: isDark),
      textSelectionTheme: appTextSelectionTheme(cs, isDark: isDark),
      iconTheme: appIconTheme(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Buttons
      // ─────────────────────────────────────────────────────────────────
      elevatedButtonTheme: appElevatedButtonTheme(cs, isDark: isDark),
      outlinedButtonTheme: appOutlinedButtonTheme(cs, isDark: isDark),
      textButtonTheme: appTextButtonTheme(cs, isDark: isDark),
      toggleButtonsTheme: appToggleButtonsTheme(cs, isDark: isDark),
      filledButtonTheme: appFilledButtonTheme(cs, isDark: isDark),
      floatingActionButtonTheme: appFabTheme(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Inputs
      // ─────────────────────────────────────────────────────────────────
      inputDecorationTheme: appInputDecorationTheme(cs, isDark: isDark),
      switchTheme: appSwitchTheme(cs, isDark: isDark),
      checkboxTheme: appCheckboxTheme(cs, isDark: isDark),
      sliderTheme: appSliderTheme(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Surfaces & Containers
      // ─────────────────────────────────────────────────────────────────
      cardTheme: appCardTheme(cs, isDark: isDark),
      chipTheme: appChipTheme(cs, isDark: isDark),
      dropdownMenuTheme: appDropdownMenuTheme(cs, isDark: isDark),
      popupMenuTheme: appPopupMenuTheme(cs, isDark: isDark),
      listTileTheme: appListTileTheme(cs, isDark: isDark),
      segmentedButtonTheme: appSegmentedButtonTheme(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Feedback
      // ─────────────────────────────────────────────────────────────────
      dialogTheme: appDialogTheme(cs, isDark: isDark),
      bottomSheetTheme: appBottomSheetTheme(cs, isDark: isDark),
      snackBarTheme: appSnackBarTheme(cs, isDark: isDark),
      progressIndicatorTheme: appProgressIndicatorTheme(cs, isDark: isDark),

      // ─────────────────────────────────────────────────────────────────
      // Design Tokens
      // ─────────────────────────────────────────────────────────────────
      // 화면에서는 AppTokens.of(context) / HomeTokens.of(context) 로 꺼내 쓴다.
      extensions: <ThemeExtension<dynamic>>[
        isDark ? AppTokens.dark : AppTokens.light,
        isDark ? HomeTokens.dark : HomeTokens.light,
        isDark ? CollectionTokens.dark : CollectionTokens.light,
      ],

      // ─────────────────────────────────────────────────────────────────
      // Misc
      // ─────────────────────────────────────────────────────────────────
      dividerColor: isDark ? AppColors.dividerDark : AppColors.divider,
    );
  }
}
