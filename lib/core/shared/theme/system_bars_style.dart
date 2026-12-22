import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 바탕 밝기에 맞춘 상태 줄과 아래 내비게이션 줄(안드로이드 점검 81번, 12-21).
///
/// 전에는 앱 바 테마와 홈이 `SystemUiOverlayStyle.dark` 상수를 썼다. 그 상수는
/// 아래 줄을 '검은 바탕·흰 단추'로 정해서, 세 단추 내비게이션이면 밝은 화면
/// 아래에 검은 띠가 깔렸다. 셸과 쇼츠는 아래 줄을 비워 둬서 앞 화면 값이 남아
/// 같은 보관함이 들를 때마다 희거나 검었다. 아래 줄도 늘 바탕에 맞춰 정한다.
///
/// 안드로이드 15+는 화면을 아래 끝까지 쓰므로 [navigationBarColor]는 무시되고
/// 단추 밝기만 남는다(시스템이 그에 맞는 반투명 띠를 깐다). 14 이하에서는 그
/// 색으로 줄을 칠한다. 아이폰은 아래 줄 값을 읽지 않는다.
SystemUiOverlayStyle appSystemBarsStyle(
  Brightness background, {
  Color? navigationBarColor,
}) {
  final dark = background == Brightness.dark;
  final icons = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    // 안드로이드는 아이콘 밝기, 아이폰은 바탕 밝기로 읽는다.
    statusBarIconBrightness: icons,
    statusBarBrightness: background,
    systemNavigationBarColor:
        navigationBarColor ?? (dark ? Colors.black : Colors.white),
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
  );
}
