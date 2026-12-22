// 더보기 '정보' 칸(정리 잡 반복 492).
//
// 앱 정보 줄의 판·빌드 번호와 '이용 안내'가 테스트에 없었다(25줄 중 24줄 안 돎).
// 판 번호는 테스터가 어느 빌드를 쓰는지 알려 주는 유일한 자리다. 이용 안내는
// 처음 한 번 저절로 뜬 뒤에도 여기서는 언제든 다시 열려야 한다.
// (개인정보 처리방침·약관은 웹 보기 화면이 플랫폼 WebView를 만들어 여기서 열지 않는다.)
//
// 실행: flutter test test/features/settings/info_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/tip_dialog.dart';
import 'package:parrokit/features/settings/more/presentation/sections/info_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Parrokit',
      packageName: 'com.parrokit.app',
      version: '2.0.0',
      buildNumber: '134',
      buildSignature: '',
    );
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: InfoSection()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('앱 정보 줄에 판과 빌드 번호를 적는다', (tester) async {
    await open(tester);
    expect(find.text('앱 정보'), findsOneWidget);
    expect(find.text('2.0.0 (134)'), findsOneWidget);
  });

  testWidgets('이용 안내는 이미 한 번 본 뒤에도 누르면 다시 열린다', (tester) async {
    // 처음 한 번 저절로 보여 준 것으로 만든다(그 표시가 기기에 있다).
    SharedPreferences.setMockInitialValues({'tip_dialog_auto_shown_v1': true});
    expect(await shouldShowTip(), isFalse);
    await open(tester);

    await tester.tap(find.text('이용 안내'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('확인'), findsOneWidget);
  });

  // 앱 어디에도 오픈소스 라이선스를 보는 곳이 없었다(안드로이드 점검 140).
  testWidgets('앱 정보 줄을 누르면 오픈소스 라이선스가 열린다', (tester) async {
    await open(tester);
    await tester.tap(find.text('앱 정보'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('패로킷'), findsWidgets);
  });
}
