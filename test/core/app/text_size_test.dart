// 글자 크기 고르기(2026-12-09 사용자 요청).
//
// - 더보기 > 앱 > 글자 크기: 시스템·작게(0.9)·보통(1.0)·크게(1.15)
// - '시스템'이면 기기 값을 따르되 0.85 ~ 1.3배 안으로 묶는다. 아이폰 손쉬운
//   사용의 큰 글자는 세 배 넘게 커지는데 그러면 화면이 무너진다
// - 높이를 숫자로 박아 둔 머리줄(보관함·커뮤니티 탭 줄 등)은 글줄 수만큼
//   늘어난 높이를 더한다. 큰 글자에서 아래가 잘렸다
//
// 실행: flutter test test/core/app/text_size_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/app.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/core/shared/widgets/tiered_header.dart';
import 'package:parrokit/core/state/provider/theme_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/app_settings_section.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/text_size_tile.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

double _scaleOf(TextScaler scaler) => scaler.scale(10) / 10;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('배율', () {
    test('고른 크기의 배율. 시스템은 기기 값을 쓴다', () {
      expect(appTextScaleOf(AppTextSize.system), isNull);
      expect(appTextScaleOf(AppTextSize.small), 0.9);
      expect(appTextScaleOf(AppTextSize.normal), 1.0);
      expect(appTextScaleOf(AppTextSize.large), 1.15);
    });

    test('시스템이면 기기 값을 0.85 ~ 1.3 안으로 묶는다', () {
      expect(minAppTextScale, 0.85);
      expect(maxAppTextScale, 1.3);
      double sys(double device) => _scaleOf(
          appTextScaler(AppTextSize.system, TextScaler.linear(device)));
      expect(sys(3.1), closeTo(1.3, 1e-9), reason: '손쉬운 사용 최대');
      expect(sys(1.3), closeTo(1.3, 1e-9));
      expect(sys(1.1), closeTo(1.1, 1e-9), reason: '한계 안이면 그대로');
      expect(sys(1.0), closeTo(1.0, 1e-9));
      expect(sys(0.85), closeTo(0.85, 1e-9));
      expect(sys(0.5), closeTo(0.85, 1e-9));
    });

    test('직접 고르면 기기 값과 상관없이 그 배율이다', () {
      for (final device in [0.8, 1.0, 3.1]) {
        final d = TextScaler.linear(device);
        expect(
            _scaleOf(appTextScaler(AppTextSize.small, d)), closeTo(0.9, 1e-9));
        expect(
            _scaleOf(appTextScaler(AppTextSize.normal, d)), closeTo(1.0, 1e-9));
        expect(
            _scaleOf(appTextScaler(AppTextSize.large, d)), closeTo(1.15, 1e-9));
      }
    });

    test('앱 전체 화면 정보: 배율을 바꾸고 음수 키보드 높이를 0으로 거른다', () {
      const media = MediaQueryData(
        textScaler: TextScaler.linear(3),
        viewInsets: EdgeInsets.only(bottom: -9732.9),
        padding: EdgeInsets.only(top: 24),
      );
      final out = appMediaData(media, AppTextSize.system);
      expect(_scaleOf(out.textScaler), closeTo(1.3, 1e-9));
      expect(out.viewInsets, EdgeInsets.zero);
      expect(out.padding, media.padding, reason: '다른 값은 건드리지 않는다');
      expect(_scaleOf(appMediaData(media, AppTextSize.large).textScaler),
          closeTo(1.15, 1e-9));
    });
  });

  group('저장', () {
    test('저장된 번호를 읽는다. 없거나 모르는 번호면 시스템', () {
      expect(textSizeFromPref(null), AppTextSize.system);
      expect(textSizeFromPref(0), AppTextSize.system);
      expect(textSizeFromPref(1), AppTextSize.small);
      expect(textSizeFromPref(2), AppTextSize.normal);
      expect(textSizeFromPref(3), AppTextSize.large);
      expect(textSizeFromPref(-1), AppTextSize.system);
      expect(textSizeFromPref(AppTextSize.values.length), AppTextSize.system);
    });

    test('고른 크기를 적고 다음 실행에 읽는다', () async {
      final a = ThemeProvider();
      await a.setTextSize(AppTextSize.large);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(textSizePrefKey), AppTextSize.large.index);
      expect(textSizePrefKey, 'textSize');

      final b = ThemeProvider();
      await b.loadTheme();
      expect(b.textSize, AppTextSize.large);
    });

    test('바꾸면 지켜보는 곳에 알린다', () async {
      final p = ThemeProvider();
      var told = 0;
      p.addListener(() => told++);
      await p.setTextSize(AppTextSize.small);
      expect(told, 1);
      expect(p.textSize, AppTextSize.small);
    });
  });

  group('설정 줄', () {
    Future<ThemeProvider> pump(WidgetTester tester) async {
      final theme = ThemeProvider();
      addTearDown(theme.dispose);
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
            of: find.byType(TextSizeTile),
            matching: find.byType(AppSegmentedTabs)))
        .selectedIndex;

    testWidgets('앱 칸에 글자 크기 줄이 있고 네 칸이다', (tester) async {
      await pump(tester);
      expect(find.text('글자 크기'), findsOneWidget);
      for (final label in ['작게', '보통', '크게']) {
        expect(
            find.descendant(
                of: find.byType(TextSizeTile), matching: find.text(label)),
            findsOneWidget);
      }
      expect(selected(tester), 0, reason: '처음에는 시스템');
    });

    testWidgets('칸을 누르면 저장소에 넣고 적는다', (tester) async {
      final theme = await pump(tester);
      await tester.tap(find.text('크게'));
      await tester.pumpAndSettle();
      expect(theme.textSize, AppTextSize.large);
      expect(selected(tester), 3);
      final prefs = await tester.runAsync(SharedPreferences.getInstance);
      expect(prefs!.getInt(textSizePrefKey), AppTextSize.large.index);

      await tester.tap(find.text('작게'));
      await tester.pumpAndSettle();
      expect(theme.textSize, AppTextSize.small);
      expect(selected(tester), 1);
    });

    testWidgets('좁은 폰에서 가장 큰 글자여도 줄이 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(
              size: Size(375, 812), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextSizeTile(value: AppTextSize.system, onChanged: (_) {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('글자 크기'), findsOneWidget);
    });
  });

  // 화면·글씨를 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서는 고르개가 제목 옆
  // 좁은 틈에 끼어 '시스템'이 절반 아래로 줄었다(손님 눈 목록 12 '크', 12-24).
  group('좁을 때의 글자 크기 줄', () {
    Future<void> at(WidgetTester tester, double width, double scale) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
              size: Size(width, 700), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextSizeTile(value: AppTextSize.system, onChanged: (_) {}),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('좁고 글씨가 크면 고르개를 아랫줄로 내리고 칸 글자를 제 크기로 둔다', (tester) async {
      await at(tester, 320, 1.3);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('글자 크기'));
      final control = tester.getRect(find.descendant(
          of: find.byType(TextSizeTile),
          matching: find.byType(AppSegmentedTabs)));
      expect(control.top, greaterThanOrEqualTo(title.bottom));
      expect(control.width, closeTo(320 - 32, 0.5), reason: '줄 너비를 다 쓴다');
    });

    testWidgets('넓으면 전처럼 한 줄이다', (tester) async {
      await at(tester, 411, 1.0);
      final title = tester.getRect(find.text('글자 크기'));
      final control = tester.getRect(find.descendant(
          of: find.byType(TextSizeTile),
          matching: find.byType(AppSegmentedTabs)));
      expect(control.left, greaterThan(title.right));
      expect((control.center.dy - title.center.dy).abs(), lessThan(1));
    });

    test('내리는 문턱', () {
      expect(TextSizeTile.stacksAt(288, 1.3), isTrue); // 320dp 폰, 큰 글씨
      expect(TextSizeTile.stacksAt(328, 1.3), isTrue); // 360dp 폰, 큰 글씨
      expect(TextSizeTile.stacksAt(288, 1.0), isTrue); // 320dp 폰
      expect(TextSizeTile.stacksAt(328, 1.0), isFalse); // 360dp 폰
      expect(TextSizeTile.stacksAt(379, 1.15), isFalse); // 411dp 폰, '크게'
    });
  });

  group('머리줄 높이', () {
    test('글줄마다 늘어난 만큼 더하고, 기본보다 작으면 그대로', () {
      expect(headerLineHeight, 22);
      expect(textGrowth(const TextScaler.linear(1.0)), 0);
      expect(textGrowth(const TextScaler.linear(0.85)), 0);
      expect(textGrowth(const TextScaler.linear(1.3)), closeTo(6.6, 1e-9));
      expect(textGrowth(const TextScaler.linear(1.3), lines: 3),
          closeTo(19.8, 1e-9));

      const tier = HeaderTier(height: 82, textLines: 2, child: SizedBox());
      expect(tier.scaledFor(const TextScaler.linear(1.3)).height,
          closeTo(82 + 13.2, 1e-9));
      expect(tier.scaledFor(TextScaler.noScaling).height, 82);
      expect(tier.scaledFor(const TextScaler.linear(0.9)).height, 82);
      const sticky = HeaderTier(height: 48, sticky: true, child: SizedBox());
      expect(sticky.scaledFor(const TextScaler.linear(1.3)).sticky, isTrue);
    });

    testWidgets('접히는 머리줄은 큰 글자에서 높아진다', (tester) async {
      Future<double> headerHeight(double scale) async {
        await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: TieredHeaderScroll(
                tiers: const [
                  HeaderTier(height: 56, child: Text('제목')),
                  HeaderTier(height: 82, textLines: 2, child: Text('탭')),
                ],
                body: ListView(
                  padding: EdgeInsets.zero,
                  children: const [
                    SizedBox(key: ValueKey('first'), height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ));
        await tester.pump();
        // 본문 첫 줄이 머리줄 바로 아래에서 시작한다.
        return tester.getTopLeft(find.byKey(const ValueKey('first'))).dy;
      }

      expect(await headerHeight(1.0), 138);
      expect(await headerHeight(1.3), closeTo(138 + 6.6 * 3, 1e-6));
    });
  });
}
