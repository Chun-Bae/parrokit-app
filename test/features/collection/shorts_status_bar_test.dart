// 쇼츠 상태 줄(안드로이드 점검 45번·79번, 12-21).
//
// 쇼츠는 바탕이 늘 검다. 상태 줄 아이콘이 앞 화면(밝은 앱 바)의 검은색으로
// 남아 시계·배터리가 안 보였다. 쇼츠는 밝은 아이콘을 쓰고, 아래 내비게이션
// 줄도 검은 바탕에 맞춘다(81번 — 비우면 앞 화면 값이 남았다. 다른 탭의
// 기본값은 `app_shell_routing_test.dart`가 본다).
//
// 실행: flutter test test/features/collection/shorts_status_bar_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/shorts_screen.dart';

void main() {
  test('검은 바탕 위라 상태 줄 아이콘이 밝다(안드로이드·아이폰 둘 다)', () {
    // 안드로이드는 아이콘 밝기, 아이폰은 바탕 밝기로 읽는다.
    expect(shortsStatusBarStyle.statusBarIconBrightness, Brightness.light);
    expect(shortsStatusBarStyle.statusBarBrightness, Brightness.dark);
    expect(shortsStatusBarStyle.statusBarColor, Colors.transparent);
  });

  test('아래 내비게이션 줄도 검은 바탕에 밝은 단추', () {
    expect(shortsStatusBarStyle.systemNavigationBarColor, Colors.black);
    expect(shortsStatusBarStyle.systemNavigationBarIconBrightness,
        Brightness.light);
  });
}
