// 보관함: 그룹 지우기·폴더 이름 바꾸기·빈 폴더 지우기·뒤로 가기(정리 잡 반복 270).
//
// `ClipProvider`의 이 갈래들이 테스트에서 돌지 않았다. 그룹 지우기는 원격까지 지우는 일이라
// 덮개를 띄우고, 실패하면 까닭을 적어야 한다. 뒤로 가기는 보던 폴더·클립을 비워야 한다 —
// 안 비우면 다른 폴더로 가도 앞 폴더 클립이 잠깐 보인다.
//
// 반복 256에서 연 `clipMigrationRepository` 자리에 가짜를 넣는다(용량 재기를 조용히 넘긴다).
//
// 실행: flutter test test/core/state/clip_provider_library_nav_test.dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';

class _Drive extends GoogleDriveStorageService {}

/// 용량 재기만 받는다(뒤에서 돌고 실패해도 삼킨다).
class _Migration implements ClipMigrationRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late ClipProvider provider;
  var dbClosed = false;

  setUp(() {
    dbClosed = false;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    provider = ClipProvider(db,
        currentUid: () => null,
        googleDriveStorageService: _Drive(),
        clipMigrationRepository: _Migration());
  });

  tearDown(() async {
    await pumpEventQueue();
    provider.dispose();
    if (!dbClosed) await db.close();
  });

  Future<int> addGroup(String name) =>
      db.into(db.groups).insert(GroupsCompanion.insert(name: name));
  Future<int> folder(String name) =>
      db.into(db.collections).insert(CollectionsCompanion.insert(name: name));
  Future<int> clipIn(int folderId) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'c',
          filePath: '/x.mp4',
          durationMs: 1,
          collectionId: Value(folderId)));

  // 덮개를 내리는 0.7초 타이머가 버려진 뒤에 돌면 예외가 난다. 전체를 돌릴 때
  // 가끔 여기 테스트가 '끝난 뒤에 실패'했다(안드로이드 점검 191번).
  test('일이 끝나자마자 버려도 덮개 타이머가 뒤늦게 부르지 않는다', () {
    fakeAsync((async) {
      final gone = ClipProvider(db,
          currentUid: () => null,
          googleDriveStorageService: _Drive(),
          clipMigrationRepository: _Migration());
      gone.endStorageTransfer();
      expect(gone.storageTransferSucceeded, isTrue);
      gone.dispose();
      async.elapse(const Duration(seconds: 1));
    });
  });

  group('그룹 지우기', () {
    test('지우고, 보던 그룹이면 선택을 풀고, 목록을 다시 읽고, 다 됐다고', () async {
      final keep = await addGroup('남음');
      final gone = await addGroup('지울 것');
      await provider.loadGroups();
      await provider.selectGroup(gone);

      await provider.deleteGroupById(gone);

      expect(provider.groups.map((g) => g.id), [keep]);
      expect(provider.selectedGroupId, isNull);
      expect(provider.storageTransferMessage, '그룹을 지웠어요');
      expect(provider.storageTransferError, isNull);
    });

    test('다른 일이 도는 중이면 아무것도 안 한다', () async {
      final id = await addGroup('그룹');
      provider.startStorageTransfer(1, '다른 일');
      await provider.deleteGroupById(id);
      expect(await db.select(db.groups).get(), hasLength(1));
    });

    test('넘어지면 까닭을 적고 덮개를 내린다', () async {
      final id = await addGroup('그룹');
      await db.close();
      dbClosed = true;
      await provider.deleteGroupById(id);
      expect(provider.storageTransferError, deleteFailedMessageFor('그룹'));
      expect(provider.isStorageTransferRunning, isFalse);
    });
  });

  group('폴더', () {
    test('이름 바꾸기는 하위까지 바꾸고 알린다', () async {
      await folder('여행');
      await folder('여행/일본');
      var notified = 0;
      provider.addListener(() => notified++);
      await provider.renameFolderPath('여행', '해외');
      final names = {
        for (final c in await db.select(db.collections).get()) c.name
      };
      expect(names, {'해외', '해외/일본'});
      expect(notified, greaterThan(0));
    });

    test('빈 폴더는 지우고 알린다, 클립이 있으면 false·안 알린다', () async {
      final full = await folder('찬');
      await clipIn(full);
      await folder('빈');
      var notified = 0;
      provider.addListener(() => notified++);
      expect(await provider.deleteEmptyFolderPath('찬'), isNull);
      expect(notified, 0);
      final gone = await provider.deleteEmptyFolderPath('빈');
      expect([for (final c in gone!) c.name], ['빈']);
      expect(notified, 1);
      await provider.restoreFolders(gone);
      expect(notified, 2);
      expect([for (final c in await db.collectionsDao.fetchAll()) c.name],
          ['찬', '빈']);
    });

    test('콜렉션 이름 바꾸기 뒤 보던 그룹의 목록을 다시 읽는다', () async {
      final id = await folder('옛');
      await provider.selectGroup(null);
      await provider.renameCollection(id, '새');
      expect(provider.collections.map((c) => c.name), ['새']);
    });
  });

  group('뒤로 가기', () {
    test('폴더에서 나오면 보던 폴더·클립을 비운다(그룹은 그대로)', () async {
      final g = await addGroup('그룹');
      final f = await folder('폴더');
      await clipIn(f);
      provider.selectedGroupId = g;
      await provider.selectCollection(f);
      expect(provider.clips, hasLength(1));

      provider.backToCollections();
      expect(provider.selectedCollectionId, isNull);
      expect(provider.clips, isEmpty);
      expect(provider.clipItems, isEmpty);
      expect(provider.selectedGroupId, g);
    });

    test('맨 위로 가면 그룹 선택과 폴더 목록까지 비우고 그룹을 다시 읽는다', () async {
      final g = await addGroup('그룹');
      await folder('폴더');
      await provider.selectGroup(null);
      expect(provider.collections, isNotEmpty);
      provider.selectedGroupId = g;

      provider.backToGroups();
      expect(provider.selectedGroupId, isNull);
      expect(provider.selectedCollectionId, isNull);
      expect(provider.collections, isEmpty);
      await pumpEventQueue();
      expect(provider.groups.map((x) => x.id), [g]);
    });
  });
}
