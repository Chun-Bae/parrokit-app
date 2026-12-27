// lib/theme/components/app_buttons_theme.dart
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_colors.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

/// 글로 된 단추(테두리 단추·글자 단추)의 파랑. 어두운 화면에서는 밝은 파랑을
/// 쓴다 - 앱 파랑(#0064FF)은 어두운 바탕 위의 글로는 3.9라 읽기 편한
/// 기준(4.5)에 못 미쳤다(사용자 결정 2026-12-14). 바탕을 칠하는 단추는 흰 글이
/// 올라가니 그대로 앱 파랑을 쓴다(밝은 파랑에 흰 글은 3.3이다).
Color _textAccent(ColorScheme cs, {required bool isDark}) =>
    isDark ? AppColors.primaryDark : cs.primary;

ButtonStyle _baseButton(ColorScheme cs, {required bool isDark}) {
  return ButtonStyle(
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
    ),
    elevation: const WidgetStatePropertyAll(0),
  );
}

ElevatedButtonThemeData appElevatedButtonTheme(ColorScheme cs,
    {required bool isDark}) {
  return ElevatedButtonThemeData(
    style: _baseButton(cs, isDark: isDark).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.12); // disabled container
        }
        if (states.contains(WidgetState.pressed)) {
          return cs.primary.withValues(alpha: 0.85);
        }
        if (states.contains(WidgetState.hovered)) {
          return cs.primary.withValues(alpha: 0.92);
        }
        return cs.primary;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38); // disabled content
        }
        return cs.onPrimary;
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return cs.onPrimary.withValues(alpha: 0.16);
        }
        if (states.contains(WidgetState.hovered)) {
          return cs.onPrimary.withValues(alpha: 0.10);
        }
        return null;
      }),
    ),
  );
}

OutlinedButtonThemeData appOutlinedButtonTheme(ColorScheme cs,
    {required bool isDark}) {
  final accent = _textAccent(cs, isDark: isDark);
  return OutlinedButtonThemeData(
    style: _baseButton(cs, isDark: isDark).copyWith(
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38);
        }
        return accent;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: cs.outlineVariant.withValues(alpha: 0.3));
        }
        if (states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.hovered)) {
          return BorderSide(color: accent.withValues(alpha: 0.75));
        }
        return BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6));
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return accent.withValues(alpha: 0.08);
        }
        if (states.contains(WidgetState.hovered)) {
          return accent.withValues(alpha: 0.04);
        }
        return null;
      }),
    ),
  );
}

TextButtonThemeData appTextButtonTheme(ColorScheme cs, {required bool isDark}) {
  final accent = _textAccent(cs, isDark: isDark);
  return TextButtonThemeData(
    style: _baseButton(cs, isDark: isDark).copyWith(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          // onSurface다. 전에는 surface였는데, 그건 버튼이 놓인 배경과 같은
          // 색이라 비활성 TextButton의 글자가 배경에 묻혀 아예 보이지 않았다.
          // 버튼이 사라진 것처럼 보이고, 자리만 남는다. 같은 파일의 나머지
          // 세 버튼 테마는 모두 onSurface를 쓰고 있다.
          return cs.onSurface.withValues(alpha: 0.38);
        }
        if (states.contains(WidgetState.pressed)) {
          return accent.withValues(alpha: 0.90);
        }
        return accent;
      }),
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return accent.withValues(alpha: 0.10);
        }
        if (states.contains(WidgetState.hovered)) {
          return accent.withValues(alpha: 0.05);
        }
        return null;
      }),
    ),
  );
}

ToggleButtonsThemeData appToggleButtonsTheme(ColorScheme cs,
    {required bool isDark}) {
  return ToggleButtonsThemeData(
    borderRadius: BorderRadius.circular(AppRadius.full),
    borderWidth: 1,
    borderColor: cs.outlineVariant.withValues(alpha: 0.6),
    selectedBorderColor: cs.primary,
    color: cs.onSurface.withValues(alpha: 0.74), // 기본 텍스트/아이콘
    selectedColor: cs.primary, // 선택 시 파란색 텍스트/아이콘
    fillColor: cs.primary.withValues(alpha: 0.08), // 아주 옅은 파란 배경
  );
}

FilledButtonThemeData appFilledButtonTheme(ColorScheme cs,
    {required bool isDark}) {
  return FilledButtonThemeData(
    style: _baseButton(cs, isDark: isDark).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.primary.withValues(alpha: 0.06); // 약한 disabled 배경
        }
        if (states.contains(WidgetState.pressed)) {
          return cs.primary.withValues(alpha: 0.14);
        }
        if (states.contains(WidgetState.hovered)) {
          return cs.primary.withValues(alpha: 0.10);
        }
        return cs.primary;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return cs.onSurface.withValues(alpha: 0.38);
        }
        return cs.onPrimary;
      }),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) {
          return cs.primary.withValues(alpha: 0.10);
        }
        if (states.contains(WidgetState.hovered)) {
          return cs.primary.withValues(alpha: 0.06);
        }
        return null;
      }),
      // 자판(Tab)으로 초점이 왔을 때 테두리를 두른다. 색을 가득 채운 단추는 초점
      // 덮개가 거의 안 보여, 홈의 '학습하기'·'오늘 복습'에 Tab이 서도 아무 표시가
      // 없었다(손님 눈 목록 15 '피', 12-24 에뮬레이터). 손가락으로 쓸 때는 두르지
      // 않는다.
      side: WidgetStateProperty.resolveWith(
          (states) => filledButtonFocusSide(cs, states)),
    ),
  );
}

/// 채운 단추가 자판 초점을 받았을 때의 테두리. 아니면 없다.
BorderSide? filledButtonFocusSide(ColorScheme cs, Set<WidgetState> states) {
  if (!states.contains(WidgetState.focused)) return null;
  if (FocusManager.instance.highlightMode != FocusHighlightMode.traditional) {
    return null;
  }
  return BorderSide(color: cs.onSurface, width: 2);
}
