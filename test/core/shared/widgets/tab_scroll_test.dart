// 접히는 머리줄 아래 탭들의 목록 자리(12-28).
//
// 문장 탭을 내리면 살려 둔 단어 탭도 같이 내려갔고, 다른 아래 탭에 갔다 오면
// 맨 위로 돌아가 있었다(둘 다 에뮬레이터에서 봄).
//
// 실행: flutter test test/core/shared/widgets/tab_scroll_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/widgets/keep_alive.dart';
import 'package:parrokit/core/shared/widgets/tab_scroll.dart';
import 'package:parrokit/core/shared/widgets/tiered_header.dart';

class _Tabs extends StatefulWidget {
  const _Tabs({required this.places, required this.rows, required this.view});

  final List<TabPlace?> places;

  /// 줄 수. 저장소에서 늦게 읽어 오는 것처럼 나중에 늘린다.
  final ValueNotifier<int> rows;
  final String view;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> with SingleTickerProviderStateMixin {
  final scrollKey = GlobalKey<NestedScrollViewState>();
  int shown = 0;
  late final TabController tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      setState(() {});
      if (shown == tabs.index) return;
      shown = tabs.index;
      WidgetsBinding.instance.addPostFrameCallback((_) =>
          keepTabRowVisible(scrollKey.currentState!, above: 56, row: 60));
    });

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Widget _list(int tab) => TabKeepAlive(
        child: TabScroll(
          tabs: tabs,
          index: tab,
          place: widget.places[tab],
          view: () => widget.view,
          child: ValueListenableBuilder(
            valueListenable: widget.rows,
            builder: (_, count, __) => CustomScrollView(
              key: ValueKey('list$tab'),
              slivers: [
                SliverList.builder(
                  itemCount: count,
                  itemBuilder: (_, i) =>
                      SizedBox(height: 50, child: Text('탭$tab 줄$i')),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: TieredHeaderScroll(
          scrollKey: scrollKey,
          tiers: [
            const HeaderTier(height: 56, child: Text('제목')),
            HeaderTier(
              height: 60,
              sticky: true,
              child: TabBar(
                controller: tabs,
                tabs: const [Tab(text: '문장'), Tab(text: '단어')],
              ),
            ),
            // 보관함처럼 문장 탭의 머리줄이 더 높다.
            HeaderTier(
                height: tabs.index == 0 ? 200 : 50,
                child: Text('칩${tabs.index}')),
          ],
          body: TabBarView(controller: tabs, children: [_list(0), _list(1)]),
        ),
      );
}

void main() {
  late List<TabPlace?> places;
  late ValueNotifier<int> rows;

  setUp(() {
    places = [TabPlace(), TabPlace()];
    rows = ValueNotifier(100);
  });

  Future<void> open(WidgetTester tester, {String view = '영어'}) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(home: _Tabs(places: places, rows: rows, view: view)));
    await tester.pumpAndSettle();
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pumpAndSettle();
  }

  /// 화면을 손가락으로 민다. 위로 밀면(음수) 목록이 내려간다.
  Future<void> push(WidgetTester tester, double dy) async {
    await tester.dragFrom(const Offset(200, 500), Offset(0, dy));
    await tester.pumpAndSettle();
  }

  double listOf(WidgetTester tester, int tab) => tester
      .state<ScrollableState>(find
          .descendant(
              of: find.byKey(ValueKey('list$tab'), skipOffstage: false),
              matching: find.byType(Scrollable, skipOffstage: false))
          .first)
      .position
      .pixels;

  double header(WidgetTester tester) => tester
      .state<NestedScrollViewState>(find.byType(NestedScrollView))
      .outerController
      .offset;

  testWidgets('한 탭을 내려도 다른 탭은 그대로다', (tester) async {
    await open(tester);
    await tester.tap(find.text('단어'));
    await tester.pumpAndSettle();
    await push(tester, -400);
    await push(tester, 80); // 탭 줄이 다시 나온다
    final word = listOf(tester, 1);
    expect(word, greaterThan(100));

    await tester.tap(find.text('문장'));
    await tester.pumpAndSettle();
    expect(listOf(tester, 0), 0);
    await push(tester, -450);
    await push(tester, -450);
    await push(tester, 120);
    final sentence = listOf(tester, 0);
    expect(sentence, greaterThan(500));
    expect(listOf(tester, 1), word);

    await tester.tap(find.text('단어'));
    await tester.pumpAndSettle();
    expect(listOf(tester, 1), word);
    // 다시 온 탭은 하던 대로 움직이고, 떠난 탭은 가만히 있다.
    // (머리줄이 먼저 접힌 뒤에 목록이 움직인다.)
    await push(tester, -300);
    expect(listOf(tester, 1), greaterThan(word));
    expect(listOf(tester, 0), sentence);
  });

  // 머리줄이 높은 문장 탭을 내려 보다가 '단어'를 누르면, 낮은 머리줄이 통째로
  // 접혀 방금 누른 탭 줄이 사라졌다(아이폰 시뮬레이터에서 봄).
  testWidgets('탭을 옮겨도 탭 줄이 보인다', (tester) async {
    await open(tester);
    // 칩 줄까지 접고 탭 줄만 남긴다.
    await push(tester, -450);
    await push(tester, -450);
    await push(tester, 80);
    final row = tester.getTopLeft(find.byType(TabBar)).dy;
    expect(row, 0);
    expect(header(tester), greaterThan(56 + 50));
    final sentence = listOf(tester, 0);

    // 처음 여는 탭은 맨 위라 칩 줄도 보인다. 탭 줄은 누른 자리에 그대로 있다.
    await tester.tap(find.text('단어'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(TabBar)).dy, row);
    expect(find.text('칩1').hitTestable(), findsOneWidget);
    expect(listOf(tester, 1), 0);

    // 보던 자리가 있는 탭으로 돌아가면 탭 줄만 보이고 목록은 그대로다.
    await push(tester, -450);
    await push(tester, 80);
    final word = listOf(tester, 1);
    await tester.tap(find.text('문장'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(TabBar)).dy, row);
    expect(listOf(tester, 0), sentence);
    await tester.tap(find.text('단어'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(TabBar)).dy, row);
    expect(listOf(tester, 1), word);
  });

  testWidgets('떠났다 오면 목록과 머리줄이 보던 자리다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);
    await push(tester, 70); // 머리줄을 조금만 다시 편다
    final list = listOf(tester, 0);
    final top = header(tester);
    expect(list, greaterThan(500));
    expect(top, inExclusiveRange(0, 316));

    await leave(tester);
    await open(tester);
    expect(listOf(tester, 0), list);
    expect(header(tester), moreOrLessEquals(top));
  });

  testWidgets('목록이 늦게 차도 다 차면 보던 자리다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);
    final list = listOf(tester, 0);

    await leave(tester);
    rows.value = 0;
    await open(tester);
    expect(listOf(tester, 0), 0);
    rows.value = 100;
    await tester.pumpAndSettle();
    expect(listOf(tester, 0), list);
  });

  testWidgets('기다리는 동안 손을 대면 끌고 가지 않는다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);

    await leave(tester);
    rows.value = 0;
    await open(tester);
    await tester.tapAt(const Offset(200, 500));
    rows.value = 100;
    await tester.pumpAndSettle();
    expect(listOf(tester, 0), 0);
  });

  testWidgets('한참 뒤에 는 줄에는 끌려가지 않는다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);

    await leave(tester);
    rows.value = 0;
    await open(tester);
    await tester.pump(const Duration(seconds: 4));
    rows.value = 100;
    await tester.pumpAndSettle();
    expect(listOf(tester, 0), 0);
  });

  testWidgets('줄이 줄었으면 끝까지만 간다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);

    await leave(tester);
    rows.value = 20;
    await open(tester);
    final position = tester
        .state<ScrollableState>(find
            .descendant(
                of: find.byKey(const ValueKey('list0')),
                matching: find.byType(Scrollable))
            .first)
        .position;
    expect(position.pixels, position.maxScrollExtent);
    expect(position.pixels, greaterThan(0));
  });

  testWidgets('다른 목록을 보고 있으면 맨 위부터다', (tester) async {
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);

    await leave(tester);
    await open(tester, view: '일본어');
    expect(listOf(tester, 0), 0);
    expect(header(tester), 0);
  });

  testWidgets('자리를 주지 않은 탭은 맨 위부터다', (tester) async {
    places = [null, null];
    await open(tester);
    await push(tester, -450);
    await push(tester, -450);

    await leave(tester);
    await open(tester);
    expect(listOf(tester, 0), 0);
  });
}
