// 인터넷이 끊기면 Firestore에 적는 일은 다시 이어질 때까지 안 끝난다. 그동안
// 저장 창이 멈추지 않는지 본다.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/cloud_write.dart';

void main() {
  const short = Duration(milliseconds: 20);

  test('서버가 답하면 그대로 끝난다', () async {
    await settleCloudWrite(Future<void>.value(), wait: short);
  });

  test('서버가 거절하면 예외가 올라온다', () async {
    await expectLater(
      settleCloudWrite(Future<void>.error(StateError('규칙')), wait: short),
      throwsStateError,
    );
  });

  test('답이 없으면 조금만 기다리고, 그 뒤엣것은 더 짧게 기다린다', () async {
    final first = Completer<void>();
    final second = Completer<void>();
    await settleCloudWrite(first.future, wait: short);

    final clock = Stopwatch()..start();
    await settleCloudWrite(second.future, wait: const Duration(seconds: 5));
    expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
    expect(clock.elapsed, greaterThan(const Duration(milliseconds: 250)),
        reason: '이 기기에 담길 틈은 준다. 0이면 목록이 먼저 읽힌다');

    // 다시 이어져 답을 받으면 처음처럼 기다린다. 늦은 거절은 밖으로 안 샌다.
    first.complete();
    second.completeError(StateError('늦은 거절'));
    await Future<void>.delayed(short);
    await expectLater(
      settleCloudWrite(
        Future<void>.delayed(short, () => throw StateError('규칙')),
        wait: const Duration(seconds: 5),
      ),
      throwsStateError,
    );
  });

  group('적기 전에 묻기', () {
    test('서버가 제때 답하면 그 답을 쓴다', () async {
      expect(await checkCloudSoon(Future.value('서버'), () async => '기기'), '서버');
    });

    test('답이 없으면 이 기기에 받아 둔 것으로 보고, 늦은 예외는 밖으로 안 샌다', () async {
      final server = Completer<String>();
      expect(
        await checkCloudSoon(server.future, () async => '기기', wait: short),
        '기기',
      );
      server.completeError(StateError('늦은 실패'));
      await pumpEventQueue();
    });

    // 단어 하나를 저장하며 세 번 묻는다. 그때마다 1초씩 기다리면 3초다.
    test('앞서 물은 것이 답을 못 받았으면 더 기다리지 않고, 답이 오면 다시 기다린다', () async {
      final first = Completer<String>();
      final second = Completer<String>();
      const long = Duration(seconds: 5);
      await checkCloudSoon(first.future, () async => '기기', wait: short);

      final clock = Stopwatch()..start();
      expect(
        await checkCloudSoon(second.future, () async => '기기', wait: long),
        '기기',
      );
      expect(clock.elapsed, lessThan(const Duration(seconds: 1)));

      first.complete('늦은 답');
      second.complete('늦은 답');
      await pumpEventQueue();
      expect(
        await checkCloudSoon(
            Future.delayed(short, () => '서버'), () async => '기기',
            wait: long),
        '서버',
      );
    });
  });

  group('목록 읽기', () {
    test('서버가 제때 답하면 한 번만 내준다', () async {
      expect(
        await loadCloudInSteps(Future.value([1, 2]), () async => [1]).toList(),
        [
          [1, 2]
        ],
      );
    });

    test('늦으면 받아 둔 것을 먼저, 답이 오면 그것도 내준다', () async {
      expect(
        await loadCloudInSteps(
          Future.delayed(const Duration(milliseconds: 60), () => [1, 2]),
          () async => [1],
          wait: short,
        ).toList(),
        [
          [1],
          [1, 2]
        ],
      );
    });

    test('받아 둔 것이 비었으면 비었다고 하지 않고 서버를 기다린다', () async {
      expect(
        await loadCloudInSteps(
          Future.delayed(const Duration(milliseconds: 60), () => [1, 2]),
          () async => <int>[],
          wait: short,
        ).toList(),
        [
          [1, 2]
        ],
      );
    });

    test('먼저 내준 뒤 서버가 실패하면 내준 것을 그대로 둔다', () async {
      expect(
        await loadCloudInSteps<int>(
          Future.delayed(
              const Duration(milliseconds: 60), () => throw StateError('끊김')),
          () async => [1],
          wait: short,
        ).toList(),
        [
          [1]
        ],
      );
      await expectLater(
        loadCloudInSteps<int>(
          Future.error(StateError('끊김')),
          () async => [1],
        ).toList(),
        throwsStateError,
      );
    });
  });
}
