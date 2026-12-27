// 적던 글이 있는 바닥 창은 끌어내려 닫을 때도 묻는다(손님 눈 목록 25 '어2', 12-25).
//
// 뒤로와 창 밖 누르기는 '쓰던 내용을 버릴까요?'를 묻는데, 끌어내리면 말없이
// 사라졌다. Flutter의 바닥 창이 끌어내릴 때 PopScope를 거치지 않아서다.
//
// 실행: flutter test test/core/shared/widgets/sheet_drag_draft_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';

void main() {
  late List<Object?> results;

  Future<void> open(WidgetTester tester, {required bool draft}) async {
    results = [];
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    unawaited(showAppSheet<String>(
      context: page,
      builder: (context) => DraftPopScope(
        hasDraft: draft,
        child: SizedBox(
          height: 300,
          child: Column(children: [
            const Text('적는 창'),
            TextButton(
                onPressed: () => Navigator.pop(context, '저장됨'),
                child: const Text('저장')),
          ]),
        ),
      ),
    ).then(results.add));
    await tester.pumpAndSettle();
  }

  final sheet = find.text('적는 창');
  final question = find.text('쓰던 내용을 버릴까요?');

  // 빠르게 튕기기, 천천히 반 넘게, 끝까지 끌기.
  final drags = <String, Future<void> Function(WidgetTester)>{
    '튕겨 내리면': (t) => t.fling(sheet, const Offset(0, 200), 1500),
    '천천히 내리면': (t) => t.timedDrag(
        sheet, const Offset(0, 220), const Duration(milliseconds: 1500)),
    '끝까지 내리면': (t) => t.timedDrag(
        sheet, const Offset(0, 340), const Duration(milliseconds: 1500)),
  };

  for (final MapEntry(key: name, value: drag) in drags.entries) {
    testWidgets('적던 글이 있을 때 $name 묻고 창은 남는다', (tester) async {
      await open(tester, draft: true);
      final place = tester.getTopLeft(sheet);
      await drag(tester);
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      expect(results, isEmpty);

      await tester.tap(find.text('계속 쓰기'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(tester.getTopLeft(sheet), place, reason: '제자리로 돌아온다');

      await drag(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('버리기'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(results, [null]);
    });

    testWidgets('적은 것이 없을 때 $name 바로 닫힌다', (tester) async {
      await open(tester, draft: false);
      await drag(tester);
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(sheet, findsNothing);
      expect(results, [null]);
    });
  }

  testWidgets('저장은 묻지 않고 닫는다', (tester) async {
    await open(tester, draft: true);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(question, findsNothing);
    expect(sheet, findsNothing);
    expect(results, ['저장됨']);
  });
}
