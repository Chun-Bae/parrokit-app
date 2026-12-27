// 읽어 오는 동안 또 부른 것은 버린다(손님 눈 목록 24 '버2', 12-25).
//
// 실행: flutter test test/core/shared/utils/wait_once_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/wait_once.dart';

void main() {
  test('기다리는 동안 또 부르면 하지 않고 null이다', () async {
    final gate = Completer<int>();
    var runs = 0;
    Future<int?> run() => waitOnce('a', () {
          runs++;
          return gate.future;
        });
    final first = run();
    expect(await run(), isNull);
    gate.complete(7);
    expect(await first, 7);
    expect(runs, 1);
    expect(await run(), 7, reason: '끝난 뒤에는 다시 한다');
  });

  test('이름이 다르면 서로 막지 않는다', () async {
    final gate = Completer<int>();
    final first = waitOnce('a', () => gate.future);
    expect(await waitOnce('b', () async => 2), 2);
    gate.complete(1);
    expect(await first, 1);
  });

  test('실패해도 다음에 다시 할 수 있다', () async {
    await expectLater(waitOnce<int>('a', () async => throw StateError('끊김')),
        throwsStateError);
    expect(await waitOnce('a', () async => 3), 3);
  });
}
