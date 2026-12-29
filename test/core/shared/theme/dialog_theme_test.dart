// 다크 대화상자 배경이 화면 바탕과 같아 가장자리가 안 보이던 것(5차).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';

void main() {
  test('다크 대화상자 배경은 화면 바탕과 다르고, 라이트는 그대로 바탕색', () {
    final dark = AppTheme.dark;
    expect(
        dark.dialogTheme.backgroundColor, isNot(dark.scaffoldBackgroundColor));
    final light = AppTheme.light;
    expect(light.dialogTheme.backgroundColor, light.colorScheme.surface);
  });

  // 사용자 결정(2026-12-14): 창의 제목·본문도 앱 글꼴이다. 전에는 글꼴 이름이
  // 없어 기기 기본 글꼴로 그려지고 단추만 앱 글꼴이었다.
  test('대화상자 제목과 본문은 앱 글꼴이다(라이트·다크)', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.dialogTheme.titleTextStyle?.fontFamily, 'IBMPlexSansKR');
      expect(theme.dialogTheme.contentTextStyle?.fontFamily, 'IBMPlexSansKR');
      expect(
          theme.textTheme.labelLarge?.fontFamily ??
              theme.textTheme.bodyMedium?.fontFamily,
          isNotNull);
    }
  });

  // 아이패드에서 안내 창이 화면 폭까지 늘어났다(12-29).
  testWidgets('창은 넓은 화면에서 560을 넘지 않고, 폰에서는 전과 같다', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (screen, width) in [
      (const Size(820, 1180), 560.0),
      (const Size(1180, 820), 560.0),
      (const Size(440, 956), 360.0),
    ]) {
      tester.view.physicalSize = screen;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(screen),
        theme: AppTheme.light,
        home: Scaffold(body: AlertDialog(content: Text('긴 안내 글 ' * 60))),
      ));
      expect(
          tester
              .getSize(find
                  .descendant(
                      of: find.byType(AlertDialog),
                      matching: find.byType(Material))
                  .first)
              .width,
          width,
          reason: '$screen');
    }
  });
}
