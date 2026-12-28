// 새 보관함의 폴더 이름 바꾸기·빈 폴더 지우기(5차). 경로 단위로, 저장 위치와
// 상관없이 하위 폴더까지 함께 다룬다. 저장 형식(collections.name)은 그대로다.
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_remote_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/remote_doc_id_resolver.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/data/local/app_database.dart';

void main() {
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late LibraryEntitySyncCoordinator coordinator;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    coordinator = LibraryEntitySyncCoordinator(
      db,
      LibraryEntityRemoteSyncDatasource(
          ClipFirestoreMetadataDatasource(db, firestore: firestore),
          GoogleDriveStorageService()),
      RemoteDocIdResolver(),
      currentUid: () => 'u1',
    );
  });
  tearDown(() => db.close());

  Future<Set<String>> names() async =>
      (await db.select(db.collections).get()).map((c) => c.name).toSet();

  Future<void> clipIn(int collectionId) => db.into(db.clips).insert(
      ClipsCompanion.insert(
          title: 'c',
          filePath: '',
          durationMs: 1000,
          collectionId: Value(collectionId)));

  test('이름 바꾸기는 위치가 달라도, 자기 폴더가 없는 상위 폴더여도 하위까지 바꾼다', () async {
    await coordinator.createCollection('여행/일본', 'local');
    await coordinator.createCollection('여행/미국', 'server');
    await coordinator.createCollection('여행행', 'local'); // 이름만 비슷한 폴더
    final changed = await coordinator.renameFolderPath('여행', '해외여행');
    expect(changed, 2);
    expect(await names(), {'해외여행/일본', '해외여행/미국', '여행행'});
    // 서버 폴더는 서버 문서 이름도 바뀐다.
    final docs = await firestore
        .collection('users/u1/namespaces/library/collections')
        .get();
    expect(docs.docs.map((d) => d['name']), contains('해외여행/미국'));
  });

  test('자기 이름과 같은 폴더도 바뀐다', () async {
    await coordinator.createCollection('단어장', 'local');
    await coordinator.createCollection('단어장/동사', 'local');
    await coordinator.renameFolderPath('단어장', '내 단어장');
    expect(await names(), {'내 단어장', '내 단어장/동사'});
  });

  test('빈 폴더는 하위까지 지우고, 클립이 하나라도 있으면 아무것도 지우지 않는다', () async {
    await coordinator.createCollection('빈/하나', 'local');
    await coordinator.createCollection('빈', 'server');
    final keep = await coordinator.createCollection('찬/둘', 'local');
    await clipIn(keep.id);

    expect(await coordinator.deleteEmptyFolderPath('찬'), isNull);
    expect(await names(), contains('찬/둘'));

    final gone = await coordinator.deleteEmptyFolderPath('빈');
    expect(gone, hasLength(2));
    expect(await names(), {'찬/둘'});
    final docs = await firestore
        .collection('users/u1/namespaces/library/collections')
        .get();
    expect(docs.docs, isEmpty, reason: '서버 폴더 문서도 지운다');

    // 되돌리면 이름과 저장 위치가 그대로 돌아온다.
    await coordinator.restoreFolders(gone!);
    expect({
      for (final c in await db.collectionsDao.fetchAll()) c.name: c.storageMode
    }, {
      '찬/둘': 'local',
      '빈/하나': 'local',
      '빈': 'server',
    });
    final back = await firestore
        .collection('users/u1/namespaces/library/collections')
        .get();
    expect([for (final d in back.docs) d.data()['name']], ['빈']);
  });

  // 클립이 둘이어도 안 지운다(정리 잡 반복 937). '클립이 있나'를 `..limit(1)` 뒤
  // `getSingleOrNull()`로 묻는데, 위 테스트는 클립 하나라 `limit`을 빼도 통과했다 -
  // 빠지면 **클립이 둘 이상인 폴더를 지우려 할 때 false 대신 오류가 난다.**
  test('클립이 둘인 폴더는 지우지 않고 false', () async {
    final c = await coordinator.createCollection('둘 있음', 'local');
    await clipIn(c.id);
    await clipIn(c.id);
    expect(await coordinator.deleteEmptyFolderPath('둘 있음'), isNull);
    expect(await names(), contains('둘 있음'));
  });

  // 그 폴더의 그룹 연결만(정리 잡 반복 921). 위 테스트들은 그룹 연결이 없어서 두
  // 거르기를 빼도 통과했다 - 빈 폴더를 지울 때 **다른 폴더의 그룹 연결까지 지우고**,
  // 서버 폴더 이름을 바꿀 때 **다른 폴더의 그룹까지** 서버 문서에 적는다.
  Future<void> link(int groupId, int collectionId) => db
      .into(db.groupCollections)
      .insert(GroupCollectionsCompanion.insert(
          groupId: groupId, collectionId: collectionId));

  test('빈 폴더를 지워도 다른 폴더의 그룹 연결은 남는다', () async {
    final group = await coordinator.createGroup('묶음', 'local');
    final empty = await coordinator.createCollection('빈', 'local');
    final keep = await coordinator.createCollection('남', 'local');
    await clipIn(keep.id);
    // 기기 쪽 연결은 부르는 쪽(ClipProvider)이 넣는다.
    for (final c in [empty, keep]) {
      await link(group.id, c.id);
    }

    expect(await coordinator.deleteEmptyFolderPath('빈'), isNotNull);
    expect(
        [for (final gc in await db.select(db.groupCollections).get()) gc.collectionId],
        [keep.id]);
  });

  test('서버 폴더 이름을 바꾸면 그 폴더의 그룹만 서버 문서에 적는다', () async {
    final mine = await coordinator.createGroup('내 묶음', 'server');
    final other = await coordinator.createGroup('남 묶음', 'server');
    final trip =
        await coordinator.createCollection('여행', 'server', groupIds: [mine.id]);
    final study =
        await coordinator.createCollection('공부', 'server', groupIds: [other.id]);
    await link(mine.id, trip.id);
    await link(other.id, study.id);

    await coordinator.renameFolderPath('여행', '해외여행');

    final docs = await firestore
        .collection('users/u1/namespaces/library/collections')
        .get();
    final renamed = docs.docs.singleWhere((d) => d['name'] == '해외여행');
    expect(renamed['groupRemoteIds'], [mine.remoteId]);
  });
}
