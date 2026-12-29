// 누르고 몇 초 걸리는 일의 기다리는 표시(12-29).
//
// '충전'·'구독'·'광고 제거'를 누르면 상품을 읽어 온 뒤에야 결제 화면이 뜬다. 느린
// 곳에서는 길면 15초인데 그동안 아무 표시가 없었다.
//
// 실행: flutter test test/core/shared/widgets/wait_or_give_up_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/wait_or_give_up.dart';

void main() {
  final sign = find.byKey(const ValueKey('wait-sign'));

  late Completer<int> work;
  Object? got;

  Future<void> start(WidgetTester tester) async {
    work = Completer<int>();
    got = 'waiting';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              try {
                got = await waitOrGiveUp(context, work.future);
              } catch (error) {
                got = error;
              }
            },
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pump();
  }

  testWidgets('금방 끝나면 표시를 띄우지 않는다', (tester) async {
    await start(tester);
    await tester.pump(const Duration(milliseconds: 300));
    work.complete(7);
    await tester.pump();
    expect(got, 7);
    await tester.pump(const Duration(seconds: 1));
    expect(sign, findsNothing);
  });

  testWidgets('길어지면 띄우고, 끝나면 거둔다', (tester) async {
    await start(tester);
    await tester.pump(waitSignDelay);
    await tester.pump(const Duration(milliseconds: 300));
    expect(sign, findsOneWidget);
    expect(got, 'waiting');

    work.complete(7);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(got, 7);
    expect(sign, findsNothing);
    expect(find.text('열기').hitTestable(), findsOneWidget);
  });

  testWidgets('기다리다 누르면 그만두고, 늦게 끝나도 아무 일 없다', (tester) async {
    await start(tester);
    await tester.pump(waitSignDelay);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(20, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sign, findsNothing);
    expect(got, isNull);

    work.completeError(StateError('늦은 실패'));
    await tester.pump();
    expect(got, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('실패는 그대로 던지고 표시를 거둔다', (tester) async {
    await start(tester);
    await tester.pump(waitSignDelay);
    await tester.pump(const Duration(milliseconds: 300));
    final error = StateError('실패');
    work.completeError(error);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(got, same(error));
    expect(sign, findsNothing);
  });
}
