import 'package:flutter/material.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/activity_cursor.dart';
import '../../domain/usecases/get_activities_usecase.dart';
import '../../data/repositories/activity_repository_impl.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';

class ActivityProvider extends ChangeNotifier {
  final GetActivitiesUseCase _getActivitiesUseCase;

  ActivityProvider({GetActivitiesUseCase? getActivitiesUseCase})
      : _getActivitiesUseCase = getActivitiesUseCase ??
            GetActivitiesUseCase(ActivityRepositoryImpl());

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  List<ActivityItem> _activities = [];
  List<ActivityItem> get activities => _activities;

  bool _isLoadingMore = false;
  bool get isLoadingMore => _isLoadingMore;

  bool _hasMore = true;
  bool get hasMore => _hasMore;

  ActivityCursor? _nextCursor;
  String? _userId;
  String? _boardType;
  String? _activityType;
  static const int _pageSize = 20;

  /// 무엇을 불러올지 정해졌는지. [fetchActivities]가 셋을 함께 정한다.
  ///
  /// 새로고침·이어 받기·한 쪽 불러오기 세 곳이 같은 세 칸 검사를 따로
  /// 적고 있었다(정리 잡 반복 300).
  bool get _hasQuery =>
      _userId != null && _boardType != null && _activityType != null;

  Future<void> fetchActivities({
    required String userId,
    required String boardType,
    required String activityType,
  }) async {
    _userId = userId;
    _boardType = boardType;
    _activityType = activityType;
    _nextCursor = null;
    _hasMore = true;
    _activities = [];
    await _loadPage(reset: true);
  }

  Future<void> refresh() async {
    if (!_hasQuery) return;
    await fetchActivities(
      userId: _userId!,
      boardType: _boardType!,
      activityType: _activityType!,
    );
  }

  /// 글을 보고 돌아왔을 때 그 글의 줄을 맞춘다. 전에는 고친 글이 옛 제목으로,
  /// 지운 글이 그대로 남아 다시 누르면 '볼 수 없어요'였다(손님 눈 목록 32 '브2').
  ///
  /// [post]는 지금 글(모르면 null), [deleted]는 방금 내가 지웠는지.
  void syncPost(String postId, {Post? post, bool deleted = false}) {
    if (!deleted && post == null) return;
    _activities = [
      for (final item in _activities)
        if (item.sourcePostId != postId)
          item
        else if (!deleted)
          item.withPost(post!),
    ];
    notifyListeners();
  }

  Future<void> loadMore() async {
    if (!_hasQuery) return;
    if (_isLoadingMore || !_hasMore) return;
    await _loadPage();
  }

  /// 화면을 닫아 dispose된 뒤인지. 불러오는 중에 뒤로 가면 끝난 뒤 해제된
  /// notifier를 알려 디버그에서 오류가 났다(5차).
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// 조회 요청 번호. 탭이나 필터를 바꾸면 올라간다.
  /// 앞선 조회가 늦게 끝나도 새 목록에 섞이지 않게 하려는 것이다.
  int _loadRequestId = 0;

  Future<void> _loadPage({bool reset = false}) async {
    if (!_hasQuery) return;

    final requestId = ++_loadRequestId;

    _isLoading = true;
    _isLoadingMore = !reset;
    _error = null;
    notifyListeners();

    try {
      final page = await _getActivitiesUseCase(
        userId: _userId!,
        boardType: _boardType!,
        activityType: _activityType!,
        limit: _pageSize,
        startAfter: _nextCursor,
      );

      // 기다리는 동안 탭이 바뀌었으면 이 결과는 버린다. loadMore가 도는 중에
      // 사용자가 다른 활동 유형으로 넘어가면, 늦게 끝난 옛 조회가 새 목록
      // 뒤에 엉뚱한 항목을 붙이고 커서까지 덮어쓴다.
      if (requestId != _loadRequestId) return;

      if (reset) {
        _activities = page.items;
      } else {
        _activities = [..._activities, ...page.items];
      }
      _hasMore = page.hasMore;
      _nextCursor = page.nextCursor;
    } catch (e) {
      if (requestId != _loadRequestId) return;
      _error = communityErrorText(CommunityJob.load, e);
    } finally {
      if (requestId == _loadRequestId) {
        _isLoading = false;
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }
}
