import 'package:flutter/material.dart';

/// 한자를 배우는 언어의 모양으로 그리는 글자 스타일. 영어처럼 정할 것이 없으면 null.
///
/// 直·海·今 같은 한자는 글자 번호가 하나인데 모양은 나라마다 다르다. 앱 언어가
/// 한국어라, 일본어·중국어 문장도 한국 한자 모양으로 나왔다. 아이폰은 한 문장
/// 안에서도 글꼴이 섞여 글자 크기가 들쭉날쭉했다(손님 눈 목록 41 '하3', 12-27).
///
/// - 안드로이드는 [TextStyle.locale]만 보고 고른다.
/// - 아이폰은 locale을 보지 않아 글꼴 이름을 적는다. 이모지 글꼴이 먼저다 -
///   뒤에 두면 히라기노가 ☀️·☁️를 까만 그림으로 그린다.
///
/// 앱 글꼴 이름을 같이 적는다. 글꼴이 없는 스타일에 합치면 이모지 글꼴이 맨 앞이
/// 되어 숫자를 이모지 글꼴로 그린다.
TextStyle? hanShapeStyle(String languageCode) => switch (languageCode) {
      'ja' => const TextStyle(
          fontFamily: 'IBMPlexSansKR',
          fontFamilyFallback: ['Apple Color Emoji', 'Hiragino Sans'],
          locale: Locale('ja')),
      'zh' => const TextStyle(
          fontFamily: 'IBMPlexSansKR',
          fontFamilyFallback: ['Apple Color Emoji', 'PingFang SC'],
          locale: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans')),
      _ => null,
    };

/// [theme]의 글자 스타일 전부에 [languageCode]의 한자 모양을 입힌다. 글자색·크기는
/// 그대로다. 글자 역할([TextTheme])과 따로 스타일을 가진 창·목록·메뉴도 함께다.
ThemeData themeWithHanShape(ThemeData theme, String languageCode) {
  final han = hanShapeStyle(languageCode);
  if (han == null) return theme;
  TextStyle on(TextStyle? style) => style?.merge(han) ?? han;
  final menuLabel = theme.popupMenuTheme.labelTextStyle;
  return theme.copyWith(
    textTheme: _everyRole(theme.textTheme, han),
    primaryTextTheme: _everyRole(theme.primaryTextTheme, han),
    appBarTheme: theme.appBarTheme
        .copyWith(titleTextStyle: on(theme.appBarTheme.titleTextStyle)),
    dialogTheme: theme.dialogTheme.copyWith(
      titleTextStyle: on(theme.dialogTheme.titleTextStyle),
      contentTextStyle: on(theme.dialogTheme.contentTextStyle),
    ),
    listTileTheme: theme.listTileTheme.copyWith(
      titleTextStyle: on(theme.listTileTheme.titleTextStyle),
      subtitleTextStyle: on(theme.listTileTheme.subtitleTextStyle),
      leadingAndTrailingTextStyle:
          on(theme.listTileTheme.leadingAndTrailingTextStyle),
    ),
    snackBarTheme: theme.snackBarTheme
        .copyWith(contentTextStyle: on(theme.snackBarTheme.contentTextStyle)),
    popupMenuTheme: theme.popupMenuTheme.copyWith(
      textStyle: on(theme.popupMenuTheme.textStyle),
      labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => on(menuLabel?.resolve(states))),
    ),
    dropdownMenuTheme: theme.dropdownMenuTheme
        .copyWith(textStyle: on(theme.dropdownMenuTheme.textStyle)),
  );
}

TextTheme _everyRole(TextTheme theme, TextStyle han) => theme.merge(TextTheme(
      displayLarge: han,
      displayMedium: han,
      displaySmall: han,
      headlineLarge: han,
      headlineMedium: han,
      headlineSmall: han,
      titleLarge: han,
      titleMedium: han,
      titleSmall: han,
      bodyLarge: han,
      bodyMedium: han,
      bodySmall: han,
      labelLarge: han,
      labelMedium: han,
      labelSmall: han,
    ));
