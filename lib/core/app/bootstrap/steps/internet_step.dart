import 'package:flutter/material.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/widgets/offline_screen.dart';
import 'package:provider/provider.dart';

// 인터넷이 없으면 앱이 뜨기 전까지 오프라인 화면을 보여 준다.
//
// 부르는 쪽은 기다리지 않는다. 느린 망에서는 조회가 3초 제한까지 가서 첫 화면이
// 그만큼 늦었다(안드로이드 점검 216번). 조회가 앱보다 늦게 끝나면 아무것도 하지
// 않는다 - 이미 뜬 앱을 덮으면 안 된다.
Future<void> showOfflineUntilApp(
  ThemeProvider themeProvider, {
  required bool Function() appShown,
}) async {
  if (await hasInternet() || appShown()) return;
  runApp(
    ChangeNotifierProvider.value(
      value: themeProvider,
      child: const OfflineScreen(),
    ),
  );
}
