// 자판을 연결해 쓰는 사람(손님 눈 목록 10 '그', 12-24 에뮬레이터).
//
// ① 문장·뜻 칸에서 Enter를 누르면 띄어쓰기 하나가 찍히고 초점은 그대로였다
//    (여러 줄 칸이라 줄바꿈으로 들어오고, 줄바꿈은 띄어쓰기로 잇기 때문).
// ② 아래 탭과 홈 재생 단추는 Tab으로 초점이 가는데 어디 있는지 표시가 없었다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';

void main() {
  // 띠를 그리고 있는 것만 찾는다(띠 자리는 늘 있고, 테두리가 있을 때만 보인다).
  final ring = find.byWidgetPredicate((w) =>
      w is DecoratedBox &&
      w.position == DecorationPosition.foreground &&
      w.decoration is BoxDecoration &&
      (w.decoration as BoxDecoration).border != null);

  group('Enter로 다음 칸', () {
    Future<(FocusNode, FocusNode)> pump(WidgetTester tester,
        {required bool wrapped}) async {
      final first = FocusNode(), second = FocusNode();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      Widget field() => TextField(
            focusNode: first,
            maxLines: null,
            textInputAction: TextInputAction.next,
            inputFormatters: const [PastedLineJoiner()],
          );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            wrapped ? EnterMovesOn(child: field()) : field(),
            TextField(focusNode: second),
          ]),
        ),
      ));
      first.requestFocus();
      await tester.pump();
      expect(first.hasFocus, isTrue);
      return (first, second);
    }

    testWidgets('문장 칸에서 Enter를 누르면 다음 칸으로 간다', (tester) async {
      final (first, second) = await pump(tester, wrapped: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(first.hasFocus, isFalse);
      expect(second.hasFocus, isTrue);
    });

    testWidgets('숫자판의 Enter도 같다', (tester) async {
      final (_, second) = await pump(tester, wrapped: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
      await tester.pump();
      expect(second.hasFocus, isTrue);
    });

    // 마지막 칸의 Enter를 다음으로 넘기면 초점이 그 아래 단추로 간다. 문장
    // 고치기에서 '뜻' 칸의 Enter가 '생성' 단추로 넘어가, 한 번 더 누르면 생성이
    // 돌았다(손님 눈 목록 13 '프', 12-24 에뮬레이터).
    testWidgets('마지막 칸에서는 다음 단추로 넘기지 않고 입력을 끝낸다', (tester) async {
      final field = FocusNode(), button = FocusNode();
      addTearDown(field.dispose);
      addTearDown(button.dispose);
      var pressed = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            EnterMovesOn(
              last: true,
              child: TextField(
                focusNode: field,
                maxLines: 3,
                minLines: 1,
                textInputAction: TextInputAction.done,
                inputFormatters: const [PastedLineJoiner()],
              ),
            ),
            TextButton(
                focusNode: button,
                onPressed: () => pressed++,
                child: const Text('생성')),
          ]),
        ),
      ));
      field.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(button.hasFocus, isFalse, reason: '단추로 넘어가면 안 된다');
      expect(field.hasFocus, isFalse);

      // 한 번 더 눌러도 단추가 눌리지 않는다.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      expect(pressed, 0);
    });

    testWidgets('감싸지 않으면 초점이 그대로다(고치기 전 모습)', (tester) async {
      final (first, second) = await pump(tester, wrapped: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(first.hasFocus, isTrue);
      expect(second.hasFocus, isFalse);
    });
  });

  group('초점 띠', () {
    tearDown(() => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic);

    Future<FocusNode> pump(WidgetTester tester) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: KeyboardFocusRing(
              child: InkWell(
                  focusNode: node,
                  onTap: () {},
                  child: const SizedBox(width: 80, height: 40)),
            ),
          ),
        ),
      ));
      return node;
    }

    testWidgets('자판으로 초점이 오면 띠를 그리고, 떠나면 지운다', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      final node = await pump(tester);
      expect(ring, findsNothing);

      node.requestFocus();
      await tester.pump();
      expect(ring, findsOneWidget);

      node.unfocus();
      await tester.pump();
      expect(ring, findsNothing);
    });

    testWidgets('손가락으로 쓸 때는 초점이 있어도 그리지 않는다', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      final node = await pump(tester);
      node.requestFocus();
      await tester.pump();
      expect(ring, findsNothing);

      // 자판을 쓰기 시작하면 그때 그린다.
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      await tester.pump();
      expect(ring, findsOneWidget);
    });

    testWidgets('아래 탭은 Tab으로 옮겨 다니면 초점 있는 탭에 띠가 생긴다', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      final tapped = <int>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          bottomNavigationBar:
              AppBottomNavBar(currentIndex: 2, onTap: tapped.add),
        ),
      ));
      await tester.pump();
      expect(find.byType(KeyboardFocusRing), findsNWidgets(5));
      expect(ring, findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ring, findsOneWidget);

      // Enter로 그 탭이 눌린다 - 띠를 그리느라 초점을 잃으면 안 눌린다.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, [0]);

      // Tab을 한 번 더 누르면 띠가 옆 탭으로 옮겨 간다.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ring, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, [0, 1]);
    });
  });
}
