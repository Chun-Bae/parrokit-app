// 아이패드처럼 넓은 화면의 탭 바와 홈 구조(2026-12-09, 사용자 요청).
//
// - 탭 바: 아이패드에서는 iOS 기본 탭 바가 이름만 그려서 아이콘이 없었다.
//   가장 짧은 변이 600 이상이면 직접 그린 바(아이콘 있음)를 폭 520 안에 쓴다
// - 홈: 폭이 800 이상이면 두 칸(무대 | 기록)으로 나눈다. 왼쪽 무대 칸은
//   아이폰 폭쯤(380~480)이다
// - 시트: 가장 짧은 변이 700 이상이면 바닥 시트 대신 가운데 카드(폭 560)로
//   띄운다. 카드 안에서는 키보드 높이·안전 영역이 0으로 보인다
// - 키보드 높이가 음수로 오면 0으로 본다(아이패드에서 오류 화면이 됐다)
//
// 실행: flutter test test/core/app/tablet_layout_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_glass_navbar/native_glass_navbar.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/character_dashboard_screen.dart';

// 논리 픽셀. 아이폰 17 Pro Max, 아이패드 미니·11인치·13인치(세로).
const _phone = Size(440, 956);
const _mini = Size(744, 1133);
const _pad11 = Size(834, 1210);
const _pad13 = Size(1032, 1376);

void main() {
  group('탭 바', () {
    test('가장 짧은 변이 600 이상이면 직접 그린 바를 쓴다', () {
      expect(usesDrawnNavBar(_phone), isFalse);
      expect(usesDrawnNavBar(_mini), isTrue);
      expect(usesDrawnNavBar(_pad13), isTrue);
      // 가로로 돌려도 같다.
      expect(usesDrawnNavBar(_pad13.flipped), isTrue);
      expect(usesDrawnNavBar(_phone.flipped), isFalse);
      expect(usesDrawnNavBar(const Size(375, 1376)), isFalse);
      expect(usesDrawnNavBar(const Size(600, 900)), isTrue, reason: '딱 600');
      expect(usesDrawnNavBar(const Size(599, 900)), isFalse);
    });

    /// [device]는 기기 화면 크기. 안 주면 앱이 화면을 다 쓴다.
    Future<void> pumpBar(WidgetTester tester, Size size, {Size? device}) async {
      tester.view.display.size = device ?? size;
      tester.view.display.devicePixelRatio = 1;
      addTearDown(tester.view.display.reset);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: AppBottomNavBar(currentIndex: 2, onTap: (_) {}),
        ),
      ));
      await tester.pump();
    }

    testWidgets('아이패드에서는 아이콘과 이름이 다 보이고 폭이 520을 넘지 않는다', (tester) async {
      await pumpBar(tester, _pad13);
      expect(find.byType(NativeGlassNavBar), findsNothing);
      // 고른 칸(홈)만 채운 그림이고 나머지는 테두리 그림이다(12-28).
      for (final icon in [
        Icons.play_circle_outline_rounded,
        Icons.people_outline_rounded,
        Icons.home_rounded,
        Icons.inventory_2_outlined,
        Icons.more_horiz_rounded,
      ]) {
        expect(find.byIcon(icon), findsOneWidget);
      }
      for (final label in ['쇼츠', '커뮤니티', '홈', '보관함', '더보기']) {
        expect(find.text(label), findsOneWidget);
      }
      // 바는 가운데에 있고 화면 폭을 다 쓰지 않는다.
      final left = tester.getTopLeft(find.text('쇼츠')).dx;
      final right = tester.getTopRight(find.text('더보기')).dx;
      // 520은 tabletNavBarMaxWidth다. 상수를 그대로 쓰면 상수가 바뀌어도
      // 테스트가 따라 바뀌어 못 잡으므로 숫자로 적는다.
      expect(tabletNavBarMaxWidth, 520);
      expect(right - left, lessThan(520));
      expect((left + right) / 2, closeTo(_pad13.width / 2, 12));
    });

    // 흰 캡슐이 쇼츠의 검은 영상 위에서 혼자 떠 보였다(12-28).
    testWidgets('쇼츠 탭에서는 밝은 화면이어도 어두운 막대로 그린다', (tester) async {
      Color barColor() => (tester
              .widgetList<DecoratedBox>(find.descendant(
                  of: find.byType(AppBottomNavBar),
                  matching: find.byType(DecoratedBox)))
              .first
              .decoration as BoxDecoration)
          .color!;

      await pumpBar(tester, _pad13);
      expect(barColor(), AppTheme.light.colorScheme.surface);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: AppBottomNavBar(
              currentIndex: AppBottomNavBar.shortsTab, onTap: (_) {}),
        ),
      ));
      await tester.pump();
      expect(barColor(), AppTheme.dark.colorScheme.surface);
      expect(barColor(), isNot(AppTheme.light.colorScheme.surface));
    });

    testWidgets('아이폰에서는 전처럼 기본 탭 바에 맡긴다', (tester) async {
      await pumpBar(tester, _phone);
      expect(find.byType(NativeGlassNavBar), findsOneWidget);
    });

    // 기본 탭 바는 아이패드에서 제 칸보다 위로 솟아, 창이 뜨면 그 띠만 밝게
    // 남고 '글쓰기' 단추가 막대에 닿았다(12-29).
    testWidgets('아이패드에서 창을 폰 폭으로 줄여도 직접 그린 바를 쓴다', (tester) async {
      await pumpBar(tester, const Size(375, 1140), device: _pad11);
      expect(find.byType(NativeGlassNavBar), findsNothing);
      expect(find.byIcon(Icons.home_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // 직접 그리는 막대(안드로이드, iOS 26 아래)는 눕힌 폰에서 화면 너비를 다
    // 덮어 아래 내용을 가렸다(에뮬레이터에서 봄, 12-28). 태블릿처럼 폭을 묶는다.
    testWidgets('눕힌 폰에서도 직접 그린 막대는 520을 넘지 않고 가운데에 있다', (tester) async {
      await pumpBar(tester, _phone.flipped);
      expect(find.byType(NativeGlassNavBar), findsOneWidget);
      final left = tester.getTopLeft(find.text('쇼츠')).dx;
      final right = tester.getTopRight(find.text('더보기')).dx;
      expect(right - left, lessThan(520));
      expect((left + right) / 2, closeTo(_phone.flipped.width / 2, 12));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('세로로 든 폰에서는 전처럼 화면 너비를 쓴다', (tester) async {
      await pumpBar(tester, _phone);
      final left = tester.getTopLeft(find.text('쇼츠')).dx;
      final right = tester.getTopRight(find.text('더보기')).dx;
      // 양쪽 여백(16)과 칸 안의 여백을 빼고도 화면의 대부분을 쓴다.
      expect(right - left, greaterThan(_phone.width * 0.7));
      expect(right, lessThanOrEqualTo(_phone.width));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('홈 두 칸', () {
    test('폭이 800 이상이면 두 칸이다', () {
      expect(usesWideDashboard(_phone), isFalse);
      expect(usesWideDashboard(_mini), isFalse, reason: '미니 세로는 한 줄');
      expect(usesWideDashboard(_pad11), isTrue);
      expect(usesWideDashboard(_pad13), isTrue);
      expect(usesWideDashboard(_mini.flipped), isTrue, reason: '미니 가로');
      expect(usesWideDashboard(const Size(800, 600)), isTrue, reason: '딱 800');
      expect(usesWideDashboard(const Size(799, 600)), isFalse);
    });

    test('무대 칸은 화면의 44%이되 380~480 안이다', () {
      expect(wideDashboardStageWidth(800), 380, reason: '352 → 아래 한계');
      expect(wideDashboardStageWidth(1000), closeTo(440, 0.001));
      expect(wideDashboardStageWidth(_pad13.width), closeTo(454.08, 0.001));
      expect(wideDashboardStageWidth(1376), 480, reason: '605 → 위 한계');
    });
  });

  group('시트를 가운데 카드로', () {
    setUp(() => openAppSheetCount.value = 0);

    test('가장 짧은 변이 700 이상이면 가운데 카드다', () {
      expect(usesCenteredSheet(_phone), isFalse);
      expect(usesCenteredSheet(_mini), isTrue);
      expect(usesCenteredSheet(_pad13), isTrue);
      expect(usesCenteredSheet(_pad13.flipped), isTrue);
      // 13인치를 반으로 나눠 띄운 창(678)은 바닥 시트 그대로다.
      expect(usesCenteredSheet(const Size(678, 1024)), isFalse);
      expect(usesCenteredSheet(const Size(700, 900)), isTrue, reason: '딱 700');
      expect(usesCenteredSheet(const Size(699, 900)), isFalse);
    });

    Future<BuildContext> pumpHost(
      WidgetTester tester,
      Size size, {
      EdgeInsets viewInsets = EdgeInsets.zero,
      EdgeInsets padding = EdgeInsets.zero,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(viewInsets: viewInsets, padding: padding),
          child: child!,
        ),
        home: Builder(builder: (context) {
          ctx = context;
          return const Scaffold(body: SizedBox.expand());
        }),
      ));
      return ctx;
    }

    testWidgets('아이패드에서는 바닥 시트가 아니라 폭 560 카드가 화면 가운데에 뜬다', (tester) async {
      final ctx = await pumpHost(tester, _pad13);
      final future = showAppSheet<void>(
        context: ctx,
        // 내용이 좁아도 카드 폭은 그대로여야 한다.
        builder: (_) => const SizedBox(
          key: ValueKey('body'),
          width: 120,
          height: 300,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(openAppSheetCount.value, 1, reason: '카드가 떠 있어도 탭 바를 숨긴다');

      // 카드는 내용을 감싼 가장 가까운 Material이다.
      final card = tester.getRect(find
          .ancestor(
            of: find.byKey(const ValueKey('body')),
            matching: find.byType(Material),
          )
          .first);
      expect(centeredSheetWidth, 560);
      expect(card.width, 560);
      expect(card.center.dx, closeTo(_pad13.width / 2, 0.5));
      // 바닥에 붙지 않는다. 위아래로 남는 자리가 같다.
      expect(card.bottom, lessThan(_pad13.height - 100));
      expect(card.center.dy, closeTo(_pad13.height / 2, 1));

      Navigator.of(ctx, rootNavigator: true).pop();
      await tester.pumpAndSettle();
      await future;
      expect(openAppSheetCount.value, 0);
    });

    testWidgets('카드 안에서는 키보드 높이와 안전 영역이 0으로 보인다', (tester) async {
      // 시트 내용은 바닥 시트용이라 스스로 키보드 높이만큼 아래를 띄운다.
      // 카드는 Dialog가 이미 키보드를 피하므로 두 번 띄우면 안 된다.
      final ctx = await pumpHost(
        tester,
        _pad13,
        viewInsets: const EdgeInsets.only(bottom: 400),
        padding: const EdgeInsets.only(top: 24, bottom: 20),
      );
      late EdgeInsets seenInsets;
      late EdgeInsets seenPadding;
      showAppSheet<void>(
        context: ctx,
        builder: (context) {
          seenInsets = MediaQuery.viewInsetsOf(context);
          seenPadding = MediaQuery.paddingOf(context);
          return const SizedBox(key: ValueKey('body'), height: 300);
        },
      );
      await tester.pumpAndSettle();

      expect(seenInsets, EdgeInsets.zero);
      expect(seenPadding.bottom, 0);
      expect(seenPadding.top, 0);
      // 카드 자체는 키보드 위로 올라가 있다.
      final body = tester.getRect(find.byKey(const ValueKey('body')));
      expect(body.bottom, lessThan(_pad13.height - 400));
    });

    testWidgets('낮게 뜨던 시트(fullHeight: false)는 카드에서도 화면의 9/16을 넘지 않는다',
        (tester) async {
      final ctx = await pumpHost(tester, _pad13);
      showAppSheet<void>(
        context: ctx,
        fullHeight: false,
        builder: (_) => const SingleChildScrollView(
          key: ValueKey('scroll'),
          child: SizedBox(height: 5000),
        ),
      );
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byKey(const ValueKey('scroll')));
      expect(box.height, lessThanOrEqualTo(_pad13.height * 9 / 16));
      expect(box.height, greaterThan(_pad13.height * 0.5));
    });

    testWidgets('dismissible을 끄면 카드 바깥을 눌러도 닫히지 않는다', (tester) async {
      final ctx = await pumpHost(tester, _pad13);
      showAppSheet<void>(
        context: ctx,
        dismissible: false,
        builder: (_) => const SizedBox(height: 200, child: Text('잠금')),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('잠금'), findsOneWidget);
    });

    testWidgets('바깥을 누르면 닫힌다(기본)', (tester) async {
      final ctx = await pumpHost(tester, _pad13);
      showAppSheet<void>(
        context: ctx,
        builder: (_) => const SizedBox(height: 200, child: Text('열림')),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('열림'), findsNothing);
      expect(openAppSheetCount.value, 0);
    });

    testWidgets('아이폰에서는 전처럼 바닥 시트다', (tester) async {
      final ctx = await pumpHost(tester, _phone);
      showAppSheet<void>(
        context: ctx,
        builder: (_) => const SizedBox(height: 200, child: Text('바닥')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      // 바닥에 붙어 있다.
      expect(tester.getRect(find.byType(BottomSheet)).bottom, _phone.height);
    });
  });

  group('음수 키보드 높이', () {
    test('음수인 쪽만 0으로 바꾼다', () {
      // 아이패드 시뮬레이터에서 실제로 온 값이다.
      expect(
        nonNegativeInsets(const EdgeInsets.fromLTRB(0, 0, 0, -9732.9)),
        EdgeInsets.zero,
      );
      expect(
        nonNegativeInsets(const EdgeInsets.fromLTRB(-1, 2, -3, 336)),
        const EdgeInsets.fromLTRB(0, 2, 0, 336),
      );
      const normal = EdgeInsets.only(bottom: 336);
      expect(nonNegativeInsets(normal), normal);
    });
  });
}
