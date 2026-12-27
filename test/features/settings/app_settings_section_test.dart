// 더보기 '앱 설정' 칸(정리 잡 반복 500).
//
// 칸 자체(9줄 중 8줄)가 테스트에 없었다. 테마 줄과 테마 저장소(ThemeProvider)를
// 잇는 곳이 여기다. 줄은 저장소의 지금 테마를 골라 보이고, 다른 칸을 누르면
// 저장소에 넣어 앱 전체 테마가 바뀌고 다음 실행을 위해 적힌다. 연습 알림 줄도
// 같이 단다.
//
// 실행: flutter test test/features/settings/app_settings_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/app_settings_section.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/practice_reminder_tile.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/theme_tile.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ThemeProvider> pump(WidgetTester tester, ThemeMode start) async {
    final theme = ThemeProvider();
    addTearDown(theme.dispose);
    await theme.setTheme(start);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
            body: SingleChildScrollView(child: AppSettingsSection())),
      ),
    ));
    await tester.pumpAndSettle();
    return theme;
  }

  int selected(WidgetTester tester) => tester
      .widget<AppSegmentedTabs>(find.descendant(
          of: find.byType(ThemeTile), matching: find.byType(AppSegmentedTabs)))
      .selectedIndex;

  testWidgets('테마 줄과 연습 알림 줄을 단다, 테마 줄은 저장소의 지금 테마를 고른다', (tester) async {
    await pump(tester, ThemeMode.dark);
    expect(find.byType(ThemeTile), findsOneWidget);
    expect(find.byType(PracticeReminderTile), findsOneWidget);
    expect(selected(tester), 2);
  });

  testWidgets('칸을 누르면 저장소의 테마가 바뀌어 줄에도 보이고, 다음 실행을 위해 적힌다', (tester) async {
    final theme = await pump(tester, ThemeMode.system);
    expect(selected(tester), 0);

    await tester.tap(find.text('라이트'));
    await tester.pumpAndSettle();
    expect(theme.themeMode, ThemeMode.light);
    expect(selected(tester), 1, reason: '저장소를 지켜보고 다시 그린다');
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getInt(themeModePrefKey), ThemeMode.light.index);

    // 바깥(다른 화면)에서 바뀌어도 따라간다.
    await tester.runAsync(() => theme.setTheme(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(selected(tester), 2);
  });

  // 발음을 끄는 길이 없었다(손님 눈 목록 45 '초3', 12-27).
  testWidgets("'발음 보기'를 끄면 다음에 켜도 꺼져 있다", (tester) async {
    addTearDown(() => AppConfig.showPronunciation.value = true);
    await pump(tester, ThemeMode.system);
    bool on() => tester
        .widget<Switch>(find.byKey(const ValueKey('pronunciation-switch')))
        .value;
    expect(on(), isTrue);

    // 글자를 눌러도 바뀐다.
    await tester.tap(find.text('발음 보기'));
    await tester.pumpAndSettle();
    expect(on(), isFalse);

    AppConfig.showPronunciation.value = true;
    await tester.runAsync(AppConfig.loadFromPrefs);
    expect(AppConfig.showPronunciation.value, isFalse);

    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pronunciation-switch')));
    await tester.pumpAndSettle();
    expect(on(), isTrue);
    expect(AppConfig.showPronunciation.value, isTrue);
  });
}
