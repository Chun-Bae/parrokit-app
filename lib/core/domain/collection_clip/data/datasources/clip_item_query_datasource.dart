// ============================================================================
// lib/core/collection_media/data/datasources/clip_item_query_datasource.dart
// ============================================================================
//
// [역할]
// 목록 화면에 필요한 ClipItem(클립 + 태그 + 세그먼트 + 썸네일 바이트)을
// 조립하는 datasource. 썸네일은 항상 ClipThumbnailDatasource를 거쳐
// clip.thumbnailFilePath/원격 썸네일 복구 로직을 타도록 합니다.
//
// [레이어]
// Core > Collection Media > Data > Datasources
// ============================================================================

import 'package:drift/drift.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'cached_files_on_disk.dart';
import 'clip_source_ref_datasource.dart';
import 'clip_thumbnail_datasource.dart';

class ClipItemQueryDatasource {
  final AppDatabase db;
  final ClipSourceRefDatasource sourceRefDatasource;
  final ClipThumbnailDatasource thumbnailDatasource;

  ClipItemQueryDatasource(
    this.db,
    this.sourceRefDatasource,
    this.thumbnailDatasource,
  );

  /// 보관함 목록에 쓰는 것만 읽는다(클립과 태그). 자막과 표지는 넣지 않는다.
  ///
  /// 전에는 클립마다 자막과 표지 그림까지 다 읽고 나서야 목록을 띄웠다. 클립이
  /// 삼백 개면 그림만 69MB였고, 새 폰에서 백업한 클립이 많으면 표지를 다 내려받을
  /// 때까지 목록이 안 떴다(손님 눈 목록 31 '드2', 12-26). 표지는 화면에 보이는
  /// 줄만 그때 읽는다(`LazyClipThumbnail`).
  Future<List<ClipItem>> fetchClipItemsByStorageMode(String storageMode) async {
    final clips =
        await sourceRefDatasource.visibleClipsByStorageMode(storageMode);
    final tagsByClip = await tagsByClipId(db, clips.map((c) => c.id));
    final serverMode = storageMode == ClipStorageConstants.storageModeServer;
    final kept = serverMode && clips.isNotEmpty
        ? {
            for (final entry in await sourceRefDatasource.currentCacheEntries())
              entry.clipId
          }
        : const <int>{};
    return [
      for (final clip in clips)
        ClipItem(
          clip: clip,
          tags: tagsByClip[clip.id] ?? const [],
          segments: const [],
          onDevice: !serverMode || kept.contains(clip.id),
        ),
    ];
  }

  Future<List<ClipItem>> fetchCachedRemoteClipItems() async {
    final clips = await _fetchCachedRemoteClips();
    return buildClipItems(clips);
  }

  Future<List<Clip>> _fetchCachedRemoteClips() async {
    final remoteClips = await sourceRefDatasource.visibleRemoteClips();
    final pairs = <({Clip clip, String filePath})>[];

    for (final clip in remoteClips) {
      final cacheEntry =
          await sourceRefDatasource.getCurrentClipCacheEntry(clip);
      if (cacheEntry == null) continue;
      pairs.add((clip: clip, filePath: cacheEntry.filePath));
    }

    // 파일이 남아 있는지 가리는 규칙은 한 곳에 둔다(5차 363).
    final kept =
        await keepFilesStillOnDisk(pairs, filePathOf: (pair) => pair.filePath);
    return [for (final pair in kept) pair.clip];
  }

  Future<List<ClipItem>> buildClipItems(List<Clip> clips) async {
    final tagsByClip = await tagsByClipId(db, clips.map((c) => c.id));

    final items = <ClipItem>[];
    for (final clip in clips) {
      final segments = await (db.select(db.segments)
            ..where((s) => s.clipId.equals(clip.id))
            ..orderBy([(s) => OrderingTerm.asc(s.startMs)]))
          .get();

      Uint8List? thumbBytes =
          await thumbnailDatasource.loadThumbnailBytes(clip);
      String? previewPath;
      if (thumbBytes == null) {
        previewPath = await _resolveExistingPreviewPath(clip);
      }
      if (previewPath != null && thumbBytes == null) {
        final absPath = await ClipPathUtils.absolutePathFor(previewPath);
        try {
          thumbBytes = await VideoThumbnail.thumbnailData(
            video: absPath,
            imageFormat: ImageFormat.JPEG,
            quality: 70,
            timeMs: 500,
          );
        } catch (_) {
          thumbBytes = null;
        }
      }

      final effectivePath = previewPath ?? clip.filePath;

      items.add(
        ClipItem(
          clip: clip.copyWith(filePath: effectivePath),
          tags: tagsByClip[clip.id] ?? const [],
          segments: segments,
          thumbnail: thumbBytes,
        ),
      );
    }

    return items;
  }

  Future<String?> _resolveExistingPreviewPath(Clip clip) async {
    if (clip.storageMode == ClipStorageConstants.storageModeLocal) {
      final sourcePath = clip.sourceFilePath ?? clip.filePath;
      if (sourcePath.isEmpty) return null;
      return await ClipPathUtils.hasContentAt(sourcePath) ? sourcePath : null;
    }

    final cacheEntry = await sourceRefDatasource.getCurrentClipCacheEntry(clip);
    if (cacheEntry == null) return null;

    return await ClipPathUtils.hasContentAt(cacheEntry.filePath)
        ? cacheEntry.filePath
        : null;
  }
}
