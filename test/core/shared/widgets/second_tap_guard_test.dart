// 화면이 바뀐 직후 같은 자리를 또 누른 것은 버린다(손님 눈 목록 24 '버2', 12-25).
//
// 단추를 빠르게 두 번 누르면 첫 누름에 뜬 창을 둘째 누름이 바로 닫아, 아무것도 안
// 열리는 것처럼 보였다.
//
// 실행: flutter test test/core/shared/widgets/second_tap_guard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget Function(BuildContext) body) =>
      tester.pumpWidget(MaterialApp(
        navigatorObservers: [SecondTapObserver()],
        builder: (_, child) => SecondTapGuard(child: child!),
        home: Scaffold(body: Builder(builder: body)),
      ));

  Future<void> tapTwice(WidgetTester tester, Offset at,
      {Duration gap = const Duration(milliseconds: 120)}) async {
    await tester.tapAt(at);
    await tester.pump();
    await tester.pump(gap);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
  }

  Widget opener(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: TextButton(
          onPressed: () => showAppSheet<void>(
              context: context,
              builder: (_) =>
                  const SizedBox(height: 200, child: Center(child: Text('창')))),
          child: const Text('열기'),
        ),
      );

  for (final ms in [0, 60, 120, 200, 280]) {
    testWidgets('두 번($ms ms) 눌러도 뜬 창이 그대로 있다', (tester) async {
      await show(tester, opener);
      await tapTwice(tester, tester.getCenter(find.text('열기')),
          gap: Duration(milliseconds: ms));
      expect(find.text('창'), findsOneWidget);
    });
  }

  testWidgets('창이 뜬 뒤 조금 있다가 바깥을 누르면 닫힌다', (tester) async {
    await show(tester, opener);
    await tapTwice(tester, tester.getCenter(find.text('열기')),
        gap: const Duration(milliseconds: 350));
    expect(find.text('창'), findsNothing);
  });

  testWidgets('다른 자리를 누른 것은 바로 듣는다', (tester) async {
    await show(tester, opener);
    final at = tester.getCenter(find.text('열기'));
    await tester.tapAt(at);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(at + const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.text('창'), findsNothing);
  });

  // 지우기 단추 위에 확인 창의 '지우기'가 겹쳐 뜨면 묻지도 않고 지워졌다.
  testWidgets('둘째 누름이 확인 창의 단추를 누르지 않는다', (tester) async {
    var deleted = false;
    await show(
        tester,
        (context) => Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => Center(
                    child: FilledButton(
                        onPressed: () => deleted = true,
                        child: const Text('정말 지우기')),
                  ),
                ),
                child: const Text('지우기'),
              ),
            ));
    await tapTwice(tester, tester.getCenter(find.text('지우기')));
    expect(deleted, isFalse);
    await tester.tap(find.text('정말 지우기'));
    expect(deleted, isTrue);
  });

  testWidgets('닫는 단추를 두 번 눌러도 뒤에 있던 것을 누르지 않는다', (tester) async {
    var behind = 0;
    await show(
        tester,
        (context) => Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => behind++,
                onLongPress: () => showDialog<void>(
                  context: context,
                  builder: (dialog) => Center(
                    child: FilledButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('닫기')),
                  ),
                ),
                child: const SizedBox.square(dimension: 200),
              ),
            ));
    await tester.longPressAt(const Offset(400, 300));
    await tester.pumpAndSettle();
    await tapTwice(tester, tester.getCenter(find.text('닫기')));
    expect(find.text('닫기'), findsNothing);
    expect(behind, 0);
  });

  testWidgets('화면이 안 바뀌면 연달아 누른 것을 다 듣는다', (tester) async {
    var count = 0;
    await show(
        tester,
        (_) => Center(
              child: TextButton(
                  onPressed: () => count++, child: const Text('하나 더')),
            ));
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.text('하나 더'));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(count, 5);
  });
}
