// ============================================================================
// lib/features/_content/shorts/data/shorts_repository.dart
// ============================================================================
//
// [역할]
// 쇼츠(Shorts) 데이터 관리 및 접근 담당.
// 랜덤 클립 조회를 위한 쿼리 및 데이터 조립 수행.
//
// [레이어]
// Data Layer > Repository
//
// ============================================================================

import 'package:drift/drift.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_cache_lookup.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_path_utils.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_tagging.dart';
import 'package:parrokit/data/local/app_database.dart'; // Import AppDatabase and Tag
import 'package:parrokit/data/models/clip_item.dart';

/// [역할]
/// 쇼츠(Shorts) 데이터 관리 및 접근 담당.
///
/// 랜덤 클립을 가져오고, 관련된 태그 및 세그먼트 정보를 로드하여 [ClipItem]으로 조립합니다.
class ShortsRepository {
  final AppDatabase pdb;

  /// 지금 로그인한 앱 계정 id. 테스트가 끼울 수 있게 받는다(정리 잡 반복 213).
  /// 안 주면 전처럼 Firebase 인증에서 읽는다.
  final String? Function() _currentUid;

  /// 저장해 둔 경로에 영상이 정말 있는지. 테스트가 끼울 수 있게 받는다.
  final Future<bool> Function(String storedPath) _hasVideo;

  /// 인터넷이 되는지. 테스트가 끼울 수 있게 받는다.
  final Future<bool> Function() _online;

  ShortsRepository(
    this.pdb, {
    String? Function()? currentUid,
    Future<bool> Function(String storedPath)? hasVideo,
    Future<bool> Function() online = hasInternet,
  })  : _currentUid =
            currentUid ?? (() => fb.FirebaseAuth.instance.currentUser?.uid),
        _hasVideo = hasVideo ?? ClipPathUtils.hasContentAt,
        _online = online;

  /// 무작위 클립 목록을 로드하여 무한 스크롤 피드를 구성합니다.
  ///
  /// [limit] 개수만큼의 클립을 랜덤하게 선택하여 반환합니다. [seen]에 든 클립은
  /// 아직 안 나온 클립이 모자랄 때만 뒤에 채웁니다.
  /// 다음과 같은 단계로 데이터를 조립합니다:
  /// 1. **클립 조회**: `RANDOM()` SQL 함수를 사용하여 무작위 [Clip] 데이터를 조회합니다.
  /// 2. **태그 매핑**: 조회된 클립 ID 리스트를 기반으로 관련 태그([Tag])들을 일괄 조회(Batch)하여 매핑합니다.
  /// 3. **세그먼트 로드**: 각 클립의 자막 구간([Segment]) 데이터를 로드합니다.
  ///
  /// 표지는 읽지 않는다. 쇼츠 화면은 표지를 쓰지 않는데 열 개씩 읽고, 없으면
  /// 영상을 열어 만들기까지 해서 첫 화면이 늦었다(손님 눈 목록 31 '드2').
  Future<List<ClipItem>> getRandomClips({
    required int limit,
    Set<int> seen = const {},
  }) async {
    final currentAccountId = _currentUid();
    final shuffled = await _clipsOf(currentAccountId).get();
    return _ready(
      [
        ...shuffled.where((c) => !seen.contains(c.id)),
        ...shuffled.where((c) => seen.contains(c.id)),
      ],
      limit: limit,
      currentAccountId: currentAccountId,
    );
  }

  /// 전에 내준 클립을 같은 차례로 다시 읽는다. 그 사이 지운 것과 지금 계정의 것이
  /// 아닌 것은 빠진다.
  Future<List<ClipItem>> getClipsAgain(List<int> clipIds) async {
    final currentAccountId = _currentUid();
    final byId = {
      for (final c in await (_clipsOf(currentAccountId)
            ..where((c) => c.id.isIn(clipIds)))
          .get())
        c.id: c,
    };
    return _ready(
      [
        for (final id in clipIds)
          if (byId[id] case final clip?) clip,
      ],
      limit: clipIds.length,
      currentAccountId: currentAccountId,
    );
  }

  /// 이 계정이 볼 수 있는 클립을 섞어서.
  SimpleSelectStatement<$ClipsTable, Clip> _clipsOf(String? currentAccountId) =>
      pdb.select(pdb.clips)
        ..where((c) =>
            c.ownerScope.equals(ClipStorageConstants.ownerScopeDevice) |
            (currentAccountId == null
                ? const Constant(false)
                : (c.ownerScope
                        .equals(ClipStorageConstants.ownerScopeAppAccount) &
                    c.ownerKey.equals(currentAccountId))))
        ..orderBy([
          (c) => OrderingTerm(expression: const CustomExpression('RANDOM()'))
        ]);

  /// [ordered]에서 지금 틀 수 있는 것을 [limit]개까지 골라 태그와 자막을 붙인다.
  Future<List<ClipItem>> _ready(
    List<Clip> ordered, {
    required int limit,
    required String? currentAccountId,
  }) async {
    // 이 기기에 둔 클립인데 영상 파일이 없으면(새 폰에 구글 백업으로 옮긴 때)
    // 쇼츠에 섞지 않는다. 넘길 때마다 '다시 불러오지 못했어요'만 떴다
    // (손님 눈 목록 29 '부2', 12-26).
    //
    // 서버에만 있고 안 받은 클립은 인터넷이 있을 때만 섞는다. 비행기에서 넘길
    // 때마다 못 연다는 말만 떴다(목록 37 '베2'). 볼 것이 그것뿐이면 그대로 둔다.
    final clips = <Clip>[];
    final needInternet = <Clip>[];
    bool? online;
    for (final c in ordered) {
      if (clips.length >= limit) break;
      if (c.storageMode == ClipStorageConstants.storageModeLocal &&
          !await _hasVideo(c.sourceFilePath ?? c.filePath)) {
        continue;
      }
      if (c.storageMode != ClipStorageConstants.storageModeLocal &&
          currentAccountId != null) {
        final entry = await clipCacheEntryForAccount(pdb, c, currentAccountId);
        if ((entry == null || !await _hasVideo(entry.filePath)) &&
            !(online ??= await _online())) {
          needInternet.add(c);
          continue;
        }
      }
      clips.add(c);
    }
    if (clips.isEmpty) clips.addAll(needInternet.take(limit));
    if (clips.isEmpty) return [];

    // 태그 정보 로드 (효율적인 Batch 조회)
    final tagsByClip = await tagsByClipId(pdb, clips.map((c) => c.id));

    final result = <ClipItem>[];

    for (final c in clips) {
      String previewPath = c.filePath;
      if (c.storageMode == ClipStorageConstants.storageModeLocal) {
        previewPath = c.sourceFilePath ?? c.filePath;
      } else if (currentAccountId != null) {
        final cacheEntry =
            await clipCacheEntryForAccount(pdb, c, currentAccountId);
        if (cacheEntry != null) {
          previewPath = cacheEntry.filePath;
        } else {
          previewPath = '';
        }
      } else {
        previewPath = '';
      }

      final clipWithAbs = c.copyWith(filePath: previewPath);

      final segments = await (pdb.select(pdb.segments)
            ..where((s) => s.clipId.equals(c.id))
            ..orderBy([(s) => OrderingTerm.asc(s.startMs)]))
          .get();

      result.add(ClipItem(
        clip: clipWithAbs,
        tags: tagsByClip[c.id] ?? const [],
        segments: segments,
      ));
    }

    return result;
  }
}
