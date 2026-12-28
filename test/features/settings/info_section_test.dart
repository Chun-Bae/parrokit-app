// 더보기 '정보' 칸(정리 잡 반복 492).
//
// 앱 정보 줄의 판·빌드 번호가 테스트에 없었다(25줄 중 24줄 안 돎). 판 번호는
// 테스터가 어느 빌드를 쓰는지 알려 주는 유일한 자리다.
// (개인정보 처리방침·약관은 웹 보기 화면이 플랫폼 WebView를 만들어 여기서 열지 않는다.)
//
// 실행: flutter test test/features/settings/info_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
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

  // 도움말로 가는 줄이 둘이었다. 사이트를 여는 것만 남겼다(사용자 요청 12-28).
  testWidgets('도움말로 가는 줄은 하나다', (tester) async {
    await open(tester);
    expect(find.text('이용 안내'), findsNothing);
    expect(find.text('자주 묻는 질문·문의'), findsOneWidget);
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
