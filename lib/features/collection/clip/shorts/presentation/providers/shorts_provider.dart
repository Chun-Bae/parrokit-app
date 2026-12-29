// ============================================================================
// lib/features/_content/shorts/presentation/providers/shorts_provider.dart
// ============================================================================
//
// [역할]
// 쇼츠(Shorts) 화면의 UI 상태 및 데이터 로딩 관리.
//
// [레이어]
// Presentation Layer > Provider (ViewModel)
//
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';

/// 새 묶음의 첫 클립이 지금 목록의 마지막 클립과 같으면 묶음 안의 다른 클립과
/// 자리를 바꾼다.
///
/// 묶음은 뒤섞여 오므로, 클립이 몇 개 없으면 묶음이 바뀌는 자리에서 같은 클립이
/// 연달아 나온다. 위로 넘겼는데 같은 클립이 또 나와 넘김이 안 먹은 것처럼
/// 보였다(손님 눈 목록 9 '주', 12-24 에뮬레이터 — 클립 넷에서 봄). 클립이
/// 하나뿐이면 바꿀 것이 없어 그대로 둔다.
List<ClipItem> withoutRepeatAtSeam(List<ClipItem> loaded, List<ClipItem> next) {
  if (loaded.isEmpty || next.length < 2) return next;
  final lastId = loaded.last.clip.id;
  if (next.first.clip.id != lastId) return next;
  final other = next.indexWhere((item) => item.clip.id != lastId);
  if (other <= 0) return next;
  final out = [...next];
  out[0] = next[other];
  out[other] = next[0];
  return out;
}

/// [역할]
/// 쇼츠(Shorts) 화면의 UI 상태 및 데이터 로딩 관리.
///
/// 데이터 로딩은 [ShortsRepository]에 위임합니다.
/// - 자동 재생 설정(AutoNext) 관리
/// - 무한 스크롤(LoadMore) / 새로고침 관리
class ShortsProvider extends ChangeNotifier {
  final ShortsRepository _repository;
  final ClipProvider _clipProvider;

  ShortsProvider(this._repository, this._clipProvider);

  // ─────────────────────────────────────────────────────────────────
  // State
  // ─────────────────────────────────────────────────────────────────
  final List<ClipItem> _shorts = [];

  /// 표시할 클립 데이터 목록
  List<ClipItem> get shorts => List.unmodifiable(_shorts);

  bool _autoNext = true;

  /// 영상 종료 시 다음 영상 자동 재생 여부
  bool get autoNext => _autoNext;

  bool _loading = false;

  /// 데이터 로딩 중 여부
  bool get loading => _loading;

  bool _warmupRunning = false;
  int _warmupGeneration = 0;
  int _lastPrefetchAtLength = -1;
  final List<int> _warmupQueue = [];

  /// 지금 보는 자리. 쇼츠를 떠났다 오면 여기서 잇는다.
  int _at = 0;
  int get at => _at;

  /// 쇼츠를 떠날 때 [at]의 클립을 어디까지 봤는지.
  Duration leftAt = Duration.zero;

  /// 보는 것 뒤로 몇 개까지 영상을 미리 받는지. 전에는 실린 열 개를 다 받아서, 서버에
  /// 둔 클립이 많으면 쇼츠를 한 번 열 때마다 안 볼 영상까지 수백 MB를 받았다(12-29).
  static const int warmupAhead = 2;

  /// 한 번에 로드할 클립 개수 (배치 크기)
  static const int pageSize = 10;

  // ─────────────────────────────────────────────────────────────────
  // Actions
  // ─────────────────────────────────────────────────────────────────

  void toggleAutoNext() {
    _autoNext = !_autoNext;
    notifyListeners();
  }

  void setAutoNext(bool value) {
    if (_autoNext == value) return;
    _autoNext = value;
    notifyListeners();
  }

  /// 쇼츠를 연다. 전에 넘기던 목록이 있으면 보던 클립부터 잇는다.
  ///
  /// 아래 탭은 화면을 새로 만든다. 전에는 그때마다 목록을 비우고 다시 섞어서, 홈에
  /// 잠깐 갔다 오면 보던 클립이 사라지고 다시 찾을 길도 없었다(12-29). 그 사이 지우거나
  /// 고친 클립이 있을 수 있어 같은 차례로 다시 읽는다.
  Future<void> open() async {
    if (_loading) return;
    if (_shorts.isEmpty) return loadInitial();
    final before = [for (final item in _shorts) item.clip.id];
    final at = _at.clamp(0, before.length - 1);
    _resetWarmupState();
    _shorts.clear();
    _loading = true;
    notifyListeners();
    try {
      final again = await _repository.getClipsAgain(before);
      final left = {for (final item in again) item.clip.id};
      if (!left.contains(before[at])) leftAt = Duration.zero;
      _shorts.addAll(again);
      _at = before.take(at).where(left.contains).length;
      if (_at >= again.length) _at = again.isEmpty ? 0 : again.length - 1;
      // 끝에 가까우면 아직 안 나온 클립을 붙인다. 클립이 하나뿐이던 사람이 하나를 더
      // 넣고 오면 넘길 곳이 없어 새 클립이 안 나온다.
      if (_at >= _shorts.length - 5) {
        final fresh = [
          for (final item
              in await _repository.getRandomClips(limit: pageSize, seen: _seen))
            // 보던 목록이 통째로 지워졌으면 나왔던 것이라도 보인다.
            if (again.isEmpty || !_seen.contains(item.clip.id)) item,
        ];
        _rememberSeen(fresh);
        _shorts.addAll(fresh);
      }
      if (_shorts.isNotEmpty) _warmUp();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 초기 데이터 로드 (첫 진입 또는 완전 초기화 시).
  ///
  /// 기존에 로드된 클립 목록을 모두 비우고([clear]),
  /// 새로운 랜덤 클립을 [limit]만큼 로드하여 채웁니다.
  /// 화면 진입 시에는 [open]이 부른다.
  Future<void> loadInitial() async {
    _resetWarmupState();
    leftAt = Duration.zero;
    _shorts.clear();
    await _loadRandomClips(limit: pageSize);
  }

  /// 목록 새로고침.
  ///
  /// 사용자가 당겨서 새로고침(Pull-to-refresh)을 수행할 때 사용됩니다.
  /// [loadInitial]과 같은 일이다 — 전에는 세 줄을 글자까지 같게 따로 적어,
  /// 한쪽만 '미리 받기 상태 비우기'를 빠뜨리면 새로고침 뒤 다음 배치를
  /// 못 당겨왔다(정리 잡 반복 299).
  Future<void> refresh() => loadInitial();

  /// 추가 데이터 로드 (무한 스크롤).
  ///
  /// 현재 목록의 끝에 도달했을 때 추가로 랜덤 클립을 로드하여 붙입니다.
  /// 이미 로딩 중이면 중복 요청을 무시합니다.
  Future<void> loadMore() async {
    await _loadRandomClips(limit: pageSize);
  }

  /// 현재 로드된 목록의 끝에서 5개 이내로 들어오면 다음 배치를 미리
  /// 불러옵니다. 절대 인덱스(예: 5, 15, 25...)가 아니라 "현재 길이 기준
  /// 상대 위치"로 판단합니다 — 클립이 6개 미만이면 PageView의 itemCount가
  /// 그보다 작아서 절대 인덱스 5에 아예 도달할 수 없고, 그러면 다음 배치를
  /// 영영 불러오지 못해 클립 10개 이하일 때의 랜덤 반복 재생이 멈춥니다.
  Future<void> prefetchNextBatch(int currentIndex) async {
    if (currentIndex < 0) return;
    _at = currentIndex;
    _warmUp();
    final total = _shorts.length;
    if (total == 0 || currentIndex < total - 5) return;
    if (_lastPrefetchAtLength == total) return;
    _lastPrefetchAtLength = total;

    await loadMore();
  }

  /// [ShortsRepository]를 통해 랜덤 클립을 로드하여 목록에 추가
  Future<void> _loadRandomClips({required int limit}) async {
    if (_loading) return;
    _loading = true;
    notifyListeners();
    try {
      final newClips = withoutRepeatAtSeam(
        _shorts,
        await _repository.getRandomClips(limit: limit, seen: _seen),
      );
      _rememberSeen(newClips);

      if (newClips.isNotEmpty) {
        _shorts.addAll(newClips);
        _warmUp();
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 이번 바퀴에 이미 내보낸 클립. 모든 클립이 한 번씩 나온 뒤에 다시 섞는다.
  ///
  /// 전에는 열 개씩 매번 처음부터 다시 뽑았다. 클립 삼백 개로 삼백 번 넘기면
  /// 백 개 남짓은 한 번도 안 나오고 어떤 클립은 다섯 번 나왔다(손님 눈 목록 31
  /// '드2', 12-26).
  final Set<int> _seen = {};

  void _rememberSeen(List<ClipItem> batch) {
    final again = {
      for (final item in batch)
        if (_seen.contains(item.clip.id)) item.clip.id,
    };
    // 이미 나온 클립이 섞여 왔으면 새 클립이 바닥난 것이다. 새 바퀴를 연다.
    if (again.isNotEmpty) {
      _seen
        ..clear()
        ..addAll(again);
      return;
    }
    _seen.addAll([for (final item in batch) item.clip.id]);
  }

  /// 리스트의 앞부분 [count]개를 삭제합니다.
  ///
  /// 무한 롤링(Cycle Refresh) 구현 시, 이전 배치를 제거하고
  /// 인덱스를 초기화하기 위해 사용됩니다.
  void removeItems(int count) {
    if (count <= 0 || count > _shorts.length) return;
    _shorts.removeRange(0, count);
    _at = _at < count ? 0 : _at - count;

    // prefetchNextBatch는 "이 길이에서는 이미 당겨왔다"를 _lastPrefetchAtLength로
    // 기억한다. 여기서 길이가 줄어드는 건 미리 불러왔기 때문이 아니라 앞 배치를
    // 버렸기 때문이므로, 그 기억은 더 이상 맞지 않는다. 지우지 않으면
    // 줄어든 길이가 마침 기억된 값과 같을 때 다음 배치를 영영 못 불러온다.
    //
    // 실제로 그렇게 됐다. 10개 로드 → 5번에서 당겨서 20개 → 10번에서 앞 10개
    // 버리면 길이가 다시 10인데 _lastPrefetchAtLength도 10이다. 그 뒤로는
    // 무한 스크롤이 멈추고 같은 10개만 돌았다.
    _lastPrefetchAtLength = -1;

    notifyListeners();
  }

  void _resetWarmupState() {
    _warmupGeneration++;
    _warmupQueue.clear();
    _warmupRunning = false;
    _lastPrefetchAtLength = -1;
    _at = 0;
  }

  /// 지금 보는 것부터 [warmupAhead]개 뒤까지 차례로 받는다. 보는 것이 맨 앞이라,
  /// 다음 것을 받느라 보는 것이 늦어지지 않는다.
  void _warmUp() {
    _warmupQueue
      ..clear()
      ..addAll({
        for (final item in _shorts.skip(_at).take(1 + warmupAhead)) item.clip.id
      });
    unawaited(_drainWarmupQueue(_warmupGeneration));
  }

  Future<void> _drainWarmupQueue(int generation) async {
    if (_warmupRunning) return;
    _warmupRunning = true;
    try {
      while (_warmupQueue.isNotEmpty) {
        if (generation != _warmupGeneration) return;

        final clipId = _warmupQueue.removeAt(0);
        try {
          await _clipProvider.fetchClipById(clipId);
        } catch (_) {
          // 원격 캐시 실패는 쇼츠 진입을 막지 않음
        }
      }
    } finally {
      _warmupRunning = false;
    }
  }
}
