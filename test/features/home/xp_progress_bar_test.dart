// 홈 머리의 경험치 막대(사용자 요청 2026-12-01).
//
// 전에는 5px `LinearProgressIndicator`라 거의 안 보였고, XP를 받아도 막대가
// 툭 바뀌었다. 지금은 굵은 알약 꼴이고 차오르듯이 움직인다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/level_badge.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/xp_progress_bar.dart';

void main() {
  const barWidth = 300.0;

  Future<void> show(WidgetTester tester, double value) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: barWidth,
              child: XpProgressBar(
                  value: value, color: Colors.blue, track: Colors.black12),
            ),
          ),
        ),
      ));

  double fillWidth(WidgetTester tester) =>
      tester.getSize(find.byKey(const ValueKey('home-xp-fill'))).width;

  testWidgets('찬 만큼 채운다', (tester) async {
    await show(tester, 0.5);
    await tester.pumpAndSettle();
    expect(fillWidth(tester), closeTo(barWidth * 0.5, 0.5));
  });

  testWidgets('0이면 채운 쪽을 그리지 않는다', (tester) async {
    await show(tester, 0);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-xp-fill')), findsNothing);
    // 빈 막대는 남는다. 어디까지 차야 하는지는 보여야 한다.
    expect(find.byKey(const ValueKey('home-xp-bar')), findsOneWidget);
  });

  testWidgets('조금이라도 찼으면 알약 한 알만큼은 보인다', (tester) async {
    // 1 XP가 0처럼 보이면 받은 티가 안 난다.
    await show(tester, 0.001);
    await tester.pumpAndSettle();
    expect(fillWidth(tester), greaterThanOrEqualTo(12));
  });

  testWidgets('범위를 넘으면 잘라 쓴다', (tester) async {
    await show(tester, 1.7);
    await tester.pumpAndSettle();
    expect(fillWidth(tester), closeTo(barWidth, 0.5));

    await show(tester, -0.3);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-xp-fill')), findsNothing);

    await show(tester, double.nan);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-xp-fill')), findsNothing);
  });

  // 그림은 아래쪽 폭 계산이 어차피 잘라서 같다(겹치는 보장). 그런데 화면
  // 읽기는 값을 그대로 읽어서 **'170%'**라고 말했다. 그래서 앞에서 자른다.
  testWidgets('화면 읽기도 넘친 값을 읽지 않는다', (tester) async {
    final handle = tester.ensureSemantics();
    await show(tester, 1.7);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.byKey(const ValueKey('home-xp-bar'))),
        matchesSemantics(label: '경험치', value: '100%'));
    handle.dispose();
  });

  testWidgets('값이 바뀌면 툭 바뀌지 않고 차오른다', (tester) async {
    await show(tester, 0.2);
    await tester.pumpAndSettle();
    final before = fillWidth(tester);

    await show(tester, 0.8);
    // 막 시작했을 때는 아직 다 차지 않았다.
    await tester.pump(XpProgressBar.fillDuration ~/ 4);
    final midway = fillWidth(tester);
    expect(midway, greaterThan(before));
    expect(midway, lessThan(barWidth * 0.8 - 1));

    await tester.pumpAndSettle();
    expect(fillWidth(tester), closeTo(barWidth * 0.8, 0.5));
  });

  // 숫자는 늘 적혀 있지 않고, 막대를 누르면 작게 떴다가 사라진다
  // (사용자 요청 2026-12-02).
  testWidgets('누르면 숫자가 작게 떴다가 사라진다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: barWidth,
            child: XpProgressBar(
                value: 0.5,
                color: Colors.blue,
                track: Colors.black12,
                label: '13 / 25 XP'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('13 / 25 XP'), findsNothing, reason: '늘 적혀 있지 않다');

    await tester.tap(find.byKey(const ValueKey('home-xp-bar')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('13 / 25 XP'), findsOneWidget);

    await tester.pump(XpProgressBar.labelDuration + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('13 / 25 XP'), findsNothing, reason: '잠깐 떴다가 사라진다');
  });

  test('말풍선은 잠깐만 뜬다', () {
    // 위 검사는 이 상수만큼 기다리므로, 상수가 길어지면 함께 늘어나 못
    // 잡는다(반복 습관대로 걸어 봐서 알았다). '잠깐'을 따로 못 박는다.
    expect(XpProgressBar.labelDuration,
        lessThanOrEqualTo(const Duration(seconds: 3)));
  });

  testWidgets('글이 없으면 말풍선을 안 단다', (tester) async {
    await show(tester, 0.5);
    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets('레벨 배지는 Lv.N 한 덩어리로 적는다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: Center(child: LevelBadge(level: 3, color: Colors.blue))),
    ));
    // 화면 읽기와 다른 테스트가 이 글자로 찾는다.
    expect(find.text('Lv.3'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  test('홈 머리가 이 막대를 쓴다', () {
    final stage = File(
            'lib/features/home/dashboard/presentation/stage_preview_screen.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    expect(stage, contains('XpProgressBar('));
    expect(stage, contains('LevelBadge('));
    // 숫자 줄은 막대 아래에서 빠지고 말풍선 글이 됐다. 최고 레벨이면 숫자 대신
    // '최고 레벨'(2026-12-02).
    // 같은 글을 레벨 창도 적는다(12-27). 막대와 창이 `xpLabel` 하나를 쓴다.
    expect(stage, contains("label: xpLabel"));
    expect(stage, contains("String get xpLabel => !xpReady"));
    expect(stage, contains("최고 레벨 · 누적"));
    // 5px 막대로 되돌아가지 않는다.
    expect(stage.contains('LinearProgressIndicator('), isFalse);
  });
}
