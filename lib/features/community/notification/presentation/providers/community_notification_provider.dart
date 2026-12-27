import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_all_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_notification_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/fetch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_all_notifications_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_notification_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/watch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/presentation/notification_error_text.dart';

class CommunityNotificationProvider extends ChangeNotifier {
  final WatchNotificationsUseCase _watchNotificationsUseCase;
  final FetchNotificationsUseCase _fetchNotificationsUseCase;
  final MarkNotificationReadUseCase _markNotificationReadUseCase;
  final MarkAllNotificationsReadUseCase _markAllNotificationsReadUseCase;
  final DeleteNotificationUseCase _deleteNotificationUseCase;
  final DeleteAllNotificationsUseCase _deleteAllNotificationsUseCase;
  final FirebaseMessagingService _messagingService;

  StreamSubscription<List<CommunityNotificationItem>>? _subscription;

  String? _currentUserId;
  bool _isLoading = false;
  String? _errorMessage;
  bool _loadFailed = false;
  List<CommunityNotificationItem> _notifications = [];
  bool _isActive = false;

  CommunityNotificationProvider({
    required WatchNotificationsUseCase watchNotificationsUseCase,
    required FetchNotificationsUseCase fetchNotificationsUseCase,
    required MarkNotificationReadUseCase markNotificationReadUseCase,
    required MarkAllNotificationsReadUseCase markAllNotificationsReadUseCase,
    required DeleteNotificationUseCase deleteNotificationUseCase,
    required DeleteAllNotificationsUseCase deleteAllNotificationsUseCase,
    required FirebaseMessagingService messagingService,
  })  : _watchNotificationsUseCase = watchNotificationsUseCase,
        _fetchNotificationsUseCase = fetchNotificationsUseCase,
        _markNotificationReadUseCase = markNotificationReadUseCase,
        _markAllNotificationsReadUseCase = markAllNotificationsReadUseCase,
        _deleteNotificationUseCase = deleteNotificationUseCase,
        _deleteAllNotificationsUseCase = deleteAllNotificationsUseCase,
        _messagingService = messagingService;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// 목록을 한 번도 못 불러왔는지. 이때는 '알림이 없어요'라고 하지 않는다.
  bool get loadFailed => _loadFailed && _notifications.isEmpty;

  /// 인터넷이 끊겨서 못 불러왔는지.
  bool get failedOffline => _errorMessage == offlineMessage;
  List<CommunityNotificationItem> get notifications => _notifications;
  int get unreadCount => _notifications.where((item) => !item.isRead).length;
  bool get hasNotifications => _notifications.isNotEmpty;

  void syncUser(String? userId) {
    final previousUserId = _currentUserId;

    if (_currentUserId == userId) {
      return;
    }

    _currentUserId = userId;
    _errorMessage = null;
    _loadFailed = false;
    _notifications = [];
    _stopListening();

    if (userId == null || userId.isEmpty) {
      if (previousUserId != null && previousUserId.isNotEmpty) {
        unawaited(_messagingService.clearUserToken(previousUserId));
      }
      _messagingService.dispose();
      _isLoading = false;
      _notifyListenersSafe();
      return;
    }

    _notifyListenersSafe();
    unawaited(_syncToken(userId));

    if (_isActive) {
      _isLoading = true;
      _notifyListenersSafe();
      unawaited(_initForUser(userId));
    }
  }

  /// 글이나 댓글을 올린 바로 뒤에 부른다. 답을 기다리게 되는 때라, 알림 허락을
  /// 아직 안 물었으면 여기서 묻는다. 전에는 알림 화면(종)을 열 때만 물어서, 종을
  /// 안 여는 사람은 내 글에 댓글이 달려도 몰랐다(안드로이드 점검 197번).
  Future<void> askAfterWrite() =>
      _messagingService.requestPermissionIfUndecided();

  /// 앱을 켤 때마다 돈다. 인터넷이 없으면 토큰을 못 받는데(SERVICE_NOT_AVAILABLE)
  /// 그대로 던지면 앱이 넘어진 것으로 Crashlytics에 쌓인다. 다음에 켤 때 다시 한다.
  Future<void> _syncToken(String userId) async {
    try {
      await _messagingService.syncUserToken(userId);
    } catch (e) {
      AppLogger.w('[CommunityNotification][FCM] 토큰을 맞추지 못했어요: $e');
    }
  }

  Future<void> activate() async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty) return;

    if (_isActive) return;
    _isActive = true;
    _isLoading = true;
    _notifyListenersSafe();
    unawaited(_messagingService.requestPermission());

    await _initForUser(userId);
  }

  Future<void> deactivate() async {
    _isActive = false;
    _stopListening();
    _isLoading = false;
  }

  Future<void> refresh() async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty) return;

    _isLoading = true;
    _notifyListenersSafe();

    try {
      final notifications = await _fetchNotificationsUseCase.execute(userId);
      // 기다리는 사이 계정이 바뀌었으면 이전 계정의 알림을 넣지 않는다.
      if (_currentUserId != userId) return;
      _notifications = notifications;
      _errorMessage = null;
      _loadFailed = false;
    } catch (e) {
      if (_currentUserId != userId) return;
      _errorMessage = notificationErrorText(NotificationJob.load, e);
      _loadFailed = true;
      AppLogger.e(
        '[CommunityNotification][Provider] refresh failed userId=$userId',
        error: e,
      );
    } finally {
      if (_currentUserId == userId) {
        _isLoading = false;
        _notifyListenersSafe();
      }
    }
  }

  /// 읽음으로 바꿨으면 true(5차 397).
  ///
  /// [quiet]면 못 바꿔도 말하지 않는다. 휴대폰 알림을 눌러 글로 바로 들어간 사람은
  /// 읽음으로 바꾸는 일을 부탁한 적이 없다.
  Future<bool> markAsRead(String notificationId, {bool quiet = false}) async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty || notificationId.isEmpty) {
      return false;
    }

    try {
      await _markNotificationReadUseCase.execute(
        userId: userId,
        notificationId: notificationId,
      );
      _clearErrorAfterSuccess();
      return true;
    } catch (e) {
      if (quiet) {
        AppLogger.w('[CommunityNotification] 누른 알림을 읽음으로 못 바꿨어요: $e');
        return false;
      }
      _errorMessage = notificationErrorText(NotificationJob.read, e);
      AppLogger.e(
        '[CommunityNotification][Provider] markAsRead failed notificationId=$notificationId',
        error: e,
      );
      _notifyListenersSafe();
      return false;
    }
  }

  /// 다 읽음으로 바꿨으면 true(5차 397).
  Future<bool> markAllAsRead() async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty) return false;

    try {
      await _markAllNotificationsReadUseCase.execute(userId);
      _clearErrorAfterSuccess();
      return true;
    } catch (e) {
      _errorMessage = notificationErrorText(NotificationJob.read, e);
      AppLogger.e(
        '[CommunityNotification][Provider] markAllAsRead failed userId=$userId',
        error: e,
      );
      _notifyListenersSafe();
      return false;
    }
  }

  /// 지웠으면 true. 화면은 이 값으로 밀어서 치울지 되돌릴지 정한다(5차 396).
  ///
  /// 예전에는 돌려주는 값이 없어, 화면이 `errorMessage`가 비었는지로
  /// 짐작했다. 앞서 다른 일로 난 오류가 남아 있으면 지웠는데도 실패로 봤다.
  Future<bool> deleteNotification(String notificationId) async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty || notificationId.isEmpty) {
      return false;
    }

    try {
      await _deleteNotificationUseCase.execute(
        userId: userId,
        notificationId: notificationId,
      );
      _clearErrorAfterSuccess();
      return true;
    } catch (e) {
      _errorMessage = notificationErrorText(NotificationJob.delete, e);
      AppLogger.e(
        '[CommunityNotification][Provider] deleteNotification failed notificationId=$notificationId',
        error: e,
      );
      _notifyListenersSafe();
      return false;
    }
  }

  /// 다 지웠으면 true(5차 397). 화면은 이 값으로 알릴지 정한다.
  Future<bool> deleteAllNotifications() async {
    final userId = _currentUserId;
    if (userId == null || userId.isEmpty) return false;

    try {
      await _deleteAllNotificationsUseCase.execute(userId);
      _clearErrorAfterSuccess();
      return true;
    } catch (e) {
      _errorMessage = notificationErrorText(NotificationJob.delete, e);
      AppLogger.e(
        '[CommunityNotification][Provider] deleteAllNotifications failed userId=$userId',
        error: e,
      );
      _notifyListenersSafe();
      return false;
    }
  }

  /// 잘 끝났으면 앞서 뜬 빨간 안내를 치운다(5차 397).
  ///
  /// 전에는 한 번 실패하면 그 글이 화면 맨 위에 남아, 다음에 잘돼도 계속
  /// 떠 있었다. 목록이 새로 올 때(스트림)만 사라졌다.
  void _clearErrorAfterSuccess() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    _notifyListenersSafe();
  }

  Future<void> _initForUser(String userId) async {
    try {
      final initialNotifications =
          await _fetchNotificationsUseCase.execute(userId);
      // 불러오는 사이 계정이 바뀌면(로그아웃 뒤 다른 계정 로그인) 예전엔
      // 이전 계정의 알림을 새 계정 화면에 넣고, 이전 계정의 실시간 구독까지
      // 붙여 둔 채 잃어버렸다(5차). 지금 계정의 요청이 아니면 버린다.
      if (_currentUserId != userId) return;
      _notifications = initialNotifications;
      _loadFailed = false;
    } catch (e) {
      if (_currentUserId != userId) return;
      _errorMessage = notificationErrorText(NotificationJob.load, e);
      _loadFailed = true;
      AppLogger.e(
        '[CommunityNotification][Provider] init failed userId=$userId',
        error: e,
      );
    }

    // 처음 읽기가 실패해도 실시간 받기는 붙인다. 인터넷이 돌아오면 저절로 들어온다.
    try {
      if (!_isActive) return;

      _stopListening();
      _subscription = _watchNotificationsUseCase.execute(userId).listen(
        (items) {
          if (!_isActive || _currentUserId != userId) return;
          _notifications = items;
          _errorMessage = null;
          _loadFailed = false;
          _isLoading = false;
          _notifyListenersSafe();
        },
        onError: (error) {
          _errorMessage = notificationErrorText(NotificationJob.load, error);
          _loadFailed = true;
          _isLoading = false;
          AppLogger.e(
            '[CommunityNotification][Provider] watch stream failed userId=$userId',
            error: error,
          );
          _notifyListenersSafe();
        },
      );
    } catch (e) {
      if (_currentUserId != userId) return;
      _errorMessage = notificationErrorText(NotificationJob.load, e);
      _loadFailed = true;
      AppLogger.e(
        '[CommunityNotification][Provider] watch failed userId=$userId',
        error: e,
      );
    } finally {
      if (_currentUserId == userId) {
        _isLoading = false;
        _notifyListenersSafe();
      }
    }
  }

  void _stopListening() {
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _notifyListenersSafe() {
    if (_isActive && hasListeners) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _stopListening();
    _messagingService.dispose();
    super.dispose();
  }
}
