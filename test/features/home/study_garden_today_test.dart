// 학습 캘린더의 '오늘'은 그릴 때마다 다시 본다(5차 377).
//
// 전에는 화면을 만들 때 한 번만 정해서, 앱을 켜 둔 채 자정을 넘기면 새 날이
// '아직 오지 않은 날'로 흐리게 보이고 눌리지도 않았다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_garden_preview.dart';

/// 날짜 칸의 안내 말(Semantics label)을 찾는다.
String labelOf(WidgetTester tester, String contains) => tester
    .widgetList<Semantics>(find.byType(Semantics))
    .map((w) => w.properties.label ?? '')
    .firstWhere((label) => label.contains(contains), orElse: () => '');

Widget _garden({required DateTime now, Map<String, int> counts = const {}}) =>
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StudyGardenPreview(
            practiceCounts: counts,
            practiceGoals: const {},
            dailyGoal: 5,
            now: now,
          ),
        ),
      ),
    );

void main() {
  testWidgets('오늘 연습한 날은 아직 오지 않은 날이 아니다', (tester) async {
    await tester.pumpWidget(_garden(
      now: DateTime(2026, 11, 17, 9),
      counts: {'2026-11-17': 3},
    ));
    await tester.pumpAndSettle();

    expect(labelOf(tester, '11월 17일'), '11월 17일, 따라 말하기 3번');
  });

  testWidgets('앞으로 올 날은 아직 오지 않은 날이라고 말한다', (tester) async {
    await tester.pumpWidget(_garden(now: DateTime(2026, 11, 17, 9)));
    await tester.pumpAndSettle();

    expect(labelOf(tester, '11월 18일'), '11월 18일, 아직 오지 않은 날');
  });

  testWidgets('자정을 넘겨 다시 그리면 새 날이 오늘이 된다', (tester) async {
    await tester.pumpWidget(_garden(
      now: DateTime(2026, 11, 17, 23, 59),
      counts: {'2026-11-18': 2},
    ));
    await tester.pumpAndSettle();
    expect(labelOf(tester, '11월 18일'), '11월 18일, 아직 오지 않은 날');

    // 날이 바뀐 뒤 같은 화면을 다시 그린다(앱을 켜 둔 채 자정을 넘긴 경우).
    await tester.pumpWidget(_garden(
      now: DateTime(2026, 11, 18, 0, 1),
      counts: {'2026-11-18': 2},
    ));
    await tester.pumpAndSettle();
    expect(labelOf(tester, '11월 18일'), '11월 18일, 따라 말하기 2번');
  });

  // 달의 날수와 1일이 놓이는 요일 칸(정리 잡 반복 836, `+ 1`↔`- 1` 바꾸기).
  // 날수(`DateTime(연, 월 + 1, 0).day`)를 `월 - 1`로, 칸의 날짜(`index - offset + 1`)를
  // `- 1`로 바꿔도 통과했다 - 있던 테스트의 11월은 두 달 전(9월)과 날수가 같고,
  // 날짜가 어느 요일 칸에 놓이는지는 아무도 안 봤다. 뒤집히면 2월에 29~31일 칸이
  // 생기거나, 모든 날짜가 요일에서 두 칸 밀린다.
  testWidgets('2월은 28일까지만 있고, 1일은 제 요일 칸에 놓인다', (tester) async {
    await tester.pumpWidget(_garden(now: DateTime(2027, 2, 10, 9)));
    await tester.pumpAndSettle();

    final days = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .map((w) => w.properties.label ?? '')
        .where((label) => RegExp(r'^\d+월 \d+일,').hasMatch(label))
        .toList();
    expect(days, hasLength(28));
    expect(days.first, startsWith('2월 1일,'));
    expect(days.last, startsWith('2월 28일,'));

    // 2027-02-01은 월요일, 02-28은 일요일이다.
    Finder day(String label) => find.byWidgetPredicate(
        (w) => w is Semantics && (w.properties.label ?? '').startsWith(label));
    double x(Finder finder) => tester.getCenter(finder).dx;
    // 칸 가운데와 요일 글자 가운데는 격자 간격만큼 조금 어긋난다. 한 칸 폭이
    // 100을 넘으니 20 안이면 같은 칸이다.
    expect(x(day('2월 1일,')), closeTo(x(find.text('월')), 20));
    expect(x(day('2월 28일,')), closeTo(x(find.text('일')), 20));
    expect((x(find.text('월')) - x(find.text('일'))).abs(), greaterThan(60));
  });
}
