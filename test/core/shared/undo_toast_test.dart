// 단추가 달린 알림 띠(12-26).
//
// 플러터는 단추가 달린 띠를 시간이 지나도 치우지 않는다(persist). '서버 백업은
// 구독하면 쓸 수 있어요'가 목록을 가린 채 그대로 있었다.
//
// 실행: flutter test test/core/shared/undo_toast_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    Future<void> Function()? onUndo,
    bool screenReader = false,
  }) async {
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data:
            MediaQuery.of(context).copyWith(accessibleNavigation: screenReader),
        child: ScaffoldMessenger(child: child!),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showUndoToast(
              ScaffoldMessenger.of(context),
              '지웠어요.',
              onUndo: onUndo ?? () async {},
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsOneWidget);
  }

  testWidgets('누르지 않으면 시간이 지나 사라진다', (tester) async {
    await show(tester);
    await tester.pump(undoToastDuration);
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsNothing);
  });

  testWidgets('화면 읽기를 쓰면 단추까지 갈 수 있게 남겨 둔다', (tester) async {
    await show(tester, screenReader: true);
    await tester.pump(undoToastDuration * 2);
    await tester.pumpAndSettle();
    expect(find.text('되돌리기'), findsOneWidget);
  });

  testWidgets('되돌리지 못하면 되돌렸다고 하지 않는다', (tester) async {
    await show(tester, onUndo: () async => throw Exception('offline'));
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(find.text(undoneMessage), findsNothing);
    expect(find.text(undoFailedMessage), findsOneWidget);
  });

  test('단추가 달린 띠는 모두 언제 사라질지 적는다', () {
    final offenders = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final code = file.readAsStringSync();
      if (code.contains('SnackBarAction(') && !code.contains('persist:')) {
        offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
