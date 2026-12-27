// Firebase가 앱 몰래 로그아웃시키면(uid가 null로 바뀜) 로그인 화면으로 보낸다(안드로이드 점검 0번, 12-20).
//
// 전에는 시작할 때 한 번만 currentUser를 읽어, 켠 직후·실행 중에 Firebase가 "자격 증명이 더 이상
// 유효하지 않음"으로 로그아웃시켜도(다른 기기에서 탈퇴, 계정 막힘) 탭 화면이 남고 읽기가 모두
// PERMISSION_DENIED였다.
//
// 묶는 약속:
// - uid가 null로 바뀌면 사람을 비우고, 저장소 로그아웃을 부르고, 라우터를 깨운다
// - uid가 들어오는 것(로그인)은 여기서 건드리지 않는다 — 로그인 길이 따로 건다
// - 이미 사람이 없으면 아무것도 안 한다
//
// 실행: flutter test test/core/state/user_provider_auth_loss_test.dart
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';

class _Repo implements UserRepository {
  AppUser? current;
  final calls = <String>[];
  final watch = StreamController<AppUser?>.broadcast();

  @override
  Future<AppUser?> getCurrentUser() async => current;
  @override
  AppUser? cachedCurrentUser() => null;
  @override
  Stream<AppUser?> watchUserById(String uid) => watch.stream;
  @override
  Future<void> signOut() async => calls.add('signOut');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _me = AppUser(id: 'u1', email: 'a@b.c', displayName: '앵무');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repo repo;
  late StreamController<String?> auth;
  late UserProvider provider;
  late int routerWakes;

  setUp(() {
    // RevenueCat 로그아웃은 기다리지 않고 부른다 — 채널만 받아 준다.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('purchases_flutter'), (call) async => null);
    repo = _Repo();
    auth = StreamController<String?>.broadcast();
    provider = UserProvider(repo, authUidChanges: auth.stream);
    routerWakes = 0;
    provider.routerRefreshNotifier.addListener(() => routerWakes++);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('purchases_flutter'), null);
    auth.close();
  });

  test('로그인한 채 uid가 null로 바뀌면 사람을 비우고 라우터를 깨운다', () async {
    repo.current = _me;
    await provider.init();
    expect(provider.isLoggedIn, isTrue);
    final wakesAfterInit = routerWakes;

    auth.add(null);
    await pumpEventQueue();

    expect(provider.currentUser, isNull);
    expect(provider.isLoggedIn, isFalse);
    expect(repo.calls, ['signOut']);
    expect(routerWakes, wakesAfterInit + 1);
  });

  test('uid가 들어오는 것(로그인)은 건드리지 않는다', () async {
    repo.current = _me;
    await provider.init();

    auth.add('u1');
    await pumpEventQueue();

    expect(provider.currentUser?.id, 'u1');
    expect(repo.calls, isEmpty);
  });

  test('사람이 없으면 null이 와도 아무것도 안 한다', () async {
    await provider.init();
    final wakes = routerWakes;

    auth.add(null);
    await pumpEventQueue();

    expect(repo.calls, isEmpty);
    expect(routerWakes, wakes);
  });
}
