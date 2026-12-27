// 자판(Tab)으로 옮긴 초점이 아래 막대 뒤에 가리지 않는지 본다.
//
// 탭 화면의 목록은 떠 있는 아래 막대 밑으로 지나간다. Tab으로 초점을 내리면 그
// 줄이 목록 끝(막대 뒤)에 맞춰져, 어느 줄에 있는지 안 보였다(손님 눈 목록 13
// '디', 12-24 에뮬레이터, 보관함 클립 탭의 셋째 줄).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_above_bar.dart';

void main() {
  group('얼마나 올릴지', () {
    test('막대에서 틈만큼 위에 다 보이면 올리지 않는다', () {
      expect(keyboardFocusLift(focusBottom: 480, viewBottom: 600, bar: 100), 0);
      expect(keyboardFocusLift(focusBottom: 492, viewBottom: 600, bar: 100), 0);
    });

    test('막대에 붙어 있으면 틈만큼 올린다', () {
      expect(keyboardFocusLift(focusBottom: 500, viewBottom: 600, bar: 100), 8);
    });

    test('가렸으면 가린 만큼에 틈을 더해 올린다', () {
      expect(keyboardFocusLift(focusBottom: 560, viewBottom: 600, bar: 100),
          60 + 8);
      expect(
          keyboardFocusLift(
              focusBottom: 560, viewBottom: 600, bar: 100, gap: 0),
          60);
    });

    test('막대가 없으면 아무 일도 없다', () {
      expect(keyboardFocusLift(focusBottom: 590, viewBottom: 600, bar: 0), 0);
    });
  });

  group('목록', () {
    const bar = 100.0;
    const screen = Size(400, 600);

    Future<void> pump(WidgetTester tester,
        {required bool guard, double clearance = 8}) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final list = ListView.builder(
        padding: const EdgeInsets.only(bottom: bar + 20),
        itemCount: 30,
        itemBuilder: (_, i) => InkWell(
          onTap: () {},
          child: SizedBox(height: 60, child: Text('줄 $i')),
        ),
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: guard
              ? KeyboardFocusAboveBar(clearance: clearance, child: list)
              : list,
          bottomNavigationBar: const SizedBox(height: bar),
        ),
      ));
    }

    Rect focusedRect() {
      final box = FocusManager.instance.primaryFocus!.context!
          .findRenderObject()! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }

    Future<void> tab(WidgetTester tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }

    testWidgets('지킴이가 없으면 초점 받은 줄이 막대 뒤에 가린다', (tester) async {
      await pump(tester, guard: false);
      for (var i = 0; i < 9; i++) {
        await tab(tester);
      }
      // 아홉째 줄(480~540)은 목록 안에는 보이지만 막대(500~600) 뒤다.
      expect(focusedRect().bottom, greaterThan(screen.height - bar));
    });

    testWidgets('Tab으로 내려가도 초점 받은 줄이 늘 막대 위에 있다', (tester) async {
      await pump(tester, guard: true);
      for (var i = 0; i < 20; i++) {
        await tab(tester);
        expect(focusedRect().bottom, lessThanOrEqualTo(screen.height - bar),
            reason: '${i + 1}번째 Tab');
        expect(focusedRect().top, greaterThanOrEqualTo(0),
            reason: '${i + 1}번째 Tab');
      }
    });

    // 초점이 한 프레임 안에 두 번 바뀌면 같은 만큼을 두 번 올렸다 — 자리를 다시
    // 잡기 전에 한 번 더 재서다. 에뮬레이터에서 필요한 것의 두 배(86dp 대신
    // 172dp)가 올라갔다(12-24).
    testWidgets('초점이 잇달아 바뀌어도 가린 만큼만 올린다', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await pump(tester, guard: true);

      Focus.of(tester.element(find.text('줄 7'))).requestFocus();
      await tester.idle();
      Focus.of(tester.element(find.text('줄 8'))).requestFocus();
      await tester.idle();
      await tester.pumpAndSettle();

      // 아홉째 줄의 아래 끝(540)이 막대 위 끝(500)에서 틈 8만큼 위로 간다.
      expect(focusedRect().bottom, screen.height - bar - 8);
    });

    // 보관함·커뮤니티처럼 머리줄이 접히는 화면. 안쪽 목록을 먼저 움직이면 머리줄이
    // 통째로 접힌 뒤에야 움직여서, 가린 것보다 훨씬 많이 올라갔다(12-24 에뮬레이터).
    testWidgets('머리줄이 접히는 화면에서도 가린 만큼만 올린다', (tester) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          extendBody: true,
          body: KeyboardFocusAboveBar(
            child: NestedScrollView(
              headerSliverBuilder: (_, __) => const [
                SliverToBoxAdapter(
                    child: SizedBox(height: 200, child: Text('머리줄'))),
              ],
              body: ListView.builder(
                padding: const EdgeInsets.only(bottom: bar + 20),
                itemCount: 30,
                itemBuilder: (_, i) => InkWell(
                  onTap: () {},
                  child: SizedBox(height: 60, child: Text('줄 $i')),
                ),
              ),
            ),
          ),
          bottomNavigationBar: const SizedBox(height: bar),
        ),
      ));

      // 여섯째 줄(500~560)이 막대(500~600) 뒤다.
      for (var i = 0; i < 6; i++) {
        await tab(tester);
      }
      expect(focusedRect().bottom, screen.height - bar - 8);
      // 머리줄은 가린 만큼(68)만 올라가고, 통째로 접히지 않는다.
      expect(tester.getTopLeft(find.text('머리줄')).dy, -68);

      // 머리줄이 다 접힌 뒤에는 안쪽 목록이 올라간다.
      for (var i = 0; i < 6; i++) {
        await tab(tester);
        expect(focusedRect().bottom, lessThanOrEqualTo(screen.height - bar));
      }
    });

    // 막대 위에 딱 붙여 올리면 줄 오른쪽 끝의 '지우기'가 '오늘 다시 볼 문장' 카드
    // 뒤에 가렸다(손님 눈 목록 14 '리', 12-24 에뮬레이터).
    testWidgets('떠 있는 단추가 있는 화면은 그 높이만큼 더 띄운다', (tester) async {
      await pump(tester, guard: true, clearance: 104);
      for (var i = 0; i < 20; i++) {
        await tab(tester);
        expect(
            focusedRect().bottom, lessThanOrEqualTo(screen.height - bar - 104),
            reason: '${i + 1}번째 Tab');
      }
      // 탭 화면에 거는 높이는 떠 있는 단추들(가장 큰 것이 94dp)보다 높다.
      expect(keyboardFocusFloatingClearance, greaterThan(94));
    });

    testWidgets('손가락으로 쓸 때는 목록을 건드리지 않는다', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      addTearDown(() => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic);
      await pump(tester, guard: true);

      Focus.of(tester.element(find.text('줄 8'))).requestFocus();
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(find.text('줄 0')).dy, 0);
    });
  });
}
