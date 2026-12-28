// 시각 고르기 시트(휠). Material 시계판 대화상자를 대신한다(5차).
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/app_time_picker_sheet.dart';

void main() {
  /// 창이 돌려준 값. 닫히기 전에는 비어 있다.
  late List<TimeOfDay?> returned;

  Future<void> open(WidgetTester tester,
      {TimeOfDay initial = const TimeOfDay(hour: 20, minute: 0)}) async {
    returned = [];
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => returned.add(await showAppTimePickerSheet(
              context: context,
              initial: initial,
              title: '알림 받을 시각',
            )),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(returned, isEmpty);
  }

  CupertinoDatePicker wheel(WidgetTester tester) =>
      tester.widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker));

  Future<void> done(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
    await tester.pumpAndSettle();
  }

  // 전에는 제목 옆에 바퀴가 가리키는 시각을 한 번 더 적었다(12-29).
  testWidgets('제목이 있고, 고른 시각은 바퀴에만 있다', (tester) async {
    await open(tester);
    expect(find.text('알림 받을 시각'), findsOneWidget);
    expect(find.text('오후 8:00'), findsNothing);
    final at = wheel(tester).initialDateTime;
    expect((at.hour, at.minute), (20, 0));
  });

  // 1분씩이라 8시에서 8시 30분까지 서른 칸을 돌려야 했다(12-29).
  testWidgets('분은 5분씩 돌고, 한 칸 돌리면 5분 뒤다', (tester) async {
    await open(tester);
    expect(wheel(tester).minuteInterval, 5);
    await tester.drag(find.byType(CupertinoPicker).at(1), const Offset(0, -32));
    await tester.pumpAndSettle();
    await done(tester);
    expect(returned, [const TimeOfDay(hour: 20, minute: 5)]);
  });

  // 전에 1분 단위로 정한 시각을 그대로 넣으면 바퀴가 열리지 않는다.
  for (final (hour, minute, want) in [(22, 48, 45), (23, 59, 55), (0, 4, 0)]) {
    testWidgets('$hour시 $minute분으로 정해 뒀으면 $want분에서 시작한다', (tester) async {
      await open(tester, initial: TimeOfDay(hour: hour, minute: minute));
      expect(tester.takeException(), isNull);
      await done(tester);
      expect(returned, [TimeOfDay(hour: hour, minute: want)]);
    });
  }

  // 폰을 24시간제로 쓰는데 바퀴에도 오전·오후 칸이 있었다(손님 눈 목록 10 '느',
  // 12-24 에뮬레이터).
  testWidgets('24시간제 폰에서는 바퀴도 24시간으로 돈다', (tester) async {
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
    addTearDown(tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    await open(tester);
    expect(find.textContaining('오전'), findsNothing);
    expect(find.textContaining('오후'), findsNothing);
    expect(wheel(tester).use24hFormat, isTrue);
  });

  testWidgets('12시간제 폰에서는 바퀴에 오전·오후가 남는다', (tester) async {
    await open(tester);
    expect(wheel(tester).use24hFormat, isFalse);
  });

  testWidgets('이 시각으로를 누르면 고른 시각이 돌아온다', (tester) async {
    await open(tester, initial: const TimeOfDay(hour: 7, minute: 5));
    await done(tester);
    expect(find.text('알림 받을 시각'), findsNothing);
    expect(returned, [const TimeOfDay(hour: 7, minute: 5)]);
  });

  testWidgets('취소하면 아무것도 돌려주지 않는다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('time-sheet-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('알림 받을 시각'), findsNothing);
    expect(returned, [null]);
  });

  testWidgets('시계판 대화상자(Material showTimePicker)를 쓰지 않는다', (tester) async {
    await open(tester);
    // 예전에는 시계판·숫자 입력 전환이 있는 큰 대화상자였다(사용자 의견).
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('OK'), findsNothing);
  });
}
