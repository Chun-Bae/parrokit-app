// ============================================================================
// lib/core/provider/clip_activity_provider.dart
// ============================================================================
//
// [역할]
// 클립 활동 관련 상태 관리 Provider.
// - 클립 수 카운팅
// - 최근 시청 기록 (recent6, logRecent)
// - 컬렉션 목록
// - 랜덤 자막/히어로 클립
//
// [레이어]
// Core Layer > Provider
// ============================================================================

import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:parrokit/core/content/recent_clips_label.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_repository.dart';

/// 클립 활동 관련 상태 관리 Provider.
class ClipActivityProvider extends ChangeNotifier {
  final AppDatabase db;
  final ClipRepository clipRepository;

  ClipActivityProvider(this.db, this.clipRepository) {
    _initWatchers();
  }

  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────

  /// 이어보기 (clipId, thumbnail, clipTitle, collectionName)
  List<(int, Uint8List?, String?, String?)> recent6 = const [];

  /// 콜렉션 (collectionId, name, storageMode, clipCount)
  List<(int, String, String?, int)> collections = const [];

  /// 헤더 카운트
  int clipCount = 0;

  /// 로딩 플래그
  bool isCounting = true;
  bool isLoadingRecents = true;
  bool isLoadingCollections = true;

  /// 헤더 인트로(애니) 노출 여부
  bool headerIntroShown = false;

  void markHeaderIntroShown() {
    if (!headerIntroShown) {
      headerIntroShown = true;
      notifyListeners();
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Public API
  // ─────────────────────────────────────────────────────────────────

  /// 최근 본 클립 기록
  Future<void> logRecent(int clipId, {bool prune = false}) async {
    await db.transaction(() async {
      await db.customUpdate(
        '''
      INSERT INTO recent_clip_views(clip_id, last_seq)
      VALUES(?, COALESCE((SELECT MAX(last_seq)+1 FROM recent_clip_views), 1))
      ON CONFLICT(clip_id) DO UPDATE SET
        last_seq = COALESCE((SELECT MAX(last_seq)+1 FROM recent_clip_views), 1);
      ''',
        variables: [Variable.withInt(clipId)],
        updates: {db.recentClipViews},
      );

      if (prune) {
        await db.customUpdate(
          '''
        DELETE FROM recent_clip_views
        WHERE last_seq < (
          SELECT MIN(last_seq) FROM (
            SELECT last_seq
            FROM recent_clip_views
            ORDER BY last_seq DESC
            LIMIT 100
          )
        )
        AND (SELECT COUNT(*) FROM recent_clip_views) > 100;
        ''',
          updates: {db.recentClipViews},
        );
      }
    });
  }

  /// 썸네일 캐시 무효화
  void invalidateThumb(int clipId) {
    _thumbCache.remove(clipId);
  }

  // ─────────────────────────────────────────────────────────────────
  // Internals: Streams
  // ─────────────────────────────────────────────────────────────────

  StreamSubscription<List<QueryRow>>? _countSub;
  StreamSubscription<List<QueryRow>>? _collectionsSub;
  StreamSubscription<List<QueryRow>>? _recentsSub;

  final _thumbCache = <int, Uint8List?>{};

  void _initWatchers() {
    // 1) clipCount 자동 갱신
    _countSub = db
        .customSelect(
          'SELECT COUNT(*) AS cnt FROM clips;',
          readsFrom: {db.clips},
        )
        .watch()
        .listen((rows) {
          final cnt =
              rows.isNotEmpty ? (rows.first.data['cnt'] as int? ?? 0) : 0;
          clipCount = cnt;
          isCounting = false;
          notifyListeners();
        });

    // 2) collections 자동 갱신 (collections 테이블 기준 집계)
    _collectionsSub = db.customSelect(r'''
SELECT
  col.id            AS cid,
  col.name          AS colName,
  col.storage_mode  AS storageMode,
  COUNT(c.id)       AS clipCount
FROM collections col
LEFT JOIN clips c ON c.collection_id = col.id
GROUP BY col.id
ORDER BY col.name;
''', readsFrom: {db.collections, db.clips}).watch().listen((rows) {
          collections = rows
              .map<(int, String, String?, int)>((row) => (
                    row.data['cid'] as int,
                    (row.data['colName'] as String?) ?? '',
                    row.data['storageMode'] as String?,
                    (row.data['clipCount'] as int?) ?? 0,
                  ))
              .toList();
          isLoadingCollections = false;
          notifyListeners();
        });

    // 3) recent6 자동 갱신
    _recentsSub = db
        .customSelect(r'''
SELECT
  rc.clip_id    AS clipId,
  c.title       AS clipTitle,
  c.owner_scope AS ownerScope,
  col.name      AS collectionName
FROM recent_clip_views rc
JOIN clips c ON c.id = rc.clip_id
LEFT JOIN collections col ON col.id = c.collection_id
ORDER BY rc.last_seq DESC;
''', readsFrom: {
          db.recentClipViews,
          db.clips,
          db.collections,
        })
        .watch()
        .listen((rows) {
          _rebuildRecents(rows);
        });
  }

  /// dispose 뒤에는 알리지 않는다. 썸네일을 받아오는 동안(서버·클라우드
  /// 클립이면 내려받기까지 한다) 화면이 사라지면, 돌아와서 알릴 곳이 없다.
  bool _disposed = false;

  bool _buildingRecents = false;
  List<QueryRow>? _pendingRecentRows;
  List<QueryRow>? _recentRows;

  /// 계정이 바뀌면 부른다. 자료는 그대로라 스스로 다시 만들어지지 않는다.
  Future<void> refreshRecents() async {
    final rows = _recentRows;
    if (rows != null) await _rebuildRecents(rows);
  }

  /// 최근 본 클립 목록을 다시 만든다.
  ///
  /// 썸네일을 받아오는 동안(서버·클라우드 클립이면 내려받기까지 한다) 스트림이
  /// 다시 울리면 예전에는 그 행들을 그냥 버렸다. 그래서 방금 본 클립이 목록에
  /// 안 나타난 채로, 다음에 clips·collections·recent_clip_views가 바뀔 때까지
  /// 낡은 목록이 남았다. 지금은 마지막 행만 기억해 두고 현재 작업이 끝나면
  /// 이어서 한 번 더 만든다.
  ///
  /// 이 폰을 같이 쓰는 다른 계정이 서버에 둔 클립은 뺀다. 전에는 그 그림과
  /// 제목이 그대로 보였다(손님 눈 목록 29 '두2', 12-26).
  Future<void> _rebuildRecents(List<QueryRow> rows) async {
    _recentRows = rows;
    if (_buildingRecents) {
      _pendingRecentRows = rows;
      return;
    }
    _buildingRecents = true;
    try {
      final result = <(int, Uint8List?, String?, String?)>[];

      for (final row in rows) {
        if (result.length == recentClipsMax) break;
        final clipId = (row.data['clipId'] as int?) ?? 0;
        final clipTitle = row.data['clipTitle'] as String?;
        final collectionName = row.data['collectionName'] as String?;
        if (row.data['ownerScope'] != ClipStorageConstants.ownerScopeDevice) {
          final clip = await _clipOf(clipId);
          if (clip == null || !await clipRepository.isClipVisible(clip)) {
            continue;
          }
        }

        Uint8List? thumb = _thumbCache[clipId];
        if (thumb == null) {
          thumb = await _loadThumbnailFor(clipId);
          _thumbCache[clipId] = thumb;
        }

        result.add((clipId, thumb, clipTitle, collectionName));
      }

      if (_disposed) return;
      recent6 = result;
      isLoadingRecents = false;
      notifyListeners();
    } finally {
      _buildingRecents = false;
    }

    if (_disposed) return;
    final pending = _pendingRecentRows;
    if (pending != null) {
      _pendingRecentRows = null;
      await _rebuildRecents(pending);
    }
  }

  /// clip.thumbnailFilePath(로컬 캐시) -> 원격(server/gdrive) 순으로 썸네일을
  /// 복구합니다. VideoThumbnail을 직접 호출하지 않고 항상 이 경로를 통해서만
  /// 썸네일을 가져와야, 서버/클라우드로 이동된 클립도 썸네일이 정상 표시됩니다.
  Future<Uint8List?> _loadThumbnailFor(int clipId) async {
    final clip = await _clipOf(clipId);
    if (clip == null) return null;
    return clipRepository.loadThumbnailBytes(clip);
  }

  Future<Clip?> _clipOf(int clipId) => (db.select(db.clips)
        ..where((c) => c.id.equals(clipId))
        ..limit(1))
      .getSingleOrNull();

  /// 최근 클립 목록 가져오기 (limit 지정 가능)
  Future<List<(int, Uint8List?, String?, String?)>> fetchRecentClips({
    int limit = 100,
    bool refreshThumb = false,
  }) async {
    final rows = await db.customSelect(
      '''
    SELECT
      rc.clip_id    AS clipId,
      c.title       AS clipTitle,
      col.name      AS collectionName
    FROM recent_clip_views rc
    JOIN clips c ON c.id = rc.clip_id
    LEFT JOIN collections col ON col.id = c.collection_id
    ORDER BY rc.last_seq DESC
    LIMIT ?
    ''',
      variables: [Variable<int>(limit)],
      readsFrom: {
        db.recentClipViews,
        db.clips,
        db.collections,
      },
    ).get();

    if (rows.isEmpty) return const [];

    final result = <(int, Uint8List?, String?, String?)>[];

    for (final row in rows) {
      final clipId = (row.data['clipId'] as int?) ?? 0;
      final clipTitle = row.data['clipTitle'] as String?;
      final collectionName = row.data['collectionName'] as String?;

      Uint8List? thumb;
      if (!refreshThumb && _thumbCache.containsKey(clipId)) {
        thumb = _thumbCache[clipId];
      } else {
        thumb = await _loadThumbnailFor(clipId);
        _thumbCache[clipId] = thumb;
      }

      result.add((clipId, thumb, clipTitle, collectionName));
    }

    return result;
  }

  // ─────────────────────────────────────────────────────────────────
  // Cleanup
  // ─────────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _disposed = true;
    _countSub?.cancel();
    _collectionsSub?.cancel();
    _recentsSub?.cancel();
    super.dispose();
  }
}
