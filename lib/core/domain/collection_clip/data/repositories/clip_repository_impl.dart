// ============================================================================
// lib/core/collection_media/data/repositories/clip_repository_impl.dart
// ============================================================================
//
// [역할]
// ClipRepository 구현체. Clip CRUD + 가시성 조회를 담당하며, 썸네일/재생
// 파일 확보/목록 조립 등 세부 구현은 각 datasource에 위임합니다.
//
// [레이어]
// Core > Collection Media > Data > Repositories
// ============================================================================

import 'package:parrokit/core/domain/collection_clip/data/utils/missing_clip_file.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_content.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_row_deletion.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/collection_pruning.dart';
import 'dart:io';

import 'package:drift/drift.dart';

import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_item_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_repository.dart';

class ClipRepositoryImpl implements ClipRepository {
  final AppDatabase db;
  final ClipSourceRefDatasource sourceRefDatasource;
  final ClipThumbnailDatasource thumbnailDatasource;
  final ClipFileSyncDatasource fileSyncDatasource;
  final ClipItemQueryDatasource itemQueryDatasource;
  final ClipFirestoreMetadataDatasource firestoreMetadataDatasource;
  final LibraryEntitySyncCoordinator libraryEntitySyncCoordinator;

  ClipRepositoryImpl({
    required this.db,
    required this.sourceRefDatasource,
    required this.thumbnailDatasource,
    required this.fileSyncDatasource,
    required this.itemQueryDatasource,
    required this.firestoreMetadataDatasource,
    required this.libraryEntitySyncCoordinator,
  });

  @override
  Future<List<Clip>> getVisibleClipsForCollection(int? collectionId) async {
    final rows = await sourceRefDatasource.visibleClips();
    final filtered = rows.where((clip) {
      if (collectionId == null) return clip.collectionId == null;
      return clip.collectionId == collectionId;
    }).toList();
    filtered.sort((a, b) => a.id.compareTo(b.id));
    return filtered;
  }

  @override
  Future<List<Clip>> getAllVisibleClips() => sourceRefDatasource.visibleClips();

  @override
  Future<bool> isClipVisible(Clip clip) =>
      sourceRefDatasource.isClipVisible(clip);

  @override
  Future<List<Clip>> getVisibleClipsForCollections(
    List<int> collectionIds,
  ) async {
    final idSet = collectionIds.toSet();
    final rows = await sourceRefDatasource.visibleClips();
    final filtered = rows
        .where((clip) =>
            clip.collectionId != null && idSet.contains(clip.collectionId))
        .toList();
    filtered.sort((a, b) => a.id.compareTo(b.id));
    return filtered;
  }

  @override
  Future<List<Clip>> getVisibleClipsForStorageMode(String storageMode) async {
    final rows =
        await sourceRefDatasource.visibleClipsByStorageMode(storageMode);
    final sorted = [...rows]..sort((a, b) => a.id.compareTo(b.id));
    return sorted;
  }

  @override
  Future<int> countVisibleClipsInCollection(int collectionId) async {
    final clips = await getVisibleClipsForCollection(collectionId);
    return clips.length;
  }

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    final clip = await (db.select(db.clips)
          ..where((c) => c.id.equals(clipId))
          ..limit(1))
        .getSingleOrNull();
    if (clip == null) return null;

    if (!await sourceRefDatasource.isClipVisible(clip)) {
      return null;
    }

    final segments = await (db.select(db.segments)
          ..where((s) => s.clipId.equals(clip.id))
          ..orderBy([(s) => OrderingTerm.asc(s.startMs)]))
        .get();

    ClipView viewAt(String path) =>
        ClipView(clip: clip.copyWith(filePath: path), segments: segments);
    try {
      return viewAt(await fileSyncDatasource.ensurePlayableClipFile(clip));
    } on MissingClipFileError catch (e) {
      throw MissingClipFileError(e.path, view: viewAt(e.path));
    }
  }

  @override
  Future<bool> deleteClipById(int clipId) async {
    Clip? target;
    try {
      target = await (db.select(db.clips)
            ..where((c) => c.id.equals(clipId))
            ..limit(1))
          .getSingleOrNull();
      if (target == null) return false;

      final oldCollectionId = target.collectionId;

      final sourceRef =
          await sourceRefDatasource.getCurrentClipSourceRef(target);
      if (sourceRef != null) {
        await sourceRefDatasource.deleteRemoteLinkSource(sourceRef);
        if (sourceRef.provider == ClipStorageConstants.providerServer &&
            sourceRef.ownerScope == ClipStorageConstants.ownerScopeAppAccount) {
          await firestoreMetadataDatasource.deleteLibraryClipDoc(
              sourceRef.ownerKey, sourceRef.remoteDocId);
        }
      }

      final cacheEntries = await (db.select(db.clipCacheEntries)
            ..where((c) => c.clipId.equals(clipId)))
          .get();

      // 1. DB 삭제 트랜잭션
      await deleteClipRows(db, clipId);

      // 2. 고아 컬렉션 정리 (원격 동기화된 콜렉션이면 원격 문서도 함께 정리)
      if (oldCollectionId != null) {
        await _pruneCollectionIfEmpty(oldCollectionId);
      }

      // 3. 파일 삭제 (절대 경로 보정 후)
      final sourcePath = target.sourceFilePath ?? target.filePath;
      if (sourcePath.isNotEmpty) {
        await _deleteClipFile(sourcePath, label: '원본 파일', clipId: clipId);
      }

      for (final cacheEntry in cacheEntries) {
        await _deleteClipFile(cacheEntry.filePath,
            label: '캐시 파일', clipId: clipId);
      }

      // 썸네일도 이 클립만 쓰는 파일이다(media/thumbnails/clip_<id>.jpg 또는
      // 원격 문서 id). 전에는 지우지 않아, 클립을 지워도 그림만 남아 저장
      // 용량에 계속 잡혔다(5차 389).
      final thumbnailPath = target.thumbnailFilePath;
      if (thumbnailPath != null && thumbnailPath.isNotEmpty) {
        await _deleteClipFile(thumbnailPath, label: '썸네일', clipId: clipId);
      }

      return true;
    } catch (e, st) {
      AppLogger.e('[ClipRepository] 클립 삭제 실패 clipId=$clipId',
          error: e, stackTrace: st);
      return false;
    }
  }

  /// [segments]를 [clipId] 클립의 구간으로 넣는다. 받은 구간의 id·clipId는
  /// 쓰지 않고, 이 클립 것으로 새로 넣는다.
  ///
  /// 만들기·고치기 두 자리가 이 열한 줄을 똑같이 적고 있었다(정리 잡 반복
  /// 314). 한쪽에만 칸이 늘면(예: 메모) 그 길로 저장한 클립만 그 칸이 빈다.
  Future<void> _insertSegments(int clipId, List<Segment> segments) async {
    for (final s in segments) {
      await db.into(db.segments).insert(
            SegmentsCompanion.insert(
              clipId: clipId,
              startMs: s.startMs,
              endMs: s.endMs,
              original: s.original,
              pron: s.pron,
              trans: s.trans,
            ),
          );
    }
  }

  /// 지운 클립이 쓰던 파일 하나를 지운다(저장해 둔 상대 경로를 풀어서).
  ///
  /// 못 지워도 던지지 않는다. DB 행은 이미 지웠으니 삭제 자체를 되돌리지는
  /// 않는다. 다만 남은 파일이 저장 용량에 계속 잡히므로 조용히 넘기지는
  /// 않는다. 원본·캐시·썸네일 세 곳이 이 일곱 줄을 따로 적고 있었다(정리
  /// 잡 반복 304).
  Future<void> _deleteClipFile(
    String storedPath, {
    required String label,
    required int clipId,
  }) async {
    try {
      final f = File(await ClipPathUtils.absolutePathFor(storedPath));
      if (await f.exists()) await f.delete();
    } catch (e) {
      AppLogger.w('[ClipRepository] $label 삭제 실패 clipId=$clipId: $e');
    }
  }

  @override
  Future<void> addMedia({
    required String? collectionName,
    required String clipTitle,
    required String filePath,
    required int durationMs,
    required List<Segment> segments,
    required List<String>? tags,
  }) async {
    final storageBytes = await ClipPathUtils.fileSizeFor(filePath);
    await db.transaction(() async {
      // 컬렉션 선택적 생성 (신규 클립은 항상 local로 시작하므로 local 스코프)
      final collectionId = await _collectionIdFor(
          collectionName, ClipStorageConstants.storageModeLocal);

      final clipId = await db.into(db.clips).insert(
            ClipsCompanion.insert(
              collectionId: Value(collectionId),
              title: clipTitle,
              filePath: filePath,
              sourceFilePath: Value(filePath),
              storageBytes: Value(storageBytes),
              durationMs: durationMs,
              ownerScope: const Value(ClipStorageConstants.ownerScopeDevice),
            ),
          );
      final thumbnailPath = await thumbnailDatasource.ensureThumbnailFile(
        clipId: clipId,
        videoPath: filePath,
      );
      if (thumbnailPath != null) {
        await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
          ClipsCompanion(thumbnailFilePath: Value(thumbnailPath)),
        );
      }

      await _insertSegments(clipId, segments);

      if (tags != null) {
        for (final name in tags) {
          await attachTagToClip(db, clipId, name);
        }
      }
    });
  }

  /// 폴더 이름으로 폴더 id를 찾거나 만든다. 이름이 없거나 빈칸뿐이면 null(폴더 없음).
  ///
  /// 만들기(`create`)와 고치기(`updateMedia`)가 같은 식을 저마다 적고 있었다
  /// (정리 잡 반복 874). 테스트는 만들기 쪽만 지켜서 고치기 쪽 앞뒤 빈칸 떼기는
  /// 빼도 아무것도 안 깨졌다.
  Future<int?> _collectionIdFor(String? name, String storageMode) async {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return (await db.collectionsDao.findOrCreate(trimmed, storageMode)).id;
  }

  @override
  Future<void> updateMedia({
    required int clipId,
    required String? collectionName,
    required String clipTitle,
    required String filePath,
    required int durationMs,
    required List<Segment> segments,
    required List<String>? tags,
    String? storageMode,
  }) async {
    final prevClip = await (db.select(db.clips)
          ..where((c) => c.id.equals(clipId)))
        .getSingle();

    var changes = const <String, Object>{};
    await db.transaction(() async {
      final before = await ClipContent.onDevice(db, clipId);
      // 새 컬렉션 결정 (클립의 현재 storageMode에 맞는 콜렉션으로 스코프)
      final newCollectionId =
          await _collectionIdFor(collectionName, prevClip.storageMode);
      // 영상을 바꾸지 않은 편집이면 파일 경로·원본 경로·크기를 건드리지 않는다.
      // (서버·Drive 클립은 경로가 빈 값이라, 덮으면 크기가 0이 된다.)
      final keepsFile = filePath == prevClip.filePath;
      final thumbnailPath = await thumbnailDatasource.ensureThumbnailFile(
        clipId: clipId,
        videoPath: keepsFile
            ? (prevClip.sourceFilePath ?? prevClip.filePath)
            : filePath,
        // 영상을 바꿨으면 표지도 새로 만든다. 전에는 예전 영상의 그림이 남았다.
        existingThumbnailPath: keepsFile ? prevClip.thumbnailFilePath : null,
      );
      final storageBytes =
          keepsFile ? null : await ClipPathUtils.fileSizeFor(filePath);

      // 클립 갱신
      await (db.update(db.clips)..where((c) => c.id.equals(clipId))).write(
        ClipsCompanion(
          collectionId: Value(newCollectionId),
          title: Value(clipTitle),
          filePath: keepsFile ? const Value.absent() : Value(filePath),
          sourceFilePath: keepsFile ? const Value.absent() : Value(filePath),
          thumbnailFilePath: Value(thumbnailPath),
          storageBytes:
              storageBytes == null ? const Value.absent() : Value(storageBytes),
          durationMs: Value(durationMs),
          storageMode:
              storageMode == null ? const Value.absent() : Value(storageMode),
        ),
      );

      // 세그먼트 재작성 (Full replace)
      await (db.delete(db.segments)..where((s) => s.clipId.equals(clipId)))
          .go();
      await _insertSegments(clipId, segments);

      // 태그 갱신
      if (tags != null) {
        await (db.delete(db.clipTags)..where((ct) => ct.clipId.equals(clipId)))
            .go();
        for (final name in tags.toSet()) {
          await attachTagToClip(db, clipId, name);
        }
      }

      final after = await ClipContent.onDevice(db, clipId);
      if (before != null && after != null) changes = after.changesFrom(before);
    });
    if (prevClip.storageMode == ClipStorageConstants.storageModeServer) {
      await _sendToServer(prevClip, changes);
    }

    // 마지막 클립을 다른 폴더로 옮겨도 폴더는 남긴다. 전에는 말없이 함께 지워,
    // 폴더를 정리하던 사람의 빈 폴더가 사라졌다(손님 눈 목록 38 '헤2'). 빈 폴더는
    // '새 폴더'로도 만들 수 있고, 폴더 메뉴에서 직접 지운다.
  }

  @override
  Future<void> moveToFolders(Map<int, String?> folders) async {
    final sends = <Clip, Map<String, Object>>{};
    await db.transaction(() async {
      for (final MapEntry(key: clipId, value: folder) in folders.entries) {
        final clip = await (db.select(db.clips)
              ..where((c) => c.id.equals(clipId)))
            .getSingleOrNull();
        if (clip == null) continue;
        final onServer =
            clip.storageMode == ClipStorageConstants.storageModeServer;
        final before = onServer ? await ClipContent.onDevice(db, clipId) : null;
        final collectionId = await _collectionIdFor(folder, clip.storageMode);
        await (db.update(db.clips)..where((c) => c.id.equals(clipId)))
            .write(ClipsCompanion(collectionId: Value(collectionId)));
        if (before == null) continue;
        final after = await ClipContent.onDevice(db, clipId);
        if (after != null) sends[clip] = after.changesFrom(before);
      }
    });
    // 한꺼번에 보낸다. 하나씩 기다리면 인터넷이 없을 때 클립 수만큼 멈춘다.
    await Future.wait([
      for (final MapEntry(key: clip, value: changes) in sends.entries)
        _sendToServer(clip, changes),
    ]);
  }

  /// 고친 칸을 서버의 클립 문서에도 적는다. 인터넷이 없으면 이어질 때 올라간다.
  ///
  /// 못 적어도 고치기는 이미 끝났으니 던지지 않는다. 다음에 서버 목록을 받을 때
  /// 다른 것을 알아보고 다시 보낸다(`pullServerClips`).
  Future<void> _sendToServer(Clip clip, Map<String, Object> changes) async {
    if (changes.isEmpty) return;
    try {
      final ref = await sourceRefDatasource.getCurrentClipSourceRef(clip);
      if (ref == null) return;
      await settleCloudWrite(firestoreMetadataDatasource.updateLibraryClipDoc(
        firestoreMetadataDatasource.libraryClipDocRef(
            ref.ownerKey, ref.remoteDocId),
        changes,
      ));
    } catch (e) {
      AppLogger.w('[ClipRepository] 고친 것을 서버에 못 적음 clipId=${clip.id}: $e');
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
  Future<List<ClipItem>> fetchClipItemsByStorageMode(String storageMode) {
    return itemQueryDatasource.fetchClipItemsByStorageMode(storageMode);
  }

  @override
  Future<List<ClipItem>> fetchCachedRemoteClipItems() {
    return itemQueryDatasource.fetchCachedRemoteClipItems();
  }

  @override
  Future<Uint8List?> loadThumbnailBytes(Clip clip) {
    return thumbnailDatasource.loadThumbnailBytes(clip);
  }
}
