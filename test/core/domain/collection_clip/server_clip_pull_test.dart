// 서버 클립 당겨 오기: 새 클립 넣기·태그·미분류 채우기·서버에서 지워진 클립 정리(정리 잡 반복 267).
//
// `ClipRemoteLibrarySyncDatasource.pullServerClips`는 폴더 경로 테스트(`nested_folder_sync_test`)만
// 있었다. 서버에서 지워진 클립을 **이 기기에서 지우는** 갈래, 태그 넣기, 이미 있는 클립의 미분류
// 채우기는 돌지 않았다. 틀리면 서버에서 지운 클립이 남거나, 남의 계정 클립까지 지운다.
//
// 가짜 Firestore 위의 진짜 동기화로 돈다. 서버 자리: `users/u1/namespaces/library/clips/{id}`.
//
// 실행: flutter test test/core/domain/collection_clip/server_clip_pull_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_remote_library_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_remote_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/remote_doc_id_resolver.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/data/local/app_database.dart';

void main() {
  late AppDatabase db;
  late FakeFirebaseFirestore fs;
  late ClipRemoteLibrarySyncDatasource sync;
  late Directory tmp;

  setUp(() async {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    fs = FakeFirebaseFirestore();
    tmp = await Directory.systemTemp.createTemp('server_pull');
    final meta = ClipFirestoreMetadataDatasource(db, firestore: fs);
    final drive = GoogleDriveStorageService();
    sync = ClipRemoteLibrarySyncDatasource(
      db,
      meta,
      ClipSourceRefDatasource(db, drive, currentUid: () => 'u1'),
      drive,
      LibraryEntitySyncCoordinator(
        db,
        LibraryEntityRemoteSyncDatasource(meta, drive),
        RemoteDocIdResolver(),
        currentUid: () => 'u1',
      ),
    );
  });

  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<void> remote(String id, Map<String, dynamic> extra) => fs
      .collection('users/u1/namespaces/library/clips')
      .doc(id)
      .set({'title': id, 'durationMs': 1000, ...extra});

  // 망이 없으면 Firestore는 목록 읽기에 오류 대신 빈 결과를 줄 수 있다. 그것을
  // '서버에서 지워졌다'로 읽으면 기기의 서버 클립과 폴더를 지우고, 학습 기록
  // (`ProgressCloudSync._ref`)은 빈 기록으로 서버를 덮는다(안드로이드 점검
  // 208번). 가짜 Firestore는 이를 흉내 내지 못해 부르는 꼴을 본다.
  test('서버 목록은 서버에서만 읽는다', () {
    final lists = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        ...RegExp(
                r'\b(libraryClipsRef|libraryCollectionRef|_ref)\([^)]*\)\s*\.get\((.*)\)')
            .allMatches(file.readAsStringSync()),
    ];
    expect(lists.map((m) => m[1]).toSet(),
        {'libraryClipsRef', 'libraryCollectionRef', '_ref'});
    for (final read in lists) {
      expect(read[2], contains('Source.server'), reason: read[1]);
    }
  });

  /// 이 기기에 이미 있는 서버 클립(연결 줄 포함).
  Future<int> localServerClip(String docId,
      {String owner = 'u1',
      int? collectionId,
      String? cachePath,
      String? thumbPath}) async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: docId,
          filePath: '',
          durationMs: 1,
          collectionId: Value(collectionId),
          thumbnailFilePath: Value(thumbPath),
          storageMode: const Value('server'),
          ownerScope: const Value('app_account'),
          ownerKey: Value(owner),
        ));
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: owner,
        remoteDocId: docId));
    if (cachePath != null) {
      await db.into(db.clipCacheEntries).insert(
          ClipCacheEntriesCompanion.insert(
              clipId: id,
              provider: 'server',
              ownerScope: 'app_account',
              ownerKey: owner,
              filePath: cachePath));
    }
    return id;
  }

  Future<List<Clip>> clips() => db.select(db.clips).get();

  test('새 클립: 제목·길이·연결·구간·태그를 넣는다', () async {
    await remote('d1', {
      'remoteDocId': 'd1',
      'storagePath': 'users/u1/clips/d1/video.mp4',
      'segments': [
        {'startMs': 0, 'endMs': 900, 'original': 'hi', 'trans': '안녕'},
      ],
      'tags': ['여름', '', 3, '여름', '바다'],
    });
    expect(await sync.pullServerClips('u1'), 1);

    final clip = (await clips()).single;
    expect(clip.title, 'd1');
    expect(clip.storageMode, 'server');
    final ref = (await db.select(db.clipSourceRefs).get()).single;
    expect([ref.remoteDocId, ref.ownerKey, ref.storagePath],
        ['d1', 'u1', 'users/u1/clips/d1/video.mp4']);
    expect((await db.select(db.segments).get()).single.trans, '안녕');
    final tags = {for (final t in await db.select(db.tags).get()) t.name};
    expect(tags, {'여름', '바다'}, reason: '빈 글·글 아닌 값은 버리고 같은 이름은 하나');
    expect(await db.select(db.clipTags).get(), hasLength(2));
  });

  // 칸이 빠진 구간(정리 잡 반복 853). 위 테스트는 원문·뜻을 적고 발음만 뺐는데
  // 발음을 보지 않아서, 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면
  // 서버에서 받은 클립의 자막에 'x' 원문·발음·뜻이 붙는다. 시각이 없으면 0이다.
  test('칸이 빠진 구간은 빈 자막과 0초로 넣는다', () async {
    await remote('d1', {
      'remoteDocId': 'd1',
      'segments': [
        <String, Object>{},
      ],
    });
    expect(await sync.pullServerClips('u1'), 1);

    final seg = (await db.select(db.segments).get()).single;
    expect([seg.original, seg.pron, seg.trans], ['', '', '']);
    expect([seg.startMs, seg.endMs], [0, 0]);
  });

  test('이미 있는 클립은 다시 넣지 않는다', () async {
    final folder = await db.into(db.collections).insert(
        CollectionsCompanion.insert(
            name: 'A', storageMode: const Value('server')));
    await localServerClip('d1', collectionId: folder);
    await remote('d1', {'remoteDocId': 'd1'});
    expect(await sync.pullServerClips('u1'), 0);
    expect(await clips(), hasLength(1));
  });

  test('폴더 없이 있던 클립은 미분류로 채우고 하나로 센다', () async {
    final id = await localServerClip('d1');
    await remote('d1', {});
    expect(await sync.pullServerClips('u1'), 1);
    final clip = (await clips()).single;
    expect(clip.id, id);
    final folder = await db.collectionsDao.findById(clip.collectionId!);
    expect(folder!.name, '미분류');
  });

  // 미분류 채우기는 그 클립만(정리 잡 반복 920). 위 테스트는 클립이 하나뿐이라
  // 고르기·고치기의 `..where(id)`를 빼도 통과했다 - 빠지면 **폴더에 든 다른
  // 클립까지 모두 '미분류'로 옮기거나**, 첫 클립을 잘못 골라 채우지 않는다.
  test('폴더에 든 다른 클립은 미분류로 옮기지 않는다', () async {
    final folder = await db.into(db.collections).insert(
        CollectionsCompanion.insert(
            name: 'A', storageMode: const Value('server')));
    await localServerClip('inA', collectionId: folder);
    await localServerClip('loose');
    await remote('inA', {'remoteDocId': 'inA'});
    await remote('loose', {'remoteDocId': 'loose'});
    expect(await sync.pullServerClips('u1'), 1);
    final names = {
      for (final c in await clips())
        c.title: (await db.collectionsDao.findById(c.collectionId!))!.name,
    };
    expect(names, {'inA': 'A', 'loose': '미분류'});
  });

  // 폴더 이름이 빈칸뿐인 서버 클립(정리 잡 반복 877). 다른 테스트는 이름이 없거나
  // 제대로 된 이름만 받아서, 빈 이름 판단의 `.trim()`을 빼도 통과했다 - 그러면
  // 빈칸뿐인 이름이 '미분류' 대신 이름 없는('') 폴더가 된다.
  test('폴더 이름이 빈칸뿐이면 미분류, 앞뒤 빈칸은 뗀다', () async {
    await remote('d1', {'collectionName': '   '});
    await remote('d2', {'collectionName': '  여행  '});
    expect(await sync.pullServerClips('u1'), 2);
    final names = {
      for (final c in await clips())
        c.title: (await db.collectionsDao.findById(c.collectionId!))!.name,
    };
    expect(names, {'d1': '미분류', 'd2': '여행'});
  });

  group('서버에서 지워진 클립', () {
    test('이 기기에서도 지우고 받아 둔 파일도 지운다', () async {
      final cache = File('${tmp.path}/cache.mp4')..writeAsBytesSync([1]);
      final folder = await db.into(db.collections).insert(
          CollectionsCompanion.insert(
              name: '여행', storageMode: const Value('server')));
      await localServerClip('gone',
          collectionId: folder, cachePath: cache.path);
      await remote('kept', {'remoteDocId': 'kept'});

      expect(await sync.pullServerClips('u1'), 2, reason: '하나 받고 하나 지움');
      expect((await clips()).map((c) => c.title), ['kept']);
      expect(cache.existsSync(), isFalse);
      expect(await db.collectionsDao.findById(folder), isNull,
          reason: '비게 된 폴더도 치운다');
    });

    // 지워진 클립의 파일만(정리 잡 반복 920). 받아 둔 파일이 지워진 클립 것뿐인
    // 테스트라 캐시 줄 고르기의 `..where(clipId)`를 빼도 통과했다 - 빠지면 **남는
    // 클립의 받아 둔 영상까지 지운다.**
    test('남는 클립의 받아 둔 파일은 지우지 않는다', () async {
      final goneCache = File('${tmp.path}/gone.mp4')..writeAsBytesSync([1]);
      final keptCache = File('${tmp.path}/kept.mp4')..writeAsBytesSync([1]);
      await localServerClip('gone', cachePath: goneCache.path);
      await localServerClip('kept', cachePath: keptCache.path);
      await remote('kept', {'remoteDocId': 'kept'});

      await sync.pullServerClips('u1');

      expect((await clips()).map((c) => c.title), ['kept']);
      expect(goneCache.existsSync(), isFalse);
      expect(keptCache.existsSync(), isTrue);
    });

    // 지금 동작(결함 후보, 반복 338): 이 길은 받아 둔 영상만 지우고 썸네일은
    // 두고 간다. 사용자가 직접 지울 때는 썸네일도 지운다(5차 389 - 안 지우면
    // 클립은 없는데 그림만 남아 저장 용량에 계속 잡힌다).
    test('지금 동작: 받아 둔 썸네일 파일은 남는다', () async {
      final cache = File('${tmp.path}/cache.mp4')..writeAsBytesSync([1]);
      final thumb = File('${tmp.path}/thumb.jpg')..writeAsBytesSync([1]);
      await localServerClip('gone',
          cachePath: cache.path, thumbPath: thumb.path);

      expect(await sync.pullServerClips('u1'), 1);

      expect(await clips(), isEmpty);
      expect(cache.existsSync(), isFalse);
      expect(thumb.existsSync(), isTrue);
    });

    // 받아 둔 파일이 여러 계정 몫으로 있으면 그 클립의 것을 모두 지운다
    // (클립 줄이 사라지므로 남기면 가리키는 것이 없다).
    test('그 클립에 받아 둔 파일이 여럿이면 모두 지운다', () async {
      final mine = File('${tmp.path}/mine.mp4')..writeAsBytesSync([1]);
      final other = File('${tmp.path}/other.mp4')..writeAsBytesSync([1]);
      final id = await localServerClip('gone', cachePath: mine.path);
      await db.into(db.clipCacheEntries).insert(
          ClipCacheEntriesCompanion.insert(
              clipId: id,
              provider: 'server',
              ownerScope: 'app_account',
              ownerKey: 'u2',
              filePath: other.path));

      expect(await sync.pullServerClips('u1'), 1);

      expect(mine.existsSync(), isFalse);
      expect(other.existsSync(), isFalse);
      expect(await db.select(db.clipCacheEntries).get(), isEmpty);
    });

    // 파일이 이미 없어도(사용자가 캐시를 비웠다) 클립 줄은 치운다.
    test('받아 둔 파일이 이미 없어도 클립은 지운다', () async {
      await localServerClip('gone', cachePath: '${tmp.path}/없는 파일.mp4');
      expect(await sync.pullServerClips('u1'), 1);
      expect(await clips(), isEmpty);
    });

    test('다른 계정의 서버 클립은 건드리지 않는다', () async {
      await localServerClip('theirs', owner: 'u2');
      expect(await sync.pullServerClips('u1'), 0);
      expect((await clips()).map((c) => c.title), ['theirs']);
    });

    test('문서 id가 아니라 remoteDocId 칸으로 맞춘다', () async {
      await localServerClip('r-1');
      await remote('doc-x', {'remoteDocId': 'r-1'});
      expect(await sync.pullServerClips('u1'), 1, reason: '미분류 채우기 하나');
      expect(await clips(), hasLength(1));
    });
  });
}
