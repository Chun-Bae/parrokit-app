// 뒤로를 스스로 받는 화면도 아이폰에서 왼쪽 가장자리를 쓸면 받는다(12-29).
//
// 실행: flutter test test/core/shared/widgets/swipe_pop_scope_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/widgets/swipe_pop_scope.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  void on(TargetPlatform platform, String name,
          Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await body(tester);
        debugDefaultTargetPlatformOverride = null;
      });

  /// 첫 화면 위에 [page]를 띄운다.
  Future<void> open(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(const MaterialApp(home: Text('첫 화면')));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<void>(MaterialPageRoute(builder: (_) => page));
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, {double from = 5, double by = 500}) =>
      tester
          .timedDragFrom(Offset(from, 300), Offset(by, 0),
              const Duration(milliseconds: 300))
          .then((_) => tester.pumpAndSettle());

  on(TargetPlatform.iOS, '쓰던 글이 있으면 쓸어도 묻는다', (tester) async {
    await open(tester,
        const DraftPopScope(hasDraft: true, child: Scaffold(body: Text('글'))));
    await swipe(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
    await tester.tap(find.text('버리기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 화면'), findsOneWidget);
  });

  on(TargetPlatform.iOS, '쓴 글이 없으면 전처럼 바로 닫힌다', (tester) async {
    await open(tester,
        const DraftPopScope(hasDraft: false, child: Scaffold(body: Text('글'))));
    await swipe(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    expect(find.text('첫 화면'), findsOneWidget);
  });

  on(TargetPlatform.iOS, '옆으로 넘기는 화면 안에서도 옆 탭이 아니라 뒤로 간다', (tester) async {
    final pages = PageController(initialPage: 1);
    addTearDown(pages.dispose);
    var backs = 0, taps = 0;
    await open(
        tester,
        Scaffold(
          body: PageView(controller: pages, children: [
            const Text('옆 탭'),
            SwipePopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) => backs++,
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand()),
            ),
          ]),
        ));
    await swipe(tester);
    expect((backs, pages.page), (1, 1));

    // 살짝 끌다 만 것과 왼쪽으로 민 것은 뒤로가 아니다.
    await tester.timedDragFrom(
        const Offset(5, 300), const Offset(60, 0), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect((backs, pages.page), (1, 1));

    // 가장자리에 있는 것도 그대로 눌린다.
    await tester.tapAt(const Offset(5, 300));
    expect(taps, 1);

    // 가운데에서 쓸면 전처럼 옆 탭으로 간다.
    await swipe(tester, from: 300);
    expect((backs, pages.page), (1, 0));
  });

  on(TargetPlatform.iOS, '바닥 창은 쓸어도 그대로다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (_) => const DraftPopScope(
            hasDraft: true, child: SizedBox(height: 200, child: Text('창'))));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SwipePopScope)).height, 200);
    await tester.timedDragFrom(const Offset(5, 500), const Offset(500, 0),
        const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
  });

  on(TargetPlatform.android, '안드로이드는 그대로다', (tester) async {
    await open(tester,
        const DraftPopScope(hasDraft: true, child: Scaffold(body: Text('글'))));
    await swipe(tester);
    expect(find.text('쓰던 내용을 버릴까요?'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('쓰던 내용을 버릴까요?'), findsOneWidget);
  });
}
