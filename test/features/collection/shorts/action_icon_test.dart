// 쇼츠 오른쪽 줄의 단추 하나(정리 잡 반복 439).
//
// '자동 넘김'·'자막'은 켜고 끄는 단추라 화면 읽기가 켜짐/꺼짐을 읽어야 한다
// (`toggle: true`). 다른 단추(연습 등)는 그냥 단추다. 켜지면 바탕이 주 색이 된다.
// 줄 전체의 켜짐/꺼짐은 shorts_controls_test가 본다. 여기서는 단추 하나를
// 따로 본다(누름·이름·바탕 색 포함). 단추 하나는 테스트 파일이 없었다.
//
// 실행: flutter test test/features/collection/shorts/action_icon_test.dart
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/collection/clip/shorts/presentation/widgets/action_icon.dart';

void main() {
  late int taps;
  setUp(() => taps = 0);

  final scheme = ColorScheme.fromSeed(seedColor: Colors.teal);

  Future<void> pump(WidgetTester tester,
          {bool active = false, bool toggle = false}) =>
      tester.pumpWidget(MaterialApp(
        theme: ThemeData(colorScheme: scheme),
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: ActionIcon(
              icon: Icons.subtitles_rounded,
              label: '자막',
              active: active,
              toggle: toggle,
              onTap: () => taps++,
            ),
          ),
        ),
      ));

  BoxDecoration circle(WidgetTester tester) => tester
      .widget<DecoratedBox>(find.byWidgetPredicate((w) =>
          w is DecoratedBox && w.position == DecorationPosition.background))
      .decoration as BoxDecoration;

  /// 자판 초점 띠. 초점이 없으면 테두리가 없다.
  BoxDecoration ring(WidgetTester tester) => tester
      .widget<DecoratedBox>(find.byWidgetPredicate((w) =>
          w is DecoratedBox && w.position == DecorationPosition.foreground))
      .decoration as BoxDecoration;

  testWidgets('이름을 아래 적고, 누르면 알린다', (tester) async {
    await pump(tester);
    expect(find.text('자막'), findsOneWidget);
    await tester.tap(find.text('자막'));
    expect(taps, 1);
  });

  testWidgets('켜고 끄는 단추면 화면 읽기가 켜짐/꺼짐을 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, toggle: true, active: true);
    var node = tester.getSemantics(find.byType(ActionIcon));
    // 두 번 적으면 '자막 자막'으로 읽힌다.
    expect(node.label, '자막');
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isToggled, Tristate.isTrue);
    // 없으면 아이폰은 '흐리게 표시됨'(못 누름)으로 읽는다.
    expect(node.flagsCollection.isEnabled, Tristate.isTrue);

    await pump(tester, toggle: true, active: false);
    node = tester.getSemantics(find.byType(ActionIcon));
    expect(node.flagsCollection.isToggled, Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('그냥 단추면 켜짐/꺼짐을 읽지 않는다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, toggle: false, active: true);
    final node = tester.getSemantics(find.byType(ActionIcon));
    expect(node.flagsCollection.isButton, isTrue);
    expect(node.flagsCollection.isToggled, Tristate.none);
    handle.dispose();
  });

  testWidgets('켜지면 바탕이 주 색, 꺼지면 어두운 반투명', (tester) async {
    await pump(tester, active: true);
    expect(circle(tester).color, scheme.primary);

    await pump(tester, active: false);
    expect(circle(tester).color, Colors.black.withValues(alpha: 0.38));
  });

  // 전에는 `GestureDetector`라 Tab이 건너뛰었다(손님 눈 목록 17 '에', 12-25
  // 에뮬레이터).
  testWidgets('Tab이 서면 흰 띠가 보이고, Enter로 누른다', (tester) async {
    await pump(tester, toggle: true);
    expect(ring(tester).border, isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect((ring(tester).border! as Border).top.color, Colors.white);
    expect(taps, 0, reason: 'Tab만으로는 눌리지 않는다');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, 1);
  });
}
