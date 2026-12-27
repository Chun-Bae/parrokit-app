// 색을 가득 채운 단추에 자판 초점이 왔을 때 테두리가 보이는지 본다.
//
// 채운 단추는 초점 덮개가 거의 안 보여, 홈의 '학습하기'·'오늘 복습'에 Tab이 서도
// 아무 표시가 없었다(손님 눈 목록 15 '피', 12-24 에뮬레이터).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/components/buttons/app_buttons_theme.dart';

void main() {
  final cs = AppTheme.light.colorScheme;

  Future<void> pump(WidgetTester tester, {FocusNode? first}) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(children: [
            FilledButton(
                focusNode: first, onPressed: () {}, child: const Text('가')),
            FilledButton(onPressed: () {}, child: const Text('나')),
          ]),
        ),
      ));

  BorderSide sideOf(WidgetTester tester, String label) {
    final material = tester.widget<Material>(find
        .descendant(
            of: find.widgetWithText(FilledButton, label),
            matching: find.byType(Material))
        .first);
    return (material.shape! as OutlinedBorder).side;
  }

  testWidgets('Tab으로 초점이 온 단추에만 테두리를 두른다', (tester) async {
    await pump(tester);
    expect(sideOf(tester, '가').style, BorderStyle.none);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(sideOf(tester, '가').width, 2);
    expect(sideOf(tester, '가').color, cs.onSurface);
    expect(sideOf(tester, '나').style, BorderStyle.none);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(sideOf(tester, '가').style, BorderStyle.none);
    expect(sideOf(tester, '나').width, 2);
  });

  testWidgets('손가락으로 쓸 때는 초점이 있어도 두르지 않는다', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
    addTearDown(() => FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.automatic);
    final node = FocusNode();
    addTearDown(node.dispose);
    await pump(tester, first: node);
    node.requestFocus();
    await tester.pumpAndSettle();
    expect(node.hasPrimaryFocus, isTrue);
    expect(sideOf(tester, '가').style, BorderStyle.none);
  });

  test('초점이 없으면 테두리가 없다', () {
    expect(filledButtonFocusSide(cs, <WidgetState>{}), isNull);
    expect(filledButtonFocusSide(cs, {WidgetState.pressed}), isNull);
  });

  // 홈의 '맨 위로'는 떠 있는 단추라 목록이 움직일 때마다 차례 속 자리가 바뀌어,
  // 한 바퀴 도는 동안 세 번이나 초점을 받았다(같은 날).
  test("홈의 '맨 위로'는 자판 차례에서 뺀다", () {
    final source = File('lib/features/home/dashboard/presentation/'
            'character_dashboard_screen.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    expect(
        source,
        contains("ExcludeFocus( child: FloatingActionButton.small( "
            "heroTag: 'dashboard-scroll-to-top'"));
  });
}
