// 더보기 '정보' 칸의 개인정보 처리방침·이용 약관 줄(정리 잡 반복 551).
//
// 두 줄을 누르면 웹 보기 화면이 올라가야 한다. 심사에서 방침을 찾는 자리라,
// 두 주소가 서로 바뀌거나 누를 때 아무 일이 없으면 반려 거리다. 지금까지는
// 소스 글자에 주소가 '있는지'만 봤다(`web_document_test`). 어느 줄이 어느
// 주소를 여는지는 아무도 보지 않았다(25줄 중 4줄 안 돎).
//
// 웹 화면은 웹뷰라 테스트에서 그리지 않는다. 올라가는 길만 잡아 무엇을
// 넘겼는지 본다(`word_edit_web_search_test`와 같은 꼴).
//
// 실행: flutter test test/features/settings/info_section_documents_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/settings/more/presentation/sections/info_section.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 올라간 화면을 그리지 않고 잡아 둔다.
class _Pushes extends NavigatorObserver {
  final routes = <MaterialPageRoute<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is MaterialPageRoute) routes.add(route);
  }
}

void main() {
  late _Pushes pushes;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Parrokit',
      packageName: 'com.parrokit.app',
      version: '2.0.0',
      buildNumber: '134',
      buildSignature: '',
    );
    pushes = _Pushes();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      navigatorObservers: [pushes],
      home: const Scaffold(body: InfoSection()),
    ));
    await tester.pumpAndSettle();
    // 첫 화면(home)도 올라간 것으로 잡힌다. 누른 뒤의 것만 센다.
    pushes.routes.clear();
  }

  /// [title] 줄을 누르고 올라간 웹 화면을 그리기 전에 꺼낸다.
  Future<WebDocumentScreen> tapRow(WidgetTester tester, String title) async {
    // 누르면 바로 밀린다. 한 프레임이라도 그리면 웹뷰를 만들다 터지므로
    // pump 없이 꺼낸다.
    await tester.tap(find.text(title));
    expect(pushes.routes, hasLength(1), reason: '$title 줄은 화면 하나를 띄운다');
    final route = pushes.routes.single;
    final screen = route.builder(tester.element(find.byType(Scaffold).first));
    // 그리기 전에 내린다(웹뷰는 테스트에서 못 그린다).
    route.navigator!.removeRoute(route);
    return screen as WebDocumentScreen;
  }

  testWidgets('개인정보 처리방침 줄은 방침 문서를 연다', (tester) async {
    await open(tester);
    final screen = await tapRow(tester, '개인정보 처리방침');
    expect(screen.title, '개인정보 처리방침');
    expect(screen.url, 'https://parrokit-support.vercel.app/privacy');
  });

  // 앱 어디에도 문의할 길이 없었다(안드로이드 점검 12-23).
  testWidgets('자주 묻는 질문·문의 줄은 지원 사이트의 문의 자리를 연다', (tester) async {
    await open(tester);
    final screen = await tapRow(tester, '자주 묻는 질문·문의');
    expect(screen.title, '자주 묻는 질문·문의');
    expect(screen.url, 'https://parrokit-support.vercel.app/support');
  });

  testWidgets('이용 약관 줄은 약관 문서를 연다', (tester) async {
    await open(tester);
    final screen = await tapRow(tester, '이용 약관');
    expect(screen.title, '이용 약관');
    expect(screen.url, 'https://parrokit-support.vercel.app/terms');
  });
}
