// 아이폰에서 시계를 누르면 보던 목록이 맨 위로 간다(12-29).
//
// 실행: flutter test test/core/shared/widgets/status_bar_top_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/status_bar_top.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 60);
    tester.view.viewPadding = const FakeViewPadding(top: 60);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => StatusBarTop(child: child!),
      home: home,
    ));
  }

  Future<void> clock(WidgetTester tester) async {
    // 진짜 아이폰은 시계를 누르면 왼쪽 맨 위 모서리로 알려 준다.
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
  }

  Widget rows(ScrollController? controller, {String name = '줄'}) =>
      ListView.builder(
          controller: controller,
          itemCount: 100,
          itemBuilder: (_, i) => SizedBox(height: 50, child: Text('$name $i')));

  void ios(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        await body(tester);
        debugDefaultTargetPlatformOverride = null;
      });

  ios('손잡이를 따로 둔 목록도 맨 위로 간다', (tester) async {
    final controller = ScrollController(initialScrollOffset: 2000);
    addTearDown(controller.dispose);
    await show(tester, Scaffold(body: rows(controller)));
    await clock(tester);
    expect(controller.offset, 0);
  });

  ios('접히는 머리줄까지 다 펴진다', (tester) async {
    await show(
        tester,
        Scaffold(
          body: NestedScrollView(
            headerSliverBuilder: (_, __) => [
              const SliverToBoxAdapter(
                  child: SizedBox(height: 200, child: Text('머리줄')))
            ],
            body: Builder(builder: (_) => rows(null)),
          ),
        ));
    final first = tester.getTopLeft(find.text('줄 0'));
    await tester.drag(find.text('줄 5'), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('머리줄'), findsNothing);
    await clock(tester);
    expect(tester.getTopLeft(find.text('머리줄')).dy, 0);
    expect(tester.getTopLeft(find.text('줄 0')), first);
  });

  ios('창이 떠 있으면 창의 목록만 간다', (tester) async {
    final page = ScrollController(initialScrollOffset: 2000);
    final sheet = ScrollController(initialScrollOffset: 1000);
    addTearDown(page.dispose);
    addTearDown(sheet.dispose);
    await show(tester, Scaffold(body: rows(page)));
    showModalBottomSheet<void>(
        context: tester.element(find.byType(Scaffold)),
        isScrollControlled: true,
        builder: (_) => SizedBox(height: 600, child: rows(sheet, name: '창')));
    await tester.pumpAndSettle();
    await clock(tester);
    expect((page.offset, sheet.offset), (2000, 0));
    // 올릴 것이 없으면 전처럼 창 밖을 누른 것이 된다.
    await clock(tester);
    expect(find.text('창 0'), findsNothing);
    expect(page.offset, 2000);
  });

  ios('안 보이는 탭의 목록은 그대로 둔다', (tester) async {
    final first = ScrollController(initialScrollOffset: 500);
    final second = ScrollController(initialScrollOffset: 700);
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await show(
        tester,
        Scaffold(
            body: IndexedStack(index: 1, children: [
          rows(first),
          rows(second),
        ])));
    await clock(tester);
    expect((first.offset, second.offset), (500, 0));
  });

  ios('쇼츠와 시각 고르는 바퀴는 되감지 않는다', (tester) async {
    final page = PageController(initialPage: 3);
    addTearDown(page.dispose);
    await show(
        tester,
        Scaffold(
            body: PageView.builder(
                controller: page,
                scrollDirection: Axis.vertical,
                itemBuilder: (_, i) => Center(child: Text('영상 $i')))));
    await clock(tester);
    expect(page.page, 3);

    final wheel = FixedExtentScrollController(initialItem: 9);
    addTearDown(wheel.dispose);
    await show(
        tester,
        Scaffold(
            body: ListWheelScrollView(
                controller: wheel,
                itemExtent: 40,
                children: [for (var i = 0; i < 24; i++) Text('$i시')])));
    await clock(tester);
    expect(wheel.selectedItem, 9);
  });

  testWidgets('안드로이드는 그대로다', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final controller = ScrollController(initialScrollOffset: 2000);
    addTearDown(controller.dispose);
    await show(tester, Scaffold(body: rows(controller)));
    await clock(tester);
    expect(controller.offset, 2000);
    debugDefaultTargetPlatformOverride = null;
  });
}
