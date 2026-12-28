// 학습 캘린더에 단어 복습 개수도 적는다(사용자 요청).
//
// 따라 말하기와 섞지 않는다. 하루 목표와 칸 색은 따라 말한 수로 재는데,
// 단어까지 그 수에 넣으면 단어만 넘겨도 '목표 완료'가 되어 버린다.
// 두 수를 나란히 적기만 한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_garden_preview.dart';

void main() {
  final now = DateTime(2026, 11, 21);

  Future<void> pump(
    WidgetTester tester, {
    Map<String, int> counts = const {},
    Map<String, int> words = const {},
    Map<String, int> goals = const {},
  }) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyGardenPreview(
              practiceCounts: counts,
              practiceGoals: goals,
              wordReviewCounts: words,
              dailyGoal: 5,
              now: now,
            ),
          ),
        ),
      ));

  testWidgets('그달 단어 복습 수를 적는다', (tester) async {
    await pump(tester, counts: const {
      '2026-11-20': 2,
    }, words: const {
      '2026-11-19': 4,
      '2026-11-20': 8,
      // 지난 달 것은 11월 수에 들어가지 않는다.
      '2026-10-30': 100,
    });

    expect(find.text('따라 말하기 2번'), findsOneWidget);
    expect(find.text('단어 복습 12개'), findsOneWidget);
  });

  testWidgets('복습한 단어가 없으면 그 칸을 적지 않는다', (tester) async {
    await pump(tester, counts: const {'2026-11-20': 2});

    expect(find.text('따라 말하기 2번'), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-month-words')), findsNothing);
  });

  testWidgets('날짜를 누르면 그날 복습한 단어 수도 적는다', (tester) async {
    await pump(tester,
        counts: const {'2026-11-20': 2}, words: const {'2026-11-20': 7});

    await tester.tap(find.byTooltip('11월 20일, 따라 말하기 2번, 단어 복습 7개'));
    await tester.pumpAndSettle();

    expect(find.text('11월 20일 · 따라 말하기 2 / 5번 · 단어 복습 7개'), findsOneWidget);
  });

  testWidgets('단어만 복습한 날은 목표 완료가 되지 않는다', (tester) async {
    await pump(tester, words: const {'2026-11-20': 50});

    // 따라 말한 수가 0이라 '목표 완료'가 아니다.
    expect(find.byTooltip('11월 20일, 따라 말하기 0번, 단어 복습 50개'), findsOneWidget);
    // 체크는 눈금의 것 하나뿐이다.
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  // 단어만 13개 복습한 날이 아무것도 안 한 날과 똑같이 보였다(12-29 아이폰).
  testWidgets('단어를 복습한 날에만 점을 찍는다', (tester) async {
    await pump(tester, counts: const {
      '2026-11-17': 5,
      '2026-11-19': 1,
    }, words: const {
      '2026-11-17': 3, // 목표도 채운 날
      '2026-11-18': 2, // 단어만 복습한 날
    });

    Color? dotOf(int day) {
      final dots = tester
          .widgetList<Container>(find.descendant(
              of: find.byWidgetPredicate((w) =>
                  w is Tooltip && (w.message ?? '').startsWith('11월 $day일,')),
              matching: find.byType(Container)))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.shape == BoxShape.circle);
      return dots.isEmpty ? null : dots.single.color;
    }

    expect(dotOf(17), Colors.white, reason: '진한 칸에서는 흰 점');
    expect(dotOf(18), isNotNull);
    expect(dotOf(18), isNot(Colors.white), reason: '옅은 칸에서 보여야 한다');
    expect(dotOf(19), isNull);
  });

  // 화면 크기와 글씨를 모두 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서 제목이
  // '학습 / 캘린 / 더'로 글자마다 꺾였다(손님 눈 목록 10 '푸', 12-24 에뮬레이터).
  testWidgets('좁고 글씨가 커도 제목은 한 줄이고 수는 화면 안에 있다', (tester) async {
    Future<Rect> titleAt(double width) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      await pump(tester,
          counts: const {'2026-11-21': 6}, words: const {'2026-11-21': 15});
      await tester.pump();
      return tester.getRect(find.text('학습 캘린더'));
    }

    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final wide = await titleAt(900);
    final narrow = await titleAt(320);
    expect(tester.takeException(), isNull);
    expect(narrow.height, wide.height, reason: '제목이 여러 줄로 꺾였다');

    expect(
        tester
            .getRect(find.byKey(const ValueKey('calendar-month-words')))
            .right,
        lessThanOrEqualTo(320));
  });
}
