// 제작 화면 '고르기' 창의 아래 끝(안드로이드 점검 12-22).
//
// 시트는 화면 아래 끝까지 깔린다. 창이 아래 시스템 줄(안드로이드 세 단추
// 48dp·아이폰 홈 막대 34pt)을 비우지 않아, 목록 끝의 줄이 그 밑에 깔려
// 가리고 눌리지 않았다. 다른 시트들은 SafeArea로 비운다.
//
// 실행: flutter test test/features/content_studio/studio_choice_sheet_inset_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';

void main() {
  const screen = Size(400, 800);
  const navBar = 48.0;

  Future<void> pumpSheet(WidgetTester tester, {required int rows}) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: navBar);
    tester.view.viewPadding = const FakeViewPadding(bottom: navBar);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: StudioChoiceSheet<int>(
            title: '고르기',
            items: List.generate(rows, (i) => i),
            nameOf: (i) => '항목 $i',
            descriptionOf: (i) => '설명 $i',
            isSelected: (_, i) => i == 0,
            accent: Colors.blue,
            onPick: (_) {},
          ),
        ),
      ),
    ));
  }

  double bottomOf(WidgetTester tester, String text) => tester
      .getRect(
          find.ancestor(of: find.text(text), matching: find.byType(ListTile)))
      .bottom;

  testWidgets('줄이 몇 안 되는 창의 마지막 줄이 아래 시스템 줄 위에 있다', (tester) async {
    await pumpSheet(tester, rows: 3);
    expect(bottomOf(tester, '항목 2'), lessThanOrEqualTo(screen.height - navBar));
  });

  testWidgets('긴 목록을 끝까지 내려도 마지막 줄이 아래 시스템 줄 위에 있다', (tester) async {
    await pumpSheet(tester, rows: 30);
    // 줄이 많아도 화면의 85%까지만 크고 그 안에서 구른다.
    expect(tester.getSize(find.byType(StudioChoiceSheet<int>)).height,
        screen.height * 0.85);
    await tester.scrollUntilVisible(find.text('항목 29'), 200);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(
        bottomOf(tester, '항목 29'), lessThanOrEqualTo(screen.height - navBar));
  });
}
