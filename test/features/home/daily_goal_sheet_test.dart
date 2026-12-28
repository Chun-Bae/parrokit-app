// 하루 목표 바텀시트(사용자 요청 2026-12-02: "오늘 목표 정하기 꾸며봐").
//
// 실행: flutter test test/features/home/daily_goal_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_goal_text.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/daily_goal_sheet.dart';

void main() {
  int? result;
  var closed = false;

  Future<void> open(WidgetTester tester,
      {int goal = 5, int completed = 0}) async {
    result = null;
    closed = false;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [HomeTokens.light]),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<int>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => DailyGoalSheet(
                      initialGoal: goal, completedToday: completed),
                );
                closed = true;
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('지금 목표에서 시작하고, 그대로 두면 이대로 둔다고 적는다', (tester) async {
    await open(tester, goal: 7);
    expect(find.byKey(const ValueKey('daily-goal-value-7')), findsOneWidget);
    expect(find.text('이대로 둘게요'), findsOneWidget);
    await tapKey(tester, 'daily-goal-save');
    expect(result, 7);
  });

  testWidgets('−/+로 하나씩, 1 아래로 내려가지 않는다', (tester) async {
    await open(tester, goal: 1);
    await tapKey(tester, 'daily-goal-minus');
    expect(find.byKey(const ValueKey('daily-goal-value-1')), findsOneWidget);
    await tapKey(tester, 'daily-goal-plus');
    await tapKey(tester, 'daily-goal-plus');
    expect(find.byKey(const ValueKey('daily-goal-value-3')), findsOneWidget);
    expect(find.text('하루 3번으로 정하기'), findsOneWidget);
  });

  // −는 하나 줄인다(정리 잡 반복 835, `+ 1`↔`- 1` 바꾸기). 위 테스트는 목표가 1일
  // 때(꺼진 단추)만 −를 눌러서, −가 `goal + 1`로 올려도 통과했다.
  testWidgets('−를 누르면 하나 줄어든다', (tester) async {
    await open(tester, goal: 5);
    await tapKey(tester, 'daily-goal-minus');
    expect(find.byKey(const ValueKey('daily-goal-value-4')), findsOneWidget);
    await tapKey(tester, 'daily-goal-save');
    expect(result, 4);
  });

  testWidgets('100에서는 더 오르지 않는다', (tester) async {
    await open(tester, goal: 100);
    await tapKey(tester, 'daily-goal-plus');
    expect(find.byKey(const ValueKey('daily-goal-value-100')), findsOneWidget);
  });

  testWidgets('누르고 있으면 빠르게 오른다', (tester) async {
    await open(tester, goal: 5);
    final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('daily-goal-plus'))));
    await tester.pump(const Duration(milliseconds: 600)); // 길게 누르기 시작
    await tester.pump(const Duration(milliseconds: 500));
    await gesture.up();
    await tester.pumpAndSettle();
    final shown = tester
        .widgetList<Text>(find.byWidgetPredicate((w) =>
            w is Text &&
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('daily-goal-value-')))
        .single;
    expect(int.parse(shown.data!), greaterThan(7));
  });

  testWidgets('자주 쓰는 목표를 누르면 그 수가 되고 골라진다', (tester) async {
    await open(tester, goal: 5);
    for (final preset in dailyGoalPresets) {
      expect(find.byKey(ValueKey('daily-goal-preset-${preset.goal}')),
          findsOneWidget);
    }
    await tapKey(tester, 'daily-goal-preset-20');
    expect(find.byKey(const ValueKey('daily-goal-value-20')), findsOneWidget);
    final chip = tester.widget<Semantics>(find
        .descendant(
            of: find.byKey(const ValueKey('daily-goal-preset-20')),
            matching: find.byType(Semantics))
        .first);
    expect(chip.properties.selected, isTrue);
    await tapKey(tester, 'daily-goal-save');
    expect(result, 20);
  });

  // 제목 아래의 '하루에 몇 번 따라 말할까요?'와, 오늘 한 것이 없을 때의 '따라
  // 말하기 5번이면 오늘 목표 완료'는 큰 숫자('5 번 따라 말하기')와 같은 말이라
  // 뺐다(에뮬레이터, 12-28).
  testWidgets('오늘 한 것이 없으면 제목과 큰 숫자만 있다', (tester) async {
    await open(tester, goal: 5);
    expect(find.text(dailyGoalDialogTitle), findsOneWidget);
    expect(find.textContaining('몇 번'), findsNothing);
    expect(find.byKey(const ValueKey('daily-goal-hint')), findsNothing);
    expect(find.textContaining('오늘 목표 완료'), findsNothing);
    expect(find.text('번 따라 말하기'), findsOneWidget);
  });

  testWidgets('미리보기 칸은 목표만큼(10칸까지), 오늘 한 만큼 안내', (tester) async {
    int cells() => tester
        .widgetList(find.descendant(
            of: find.byKey(const ValueKey('daily-goal-preview')),
            matching: find.byType(AnimatedContainer)))
        .length;
    await open(tester, goal: 3, completed: 1);
    expect(cells(), 3);
    expect(find.text('오늘 1번 했어요 · 2번 더 하면 완료'), findsOneWidget);
    await tapKey(tester, 'daily-goal-preset-30');
    expect(cells(), 10);
  });

  // −/+는 그림뿐이라 화면 읽기에 이름 없는 단추로 나왔다(손님 눈 목록 6 '도',
  // 12-24 에뮬레이터).
  testWidgets('−/+ 단추는 화면 읽기에 이름이 있고 눌린다', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, goal: 1);
    expect(
        tester.getSemantics(find.bySemanticsLabel('한 번 늘리기')),
        containsSemantics(
            label: '한 번 늘리기',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true));
    // 더 못 줄이면 꺼진 단추로 읽는다.
    expect(
        tester.getSemantics(find.bySemanticsLabel('한 번 줄이기')),
        containsSemantics(
            label: '한 번 줄이기',
            isButton: true,
            hasEnabledState: true,
            isEnabled: false));
    tester.semantics.tap(find.semantics.byLabel('한 번 늘리기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('daily-goal-value-2')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('닫기는 아무것도 바꾸지 않는다', (tester) async {
    await open(tester, goal: 5);
    await tapKey(tester, 'daily-goal-plus');
    await tapKey(tester, 'daily-goal-close');
    expect(closed, isTrue);
    expect(result, isNull);
  });

  test('안내 글', () {
    // 오늘 한 것이 없으면 적지 않는다. 큰 숫자가 같은 말을 한다(12-28).
    expect(dailyGoalHint(goal: 5, completed: 0), isNull);
    expect(dailyGoalHint(goal: 5, completed: 2), '오늘 2번 했어요 · 3번 더 하면 완료');
    expect(dailyGoalHint(goal: 3, completed: 4), contains('벌써 채웠어요'));
  });
}
