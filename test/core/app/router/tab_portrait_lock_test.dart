// 폰에서 탭 화면만 세로로 묶는다(사용자 결정 12-28).
//
// 실행: flutter test test/core/app/router/tab_portrait_lock_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/app/router/tab_portrait_lock.dart';

void main() {
  /// 앱이 마지막으로 정한 방향. 정한 적이 없으면 null, 푼 것은 빈 목록.
  List<dynamic>? asked;

  setUp(() {
    asked = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        asked = call.arguments as List<dynamic>;
      }
      return null;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));

  const locked = ['DeviceOrientation.portraitUp'];

  Future<GoRouter> open(WidgetTester tester,
      {Size size = const Size(411, 914), Size? device}) async {
    tester.view.display.size = device ?? size;
    tester.view.display.devicePixelRatio = 1;
    addTearDown(tester.view.display.reset);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pages = TopPageObserver();
    GoRoute page(String path) => GoRoute(
        path: path,
        pageBuilder: (_, __) =>
            NoTransitionPage(child: Scaffold(body: Text(path))));
    final router = GoRouter(
      initialLocation: AppRoutes.dashboardPath,
      observers: [pages],
      routes: [
        page('/community/menu'),
        ShellRoute(
          builder: (context, state, child) => TabPortraitLock(
            portrait: tabStaysPortrait(GoRouterState.of(context).uri.path),
            pages: pages,
            child: child,
          ),
          routes: [
            page(AppRoutes.dashboardPath),
            page(AppRoutes.explorePath),
            page(AppRoutes.collectionPath),
            page('/clips/play/1'),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  test('탭 막대가 보이는 화면 가운데 쇼츠만 돌아간다', () {
    for (final path in [
      AppRoutes.dashboardPath,
      AppRoutes.learningHubPath,
      AppRoutes.communityPath,
      AppRoutes.collectionPath,
      AppRoutes.morePath,
    ]) {
      expect(tabStaysPortrait(path), isTrue, reason: path);
    }
    for (final path in [
      AppRoutes.explorePath,
      '/clips/play/1',
      '/clips/edit/1',
      AppRoutes.contentStudioHubPath,
    ]) {
      expect(tabStaysPortrait(path), isFalse, reason: path);
    }
  });

  testWidgets('쇼츠와 클립 보기로 가면 풀고, 탭으로 돌아오면 다시 묶는다', (tester) async {
    final router = await open(tester);
    expect(asked, locked);
    router.go(AppRoutes.explorePath);
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    router.go(AppRoutes.collectionPath);
    await tester.pumpAndSettle();
    expect(asked, locked);
    router.push('/clips/play/1');
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    router.pop();
    await tester.pumpAndSettle();
    expect(asked, locked);
  });

  testWidgets('셸 위로 화면이 올라오면 풀고, 시트와 대화상자로는 풀지 않는다', (tester) async {
    final router = await open(tester);
    final root = router.routerDelegate.navigatorKey.currentState!;

    showDialog<void>(context: root.context, builder: (_) => const Text('묻는 창'));
    await tester.pumpAndSettle();
    expect(asked, locked);
    // 창 위에서 연 화면도 화면이다.
    root.push(MaterialPageRoute<void>(builder: (_) => const Text('사진')));
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    root.pop();
    await tester.pumpAndSettle();
    expect(asked, locked);
    root.pop();
    await tester.pumpAndSettle();

    router.push('/community/menu');
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
    router.pop();
    await tester.pumpAndSettle();
    expect(asked, locked);

    // 로그아웃처럼 셸이 통째로 사라져도 묶인 채 남지 않는다.
    router.go('/community/menu');
    await tester.pumpAndSettle();
    expect(asked, isEmpty);
  });

  testWidgets('태블릿은 묶지 않는다', (tester) async {
    await open(tester, size: const Size(820, 1180));
    expect(asked, isNull);
  });

  testWidgets('창을 폰 폭으로 줄인 태블릿도 묶지 않는다', (tester) async {
    await open(tester,
        size: const Size(375, 1140), device: const Size(820, 1180));
    expect(asked, isNull);
  });
}
