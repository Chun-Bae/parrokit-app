// 글 상세의 공감·스크랩 버튼(5차). 공감은 수를 버튼에 함께 보인다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/features/community/board/presentation/widgets/board_action_tile.dart';

Widget _wrap(Widget child) =>
    MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('수를 주면 글자 옆에 함께 보인다', (tester) async {
    await tester.pumpWidget(_wrap(BoardActionTile(
      icon: Icons.thumb_up_outlined,
      label: '공감',
      count: 4,
      selected: false,
      accentColor: Colors.blue,
      onTap: () {},
    )));
    expect(find.text('공감 4'), findsOneWidget);
    expect(find.text('공감'), findsNothing);
  });

  testWidgets('수가 없으면 글자만 보인다(스크랩)', (tester) async {
    await tester.pumpWidget(_wrap(BoardActionTile(
      icon: Icons.bookmark_outline,
      label: '스크랩',
      selected: false,
      accentColor: Colors.blue,
      onTap: () {},
    )));
    expect(find.text('스크랩'), findsOneWidget);
  });

  testWidgets('0이어도 수를 보인다', (tester) async {
    await tester.pumpWidget(_wrap(BoardActionTile(
      icon: Icons.thumb_up_outlined,
      label: '공감',
      count: 0,
      selected: false,
      accentColor: Colors.blue,
      onTap: () {},
    )));
    expect(find.text('공감 0'), findsOneWidget);
  });

  testWidgets('누르면 알려 준다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(BoardActionTile(
      icon: Icons.thumb_up_outlined,
      label: '공감',
      count: 1,
      selected: true,
      accentColor: Colors.blue,
      onTap: () => taps++,
    )));
    await tester.tap(find.text('공감 1'));
    expect(taps, 1);
  });

  // 단추가 제 바탕을 칠해서 초점 덮개가 그 밑에 깔렸다. Tab이 '공감'·'스크랩'에 서도
  // 아무 표시가 없었다(손님 눈 목록 16 '레', 12-24 에뮬레이터).
  testWidgets('Tab으로 초점이 오면 띠가 보이고, Tab만으로는 눌리지 않는다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(BoardActionTile(
      icon: Icons.thumb_up_outlined,
      label: '공감',
      count: 1,
      selected: false,
      accentColor: Colors.blue,
      onTap: () => taps++,
    )));
    expect(_ringOf(tester, find.text('공감 1')).border, isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_ringOf(tester, find.text('공감 1')).border, isNotNull);
    expect(taps, 0);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}

BoxDecoration _ringOf(WidgetTester tester, Finder inside) => tester
    .widget<DecoratedBox>(find
        .descendant(
            of: find
                .ancestor(of: inside, matching: find.byType(KeyboardFocusRing))
                .first,
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox &&
                w.position == DecorationPosition.foreground))
        .first)
    .decoration as BoxDecoration;
