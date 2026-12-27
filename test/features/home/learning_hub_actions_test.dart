// 학습하기 화면의 방식 칸(정리 잡 반복 512, 12-28에 고침).
//
// `applyStudyMode`와 탭 요청은 `learning_hub_test`가 본다. 남은 것은 화면:
// 방식 칸을 누르면 그 방식을 적용하고 보관함의 **클립 탭**을 연다. 전에는 칸을
// 골라 놓고 아래 '영상 고르기' 단추를 한 번 더 눌러야 했다. 좁은 화면·큰
// 글자면 칸을 세로로 쌓는다.
//
// 실행: flutter test test/features/home/learning_hub_actions_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/learning_hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.libraryTab = CollectionShellScreen.wordTab;
    CollectionShellScreen.requestedTab.value = null;
  });

  Future<void> pump(WidgetTester tester,
      {Size size = const Size(440, 1400), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const LearningHubScreen()),
      GoRoute(
          path: AppRoutes.collectionPath,
          builder: (_, __) => const Scaffold(body: Text('보관함'))),
      GoRoute(
          path: AppRoutes.explorePath,
          builder: (_, __) => const Scaffold(body: Text('쇼츠'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MediaQuery(
      data:
          MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.pump();
  }

  Finder card(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(InkWell)).first;

  testWidgets('고르는 표시와 따로 누르는 단추가 없다', (tester) async {
    await pump(tester);
    expect(find.byKey(const ValueKey('study-start')), findsNothing);
    expect(find.byKey(const ValueKey('study-mode-hint')), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    expect(find.textContaining('영상 고르기'), findsNothing);
  });

  testWidgets('반복 듣기 칸을 누르면 그 방식으로 보관함의 클립 탭을 연다', (tester) async {
    await pump(tester);
    await tester.tap(card('반복 듣기'));
    await tester.pumpAndSettle();
    expect(AppConfig.loopSegment, isTrue);
    expect(AppConfig.playWholeClip, isFalse);
    expect(AppConfig.libraryTab, CollectionShellScreen.clipTab);
    expect(CollectionShellScreen.requestedTab.value,
        CollectionShellScreen.clipTab);
    expect(find.text('보관함'), findsOneWidget);
  });

  testWidgets('따라 말하기 칸을 누르면 한 줄마다 멈추는 방식으로 클립 탭을 연다', (tester) async {
    AppConfig.loopSegment = true;
    await pump(tester);
    // '오늘 할 것'에도 '따라 말하기'가 있다. 방식 칸은 열쇠로 찾는다.
    await tester.tap(find.byKey(const ValueKey('study-mode-0')));
    await tester.pumpAndSettle();
    expect(AppConfig.playWholeClip, isTrue);
    expect(AppConfig.pauseEachLine, isTrue);
    expect(AppConfig.loopSegment, isFalse);
    expect(AppConfig.libraryTab, CollectionShellScreen.clipTab);
    expect(find.text('보관함'), findsOneWidget);
  });

  for (final (label, size, scale, stacked) in [
    ('넓은 화면', const Size(440, 1400), 1.0, false),
    ('좁은 화면', const Size(300, 1600), 1.0, true),
    ('큰 글자', const Size(440, 2400), 1.5, true),
  ]) {
    testWidgets('$label이면 카드를 ${stacked ? '세로로 쌓는다' : '나란히 둔다'}',
        (tester) async {
      await pump(tester, size: size, textScale: scale);
      final a = tester.getTopLeft(card('따라 말하기'));
      final b = tester.getTopLeft(card('반복 듣기'));
      if (stacked) {
        expect(b.dy, greaterThan(a.dy));
        expect(b.dx, closeTo(a.dx, 0.5));
      } else {
        expect(b.dy, closeTo(a.dy, 0.5));
        expect(b.dx, greaterThan(a.dx));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
