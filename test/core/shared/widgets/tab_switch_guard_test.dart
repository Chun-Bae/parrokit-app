// 탭을 누르자마자 본문을 누르면 탭과 본문이 어긋나던 것(안드로이드 점검 179).
//
// 보관함에서 위 '단어'를 누르고 넘어가는 사이 본문을 한 번 더 누르면, 넘어가던
// 페이지가 멈춰 옛 탭(클립)으로 돌아가는데 탭 표시는 '단어'에 남았다(아이폰
// 시뮬레이터에서 두 번 다 재현). 넘어가는 동안 본문 누름을 막는다. 이 테스트
// 환경의 단순한 TabBarView로는 어긋남 자체가 재현되지 않아(보관함은 접히는
// 머리줄 아래 세로 목록이다), 막는 것을 직접 보고 효과는 시뮬레이터에서 봤다.
//
// 실행: flutter test test/core/shared/widgets/tab_switch_guard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/keep_alive.dart';

class _Tabs extends StatefulWidget {
  const _Tabs({required this.guarded, required this.onController});

  final bool guarded;
  final ValueChanged<TabController> onController;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> with SingleTickerProviderStateMixin {
  late final controller =
      TabController(length: 3, vsync: this, initialIndex: 2);

  @override
  void initState() {
    super.initState();
    widget.onController(controller);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = TabBarView(
      controller: controller,
      children: [
        for (final name in ['문장 본문', '단어 본문', '클립 본문'])
          GestureDetector(
            onTap: () {},
            child: ColoredBox(
              color: Colors.white,
              child: Center(child: Text(name)),
            ),
          ),
      ],
    );
    return widget.guarded
        ? TabSwitchGuard(controller: controller, child: view)
        : view;
  }
}

void main() {
  Future<TabController> open(WidgetTester tester,
      {required bool guarded}) async {
    late TabController controller;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: _Tabs(guarded: guarded, onController: (c) => controller = c),
      ),
    ));
    return controller;
  }

  /// 위 탭을 누른 것처럼 넘기고, 넘어가는 중에 본문을 누른다.
  Future<void> switchAndTapContent(
      WidgetTester tester, TabController controller) async {
    controller.animateTo(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // 실제 손가락처럼 잠깐 눌렀다 뗀다.
    final finger = await tester.startGesture(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 100));
    await finger.up();
    await tester.pumpAndSettle();
  }

  testWidgets('탭을 누르자마자 본문을 눌러도 탭과 본문이 같은 곳에 선다', (tester) async {
    final controller = await open(tester, guarded: true);
    await switchAndTapContent(tester, controller);

    expect(controller.index, 1);
    expect(find.text('단어 본문'), findsOneWidget);
    expect(find.text('클립 본문'), findsNothing);
  });

  testWidgets('넘어가는 동안만 본문 누름을 막고, 다 넘어가면 다시 받는다', (tester) async {
    final controller = await open(tester, guarded: true);
    bool ignoring() => tester
        .widget<IgnorePointer>(find
            .descendant(
                of: find.byType(TabSwitchGuard),
                matching: find.byType(IgnorePointer))
            .first)
        .ignoring;
    expect(ignoring(), isFalse);

    controller.animateTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(ignoring(), isTrue, reason: '넘어가는 중');

    await tester.pumpAndSettle();
    expect(ignoring(), isFalse, reason: '다 넘어간 뒤');
  });
}
