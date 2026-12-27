// 화면이 보는 사람·지갑 상태(정리 잡 반복 204, `user_provider` 커버리지 0 / 209줄).
//
// 이 파일을 쓰는 테스트는 많지만 모두 가짜 UserProvider를 끼워 **진짜는 한 줄도 안
// 돌았다.** 저장소만 가짜로 두고 진짜 UserProvider를 돌린다:
// - 패롯·크래커 더하기는 **저장소(=서버)가 돌려준 사람**으로 바꾼다
// - 환전은 먼저 화면에 반영하고(낙관), 실패하면 다시 읽어 되돌리고 던진다
// - 사람 문서를 지켜보다 바뀌면 칸을 합친다 - **지금 동작: 구독 패롯(subParrots)은 안 합친다**
// - 로그아웃하면 지켜보기를 끊어 늦게 온 문서가 사람을 되살리지 않는다
//
// 실행: flutter test test/core/state/user_provider_wallet_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';

class _Repo implements UserRepository {
  AppUser? current;
  AppUser? afterAdd;
  AppUser? afterReload;
  Object? exchangeError;
  Object? reloadError;
  final calls = <String>[];
  final watch = StreamController<AppUser?>.broadcast();

  @override
  Future<AppUser?> getCurrentUser() async => current;
  @override
  AppUser? cachedCurrentUser() => null;
  @override
  Stream<AppUser?> watchUserById(String uid) {
    calls.add('watch $uid');
    return watch.stream;
  }

  @override
  Future<AppUser?> addCoins(int delta) async {
    calls.add('addCoins $delta');
    return afterAdd;
  }

  @override
  Future<AppUser?> addCrackers(int delta) async {
    calls.add('addCrackers $delta');
    return afterAdd;
  }

  @override
  Future<void> exchangeCurrency(
      {required int amountToDeduct,
      required int amountToAdd,
      required bool isParrotsToCrackers,
      required String requestId}) async {
    calls.add(
        'exchange $amountToDeduct $amountToAdd $isParrotsToCrackers $requestId');
    if (exchangeError != null) throw exchangeError!;
  }

  @override
  Future<AppUser?> reloadFirebaseUser() async {
    calls.add('reload');
    if (reloadError != null) throw reloadError!;
    return afterReload;
  }

  @override
  Future<void> signOut() async => calls.add('signOut');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _me = AppUser(
    id: 'u1', email: 'a@b.c', displayName: '앵무', parrots: 10, crackers: 1000);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late UserProvider provider;

  setUp(() {
    repo = _Repo();
    provider = UserProvider(repo);
  });

  tearDown(() => repo.watch.close());

  group('더하기', () {
    test('사람이 없으면 저장소를 안 부른다', () async {
      await provider.addCoins(3);
      await provider.addCrackers(3);
      expect(repo.calls, isEmpty);
    });

    test('저장소가 돌려준 사람으로 바꾸고 알린다', () async {
      repo.current = _me;
      await provider.init();
      repo.afterAdd = _me.copyWith(parrots: 50, crackers: 7);
      var notified = 0;
      provider.addListener(() => notified++);
      await provider.addCoins(3);
      expect(provider.currentUser!.parrots, 50);
      expect(provider.currentUser!.crackers, 7, reason: '서버 쪽 크래커도 따라온다');
      expect(notified, greaterThan(0));
      repo.afterAdd = _me.copyWith(crackers: 1100);
      await provider.addCrackers(100);
      expect(provider.currentUser!.crackers, 1100);
    });

    test('저장소가 null이면 그대로', () async {
      repo.current = _me;
      await provider.init();
      await provider.addCoins(3);
      expect(provider.currentUser, _me);
    });
  });

  group('환전', () {
    setUp(() async {
      repo.current = _me;
      await provider.init();
    });

    test('먼저 화면에 반영하고 저장소에 보낸다(패롯 → 크래커)', () async {
      await provider.exchangeCurrency(
          amountToDeduct: 1,
          amountToAdd: 1000,
          isParrotsToCrackers: true,
          requestId: 'ex1');
      expect(provider.currentUser!.parrots, 9);
      expect(provider.currentUser!.crackers, 2000);
      expect(repo.calls.last, 'exchange 1 1000 true ex1');
    });

    test('크래커 → 패롯도 거꾸로 반영한다', () async {
      await provider.exchangeCurrency(
          amountToDeduct: 1000,
          amountToAdd: 1,
          isParrotsToCrackers: false,
          requestId: 'ex2');
      expect(provider.currentUser!.parrots, 11);
      expect(provider.currentUser!.crackers, 0);
    });

    test('실패하면 다시 읽어 되돌리고 던진다', () async {
      repo.exchangeError = Exception('부족');
      repo.afterReload = _me;
      await expectLater(
          provider.exchangeCurrency(
              amountToDeduct: 1,
              amountToAdd: 1000,
              isParrotsToCrackers: true,
              requestId: 'ex3'),
          throwsException);
      expect(repo.calls, contains('reload'));
      expect(provider.currentUser!.parrots, 10);
      expect(provider.currentUser!.crackers, 1000);
      expect(provider.isLoading, isFalse);
    });

    // 인터넷이 없으면 다시 읽기도 실패한다. 전에는 바꾼 잔액이 그대로 남아,
    // '환전하지 못했어요'라면서 숫자는 바뀌어 있었다(손님 눈 목록 31 '후2').
    test('다시 읽기까지 실패해도 잔액은 되돌리고 처음 오류를 던진다', () async {
      final first = Exception('network');
      repo.exchangeError = first;
      repo.reloadError = Exception('다시 읽기 실패');
      await expectLater(
          provider.exchangeCurrency(
              amountToDeduct: 1,
              amountToAdd: 1000,
              isParrotsToCrackers: true,
              requestId: 'ex4'),
          throwsA(same(first)));
      expect(provider.currentUser!.parrots, 10);
      expect(provider.currentUser!.crackers, 1000);
      expect(provider.isLoading, isFalse);
    });

    test('답만 못 받고 서버에서 바뀌었으면 다시 읽은 잔액을 쓴다', () async {
      repo.exchangeError = Exception('network');
      repo.afterReload = _me.copyWith(parrots: 9, crackers: 2000);
      await expectLater(
          provider.exchangeCurrency(
              amountToDeduct: 1,
              amountToAdd: 1000,
              isParrotsToCrackers: true,
              requestId: 'ex5'),
          throwsException);
      expect(provider.currentUser!.parrots, 9);
      expect(provider.currentUser!.crackers, 2000);
    });

    test('사람이 없으면 아무것도 안 한다', () async {
      final empty = UserProvider(_Repo());
      await empty.exchangeCurrency(
          amountToDeduct: 1,
          amountToAdd: 1000,
          isParrotsToCrackers: true,
          requestId: 'x');
      expect(empty.currentUser, isNull);
    });
  });

  group('사람 문서 지켜보기', () {
    test('바뀐 칸을 합친다', () async {
      repo.current = _me;
      await provider.init();
      expect(repo.calls, ['watch u1']);
      repo.watch.add(_me.copyWith(
          parrots: 77,
          crackers: 5,
          unreadNotificationCount: 4,
          blockedUserIds: ['x']));
      await pumpEventQueue();
      expect(provider.currentUser!.parrots, 77);
      expect(provider.currentUser!.crackers, 5);
      expect(provider.unreadNotificationCount, 4);
      expect(provider.blockedUserIds, ['x']);
    });

    // 전에는 이 칸을 안 합쳐, 서버가 구독 패롯을 넣거나 써도 앱을 다시 켤 때까지
    // 지갑이 옛 값이었다(반복 204에서 찾고 안드로이드 점검 216번에서 고침).
    test('구독 패롯(subParrots)도 따라온다', () async {
      repo.current = _me.copyWith(subParrots: 0);
      await provider.init();
      repo.watch.add(_me.copyWith(subParrots: 300));
      await pumpEventQueue();
      expect(provider.currentUser!.subParrots, 300);
      expect(provider.coins, _me.parrots + 300);
    });

    test('로그아웃하면 끊어서 늦게 온 문서가 사람을 되살리지 않는다', () async {
      repo.current = _me;
      await provider.init();
      await provider.signOut();
      expect(provider.currentUser, isNull);
      repo.watch.add(_me);
      await pumpEventQueue();
      expect(provider.currentUser, isNull);
      expect(provider.isLoggedIn, isFalse);
    });

    test('null 문서는 무시한다', () async {
      repo.current = _me;
      await provider.init();
      repo.watch.add(null);
      await pumpEventQueue();
      expect(provider.currentUser, _me);
    });
  });

  group('라우터 알림', () {
    test('로그인·닉네임 상태가 바뀔 때만 알린다', () async {
      var routerHits = 0;
      provider.routerRefreshNotifier.addListener(() => routerHits++);
      repo.current = _me;
      await provider.init();
      expect(routerHits, 1, reason: '로그아웃 → 로그인');
      repo.afterAdd = _me.copyWith(parrots: 99);
      await provider.addCoins(1);
      expect(routerHits, 1, reason: '잔액만 바뀌면 라우터는 그대로');
      await provider.signOut();
      expect(routerHits, 2);
    });
  });

  // 반복 752: 화면 열넷이 읽는 쓸 수 있는 패롯(`coins`)과 닫을 때 정리가
  // 커버리지(반복 743)에서 안 돌았다.
  group('쓸 수 있는 패롯·닫기', () {
    test('쓸 수 있는 패롯은 구독 패롯까지 더하고, 사람이 없으면 0', () async {
      expect(provider.coins, 0);
      repo.current = _me.copyWith(parrots: 10, subParrots: 40);
      await provider.init();
      expect(provider.coins, 50);
    });

    test('닫으면 라우터 알림도 닫는다', () {
      final notifier = provider.routerRefreshNotifier;
      provider.dispose();
      expect(() => notifier.addListener(() {}), throwsFlutterError);
    });
  });
}
