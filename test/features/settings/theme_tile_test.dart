// 더보기 '테마' 줄(정리 잡 반복 494).
//
// 세 칸(시스템·라이트·다크)과 테마 값의 짝이 테스트에 없었다(13줄 전부 안 돎).
// 짝이 어긋나면 '다크'를 눌렀는데 라이트가 되거나, 지금 테마와 다른 칸이
// 골라져 보인다.
//
// 실행: flutter test test/features/settings/theme_tile_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/theme_tile.dart';

void main() {
  Future<List<ThemeMode>> pump(WidgetTester tester, ThemeMode value) async {
    final picked = <ThemeMode>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ThemeTile(value: value, onChanged: picked.add),
        ),
      ),
    ));
    await tester.pump();
    return picked;
  }

  int selected(WidgetTester tester) => tester
      .widget<AppSegmentedTabs>(find.byType(AppSegmentedTabs))
      .selectedIndex;

  testWidgets('칸은 시스템·라이트·다크 차례이고, 지금 테마의 칸이 골라져 있다', (tester) async {
    await pump(tester, ThemeMode.system);
    expect(
        tester
            .widgetList<Text>(find.descendant(
                of: find.byType(AppSegmentedTabs), matching: find.byType(Text)))
            .map((t) => t.data)
            .toList(),
        ['시스템', '라이트', '다크']);
    expect(selected(tester), 0);
    await pump(tester, ThemeMode.light);
    expect(selected(tester), 1);
    await pump(tester, ThemeMode.dark);
    expect(selected(tester), 2);
  });

  testWidgets('칸을 누르면 그 테마를 알린다', (tester) async {
    final picked = await pump(tester, ThemeMode.system);
    await tester.tap(find.text('다크'));
    await tester.tap(find.text('라이트'));
    await tester.tap(find.text('시스템'));
    await tester.pump();
    expect(picked, [ThemeMode.dark, ThemeMode.light, ThemeMode.system]);
  });

  // 갤럭시처럼 폭 360인 폰에서 글자를 키우면 '테마'가 '테/마'로 쪼개졌다
  // (안드로이드 점검 193번).
  testWidgets('폭 360에서 글자를 키워도 이름이 한 줄이고 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, ThemeMode.system);
    expect(tester.takeException(), isNull);
    final name = tester.renderObject<RenderParagraph>(find.text('테마'));
    expect(name.size.height, lessThan(name.text.style!.fontSize! * 1.3 * 2));
  });
}
