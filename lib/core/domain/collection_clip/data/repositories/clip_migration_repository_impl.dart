import 'package:parrokit/core/domain/collection_clip/data/utils/clip_lookup.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_row_deletion.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/collection_pruning.dart';
import 'package:parrokit/features/collection/shared/drive_disconnect.dart';
// ============================================================================
// lib/core/collection_media/data/repositories/clip_migration_repository_impl.dart
// ============================================================================
//
// [역할]
// ClipMigrationRepository 구현체. moveClipToServer/GoogleDrive/Local과
// 저장 용량·Google Drive 계정 조회를 담당하며, 나머지 세부 로직(썸네일,
// 재생 파일 확보, 소스 참조 기록, Firestore/gdrive 메타데이터)은 각
// datasource에 위임하는 최상위 오케스트레이터입니다.
//
// [레이어]
// Core > Collection Media > Data > Repositories
// ============================================================================

import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:mime/mime.dart';
import 'package:drift/drift.dart';

import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/domain/collection_clip/data/services/storage_quota_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/collection_group_mirror_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_remote_library_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_cloud_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_detail_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/remote_doc_id_resolver.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';

class ClipMigrationRepositoryImpl implements ClipMigrationRepository {
  final AppDatabase db;
  final ClipSourceRefDatasource sourceRefDatasource;
  final ClipThumbnailDatasource thumbnailDatasource;
  final ClipFileSyncDatasource fileSyncDatasource;
  final CollectionGroupMirrorDatasource collectionGroupMirrorDatasource;
  final ClipRemoteLibrarySyncDatasource remoteLibrarySyncDatasource;
  final ClipFirestoreMetadataDatasource firestoreMetadataDatasource;
  final ClipCloudMetadataDatasource cloudMetadataDatasource;
  final ClipDetailQueryDatasource detailQueryDatasource;
  final RemoteDocIdResolver remoteDocIdResolver;
  final GoogleDriveStorageService googleDriveStorageService;
  final LibraryEntitySyncCoordinator libraryEntitySyncCoordinator;

  /// 서버에 올리기 전에 자리를 묻는 곳. 테스트에서 바꿔 끼운다.
  final StorageQuotaService storageQuotaService;

  ClipMigrationRepositoryImpl({
    required this.db,
    required this.sourceRefDatasource,
    required this.thumbnailDatasource,
    required this.fileSyncDatasource,
    required this.collectionGroupMirrorDatasource,
    required this.remoteLibrarySyncDatasource,
    required this.firestoreMetadataDatasource,
    required this.cloudMetadataDatasource,
    required this.detailQueryDatasource,
    required this.remoteDocIdResolver,
    required this.googleDriveStorageService,
    required this.libraryEntitySyncCoordinator,
    StorageQuotaService? storageQuotaService,
    String? Function()? currentUid,
  })  : storageQuotaService = storageQuotaService ?? StorageQuotaService(),
        _currentUid =
            currentUid ?? (() => fb.FirebaseAuth.instance.currentUser?.uid);

  /// 지금 로그인한 앱 계정 id. 테스트가 끼울 수 있게 받는다(정리 잡 반복 196).
  /// 안 주면 전처럼 Firebase 인증에서 읽는다. 전에는 여섯 자리가
  /// `FirebaseAuth.instance`를 직접 읽어 이 파일은 테스트에서 한 줄도 안 돌았다.
  final String? Function() _currentUid;

  @override
  Future<void> moveClipToServer(
    int clipId, {
    ClipMigrationProgressCallback? onProgress,
  }) async {
    AppLogger.i('[Clip][Storage] move-to-server start clipId=$clipId');

    // 집는 일은 clip_lookup.dart 한 곳에 있다(반복 120).
    final target = await requireClipById(db, clipId);

    final uid = _currentUid();
    if (uid == null) {
      throw StateError('서버 저장하려면 로그인이 필요합니다.');
    }

    final previousStorageMode = target.storageMode;
    final previousSourceRef =
        await sourceRefDatasource.getCurrentClipSourceRef(target);
    if (previousStorageMode == ClipStorageConstants.storageModeServer &&
        previousSourceRef != null) {
      AppLogger.i(
        '[Clip][Storage] move-to-server skip already-server clipId=$clipId',
      );
      return;
    }

    final sourcePath = await fileSyncDatasource.resolveUploadSourcePath(target);
    final absPath = await ClipPathUtils.absolutePathFor(sourcePath);
    final file = File(absPath);
    if (!await file.exists()) {
      throw StateError('업로드할 파일을 찾을 수 없습니다.');
    }

    final remoteDocId =
        previousSourceRef?.remoteDocId ?? remoteDocIdResolver.newClipDocId();
    final normalizedExtension = ClipPathUtils.videoExtensionOf(absPath);
    final contentType = lookupMimeType(absPath) ?? 'application/octet-stream';
    final fileSize = await file.length();
    onProgress?.call(0, fileSize, '영상 파일을 확인하고 있어요');

    // 올리기 전에 서버에 자리를 묻는다. 쓴 양과 한도는 서버 값만 본다(5차).
    // 서버가 답하지 않으면 막지 않는다. 올라가면 서버가 센다.
    final quota = await storageQuotaService.check(bytes: fileSize);
    if (!quota.allowed) {
      AppLogger.i(
        '[Clip][Storage] server-upload blocked clipId=$clipId '
        'tier=${quota.tier} need=$fileSize left=${quota.remainingBytes}',
      );
      // 자리가 없다는 말은 사용자가 고칠 수 있는 일이라 그대로 보여 준다
      // (5차 518). 뭉뚱그린 '서버에 저장하지 못했어요'로 덮이면 안 된다.
      throw ClipTransferBlocked(storageQuotaMessage(quota));
    }
    final storagePath =
        'users/$uid/clips/$remoteDocId/video$normalizedExtension';
    final thumbnailPath = await thumbnailDatasource.ensureThumbnailFile(
      clipId: clipId,
      videoPath: sourcePath,
      existingThumbnailPath: target.thumbnailFilePath,
      remoteDocId: remoteDocId,
    );
    final thumbnailFile = thumbnailPath == null
        ? null
        : File(await ClipPathUtils.absolutePathFor(thumbnailPath));
    final thumbnailStoragePath = 'users/$uid/clips/$remoteDocId/thumbnail.jpg';

    // 영상과 썸네일을 각각 0%부터 올리면 진행률이 두 번 리셋되는 것처럼
    // 보인다. 두 파일 크기를 합친 하나의 진행률로 통일한다.
    final hasThumbnail = thumbnailFile != null && await thumbnailFile.exists();
    final thumbnailFileSize = hasThumbnail ? await thumbnailFile.length() : 0;
    final combinedUploadTotal = fileSize + thumbnailFileSize;

    // 이번 호출에서 올린 키. 뒤 단계가 엎어지면 이것만 지운다(5차 510).
    final uploadedKeys = <String>[];

    Future<({String storagePath, String downloadUrl})> uploadToPath(
      String storagePath, {
      required File uploadFile,
      required String uploadContentType,
      required int baseBytes,
    }) async {
      final uploadFileSize = await uploadFile.length();
      AppLogger.d(
        '[Clip][Storage] server-upload start clipId=$clipId path=$storagePath contentType=$uploadContentType bytes=$uploadFileSize',
      );
      // R2는 presigned PUT 한 번이라 이어 올리기가 없다. 끊기면 처음부터다.
      final result = await UserFileStorage.instance.uploadFile(
        uploadFile,
        path: storagePath,
        contentType: uploadContentType,
        onProgress: (sent, _) {
          onProgress?.call(
            baseBytes + sent,
            combinedUploadTotal,
            '서버에 업로드하고 있어요',
          );
        },
      );
      AppLogger.d(
        '[Clip][Storage] server-upload-finished clipId=$clipId path=$storagePath',
      );
      uploadedKeys.add(result.path);
      return (storagePath: result.path, downloadUrl: result.url);
    }

    late final ({String storagePath, String downloadUrl}) uploadResult;
    ({String storagePath, String downloadUrl})? thumbnailUploadResult;
    try {
      uploadResult = await uploadToPath(
        storagePath,
        uploadFile: file,
        uploadContentType: contentType,
        baseBytes: 0,
      );
      if (hasThumbnail) {
        thumbnailUploadResult = await uploadToPath(
          thumbnailStoragePath,
          uploadFile: thumbnailFile,
          uploadContentType: 'image/jpeg',
          baseBytes: fileSize,
        );
      }

      final now = DateTime.now();
      final segments = await detailQueryDatasource.segmentsForClip(clipId);
      final tagNames = await detailQueryDatasource.tagNamesForClip(clipId);
      final collection = target.collectionId == null
          ? null
          : await (db.select(db.collections)
                ..where((c) => c.id.equals(target.collectionId!))
                ..limit(1))
              .getSingleOrNull();
      final groupNames = await cloudMetadataDatasource
          .groupNamesForCollection(target.collectionId);

      final docRef =
          firestoreMetadataDatasource.libraryClipDocRef(uid, remoteDocId);
      await firestoreMetadataDatasource.cleanupLegacyLibraryClipDocs(
        uid: uid,
        clipId: clipId,
        keepDocId: remoteDocId,
      );
      await docRef.set({
        ClipStorageConstants.localIdField: target.id,
        'title': target.title,
        'storageMode': ClipStorageConstants.storageModeServer,
        'provider': ClipStorageConstants.providerServer,
        'ownerScope': ClipStorageConstants.ownerScopeAppAccount,
        'ownerKey': uid,
        'remoteDocId': remoteDocId,
        'storageBytes': fileSize,
        'durationMs': target.durationMs,
        'storagePath': uploadResult.storagePath,
        'downloadUrl': uploadResult.downloadUrl,
        'thumbnailStoragePath':
            thumbnailUploadResult?.storagePath ?? FieldValue.delete(),
        'thumbnailDownloadUrl':
            thumbnailUploadResult?.downloadUrl ?? FieldValue.delete(),
        // 다른 기기에서 pull sync로 받아올 때 콜렉션에 자동으로 넣어주기
        // 위한 최소 정보. collectionRemoteId가 있으면 정확히 매칭되고,
        // 없으면 collectionName으로 폴백한다.
        'collectionName': collection?.name ?? FieldValue.delete(),
        'collectionRemoteId': collection?.remoteId ?? FieldValue.delete(),
        // 참고용 정보일 뿐 pull sync에서 자동으로 적용하지 않는다 — 그룹은
        // 저장위치별로 독립된 개념이라 이동/당겨오기 시 그대로 따라가지
        // 않는다.
        'groupNames': groupNames.isNotEmpty ? groupNames : FieldValue.delete(),
        'segments': segments
            .map(
              (segment) => {
                'startMs': segment.startMs,
                'endMs': segment.endMs,
                'original': segment.original,
                'pron': segment.pron,
                'trans': segment.trans,
              },
            )
            .toList(),
        'tags': tagNames,
        'remoteFileId': FieldValue.delete(),
        'cloudFolderId': FieldValue.delete(),
        'storageProvider': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await sourceRefDatasource.upsertClipSourceRef(
        clipId: clipId,
        provider: ClipStorageConstants.providerServer,
        ownerScope: ClipStorageConstants.ownerScopeAppAccount,
        ownerKey: uid,
        remoteDocId: remoteDocId,
        storagePath: uploadResult.storagePath,
        downloadUrl: uploadResult.downloadUrl,
        thumbnailStoragePath: thumbnailUploadResult?.storagePath,
        thumbnailDownloadUrl: thumbnailUploadResult?.downloadUrl,
        lastSyncedAt: now,
      );
      await sourceRefDatasource.upsertClipCacheEntry(
        clipId: clipId,
        provider: ClipStorageConstants.providerServer,
        ownerScope: ClipStorageConstants.ownerScopeAppAccount,
        ownerKey: uid,
        filePath: sourcePath,
        storageBytes: fileSize,
      );

      final oldCollectionId = target.collectionId;
      final newCollectionId =
          await collectionGroupMirrorDatasource.mirrorCollectionForClip(
        currentCollectionId: oldCollectionId,
        destinationStorageMode: ClipStorageConstants.storageModeServer,
      );

      await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
        ClipsCompanion(
          collectionId: Value(newCollectionId),
          filePath: const Value(''),
          sourceFilePath: const Value.absent(),
          ownerScope: const Value(ClipStorageConstants.ownerScopeAppAccount),
          ownerKey: Value(uid),
          storageMode: const Value(ClipStorageConstants.storageModeServer),
          storageBytes: Value(fileSize),
          thumbnailFilePath: Value(thumbnailPath),
        ),
      );
      await _pruneLeftCollection(oldCollectionId, newCollectionId);

      await _cleanupPreviousRemoteSource(
        clipId: clipId,
        previousStorageMode: previousStorageMode,
        previousSourceRef: previousSourceRef,
        currentProvider: ClipStorageConstants.providerServer,
        currentOwnerScope: ClipStorageConstants.ownerScopeAppAccount,
        currentOwnerKey: uid,
      );
      await sourceRefDatasource.retainOnlyCurrentRemoteRows(
        clipId: clipId,
        provider: ClipStorageConstants.providerServer,
        ownerScope: ClipStorageConstants.ownerScopeAppAccount,
        ownerKey: uid,
      );

      AppLogger.i(
        '[Clip][Storage] move-to-server success clipId=$clipId remoteId=$remoteDocId',
      );
    } on fb.FirebaseException catch (e, st) {
      AppLogger.e(
        '[Clip][Storage] server-upload firebase-error clipId=$clipId code=${e.code} message=${e.message}',
        error: e,
        stackTrace: st,
      );
      await _discardUploadedObjects(uploadedKeys, clipId: clipId);
      rethrow;
    } catch (e, st) {
      // Exception만 잡으면 안 된다(5차 563). Dart의 Error는 Exception이
      // 아니라서 StateError·TypeError가 나면 되돌리기를 건너뛴다. 이 블록
      // 안에는 StateError를 던지는 자리와 Firestore 값을 캐스팅하는 자리가
      // 있다. 건너뛰면 올라간 파일이 아무도 가리키지 않는 채 남아 용량만
      // 먹고, 앱에서는 지울 길이 없다.
      AppLogger.e(
        '[Clip][Storage] server-upload error clipId=$clipId',
        error: e,
        stackTrace: st,
      );
      await _discardUploadedObjects(uploadedKeys, clipId: clipId);
      rethrow;
    }
  }

  /// 서버로 옮기다 엎어졌을 때 이번에 올린 파일을 지운다.
  ///
  /// 영상은 올라갔는데 썸네일이나 Firestore 쓰기에서 실패하면, 클립은
  /// 기기에 그대로 남는데 R2에는 아무도 가리키지 않는 파일이 남는다.
  /// r2FinishUpload가 이미 용량에 더해 놓았으므로 그 파일은 화면에
  /// 보이지도 않으면서 구독 용량만 먹는다. 다시 눌러 볼 때마다 새
  /// remoteDocId로 또 하나씩 쌓인다(5차 510).
  ///
  /// 이미 서버에 있던 클립은 위에서 일찍 돌아가므로, 여기 담긴 키는
  /// 모두 이번 호출이 올린 것이다. 지우다 또 실패해도 원래 오류를
  /// 덮지 않게 조용히 넘어간다.
  Future<void> _discardUploadedObjects(
    List<String> keys, {
    required int clipId,
  }) async {
    for (final key in keys) {
      final gone = await UserFileStorage.instance.deleteQuietly(path: key);
      AppLogger.i(
        '[Clip][Storage] server-upload rollback clipId=$clipId '
        'path=$key deleted=$gone',
      );
    }
  }

  /// Drive로 옮기다 엎어졌을 때 이번에 만든 폴더를 지운다.
  ///
  /// 폴더를 통째로 지우면 그 안의 video·thumbnail·metadata.json이 한 번에
  /// 사라진다. 파일을 하나씩 지우면 중간에 실패한 호출 탓에 metadata.json만
  /// 남은 폴더가 생기고, pull sync가 그것을 딴 클립으로 주워 온다
  /// (`clip_source_ref_datasource.dart`의 같은 주석).
  ///
  /// 지우다 또 실패해도 원래 오류를 덮지 않게 조용히 넘어간다.
  Future<void> _discardUploadedDriveFolder(
    String? folderId, {
    required int clipId,
  }) async {
    if (folderId == null || folderId.isEmpty) return;
    try {
      await googleDriveStorageService.deleteFile(folderId);
      AppLogger.i(
        '[Clip][Storage] gdrive-upload rollback clipId=$clipId '
        'folderId=$folderId deleted=true',
      );
    } catch (e, st) {
      AppLogger.w(
        '[Clip][Storage] gdrive-upload rollback failed clipId=$clipId '
        'folderId=$folderId',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> moveClipToGoogleDrive(
    int clipId, {
    ClipMigrationProgressCallback? onProgress,
  }) async {
    AppLogger.i('[Clip][Storage] move-to-gdrive start clipId=$clipId');

    // 집는 일은 clip_lookup.dart 한 곳에 있다(반복 120).
    final target = await requireClipById(db, clipId);

    final previousStorageMode = target.storageMode;
    final previousSourceRef =
        await sourceRefDatasource.getCurrentClipSourceRef(target);
    if (previousStorageMode == ClipStorageConstants.storageModeGoogleDrive &&
        previousSourceRef != null) {
      AppLogger.i(
        '[Clip][Storage] move-to-gdrive skip already-gdrive clipId=$clipId',
      );
      return;
    }

    final sourcePath = await fileSyncDatasource.resolveUploadSourcePath(target);
    final absPath = await ClipPathUtils.absolutePathFor(sourcePath);
    final file = File(absPath);
    if (!await file.exists()) {
      throw StateError('업로드할 파일을 찾을 수 없습니다.');
    }
    final fileSize = await file.length();

    final remoteDocId =
        previousSourceRef?.remoteDocId ?? remoteDocIdResolver.newClipDocId();
    final normalizedExtension = ClipPathUtils.videoExtensionOf(absPath);
    onProgress?.call(0, 0, 'Google Drive 연결을 확인하고 있어요');
    final fileName = ClipPathUtils.buildDriveFileName(absPath);
    final cloudStoragePath = 'clips/$remoteDocId/video$normalizedExtension';
    final thumbnailPath = await thumbnailDatasource.ensureThumbnailFile(
      clipId: clipId,
      videoPath: sourcePath,
      existingThumbnailPath: target.thumbnailFilePath,
      remoteDocId: remoteDocId,
    );
    final thumbnailFile = thumbnailPath == null
        ? null
        : File(await ClipPathUtils.absolutePathFor(thumbnailPath));
    final thumbnailStoragePath = 'clips/$remoteDocId/thumbnail.jpg';
    final metadataPath = 'clips/$remoteDocId/metadata.json';

    // 영상과 썸네일을 각각 0%부터 올리면 진행률이 두 번 리셋되는 것처럼
    // 보인다. 두 파일 크기를 합친 하나의 진행률로 통일한다. 내부 서비스가
    // 완료 시 보내는 (1, 1) 같은 가짜 총량 신호는 걸러낸다.
    final hasThumbnail = thumbnailFile != null && await thumbnailFile.exists();
    final thumbnailFileSize = hasThumbnail ? await thumbnailFile.length() : 0;
    final combinedUploadTotal = fileSize + thumbnailFileSize;

    // 이번 호출에서 만든 Drive 폴더. 뒤 단계가 엎어지면 이것만 지운다.
    //
    // 서버(R2) 쪽에는 같은 되돌리기가 이미 있다(5차 510). Drive 쪽에는 없어서,
    // 영상은 올라갔는데 metadata나 DB 쓰기에서 실패하면 아무도 가리키지 않는
    // 폴더가 Drive에 남았다. 그 폴더에는 metadata.json이 들어 있어
    // **다음 클라우드 pull이 그것을 딴 클립으로 주워 온다**(중복). 다시 눌러 볼
    // 때마다 새 remoteDocId로 또 하나씩 쌓인다.
    String? uploadedFolderId;
    try {
      final result = await googleDriveStorageService.uploadClipFile(
        file: file,
        fileName: fileName,
        clipId: target.id.toString(),
        storagePath: cloudStoragePath,
        title: target.title,
        storageBytes: fileSize,
        durationMs: target.durationMs,
        remoteDocId: remoteDocId,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        onProgress: (current, total, message) {
          if (total <= 1) return;
          onProgress?.call(current, combinedUploadTotal, message);
        },
      );
      uploadedFolderId = result.folderId;
      GoogleDriveUploadResult? thumbnailResult;
      if (hasThumbnail) {
        thumbnailResult = await googleDriveStorageService.uploadClipFile(
          file: thumbnailFile,
          fileName: 'thumbnail.jpg',
          clipId: target.id.toString(),
          storagePath: thumbnailStoragePath,
          title: target.title,
          storageBytes: thumbnailFileSize,
          durationMs: target.durationMs,
          remoteDocId: remoteDocId,
          ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
          onProgress: (current, total, message) {
            if (total <= 1) return;
            onProgress?.call(fileSize + current, combinedUploadTotal, message);
          },
        );
      }

      onProgress?.call(
        combinedUploadTotal,
        combinedUploadTotal,
        '저장 정보를 정리하고 있어요',
      );
      final metadata = await cloudMetadataDatasource.buildCloudClipMetadata(
        clip: target,
        remoteDocId: remoteDocId,
        ownerKey: result.accountKey,
        storagePath: cloudStoragePath,
        thumbnailStoragePath:
            thumbnailResult == null ? null : thumbnailStoragePath,
        storageBytes: fileSize,
      );
      await googleDriveStorageService.upsertJsonFile(
        storagePath: metadataPath,
        content: metadata,
        appProperties: {
          'clipId': target.id.toString(),
          'remoteDocId': remoteDocId,
          'storageMode': ClipStorageConstants.storageModeGoogleDrive,
          'provider': ClipStorageConstants.providerGoogleDrive,
          'ownerScope': ClipStorageConstants.ownerScopeCloudAccount,
          'ownerKey': result.accountKey,
          'metadataPath': metadataPath,
        },
      );

      final now = DateTime.now();
      await sourceRefDatasource.upsertClipSourceRef(
        clipId: clipId,
        provider: ClipStorageConstants.providerGoogleDrive,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: result.accountKey,
        remoteDocId: remoteDocId,
        storagePath: cloudStoragePath,
        downloadUrl: result.webContentLink ?? result.webViewLink,
        remoteFileId: result.fileId,
        thumbnailStoragePath:
            thumbnailResult == null ? null : thumbnailStoragePath,
        thumbnailDownloadUrl:
            thumbnailResult?.webContentLink ?? thumbnailResult?.webViewLink,
        thumbnailRemoteFileId: thumbnailResult?.fileId,
        cloudFolderId: result.folderId,
        metadataPath: metadataPath,
        lastSyncedAt: now,
      );
      await sourceRefDatasource.upsertClipCacheEntry(
        clipId: clipId,
        provider: ClipStorageConstants.providerGoogleDrive,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: result.accountKey,
        filePath: sourcePath,
        storageBytes: fileSize,
      );
      final oldCollectionId = target.collectionId;
      final newCollectionId =
          await collectionGroupMirrorDatasource.mirrorCollectionForClip(
        currentCollectionId: oldCollectionId,
        destinationStorageMode: ClipStorageConstants.storageModeGoogleDrive,
      );

      await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
        ClipsCompanion(
          collectionId: Value(newCollectionId),
          filePath: const Value(''),
          sourceFilePath: const Value.absent(),
          ownerScope: const Value(ClipStorageConstants.ownerScopeCloudAccount),
          ownerKey: Value(result.accountKey),
          storageMode: const Value(ClipStorageConstants.storageModeGoogleDrive),
          storageBytes: Value(fileSize),
          thumbnailFilePath: Value(thumbnailPath),
        ),
      );
      await _pruneLeftCollection(oldCollectionId, newCollectionId);

      await _cleanupPreviousRemoteSource(
        clipId: clipId,
        previousStorageMode: previousStorageMode,
        previousSourceRef: previousSourceRef,
        currentProvider: ClipStorageConstants.providerGoogleDrive,
        currentOwnerScope: ClipStorageConstants.ownerScopeCloudAccount,
        currentOwnerKey: result.accountKey,
      );
      await sourceRefDatasource.retainOnlyCurrentRemoteRows(
        clipId: clipId,
        provider: ClipStorageConstants.providerGoogleDrive,
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: result.accountKey,
      );

      AppLogger.i(
        '[Clip][Storage] move-to-gdrive success clipId=$clipId remoteId=${result.fileId}',
      );
    } on fb.FirebaseException catch (e, st) {
      AppLogger.e(
        '[Clip][Storage] gdrive-upload firebase-error clipId=$clipId code=${e.code} message=${e.message}',
        error: e,
        stackTrace: st,
      );
      await _discardUploadedDriveFolder(uploadedFolderId, clipId: clipId);
      rethrow;
    } catch (e, st) {
      // Exception만 잡으면 안 된다(5차 563). Dart의 Error는 Exception이 아니라서
      // StateError·TypeError가 나면 되돌리기를 건너뛴다. 이 블록 안에는
      // StateError를 던지는 자리와 Firestore·Drive 값을 캐스팅하는 자리가 있다.
      AppLogger.e(
        '[Clip][Storage] gdrive-upload error clipId=$clipId',
        error: e,
        stackTrace: st,
      );
      await _discardUploadedDriveFolder(uploadedFolderId, clipId: clipId);
      rethrow;
    }
  }

  @override
  Future<void> moveClipToLocal(
    int clipId, {
    ClipMigrationProgressCallback? onProgress,
  }) async {
    AppLogger.i('[Clip][Storage] move-to-local start clipId=$clipId');

    // 집는 일은 clip_lookup.dart 한 곳에 있다(반복 120).
    final target = await requireClipById(db, clipId);
    if (target.storageMode == ClipStorageConstants.storageModeLocal) {
      AppLogger.i(
        '[Clip][Storage] move-to-local skip already-local clipId=$clipId',
      );
      return;
    }

    final uid = _currentUid();
    if (uid == null) {
      throw StateError('이 기기로 옮기려면 로그인 정보가 필요해요.');
    }

    final sourceRef = await sourceRefDatasource.getCurrentClipSourceRef(target);
    if (sourceRef == null) {
      throw StateError('현재 계정의 원격 원본 정보를 찾을 수 없습니다.');
    }

    onProgress?.call(0, 0, '원본 영상을 내려받고 있어요');
    final sourcePath = await fileSyncDatasource.ensureLocalSourcePath(
      target: target,
      sourceRef: sourceRef,
    );
    onProgress?.call(0, 0, '내 기기에 정리하고 있어요');
    final thumbnailPath = await thumbnailDatasource.ensureThumbnailFile(
      clipId: clipId,
      videoPath: sourcePath,
      existingThumbnailPath: target.thumbnailFilePath,
      remoteDocId: sourceRef.remoteDocId,
    );

    await sourceRefDatasource.deleteRemoteLinkSource(sourceRef);
    if (sourceRef.provider == ClipStorageConstants.providerServer &&
        sourceRef.ownerScope == ClipStorageConstants.ownerScopeAppAccount) {
      await firestoreMetadataDatasource.deleteLibraryClipDoc(
        sourceRef.ownerKey,
        sourceRef.remoteDocId,
      );
    }

    final oldCollectionId = target.collectionId;
    final newCollectionId =
        await collectionGroupMirrorDatasource.mirrorCollectionForClip(
      currentCollectionId: oldCollectionId,
      destinationStorageMode: ClipStorageConstants.storageModeLocal,
    );

    await db.transaction(() async {
      await sourceRefDatasource.deleteAllRemoteRowsForClip(clipId);
      await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
        ClipsCompanion(
          collectionId: Value(newCollectionId),
          filePath: Value(sourcePath),
          sourceFilePath: Value(sourcePath),
          ownerScope: const Value(ClipStorageConstants.ownerScopeDevice),
          ownerKey: const Value.absent(),
          storageMode: const Value(ClipStorageConstants.storageModeLocal),
          storageBytes: Value(await ClipPathUtils.fileSizeFor(sourcePath)),
          thumbnailFilePath: Value(thumbnailPath),
        ),
      );
    });
    await _pruneLeftCollection(oldCollectionId, newCollectionId);

    AppLogger.i(
      '[Clip][Storage] move-to-local success clipId=$clipId remoteId=${sourceRef.remoteDocId}',
    );
  }

  /// 클립을 다른 저장 방식으로 옮겨 콜렉션이 [newCollectionId]로 바뀌었으면,
  /// 빠져나온 [oldCollectionId]가 비었는지 보고 치운다. 콜렉션이 없었거나
  /// 같은 콜렉션에 남았으면 아무것도 안 한다.
  ///
  /// 서버·드라이브·기기로 옮기기 세 자리가 이 세 줄을 따로 적고 있었다(정리
  /// 잡 반복 312). 한 자리만 빠뜨리면 그 방향으로 옮긴 뒤 빈 폴더가 남는다.
  Future<void> _pruneLeftCollection(
    int? oldCollectionId,
    int? newCollectionId,
  ) async {
    if (oldCollectionId != null && oldCollectionId != newCollectionId) {
      await _pruneCollectionIfEmpty(oldCollectionId);
    }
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

  @override
  Future<bool> clearRemoteClipCache(int clipId) {
    return fileSyncDatasource.clearRemoteClipCache(clipId);
  }

  @override
  Future<void> clearCachedFilesForCurrentAccount() async {
    final uid = _currentUid();
    if (uid == null) return;
    await fileSyncDatasource.clearCacheForOwner(
      ownerScope: ClipStorageConstants.ownerScopeAppAccount,
      ownerKey: uid,
    );
  }

  /// 전에는 탈퇴해도 그 사람이 서버에 둔 클립의 제목·자막과 받아 둔 영상이 이
  /// 폰에 남았다. 다시 가입해도 계정 번호가 새것이라 아무도 못 보고, 지울 길도
  /// 없이 자리만 차지했다(손님 눈 목록 34 '비2', 12-26).
  @override
  Future<void> forgetAccountClips(String uid) async {
    final clips = await (db.select(db.clips)
          ..where((c) =>
              c.ownerScope.equals(ClipStorageConstants.ownerScopeAppAccount) &
              c.ownerKey.equals(uid)))
        .get();
    final files = <String>{};
    for (final clip in clips) {
      final cached = await (db.select(db.clipCacheEntries)
            ..where((c) => c.clipId.equals(clip.id)))
          .get();
      files.addAll([
        clip.sourceFilePath ?? clip.filePath,
        clip.thumbnailFilePath ?? '',
        for (final entry in cached) entry.filePath,
      ]);
      await deleteClipRows(db, clip.id);
    }
    // 지운 클립이 하나뿐이던 폴더. 다른 계정의 클립이 든 폴더는 남는다. 다른
    // 계정의 빈 폴더는 그 계정이 로그인할 때 서버에서 다시 받는다.
    await _dropEmptyServerFolders();
    // 남은 클립이 같은 파일을 쓰면 둔다.
    for (final clip in await db.select(db.clips).get()) {
      files
        ..remove(clip.sourceFilePath)
        ..remove(clip.filePath)
        ..remove(clip.thumbnailFilePath);
    }
    for (final path in files.where((path) => path.isNotEmpty)) {
      try {
        final file = File(await ClipPathUtils.absolutePathFor(path));
        if (await file.exists()) await file.delete();
      } catch (e) {
        AppLogger.w('[Clip][Storage] 탈퇴한 계정의 파일을 못 지움: $e');
      }
    }
  }

  Future<void> _dropEmptyServerFolders() => db.transaction(() async {
        const server = ClipStorageConstants.storageModeServer;
        final collections = await (db.select(db.collections)
              ..where((c) => c.storageMode.equals(server)))
            .get();
        for (final collection in collections) {
          final clip = await (db.select(db.clips)
                ..where((c) => c.collectionId.equals(collection.id))
                ..limit(1))
              .getSingleOrNull();
          if (clip != null) continue;
          await (db.delete(db.groupCollections)
                ..where((gc) => gc.collectionId.equals(collection.id)))
              .go();
          await (db.delete(db.collections)
                ..where((c) => c.id.equals(collection.id)))
              .go();
        }
        final groups = await (db.select(db.groups)
              ..where((g) => g.storageMode.equals(server)))
            .get();
        for (final group in groups) {
          final link = await (db.select(db.groupCollections)
                ..where((gc) => gc.groupId.equals(group.id))
                ..limit(1))
              .getSingleOrNull();
          if (link != null) continue;
          await (db.delete(db.groups)..where((g) => g.id.equals(group.id)))
              .go();
        }
      });

  @override
  Future<({int device, int server})> countClipsBeforeLeaving() async {
    final uid = _currentUid();
    final all = await db.select(db.clips).get();
    int owned(bool Function(Clip clip) test) => all.where(test).length;
    return (
      device: owned(
          (clip) => clip.ownerScope == ClipStorageConstants.ownerScopeDevice),
      server: owned((clip) =>
          clip.ownerScope == ClipStorageConstants.ownerScopeAppAccount &&
          uid != null &&
          clip.ownerKey == uid),
    );
  }

  @override
  Future<int> pullServerClipsForCurrentAccount() async {
    final uid = _currentUid();
    if (uid == null) return 0;
    return remoteLibrarySyncDatasource.pullServerClips(uid);
  }

  @override
  Future<int> pullCloudClipsForCurrentAccount() async {
    final accountKey = await googleDriveStorageService.currentAccountKey();
    if (accountKey == null) return 0;
    return remoteLibrarySyncDatasource.pullCloudClips(accountKey);
  }

  @override
  Future<int> pullServerLibraryStructureForCurrentAccount() async {
    final uid = _currentUid();
    if (uid == null) return 0;
    return libraryEntitySyncCoordinator.pullServer(uid);
  }

  @override
  Future<int> pullCloudLibraryStructureForCurrentAccount() async {
    final accountKey = await googleDriveStorageService.currentAccountKey();
    if (accountKey == null) return 0;
    return libraryEntitySyncCoordinator.pullCloud();
  }

  @override
  Future<int> reconcileServerLibraryStructureForCurrentAccount() async {
    final uid = _currentUid();
    if (uid == null) return 0;
    return libraryEntitySyncCoordinator.reconcileServerAfterClips(uid);
  }

  @override
  Future<int> reconcileCloudLibraryStructureForCurrentAccount() async {
    final accountKey = await googleDriveStorageService.currentAccountKey();
    if (accountKey == null) return 0;
    return libraryEntitySyncCoordinator.reconcileCloudAfterClips();
  }

  @override
  Future<int> getServerStorageUsedBytes() async {
    final rows = await sourceRefDatasource
        .visibleClipsByStorageMode(ClipStorageConstants.storageModeServer);
    return rows.fold<int>(
        0, (totalBytes, clip) => totalBytes + clip.storageBytes);
  }

  @override
  Future<int> getLocalStorageUsedBytes() async {
    final rows = await (db.select(db.clips)
          ..where((c) =>
              c.storageMode.equals(ClipStorageConstants.storageModeLocal)))
        .get();
    return rows.fold<int>(
        0, (totalBytes, clip) => totalBytes + clip.storageBytes);
  }

  @override
  Future<int> getCloudStorageUsedBytes() async {
    final rows = await sourceRefDatasource.visibleRemoteClips().then(
          (clips) => clips
              .where((clip) =>
                  clip.storageMode ==
                  ClipStorageConstants.storageModeGoogleDrive)
              .toList(),
        );
    return rows.fold<int>(
        0, (totalBytes, clip) => totalBytes + clip.storageBytes);
  }

  @override
  Future<bool> hasGoogleDriveLinked() async {
    return googleDriveStorageService.hasConnectedAccount();
  }

  @override
  Future<void> connectGoogleDrive() async {
    final account = await googleDriveStorageService.connect();
    if (account == null) {
      throw StateError('Google Drive 연동이 취소되었습니다.');
    }
  }

  Future<int> _moveAllGoogleDriveClipsToLocal({
    void Function(int current, int total, String message)? onProgress,
  }) async {
    final clips = await sourceRefDatasource
        .visibleClipsByStorageMode(ClipStorageConstants.storageModeGoogleDrive);

    if (clips.isEmpty) {
      onProgress?.call(0, 0, '옮길 Google Drive 파일이 없어요.');
      return 0;
    }

    var current = 0;
    for (final clip in clips) {
      onProgress?.call(
        current,
        clips.length,
        driveMovingToDeviceMessage,
      );
      await moveClipToLocal(clip.id);
      current++;
      onProgress?.call(
        current,
        clips.length,
        driveMovingToDeviceMessage,
      );
    }

    return current;
  }

  @override
  Future<void> disconnectGoogleDriveAfterLocalMove({
    void Function(int current, int total, String message)? onProgress,
  }) async {
    await _moveAllGoogleDriveClipsToLocal(onProgress: onProgress);
    final accountKey = await googleDriveStorageService.currentAccountKey();
    if (accountKey != null) {
      await fileSyncDatasource.clearCacheForOwner(
        ownerScope: ClipStorageConstants.ownerScopeCloudAccount,
        ownerKey: accountKey,
      );
    }
    await googleDriveStorageService.disconnect();
  }

  @override
  Future<int> getCachedRemoteStorageUsedBytes() async {
    final entries = await sourceRefDatasource.currentCacheEntries();
    return entries.fold<int>(
      0,
      (totalBytes, entry) => totalBytes + entry.storageBytes,
    );
  }

  @override
  Future<int> getCachedRemoteClipCount() async {
    final entries = await sourceRefDatasource.currentCacheEntries();
    return entries.length;
  }

  @override
  Future<GoogleDriveStorageQuota?> getGoogleDriveStorageQuota() async {
    return googleDriveStorageService.fetchStorageQuota();
  }

  Future<void> _cleanupPreviousRemoteSource({
    required int clipId,
    required String previousStorageMode,
    required ClipSourceRef? previousSourceRef,
    required String currentProvider,
    required String currentOwnerScope,
    required String currentOwnerKey,
  }) async {
    if (previousSourceRef == null) {
      return;
    }

    if (previousStorageMode == ClipStorageConstants.storageModeLocal) {
      return;
    }

    if (previousSourceRef.provider == currentProvider &&
        previousSourceRef.ownerScope == currentOwnerScope &&
        previousSourceRef.ownerKey == currentOwnerKey) {
      return;
    }

    try {
      await sourceRefDatasource.deleteRemoteLinkSource(previousSourceRef);
      if (previousSourceRef.provider == ClipStorageConstants.providerServer &&
          previousSourceRef.ownerScope ==
              ClipStorageConstants.ownerScopeAppAccount) {
        await firestoreMetadataDatasource.deleteLibraryClipDoc(
          previousSourceRef.ownerKey,
          previousSourceRef.remoteDocId,
        );
      }
    } catch (e, st) {
      AppLogger.w(
        '[Clip][Storage] previous-remote-delete failed clipId=$clipId remoteDocId=${previousSourceRef.remoteDocId}',
        error: e,
        stackTrace: st,
      );
    }
  }
}
