// 이 기기 클립을 서버로 옮기는 본길과 되돌리기(정리 잡 반복 198).
//
// `server_upload_rollback_test`는 "moveClipToServer는 DB와 Firebase가 다 있어야 돌아서
// 통째로 부르는 테스트를 두기 어렵다"며 소스 글자만 봤다. 반복 196에서 계정을 받게 했고
// 저장소(`UserFileStorage.instance`)는 바꿔 끼울 수 있어서, 이제 **실제로 돌린다**:
// - 올린 뒤 서버 문서·연결 줄·캐시 줄·클립 줄이 서버 것으로 바뀌고 빈 콜렉션을 치운다
// - **자리가 없으면 아무것도 올리지 않고** 고칠 수 있는 말로 막는다(5차 518)
// - 올린 뒤 엎어지면 **이번에 올린 파일을 지우고**(5차 510) 클립은 기기 것 그대로 둔다.
//   Error(StateError)여도 지운다(5차 563)
//
// 실행: flutter test test/core/domain/collection_clip/clip_move_to_server_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_cloud_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_detail_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_remote_library_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/collection_group_mirror_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/remote_doc_id_resolver.dart';
import 'package:parrokit/core/domain/collection_clip/data/repositories/clip_migration_repository_impl.dart';
import 'package:parrokit/core/domain/collection_clip/data/services/storage_quota_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

/// R2 대신. 올린 경로와 지운 경로를 적는다.
class _Storage implements UserFileStorage {
  final uploaded = <String>[];
  final deleted = <String>[];

  @override
  Future<UploadedFile> uploadFile(File file,
      {required String path,
      String? contentType,
      void Function(int sent, int total)? onProgress}) async {
    final size = await file.length();
    onProgress?.call(size, size);
    uploaded.add(path);
    return UploadedFile(path: path, url: 'https://r2/$path', size: size);
  }

  @override
  Future<bool> deleteQuietly({String? path, String? url}) async {
    deleted.add(path ?? url ?? '');
    return true;
  }

  @override
  Future<UploadedFile> uploadBytes(Uint8List bytes,
          {required String path,
          String? contentType,
          void Function(int sent, int total)? onProgress}) =>
      throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => null;
}

class _FileSync implements ClipFileSyncDatasource {
  _FileSync(this.path);
  final String path;
  @override
  Future<String> resolveUploadSourcePath(Clip clip) async => path;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Thumb implements ClipThumbnailDatasource {
  _Thumb(this.path);
  final String path;
  @override
  Future<String?> ensureThumbnailFile(
          {required int clipId,
          required String videoPath,
          String? existingThumbnailPath,
          String? remoteDocId}) async =>
      path;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Mirror implements CollectionGroupMirrorDatasource {
  _Mirror(this.db);
  @override
  final AppDatabase db;
  @override
  Future<int?> mirrorCollectionForClip(
      {required int? currentCollectionId,
      required String destinationStorageMode}) async {
    if (currentCollectionId == null) return null;
    return (await db.collectionsDao.findOrCreate('A', destinationStorageMode))
        .id;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Ids implements RemoteDocIdResolver {
  @override
  String newClipDocId() => 'r1';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _CloudMeta implements ClipCloudMetadataDatasource {
  @override
  Future<List<String>> groupNamesForCollection(int? collectionId) async =>
      const [];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// 구간 읽기에서 엎어지게 할 수 있다(올린 뒤 실패).
class _Details extends ClipDetailQueryDatasource {
  _Details(super.db);
  bool fail = false;

  /// 있으면 이것을 던진다(Firebase 쪽 실패 흉내).
  Object? error;
  @override
  Future<List<Segment>> segmentsForClip(int clipId) async {
    if (error != null) throw error!;
    if (fail) throw StateError('구간을 못 읽었다');
    return super.segmentsForClip(clipId);
  }
}

class _Quota implements StorageQuotaService {
  bool allowed = true;
  @override
  Future<StorageQuotaResult> check({required int bytes}) async =>
      StorageQuotaResult(
          allowed: allowed,
          usedBytes: 0,
          quotaBytes: 100,
          remainingBytes: allowed ? 100 : 0,
          tier: 'free');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Coordinator implements LibraryEntitySyncCoordinator {
  final deleted = <int>[];
  @override
  Future<void> deleteCollection(int id) async => deleted.add(id);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Unused implements ClipRemoteLibrarySyncDatasource {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}은 이 길에서 부르면 안 된다');
}

void main() {
  late Directory root;
  late AppDatabase db;
  late FakeFirebaseFirestore firestore;
  late _Storage storage;
  late _Quota quota;
  late _Details details;
  late _Coordinator coordinator;
  late ClipMigrationRepositoryImpl repo;
  late String videoPath;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('move_to_server');
    PathProviderPlatform.instance = _PathProvider(root.path);
    videoPath = '${root.path}/video.mp4';
    await File(videoPath).writeAsBytes(List.filled(7, 1));
    final thumbPath = '${root.path}/thumb.jpg';
    await File(thumbPath).writeAsBytes(List.filled(3, 1));
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    firestore = FakeFirebaseFirestore();
    storage = _Storage();
    // 기본값(R2)을 읽으면 Firebase를 연다 - 읽지 않고 바로 바꿔 끼운다.
    // 테스트 파일마다 따로 돌므로 되돌릴 필요가 없다.
    UserFileStorage.instance = storage;
    quota = _Quota();
    details = _Details(db);
    coordinator = _Coordinator();
    final drive = _Drive();
    repo = ClipMigrationRepositoryImpl(
      db: db,
      sourceRefDatasource:
          ClipSourceRefDatasource(db, drive, currentUid: () => 'u1'),
      thumbnailDatasource: _Thumb(thumbPath),
      fileSyncDatasource: _FileSync(videoPath),
      collectionGroupMirrorDatasource: _Mirror(db),
      remoteLibrarySyncDatasource: _Unused(),
      firestoreMetadataDatasource:
          ClipFirestoreMetadataDatasource(db, firestore: firestore),
      cloudMetadataDatasource: _CloudMeta(),
      detailQueryDatasource: details,
      remoteDocIdResolver: _Ids(),
      googleDriveStorageService: drive,
      libraryEntitySyncCoordinator: coordinator,
      storageQuotaService: quota,
      currentUid: () => 'u1',
    );
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  Future<(int, int)> localClip() async {
    final collection = await db.collectionsDao
        .findOrCreate('A', ClipStorageConstants.storageModeLocal);
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
        title: '제목',
        filePath: videoPath,
        durationMs: 1234,
        collectionId: Value(collection.id)));
    return (id, collection.id);
  }

  Future<Clip> row(int id) =>
      (db.select(db.clips)..where((c) => c.id.equals(id))).getSingle();

  DocumentReferenceLike doc() => DocumentReferenceLike(firestore
      .collection('users')
      .doc('u1')
      .collection('namespaces')
      .doc('library')
      .collection('clips')
      .doc('r1'));

  test('올리고 → 서버 문서·연결·캐시·클립 줄을 서버 것으로 → 빈 콜렉션 치운다', () async {
    final (id, oldCollection) = await localClip();
    final progress = <String>[];
    await repo.moveClipToServer(id, onProgress: (_, __, m) => progress.add(m));

    expect(storage.uploaded, [
      'users/u1/clips/r1/video.mp4',
      'users/u1/clips/r1/thumbnail.jpg',
    ]);
    expect(storage.deleted, isEmpty);
    expect(progress.first, '영상 파일을 확인하고 있어요');
    expect(progress, contains('서버에 업로드하고 있어요'));

    final data = (await doc().get())!;
    expect(data[ClipStorageConstants.localIdField], id);
    expect(data['ownerKey'], 'u1');
    expect(data['storageBytes'], 7);
    expect(data['storagePath'], 'users/u1/clips/r1/video.mp4');
    expect(data['downloadUrl'], 'https://r2/users/u1/clips/r1/video.mp4');
    expect(data['thumbnailStoragePath'], 'users/u1/clips/r1/thumbnail.jpg');
    expect(data['title'], '제목');
    expect(data['collectionName'], 'A');

    final ref = (await db.select(db.clipSourceRefs).get()).single;
    expect([ref.provider, ref.ownerScope, ref.ownerKey, ref.remoteDocId],
        ['server', 'app_account', 'u1', 'r1']);
    final cache = (await db.select(db.clipCacheEntries).get()).single;
    expect(cache.filePath, videoPath, reason: '받아 둔 파일로 남긴다');

    final clip = await row(id);
    expect(clip.storageMode, ClipStorageConstants.storageModeServer);
    expect(clip.ownerScope, ClipStorageConstants.ownerScopeAppAccount);
    expect(clip.ownerKey, 'u1');
    expect(clip.filePath, '');
    expect(clip.storageBytes, 7);
    expect(coordinator.deleted, [oldCollection]);
    expect(await db.collectionsDao.findById(oldCollection), isNull);
  });

  // 옛 폰에서 올린 클립과 기기 안 번호가 겹쳐도 그 문서는 남는다(안드로이드
  // 점검 209번).
  test('다른 기기에서 올린, 번호가 같은 클립의 서버 문서는 그대로 둔다', () async {
    final (id, _) = await localClip();
    final clips = firestore.collection('users/u1/namespaces/library/clips');
    await clips.doc('phone-a').set({
      ClipStorageConstants.localIdField: id,
      'remoteDocId': 'phone-a',
      'storagePath': 'users/u1/clips/phone-a/video.mp4',
      'title': '옛 폰에서 올린 것',
    });

    await repo.moveClipToServer(id);

    expect(
        (await clips.get()).docs.map((d) => d.id).toSet(), {'phone-a', 'r1'});
  });

  // 옆 클립은 그대로(정리 잡 반복 923). 위 테스트는 클립이 하나뿐이라 클립 줄 고치기와
  // 콜렉션 고르기의 `..where(...)`를 통째로 빼도 통과했다 - 빠지면 **클립 하나를
  // 올리는데 기기의 모든 클립이 서버 것(빈 경로)으로 바뀌고**, 서버 문서의 폴더
  // 이름이 첫 폴더 이름이 된다.
  test('클립 하나를 올려도 옆의 기기 클립은 기기 것 그대로', () async {
    final sideFolder = await db.collectionsDao
        .findOrCreate('B', ClipStorageConstants.storageModeLocal);
    final side = await db.into(db.clips).insert(ClipsCompanion.insert(
        title: '옆',
        filePath: '/docs/side.mp4',
        durationMs: 1,
        collectionId: Value(sideFolder.id)));
    final (id, _) = await localClip();

    await repo.moveClipToServer(id);

    expect((await doc().get())!['collectionName'], 'A');
    final after = await row(side);
    expect(
        [after.storageMode, after.ownerScope, after.filePath, after.collectionId],
        [
          ClipStorageConstants.storageModeLocal,
          'device',
          '/docs/side.mp4',
          sideFolder.id
        ]);
  });

  // 자막 구간도 서버 문서에 적는다. 이 줄이 깨지면 서버 사본(다른 기기·
  // 다시 받기)에서 자막이 사라진다. 전에는 구간 없는 클립만 옮겨 봤다
  // (정리 잡 반복 441).
  test('자막 구간을 차례대로 서버 문서에 적는다', () async {
    final (id, _) = await localClip();
    for (final (start, end, original, pron, trans) in [
      (0, 1000, 'Hello', '헬로', '안녕'),
      (1000, 2500, 'World', '월드', ''),
    ]) {
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: id,
          startMs: start,
          endMs: end,
          original: original,
          pron: pron,
          trans: trans));
    }
    await repo.moveClipToServer(id);

    final segments = (await doc().get())!['segments'] as List;
    expect(segments, [
      {'startMs': 0, 'endMs': 1000, 'original': 'Hello', 'pron': '헬로', 'trans': '안녕'},
      {'startMs': 1000, 'endMs': 2500, 'original': 'World', 'pron': '월드', 'trans': ''},
    ]);
  });

  test('자리가 없으면 아무것도 올리지 않고 막는다', () async {
    quota.allowed = false;
    final (id, _) = await localClip();
    await expectLater(
        repo.moveClipToServer(id), throwsA(isA<ClipTransferBlocked>()));
    expect(storage.uploaded, isEmpty);
    expect((await row(id)).storageMode, ClipStorageConstants.storageModeLocal);
    expect(await doc().get(), isNull);
  });

  test('올린 뒤 엎어지면(Error여도) 이번에 올린 파일을 지우고 클립은 그대로', () async {
    details.fail = true;
    final (id, oldCollection) = await localClip();
    await expectLater(repo.moveClipToServer(id), throwsStateError);
    expect(storage.deleted, storage.uploaded, reason: '올린 둘을 모두 지운다');
    expect(storage.deleted, hasLength(2));
    final clip = await row(id);
    expect(clip.storageMode, ClipStorageConstants.storageModeLocal);
    expect(clip.filePath, videoPath);
    expect(await db.select(db.clipSourceRefs).get(), isEmpty);
    expect(await db.collectionsDao.findById(oldCollection), isNotNull);
  });

  // Firebase 예외는 따로 잡는 갈래(code를 로그에 남긴다)로 간다. 그 갈래도
  // 올린 파일을 지우고 같은 예외를 그대로 던져야 한다(정리 잡 반복 442).
  test('올린 뒤 Firebase가 엎어져도 올린 파일을 지우고 그 예외를 그대로 던진다', () async {
    final failure =
        FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    details.error = failure;
    final (id, oldCollection) = await localClip();
    await expectLater(repo.moveClipToServer(id), throwsA(same(failure)));
    expect(storage.deleted, storage.uploaded, reason: '올린 둘을 모두 지운다');
    expect(storage.deleted, hasLength(2));
    final clip = await row(id);
    expect(clip.storageMode, ClipStorageConstants.storageModeLocal);
    expect(clip.filePath, videoPath);
    expect(await db.select(db.clipSourceRefs).get(), isEmpty);
    expect(await db.collectionsDao.findById(oldCollection), isNotNull);
  });

  test('이미 서버에 있고 연결이 있으면 아무것도 안 한다', () async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
        title: 'c',
        filePath: '',
        durationMs: 1,
        storageMode: const Value('server'),
        ownerScope: const Value('app_account'),
        ownerKey: const Value('u1')));
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        remoteDocId: 'old'));
    await repo.moveClipToServer(id);
    expect(storage.uploaded, isEmpty);
  });

  test('올릴 파일이 없으면 올리기 전에 던진다', () async {
    final (id, _) = await localClip();
    await File(videoPath).delete();
    await expectLater(repo.moveClipToServer(id), throwsStateError);
    expect(storage.uploaded, isEmpty);
  });
}

/// 문서 하나를 읽는 작은 감싸개(테스트를 짧게).
class DocumentReferenceLike {
  DocumentReferenceLike(this.ref);
  final dynamic ref;
  Future<Map<String, dynamic>?> get() async => (await ref.get()).data();
}
