// ============================================================================
// lib/core/collection_media/data/datasources/clip_remote_library_sync_datasource.dart
// ============================================================================
//
// [역할]
// 계정의 서버(Firestore)/클라우드(Google Drive) 클립 목록을 조회해서, 이
// 기기 로컬 DB에 아직 없는 클립을 찾아 로컬에 반영(pull sync)하는
// datasource. 다른 기기에서 서버/클라우드로 옮긴 클립을 이 기기에서도
// 보이게 하기 위한 용도입니다.
//
// [레이어]
// Core > Collection Media > Data > Datasources
// ============================================================================

import 'package:parrokit/core/domain/collection_clip/data/utils/clip_content.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_row_deletion.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/collection_pruning.dart';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart'
    show GetOptions, QueryDocumentSnapshot, Source;
import 'package:drift/drift.dart';

import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'clip_firestore_metadata_datasource.dart';
import 'clip_source_ref_datasource.dart';
import 'library_entity_sync_coordinator.dart';

class ClipRemoteLibrarySyncDatasource {
  final AppDatabase db;
  final ClipFirestoreMetadataDatasource firestoreMetadataDatasource;
  final ClipSourceRefDatasource sourceRefDatasource;
  final GoogleDriveStorageService googleDriveStorageService;
  final LibraryEntitySyncCoordinator libraryEntitySyncCoordinator;

  ClipRemoteLibrarySyncDatasource(
    this.db,
    this.firestoreMetadataDatasource,
    this.sourceRefDatasource,
    this.googleDriveStorageService,
    this.libraryEntitySyncCoordinator,
  );

  /// [uid] 계정의 서버 클립 중 이 기기에 없는 것을 로컬로 받아옵니다.
  /// 새로 반영된 클립 개수를 반환합니다.
  Future<int> pullServerClips(String uid) async {
    final knownDocIds =
        await _localDocIds(ClipStorageConstants.providerServer, uid);
    // 서버에서만 읽는다. 망이 없으면 Firestore는 오류 대신 빈 결과를 줄 수
    // 있고, 그러면 아래에서 '서버에서 지워졌다'로 알고 기기 클립을 지운다
    // (안드로이드 점검 208번).
    final snapshot = await firestoreMetadataDatasource
        .libraryClipsRef(uid)
        .get(const GetOptions(source: Source.server));
    AppLogger.i(
      '[Clip][RemoteSync] server-pull start uid=$uid docs=${snapshot.docs.length}',
    );
    var pulledCount = 0;

    for (final doc in snapshot.docs) {
      final data = doc.data();
      final remoteDocId = data['remoteDocId'] as String? ?? doc.id;
      final existingClipId = await _findLocalClipId(
        provider: ClipStorageConstants.providerServer,
        ownerKey: uid,
        remoteDocId: remoteDocId,
      );
      if (existingClipId != null) {
        final backfilled = await _backfillUncategorizedIfNeeded(
          existingClipId,
          ClipStorageConstants.storageModeServer,
        );
        final edited = await _matchServerClip(existingClipId, uid, doc);
        if (backfilled || edited) pulledCount++;
        continue;
      }

      final clipId = await _insertClipRow(
        data: data,
        storageMode: ClipStorageConstants.storageModeServer,
        ownerScope: ClipStorageConstants.ownerScopeAppAccount,
        ownerKey: uid,
      );
      await sourceRefDatasource.upsertClipSourceRef(
        clipId: clipId,
        provider: ClipStorageConstants.providerServer,
        ownerScope: ClipStorageConstants.ownerScopeAppAccount,
        ownerKey: uid,
        remoteDocId: remoteDocId,
        storagePath: data['storagePath'] as String?,
        downloadUrl: data['downloadUrl'] as String?,
        thumbnailStoragePath: data['thumbnailStoragePath'] as String?,
        thumbnailDownloadUrl: data['thumbnailDownloadUrl'] as String?,
        lastSyncedAt: ClipContent.serverTime(data) ?? DateTime.now(),
      );
      await _insertSegments(clipId, data['segments']);
      await _insertTags(clipId, data['tags']);
      pulledCount++;
    }

    // 서버가 source of truth. 이번에 조회한 문서 목록에 없는 로컬 서버
    // 클립은 서버에서 직접(콘솔 등 앱 밖에서) 지워진 것이므로 그대로
    // 정리한다. (gdrive 쪽은 이미 _pruneLocalClipsGoneFromCloud로 하고
    // 있었는데 서버 쪽엔 대응되는 정리가 빠져있었다.)
    final remoteDocIds = snapshot.docs
        .map((doc) => (doc.data()['remoteDocId'] as String?) ?? doc.id)
        .toSet();
    pulledCount += await _pruneLocalClipsGoneFromServer(
      uid: uid,
      remoteDocIds: remoteDocIds,
      knownDocIds: knownDocIds,
    );

    AppLogger.i('[Clip][RemoteSync] server-pull done pulled=$pulledCount');
    return pulledCount;
  }

  /// 이미 있는 서버 클립 [clipId]를 서버 문서 [doc]와 맞춘다. 이 기기 것이
  /// 바뀌었으면 true.
  ///
  /// 전에는 이미 있는 클립을 건너뛰기만 해서, 다른 기기에서 고친 제목·자막·태그·
  /// 폴더가 끝내 안 왔다(손님 눈 목록 40 '아3', 12-26). 다르면 둘 중 하나다.
  ///
  /// - 우리가 마지막으로 본 뒤에 **다른 기기가 고쳤다** - 서버 것을 받는다
  /// - 그런 적이 없다 - 이 기기에서 고친 것이 아직 안 올라갔다(고친 것을 보내지
  ///   않던 옛 앱에서 고쳤다). 이 기기 것을 보낸다. 서버 것을 받으면 고쳐 둔
  ///   자막이 사라진다
  Future<bool> _matchServerClip(
    int clipId,
    String uid,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    // 이 기기에서 막 고친 것이 올라가는 중이다.
    if (doc.metadata.hasPendingWrites) return false;
    final data = doc.data();
    final server = ClipContent.fromServer(data);
    final mine = await ClipContent.onDevice(db, clipId);
    final ref = await sourceRefDatasource.getClipSourceRef(
      clipId: clipId,
      provider: ClipStorageConstants.providerServer,
      ownerScope: ClipStorageConstants.ownerScopeAppAccount,
      ownerKey: uid,
    );
    if (mine == null || ref == null) return false;

    final changes = mine.changesFrom(server);
    final editedAt = ClipContent.editedAt(data);
    if (changes.isEmpty) {
      await _markSeen(ref, ClipContent.serverTime(data));
      return false;
    }
    if (editedAt != null && _isAfter(editedAt, ref.lastSyncedAt)) {
      await _applyServerContent(clipId, server, mine);
      await _markSeen(ref, editedAt);
      return true;
    }

    if (editedAt == null) {
      // 옛 앱의 것끼리 다르다. 이 기기에 없는 것이 지운 것인지 못 받은 것인지
      // 모르니, 비운 채로 서버의 자막과 태그를 지우지는 않는다.
      if (mine.segments.isEmpty) changes.remove('segments');
      if (mine.tags.isEmpty) changes.remove('tags');
      if (changes.isEmpty) return false;
    }
    try {
      await settleCloudWrite(firestoreMetadataDatasource.updateLibraryClipDoc(
          doc.reference, changes));
      AppLogger.i(
          '[Clip][RemoteSync] sent-edit clipId=$clipId ${changes.keys.toList()}');
    } catch (e) {
      AppLogger.w('[Clip][RemoteSync] sent-edit failed clipId=$clipId: $e');
    }
    return false;
  }

  /// DB는 초까지만 적는다. 그 아래를 재면 받은 것을 매번 새것으로 본다.
  static int _seconds(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;

  static bool _isAfter(DateTime a, DateTime? b) =>
      b == null || _seconds(a) > _seconds(b);

  /// 서버의 [at] 것까지 이 기기에 있다고 적는다.
  Future<void> _markSeen(ClipSourceRef ref, DateTime? at) async {
    final seen = ref.lastSyncedAt;
    if (at == null || (seen != null && _seconds(at) == _seconds(seen))) return;
    await (db.update(db.clipSourceRefs)
          ..where((r) =>
              r.clipId.equals(ref.clipId) &
              r.provider.equals(ref.provider) &
              r.ownerScope.equals(ref.ownerScope) &
              r.ownerKey.equals(ref.ownerKey)))
        .write(ClipSourceRefsCompanion(lastSyncedAt: Value(at)));
  }

  /// 영상 파일·썸네일·복습 기록은 그대로 두고 고친 칸만 서버 것으로 바꾼다.
  Future<void> _applyServerContent(
    int clipId,
    ClipContent server,
    ClipContent mine,
  ) =>
      db.transaction(() async {
        final collectionId = server.sameFolder(mine)
            ? null
            : await _resolveCollectionId(
                server.folder,
                ClipStorageConstants.storageModeServer,
                collectionRemoteId: server.folderRemoteId,
              );
        await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
          ClipsCompanion(
            title: Value(server.title),
            durationMs: Value(server.durationMs),
            collectionId: collectionId == null
                ? const Value.absent()
                : Value(collectionId),
          ),
        );
        if (!server.sameSegments(mine)) {
          await (db.delete(db.segments)..where((s) => s.clipId.equals(clipId)))
              .go();
          await _insertSegments(clipId, server.segments);
        }
        if (!server.sameTags(mine)) {
          await (db.delete(db.clipTags)
                ..where((ct) => ct.clipId.equals(clipId)))
              .go();
          await _insertTags(clipId, server.tags.toList());
        }
      });

  /// 원격 목록을 읽기 **전에** 이 기기에 있던 클립의 원격 id. 정리는 이 안에서만 한다.
  /// 목록을 읽은 뒤 이 기기에서 올린 클립은 그 목록에 없지만 지워진 것이 아니다
  /// (안드로이드 점검 210번).
  Future<Set<String>> _localDocIds(String provider, String ownerKey) async => {
        for (final ref in await (db.select(db.clipSourceRefs)
              ..where((r) =>
                  r.provider.equals(provider) & r.ownerKey.equals(ownerKey)))
            .get())
          ref.remoteDocId,
      };

  /// [uid] 소유의 서버 클립 중, 이번에 조회한 원격 문서 목록에 더 이상
  /// 없는 것을 찾아 로컬에서 정리합니다(캐시 파일 포함). 정리한 클립
  /// 개수를 반환합니다.
  Future<int> _pruneLocalClipsGoneFromServer({
    required String uid,
    required Set<String> remoteDocIds,
    required Set<String> knownDocIds,
  }) async {
    final localRefs = await (db.select(db.clipSourceRefs)
          ..where(
            (r) =>
                r.provider.equals(ClipStorageConstants.providerServer) &
                r.ownerKey.equals(uid),
          ))
        .get();

    var removedCount = 0;
    for (final ref in localRefs) {
      if (remoteDocIds.contains(ref.remoteDocId)) continue;
      if (!knownDocIds.contains(ref.remoteDocId)) continue;
      AppLogger.i(
        '[Clip][RemoteSync] server-pull remote-gone clipId=${ref.clipId} remoteDocId=${ref.remoteDocId}',
      );
      final removed = await _deleteLocalClip(ref.clipId);
      if (removed) removedCount++;
    }
    return removedCount;
  }

  /// [accountKey](gdrive 계정) 소유 클립 중 이 기기에 없는 것을 로컬로
  /// 받아옵니다. 새로 반영된 클립 개수를 반환합니다.
  Future<int> pullCloudClips(String accountKey) async {
    final knownDocIds = await _localDocIds(
        ClipStorageConstants.providerGoogleDrive, accountKey);
    final clipFolders = await googleDriveStorageService.listClipFolders();
    AppLogger.i(
      '[Clip][RemoteSync] cloud-pull start accountKey=$accountKey folders=${clipFolders.length}',
    );
    var pulledCount = 0;

    for (final (remoteDocId, folderId) in clipFolders) {
      final existingClipId = await _findLocalClipId(
        provider: ClipStorageConstants.providerGoogleDrive,
        ownerKey: accountKey,
        remoteDocId: remoteDocId,
      );
      if (existingClipId != null) {
        AppLogger.d(
            '[Clip][RemoteSync] cloud-pull skip-existing remoteDocId=$remoteDocId');
        final backfilled = await _backfillUncategorizedIfNeeded(
          existingClipId,
          ClipStorageConstants.storageModeGoogleDrive,
        );
        if (backfilled) pulledCount++;
        continue;
      }

      final Map<String, String> files;
      final String? metadataFileId;
      final Map<String, dynamic>? data;
      try {
        files = await googleDriveStorageService.listFilesInFolder(folderId);
        metadataFileId = files['metadata.json'];
        data = metadataFileId == null
            ? null
            : await _downloadJsonMap(metadataFileId);
      } on StateError catch (e) {
        // Drive가 이 클립만 안 준다. 나머지는 받고, 이것은 다음에 받는다.
        // 망이 끊긴 것(StateError가 아님)이면 그대로 던져 처음부터 다시 받는다.
        AppLogger.w(
          '[Clip][RemoteSync] cloud-pull skip-unreadable remoteDocId=$remoteDocId $e',
        );
        continue;
      }
      if (metadataFileId == null) {
        AppLogger.w(
          '[Clip][RemoteSync] cloud-pull skip-no-metadata remoteDocId=$remoteDocId files=${files.keys.toList()}',
        );
        continue;
      }
      if (data == null) {
        AppLogger.w(
          '[Clip][RemoteSync] cloud-pull skip-bad-metadata remoteDocId=$remoteDocId',
        );
        continue;
      }

      // metadata.json은 있지만 실제 영상 파일이 없는 폴더는, 예전에 이동/
      // 삭제 중 일부 파일만 지워지고 남은 고아 폴더다. 이런 폴더까지
      // 클립으로 만들면 같은 클립이 두 개로 보이는 원인이 되므로, 건너뛰고
      // 폴더 자체를 정리한다.
      final videoFileName = _fileNameFromPath(data['storagePath'] as String?);
      if (videoFileName == null) {
        AppLogger.w(
          '[Clip][RemoteSync] cloud-pull skip-no-video-name remoteDocId=$remoteDocId',
        );
        continue;
      }
      final videoFileId = files[videoFileName];
      if (videoFileId == null) {
        AppLogger.w(
          '[Clip][RemoteSync] cloud-pull skip-orphan-no-video remoteDocId=$remoteDocId files=${files.keys.toList()}',
        );
        await googleDriveStorageService.deleteFile(folderId);
        continue;
      }

      final clipId = await _insertClipRow(
        data: data,
        storageMode: ClipStorageConstants.storageModeGoogleDrive,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: accountKey,
      );
      await sourceRefDatasource.upsertClipSourceRef(
        clipId: clipId,
        provider: ClipStorageConstants.providerGoogleDrive,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: accountKey,
        remoteDocId: remoteDocId,
        storagePath: data['storagePath'] as String?,
        remoteFileId: videoFileId,
        thumbnailStoragePath: data['thumbnailStoragePath'] as String?,
        thumbnailRemoteFileId:
            files[_fileNameFromPath(data['thumbnailStoragePath'] as String?)],
        cloudFolderId: folderId,
        metadataPath: 'clips/$remoteDocId/metadata.json',
        lastSyncedAt: DateTime.now(),
      );
      await _insertSegments(clipId, data['segments']);
      await _insertTags(clipId, data['tags']);
      pulledCount++;
    }

    // Drive가 source of truth. 이번에 조회한 폴더 목록에 없는 로컬 gdrive
    // 클립은 Drive에서 직접(앱 밖에서) 지워진 것이므로 그대로 정리한다.
    final remoteFolderIds = clipFolders.map((f) => f.$1).toSet();
    pulledCount += await _pruneLocalClipsGoneFromCloud(
      accountKey: accountKey,
      remoteFolderIds: remoteFolderIds,
      knownDocIds: knownDocIds,
    );

    AppLogger.i('[Clip][RemoteSync] cloud-pull done pulled=$pulledCount');
    return pulledCount;
  }

  /// [accountKey] 소유의 gdrive 클립 중, 이번에 조회한 Drive 폴더 목록에
  /// 더 이상 없는 것을 찾아 로컬에서 정리합니다(캐시 파일 포함). 정리한
  /// 클립 개수를 반환합니다.
  Future<int> _pruneLocalClipsGoneFromCloud({
    required String accountKey,
    required Set<String> remoteFolderIds,
    required Set<String> knownDocIds,
  }) async {
    final localRefs = await (db.select(db.clipSourceRefs)
          ..where(
            (r) =>
                r.provider.equals(ClipStorageConstants.providerGoogleDrive) &
                r.ownerKey.equals(accountKey),
          ))
        .get();

    var removedCount = 0;
    for (final ref in localRefs) {
      if (remoteFolderIds.contains(ref.remoteDocId)) continue;
      if (!knownDocIds.contains(ref.remoteDocId)) continue;
      AppLogger.i(
        '[Clip][RemoteSync] cloud-pull remote-gone clipId=${ref.clipId} remoteDocId=${ref.remoteDocId}',
      );
      final removed = await _deleteLocalClip(ref.clipId);
      if (removed) removedCount++;
    }
    return removedCount;
  }

  /// 원격에 이미 없는 클립의 로컬 흔적(DB 행, 캐시 파일)만 정리합니다.
  /// 원격 삭제는 시도하지 않습니다 — 애초에 원격에 없어서 호출된 경로라
  /// deleteFile을 다시 불러도 404만 돌아옵니다.
  Future<bool> _deleteLocalClip(int clipId) async {
    final target = await (db.select(db.clips)
          ..where((c) => c.id.equals(clipId))
          ..limit(1))
        .getSingleOrNull();
    if (target == null) return false;

    final oldCollectionId = target.collectionId;
    final cacheEntries = await (db.select(db.clipCacheEntries)
          ..where((c) => c.clipId.equals(clipId)))
        .get();

    await deleteClipRows(db, clipId);

    if (oldCollectionId != null) {
      await _pruneCollectionIfEmpty(oldCollectionId);
    }

    for (final cacheEntry in cacheEntries) {
      try {
        final abs = await ClipPathUtils.absolutePathFor(cacheEntry.filePath);
        final file = File(abs);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }

    return true;
  }

  /// 클립이 빠져나간 콜렉션에 더 이상 클립이 없으면 콜렉션을 지운다.
  /// 원격에 동기화된 콜렉션(server/gdrive)이면 원격 문서도 함께 지워야
  /// 다음 pull 동기화 때 빈 콜렉션이 다시 살아나지 않는다.
  // 치우는 일 자체는 collection_pruning.dart 한 곳에 있다(반복 102).
  Future<void> _pruneCollectionIfEmpty(int collectionId) =>
      pruneCollectionIfEmpty(
        db: db,
        libraryEntitySyncCoordinator: libraryEntitySyncCoordinator,
        collectionId: collectionId,
      );

  /// 이 기기에 이미 있는 클립이면 그 clipId를, 없으면 null을 반환합니다.
  Future<int?> _findLocalClipId({
    required String provider,
    required String ownerKey,
    required String remoteDocId,
  }) async {
    final existing = await (db.select(db.clipSourceRefs)
          ..where(
            (r) =>
                r.remoteDocId.equals(remoteDocId) &
                r.provider.equals(provider) &
                r.ownerKey.equals(ownerKey),
          )
          ..limit(1))
        .getSingleOrNull();
    return existing?.clipId;
  }

  /// 예전 버전에서 콜렉션 정보 없이 당겨온 클립(collectionId=null)을
  /// "미분류" 콜렉션으로 채워 넣습니다. 실제로 채워 넣었으면 true를
  /// 반환합니다.
  Future<bool> _backfillUncategorizedIfNeeded(
      int clipId, String storageMode) async {
    final clip = await (db.select(db.clips)
          ..where((c) => c.id.equals(clipId))
          ..limit(1))
        .getSingleOrNull();
    if (clip == null || clip.collectionId != null) return false;

    final collectionId = await _resolveCollectionId(null, storageMode);
    await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
      ClipsCompanion(collectionId: Value(collectionId)),
    );
    return true;
  }

  Future<int> _insertClipRow({
    required Map<String, dynamic> data,
    required String storageMode,
    required String ownerScope,
    required String ownerKey,
  }) async {
    final collectionId = await _resolveCollectionId(
      data['collectionName'] as String?,
      storageMode,
      collectionRemoteId: data['collectionRemoteId'] as String?,
    );

    return db.into(db.clips).insert(
          ClipsCompanion.insert(
            collectionId: Value(collectionId),
            title: (data['title'] as String?) ?? '제목 없음',
            filePath: '',
            durationMs: (data['durationMs'] as num?)?.toInt() ?? 0,
            storageBytes: Value((data['storageBytes'] as num?)?.toInt() ?? 0),
            ownerScope: Value(ownerScope),
            ownerKey: Value(ownerKey),
            storageMode: Value(storageMode),
          ),
        );
  }

  /// 콜렉션 없이 당겨온 클립은 폴더 화면에서 도달할 방법이 없으므로,
  /// 이름이 없으면 "미분류" 콜렉션으로 대신 묶습니다.
  static const _uncategorizedCollectionName = ClipContent.uncategorized;

  Future<int> _resolveCollectionId(
    String? collectionName,
    String storageMode, {
    String? collectionRemoteId,
  }) async {
    if (collectionRemoteId != null && collectionRemoteId.isNotEmpty) {
      final byRemoteId =
          await db.collectionsDao.findByRemoteId(collectionRemoteId);
      if (byRemoteId != null) return byRemoteId.id;
    }
    final name = collectionName != null && collectionName.trim().isNotEmpty
        ? collectionName.trim()
        : _uncategorizedCollectionName;
    final collection = await db.collectionsDao.findOrCreate(
      name,
      storageMode,
      remoteId: collectionRemoteId,
    );
    return collection.id;
  }

  Future<Map<String, dynamic>?> _downloadJsonMap(String fileId) async {
    final content = await googleDriveStorageService.downloadFileContent(fileId);
    if (content == null) return null;
    try {
      final decoded = jsonDecode(content);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  String? _fileNameFromPath(String? path) {
    if (path == null || path.isEmpty) return null;
    final segments = path.split('/');
    return segments.isEmpty ? null : segments.last;
  }

  Future<void> _insertSegments(int clipId, Object? rawSegments) async {
    if (rawSegments is! List) return;
    for (final raw in rawSegments) {
      if (raw is! Map) continue;
      await db.into(db.segments).insert(
            SegmentsCompanion.insert(
              clipId: clipId,
              startMs: (raw['startMs'] as num?)?.toInt() ?? 0,
              endMs: (raw['endMs'] as num?)?.toInt() ?? 0,
              original: (raw['original'] as String?) ?? '',
              pron: (raw['pron'] as String?) ?? '',
              trans: (raw['trans'] as String?) ?? '',
            ),
          );
    }
  }

  Future<void> _insertTags(int clipId, Object? rawTags) async {
    if (rawTags is! List) return;
    for (final raw in rawTags) {
      if (raw is! String || raw.isEmpty) continue;
      await attachTagToClip(db, clipId, raw);
    }
  }
}
