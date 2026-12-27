// 원격 클립 당겨 오기: 로그인 때 한 번만, 저장 방식마다 하나씩만(정리 잡 반복 256).
//
// `ClipProvider`의 당겨 오기는 서버·드라이브를 불러서 테스트에서 돌지 않았다. 반복 256에서
// 옮기기·당겨 오기 저장소를 바꿔 끼울 수 있게 했다(기본값은 그대로). 여기가 틀리면 로그인
// 직후 자동 당겨 오기와 손으로 당겨 오기가 겹쳐 **같은 클립이 두 번 생긴다.**
//
// - 서버: 폴더 구조 → 클립 → 정리 차례로 부르고 셋을 더한 수를 돌려준다(드라이브도 같다)
// - 지금 보고 있는 탭과 같은 저장 방식이고 받은 것이 있을 때만 목록을 다시 읽는다
// - 다른 저장 방식이어도 받은 것이 있으면 알린다(보관함은 모든 위치를 한 목록에 보인다)
// - 같은 저장 방식은 하나가 도는 동안 또 부르면 부르지 않고 0
// - 로그인: 같은 계정이면 한 번만, 로그아웃하면 다음 로그인 때 다시
//
// 실행: flutter test test/core/state/clip_provider_pull_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';

class _Drive extends GoogleDriveStorageService {}

class _Migration implements ClipMigrationRepository {
  final calls = <String>[];
  int library = 1, clips = 2, reconcile = 3;
  Completer<void>? hold;

  /// 지금 로그인한 계정과, 걸음마다 누구였는지. 진짜 저장소도 걸음마다 묻는다.
  String? uid = 'u1';
  final callsBy = <String>[];
  int storageRefreshes = 0;
  bool failCloudOnce = false;
  bool failServerOnce = false;

  Future<int> _step(String name, int value) async {
    calls.add(name);
    callsBy.add('$uid $name');
    if (hold != null) await hold!.future;
    return value;
  }

  @override
  Future<int> pullServerLibraryStructureForCurrentAccount() {
    if (failServerOnce) {
      failServerOnce = false;
      return Future.error(StateError('서버가 답하지 않는다'));
    }
    return _step('server library', library);
  }

  @override
  Future<int> pullServerClipsForCurrentAccount() =>
      _step('server clips', clips);
  @override
  Future<int> reconcileServerLibraryStructureForCurrentAccount() =>
      _step('server reconcile', reconcile);
  @override
  Future<int> pullCloudLibraryStructureForCurrentAccount() {
    if (failCloudOnce) {
      failCloudOnce = false;
      return Future.error(StateError('Drive가 답하지 않는다'));
    }
    return _step('cloud library', library);
  }

  @override
  Future<int> pullCloudClipsForCurrentAccount() => _step('cloud clips', clips);
  @override
  Future<int> reconcileCloudLibraryStructureForCurrentAccount() =>
      _step('cloud reconcile', reconcile);

  /// 목록을 다시 읽으면(loadGroups) 용량도 다시 잰다. 그 첫 부르기를 센다.
  @override
  Future<int> getServerStorageUsedBytes() async {
    storageRefreshes++;
    return 0;
  }

  // 용량 재기의 나머지는 뒤에서 돌고 실패해도 삼킨다. 여기서는 부르지 않아도 된다.
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late _Migration migration;
  late ClipProvider provider;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    migration = _Migration();
    provider = ClipProvider(db,
        currentUid: () => migration.uid,
        googleDriveStorageService: _Drive(),
        clipMigrationRepository: migration);
  });

  tearDown(() async {
    await pumpEventQueue();
    provider.dispose();
    await db.close();
  });

  test('서버: 구조 → 클립 → 정리 차례로, 셋을 더한 수', () async {
    expect(await provider.pullRemoteServerClips(), 6);
    expect(migration.calls,
        ['server library', 'server clips', 'server reconcile']);
  });

  test('드라이브도 같은 차례', () async {
    expect(await provider.pullRemoteCloudClips(), 6);
    expect(
        migration.calls, ['cloud library', 'cloud clips', 'cloud reconcile']);
  });

  group('목록 다시 읽기', () {
    test('보고 있는 탭과 같고 받은 것이 있으면 다시 읽는다', () async {
      await provider
          .setActiveStorageMode(ClipStorageConstants.storageModeServer);
      await pumpEventQueue();
      final before = migration.storageRefreshes;
      await provider.pullRemoteServerClips();
      await pumpEventQueue();
      expect(migration.storageRefreshes, before + 1);
    });

    test('다른 탭이면 안 읽는다', () async {
      await pumpEventQueue();
      final before = migration.storageRefreshes;
      await provider.pullRemoteServerClips(); // 지금은 기기 탭
      await pumpEventQueue();
      expect(migration.storageRefreshes, before);
    });

    // 서버 탭은 없어졌고 보관함은 모든 위치를 한 목록에 보인다. 알리지 않으면 새
    // 폰에서 로그인하고 바로 연 보관함이 빈 채로 남았다(안드로이드 점검 206번).
    test('다른 탭이어도 받은 것이 있으면 알리고, 없으면 알리지 않는다', () async {
      await pumpEventQueue();
      var told = 0;
      provider.addListener(() => told++);
      await provider.pullRemoteServerClips(); // 지금은 기기 탭
      expect(told, 1);

      migration
        ..library = 0
        ..clips = 0
        ..reconcile = 0;
      await provider.pullRemoteServerClips();
      expect(told, 1);
    });

    test('받은 것이 없으면 안 읽는다', () async {
      await provider
          .setActiveStorageMode(ClipStorageConstants.storageModeServer);
      await pumpEventQueue();
      final before = migration.storageRefreshes;
      migration
        ..library = 0
        ..clips = 0
        ..reconcile = 0;
      expect(await provider.pullRemoteServerClips(), 0);
      await pumpEventQueue();
      expect(migration.storageRefreshes, before);
    });
  });

  group('겹치기', () {
    test('같은 저장 방식이 도는 동안 또 부르면 부르지 않고 0', () async {
      migration.hold = Completer<void>();
      final first = provider.pullRemoteServerClips();
      expect(await provider.pullRemoteServerClips(), 0);
      expect(migration.calls, ['server library']);
      migration.hold!.complete();
      expect(await first, 6);
      expect(migration.calls.where((c) => c == 'server clips'), hasLength(1));
    });

    test('다른 저장 방식은 함께 돈다', () async {
      migration.hold = Completer<void>();
      final server = provider.pullRemoteServerClips();
      final cloud = provider.pullRemoteCloudClips();
      await pumpEventQueue();
      expect(migration.calls, ['server library', 'cloud library']);
      migration.hold!.complete();
      await Future.wait([server, cloud]);
    });

    test('끝나면(실패여도) 다시 부를 수 있다', () async {
      final failing = _Failing();
      final p = ClipProvider(db,
          currentUid: () => 'u1',
          googleDriveStorageService: _Drive(),
          clipMigrationRepository: failing);
      addTearDown(p.dispose);
      await expectLater(p.pullRemoteServerClips(), throwsStateError);
      await expectLater(p.pullRemoteServerClips(), throwsStateError);
      expect(failing.tries, 2);
    });
  });

  group('로그인', () {
    test('같은 계정이면 한 번만, 서버·드라이브 둘 다', () async {
      provider.syncRemoteClipsOnLogin('u1');
      // 첫 당겨 오기가 끝난 뒤에 또 불러도 다시 당기지 않는다(겹치기 막기와 따로).
      await pumpEventQueue();
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(migration.calls.where((c) => c.endsWith('library')),
          ['server library', 'cloud library']);
    });

    // 앱을 끄지 않고 며칠 쓰면 다른 기기에서 백업한 클립이 안 보였다('바3', 12-26).
    test('한참 떠났다 돌아오면 같은 계정도 다시 받는다', () async {
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      provider.syncRemoteClipsOnLogin('u1', again: true);
      await pumpEventQueue();
      expect(migration.calls.where((c) => c == 'server library'), hasLength(2));
      provider.syncRemoteClipsOnLogin(null, again: true);
      await pumpEventQueue();
      expect(migration.calls.where((c) => c == 'server library'), hasLength(2),
          reason: '로그인 안 했으면 받을 것이 없다');
    });

    test('다른 계정이면 다시, 로그아웃 뒤 같은 계정도 다시', () async {
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      provider.syncRemoteClipsOnLogin('u2');
      await pumpEventQueue();
      provider.syncRemoteClipsOnLogin(null);
      provider.syncRemoteClipsOnLogin('u2');
      await pumpEventQueue();
      expect(migration.calls.where((c) => c == 'server library'), hasLength(3));
    });

    // 전에는 한 번 실패하면 앱을 다시 켤 때까지 안 받았고, 오류가 처리되지 않은
    // 채 위로 올라갔다(안드로이드 점검 208번).
    test('서버 것을 못 받으면 오류를 삼키고, 다음에 부를 때 다시 받는다', () async {
      final failing = _Failing();
      final p = ClipProvider(db,
          currentUid: () => 'u1',
          googleDriveStorageService: _Drive(),
          clipMigrationRepository: failing);
      addTearDown(p.dispose);
      p.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(failing.tries, 1);
      p.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(failing.tries, 2);
    });

    // 새 폰은 받는 동안 목록이 비어 있다. 보관함이 '아직 클립이 없어요'라고 하지
    // 않으려면 받는 중인지, 못 받았는지를 알아야 한다(손님 눈 목록 38 '테2').
    test('서버 클립을 받는 중·못 받음·다 받음을 알린다', () async {
      expect(provider.serverClipsPull, ServerClipsPull.done);
      final hold = migration.hold = Completer<void>();
      provider.syncRemoteClipsOnLogin('u1');
      expect(provider.serverClipsPull, ServerClipsPull.receiving);

      var told = 0;
      provider.addListener(() => told++);
      migration
        ..hold = null
        ..library = 0
        ..clips = 0
        ..reconcile = 0;
      hold.complete();
      await pumpEventQueue();
      expect(provider.serverClipsPull, ServerClipsPull.done);
      expect(told, greaterThan(0), reason: '받은 것이 없어도 기다리던 화면에 알린다');

      provider.syncRemoteClipsOnLogin(null);
      expect(provider.serverClipsPull, ServerClipsPull.done);
    });

    test('못 받았으면 그렇게 알리고, 당겨서 받으면 풀린다', () async {
      migration.failServerOnce = true;
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(provider.serverClipsPull, ServerClipsPull.failed);
      await provider.pullRemoteServerClips();
      expect(provider.serverClipsPull, ServerClipsPull.done);
    });

    test('Drive만 못 받았으면 Drive만 다시 받는다', () async {
      migration.failCloudOnce = true;
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      migration.calls.clear();
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(migration.calls.where((c) => c.endsWith('library')),
          ['cloud library']);
      migration.calls.clear();
      provider.syncRemoteClipsOnLogin('u1');
      await pumpEventQueue();
      expect(migration.calls, isEmpty);
    });

    // 전에는 앞 계정 것을 받는 중이면 새 계정 것은 '도는 중'이라며 0으로 끝내고
    // 받은 것으로 쳤다. 앱을 다시 켤 때까지 새 계정의 클립이 안 보였다. 도는
    // 것도 남은 걸음을 새 계정으로 이어 가, 앞 계정 폴더에 새 계정 클립이
    // 들어갔다(안드로이드 점검 213번).
    group('받는 도중 계정이 바뀌면', () {
      Iterable<String> server() =>
          migration.callsBy.where((c) => c.contains('server'));

      Future<void> switchTo(String? uid) async {
        migration.uid = uid;
        provider.syncRemoteClipsOnLogin(uid);
        await pumpEventQueue();
      }

      Future<void> release() async {
        final hold = migration.hold!;
        migration.hold = null;
        hold.complete();
        await pumpEventQueue();
      }

      setUp(() async {
        migration.hold = Completer<void>();
        await switchTo('u1');
        expect(server(), ['u1 server library']);
      });

      test('앞 계정 것은 거기서 멈추고, 새 계정 것을 처음부터 받는다', () async {
        await switchTo('u2');
        await release();
        expect(server(), [
          'u1 server library',
          'u2 server library',
          'u2 server clips',
          'u2 server reconcile',
        ]);
      });

      test('로그아웃하면 멈추고 아무것도 더 안 받는다', () async {
        await switchTo(null);
        await release();
        expect(server(), ['u1 server library']);
      });

      test('기다리는 사이 또 바뀌면 마지막 계정 것만 받는다', () async {
        await switchTo('u2');
        await switchTo('u3');
        await release();
        expect(server().where((c) => c.startsWith('u2')), isEmpty);
        expect(server().where((c) => c.startsWith('u3')), hasLength(3));
      });

      test('앞 계정 것이 실패로 끝나도 새 계정 것을 받는다', () async {
        await switchTo('u2');
        final hold = migration.hold!;
        migration.hold = null;
        hold.completeError(StateError('권한이 없다'));
        await pumpEventQueue();
        expect(server().where((c) => c.startsWith('u2')), hasLength(3));
      });
    });

    test('로그아웃만으로는 부르지 않는다', () async {
      provider.syncRemoteClipsOnLogin(null);
      await pumpEventQueue();
      expect(migration.calls, isEmpty);
    });
  });
}

class _Failing extends _Migration {
  int tries = 0;
  @override
  Future<int> pullServerLibraryStructureForCurrentAccount() async {
    tries++;
    throw StateError('서버가 넘어졌다');
  }
}
