// 앱을 켤 때 이 기기에 적어 둔 사람으로 바로 시작한다(안드로이드 점검 216번).
//
// 전에는 서버 문서를 읽을 때까지 첫 화면이 안 떴다(온라인 2~4초, 느린 망 5초).
//
// 묶는 약속:
// - 적어 둔 사람이 있으면 서버 답을 기다리지 않고 끝난다
// - 서버 것이 오면 바꾼다. 그 사이 지켜보기나 로그아웃이 바꿨으면 그쪽을 둔다
// - 서버를 못 읽어도 넘어지지 않는다
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/repositories/user_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';

class _Repo implements UserRepository {
  AppUser? cached;
  final server = Completer<AppUser?>();
  final watch = StreamController<AppUser?>.broadcast();

  @override
  AppUser? cachedCurrentUser() => cached;
  @override
  Future<AppUser?> getCurrentUser() => server.future;
  @override
  Stream<AppUser?> watchUserById(String uid) => watch.stream;
  @override
  Future<void> signOut() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _me = AppUser(id: 'u1', email: 'a@b.c', displayName: '앵무', parrots: 3);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const purchases = MethodChannel('purchases_flutter');

  late _Repo repo;
  late UserProvider provider;

  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(purchases, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(purchases, null));
    repo = _Repo()..cached = _me;
    provider = UserProvider(repo);
  });

  test('서버가 답하지 않아도 적어 둔 사람으로 끝나고, 라우터를 깨운다', () async {
    var wakes = 0;
    provider.routerRefreshNotifier.addListener(() => wakes++);
    await provider.init();
    expect(provider.currentUser, _me);
    expect(provider.isLoggedIn, isTrue);
    expect(provider.isLoading, isFalse);
    expect(wakes, 1);
  });

  test('적어 둔 사람이 없으면 서버를 기다린다', () async {
    repo.cached = null;
    var done = false;
    final init = provider.init().then((_) => done = true);
    await pumpEventQueue();
    expect(done, isFalse);
    repo.server.complete(_me);
    await init;
    expect(provider.currentUser, _me);
  });

  test('서버 것이 오면 바꾸고 알린다', () async {
    await provider.init();
    var notified = 0;
    provider.addListener(() => notified++);
    repo.server.complete(_me.copyWith(parrots: 50));
    await pumpEventQueue();
    expect(provider.currentUser!.parrots, 50);
    expect(notified, 1);
  });

  test('지켜보기가 먼저 바꿨으면 늦게 온 서버 것으로 되돌리지 않는다', () async {
    await provider.init();
    repo.watch.add(_me.copyWith(parrots: 80));
    await pumpEventQueue();
    repo.server.complete(_me.copyWith(parrots: 50));
    await pumpEventQueue();
    expect(provider.currentUser!.parrots, 80);
  });

  test('그 사이 로그아웃했으면 되살리지 않는다', () async {
    await provider.init();
    await provider.signOut();
    repo.server.complete(_me);
    await pumpEventQueue();
    expect(provider.currentUser, isNull);
  });

  test('서버를 못 읽어도 적어 둔 사람 그대로다', () async {
    await provider.init();
    repo.server.completeError(StateError('끊김'));
    await pumpEventQueue();
    expect(provider.currentUser, _me);
  });
}
