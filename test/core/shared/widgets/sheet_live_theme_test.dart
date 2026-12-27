// 창이 떠 있는 동안 폰이 어두운 화면으로 바뀌면(배터리 절약, 해 질 때) 창도 따라
// 바뀐다(손님 눈 목록 25 '터2', 12-25).
//
// 홈은 앱 색 위에 자기 색을 얹어 쓴다. 그 화면에서 연 창은 열 때의 색을 베껴 두어,
// 뒤는 어두워지는데 적던 창만 밝게 남았다. 색을 바꾸느라 적던 글이 지워져도 안 된다.
//
// 실행: flutter test test/core/shared/widgets/sheet_live_theme_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

void main() {
  const homeBlue = Color(0xFF123456);

  Future<void> open(WidgetTester tester) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: Builder(builder: (context) {
        final app = Theme.of(context);
        return Theme(
          data: app.copyWith(
              colorScheme: app.colorScheme.copyWith(primary: homeBlue)),
          child: Scaffold(body: Builder(builder: (context) {
            page = context;
            return const SizedBox.expand();
          })),
        );
      }),
    ));
    unawaited(showAppSheet<void>(
      context: page,
      builder: (_) => const SizedBox(height: 200, child: TextField()),
    ));
    await tester.pumpAndSettle();
  }

  ThemeData inSheet(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(TextField)));

  testWidgets('창은 연 화면의 색을 쓴다', (tester) async {
    await open(tester);
    expect(inSheet(tester).colorScheme.primary, homeBlue);
  });

  testWidgets('떠 있는 동안 어두워지면 창도 어두워지고 적던 글은 남는다', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '적던 글');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(inSheet(tester).brightness, Brightness.dark);
    expect(find.text('적던 글'), findsOneWidget);
    final sheet = tester.widget<Material>(find
        .descendant(
            of: find.byType(BottomSheet), matching: find.byType(Material))
        .first);
    expect(sheet.color, AppTheme.dark.colorScheme.surface);

    // 다시 밝아지면 연 화면의 색으로 돌아온다.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(inSheet(tester).colorScheme.primary, homeBlue);
    expect(find.text('적던 글'), findsOneWidget);
  });

  test('적는 창의 단추 띠는 바탕을 따로 칠하지 않는다', () {
    final painted = RegExp(
        r'surface,\s*border:\s*Border\(top: BorderSide\(color: context\.tokens\.dividerSubtle');
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(files.length, greaterThan(100));
    expect([
      for (final file in files)
        if (painted.hasMatch(file.readAsStringSync())) file.path
    ], isEmpty, reason: '홈에서 연 어두운 창에서 그 띠만 푸르게 뜬다');
  });
}
