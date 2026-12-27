// unreachable_from_main 오탐: firebaseMessagingBackgroundHandler의
// @pragma('vm:entry-point') 때문에 이 파일이 "executable library"로
// 분류되어, 실제로는 bootstrap.dart/providers.dart에서 쓰이는
// FirebaseMessagingService 멤버들이 파일 내부 기준으로만 도달 불가 판정됨.
// ignore_for_file: unreachable_from_main

import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:parrokit/core/app/config/firebase_options.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:parrokit/core/app/router/open_push_route.dart';
import 'package:shared_preferences/shared_preferences.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    AppLogger.d(
      '[CommunityNotification][FCM] background message received '
      'messageId=${message.messageId ?? "unknown"}',
    );
  } catch (e) {
    AppLogger.e('[CommunityNotification][FCM] background handler failed',
        error: e);
  }
}

/// 푸시에 담겨 오는 길(routePath)을 읽는다. 열 수 없는 값이면 null(5차 379).
///
/// 서버가 `routePath`를 보내는데 앱은 읽지 않았다. 그래서 커뮤니티 알림을
/// 눌러도 앱만 열리고 보던 화면 그대로였다. 앱 안의 길('/'로 시작하는 것)만
/// 받는다. 바깥 주소(http://…)나 이상한 값은 받지 않는다.
String? pushRoute(Map<String, dynamic>? data) {
  final raw = (data?['routePath'] as Object?)?.toString().trim() ?? '';
  if (raw.isEmpty) return null;
  if (!raw.startsWith('/')) return null;
  if (raw.startsWith('//') || raw.contains('://')) return null;
  return raw;
}

/// 푸시가 가리키는 알림. 알림 화면에서 읽은 것으로 바꾸는 데 쓴다.
String? pushNoticeId(Map<String, dynamic>? data) {
  final id = (data?['notificationId'] as Object?)?.toString().trim() ?? '';
  return id.isEmpty ? null : id;
}

class FirebaseMessagingService {
  final FirebaseMessaging _messaging;
  final FirebaseUserService _firebaseUserService;

  StreamSubscription<String>? _tokenRefreshSubscription;
  String? _currentUserId;
  String? _currentToken;

  /// 로그아웃하며 토큰을 버리는 중이면 그 일. 곧바로 다른 계정으로 들어와도 버릴
  /// 토큰을 새 계정에 적지 않게 기다린다.
  Future<void>? _releasing;

  /// 기기에 남은 앞 계정의 토큰을 버렸는지. 인터넷 없이 로그아웃해 못 버린 채
  /// 앱이 꺼져도 다음에 이어 버린다. 값이 없으면 195번을 고치기 전 판에서 올라온
  /// 기기다. 앞 계정 문서에 토큰이 남아 있을 수 있어 한 번 버린다(안드로이드 점검
  /// 198번).
  static const tokenReleasedKey = 'push.tokenReleased';

  FirebaseMessagingService({
    FirebaseMessaging? messaging,
    FirebaseUserService? firebaseUserService,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _firebaseUserService = firebaseUserService ?? FirebaseUserService();

  static void registerBackgroundHandler() {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  /// 알림을 눌렀을 때 화면을 옮기는 길. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static void Function(String route, String? notificationId) go = _open;

  static void _open(String route, String? notificationId) =>
      unawaited(openPushRoute(route, notificationId: notificationId));

  /// 눌러서 연 알림 하나를 처리한다.
  static void handleOpened(RemoteMessage? message) {
    final route = pushRoute(message?.data);
    if (route == null) return;
    AppLogger.i('[CommunityNotification][FCM] open route=$route');
    go(route, pushNoticeId(message?.data));
  }

  /// 앱을 보는 중에 온 푸시를 띄운다. 안드로이드만 부른다(아이폰은
  /// `setForegroundNotificationPresentationOptions`로 시스템이 띄운다).
  static Future<void> handleForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;
    await LocalNotificationService.showPush(
      key: message.messageId ?? '${message.sentTime ?? DateTime.now()}',
      title: notification.title,
      body: notification.body,
      route: pushRoute(message.data),
      notificationId: pushNoticeId(message.data),
    );
  }

  /// 알림을 눌러 들어오는 길을 듣는다. 앱이 알림으로 켜진 경우도 본다.
  /// 안드로이드는 앱을 보는 중에 온 것도 여기서 받아 띄운다.
  Future<void> listenForNotificationTaps() async {
    try {
      if (Platform.isAndroid) {
        FirebaseMessaging.onMessage.listen(handleForeground);
      }
      FirebaseMessaging.onMessageOpenedApp.listen(handleOpened);
      handleOpened(await _messaging.getInitialMessage());
    } catch (error) {
      AppLogger.w('[CommunityNotification][FCM] 알림 누름을 듣지 못했어요: $error');
    }
  }

  /// 휴대폰 알림을 허락받는다. 알림 화면(종)을 열 때 부른다.
  Future<void> requestPermission() async {
    try {
      await _messaging.requestPermission(alert: true, badge: true, sound: true);
    } catch (error) {
      AppLogger.w('[CommunityNotification][FCM] 알림 허락을 묻지 못했어요: $error');
    }
  }

  /// 아직 한 번도 묻지 않았으면 묻는다. 이미 허락했거나 거절했으면 그대로 둔다.
  Future<void> requestPermissionIfUndecided() async {
    try {
      final now = await _messaging.getNotificationSettings();
      if (now.authorizationStatus != AuthorizationStatus.notDetermined) return;
    } catch (error) {
      AppLogger.w('[CommunityNotification][FCM] 알림 허락을 읽지 못했어요: $error');
      return;
    }
    await requestPermission();
  }

  /// 이 기기의 푸시 토큰을 [userId] 문서에 적는다. 허락은 묻지 않는다.
  ///
  /// 전에는 여기서 허락을 묻고 거절이면 토큰을 안 적었다. 나중에 휴대폰 설정에서
  /// 알림을 켜도 앱을 새로 켜기 전까지 푸시가 안 왔다(안드로이드 점검 195번).
  /// 허락이 없으면 휴대폰이 띄우지 않을 뿐이라, 토큰은 늘 적어 둔다.
  Future<void> syncUserToken(String userId) async {
    if (userId.isEmpty) return;

    try {
      final previousUserId = _currentUserId;
      final previousToken = _currentToken;
      _currentUserId = userId;
      // 아이폰은 켠 직후 토큰이 아직 없을 수 있다. 먼저 들어 두면 나오는 대로 적는다.
      _startTokenRefreshListener();

      await _releasing;
      if (await _hasLeftoverToken()) await _releaseToken();
      if (_currentUserId != userId) return;

      if (Platform.isIOS || Platform.isMacOS) {
        await _messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      final token = await _messaging.getToken();
      if (token == null || token.isEmpty) {
        AppLogger.w(
          '[CommunityNotification][FCM] token unavailable uid=$userId',
        );
        return;
      }
      // 기다리는 사이 로그아웃했거나 계정이 바뀌었다.
      if (_currentUserId != userId) return;

      await _syncToken(
        userId: userId,
        token: token,
        previousUserId: previousUserId,
        previousToken: previousToken,
      );
    } on MissingPluginException catch (e) {
      AppLogger.w(
        '[CommunityNotification][FCM] plugin unavailable uid=$userId',
      );
      AppLogger.d(
        '[CommunityNotification][FCM] missing plugin detail=$e',
      );
      return;
    } on FirebaseException catch (e) {
      if (e.code == 'apns-token-not-set') {
        AppLogger.w(
          '[CommunityNotification][FCM] APNs token not ready uid=$userId',
        );
        AppLogger.d(
          '[CommunityNotification][FCM] apns-token-not-set detail=$e',
        );
        return;
      }
      rethrow;
    }
  }

  /// 로그아웃한 기기로 떠난 계정의 푸시가 오지 않게 토큰을 버린다.
  ///
  /// 전에는 사람 문서에서 토큰을 지우려 했는데, 이때는 이미 로그아웃한 뒤라
  /// 규칙(주인만 씀)에 늘 막혔다. 그래서 로그아웃하거나 다른 계정으로 들어와도
  /// 앞 계정의 댓글 알림이 계속 왔다(안드로이드 점검 195번). 토큰을 버리는 일은
  /// 로그인이 필요 없고, 문서에 남은 것은 서버가 다음에 보낼 때 치운다
  /// (`pruneDeadTokens`).
  Future<void> clearUserToken(String userId) {
    if (userId.isEmpty) return Future.value();
    _currentUserId = null;
    _currentToken = null;
    return _releasing = _releaseToken();
  }

  /// 로그인하지 않은 채 켰을 때, 떠난 계정의 토큰이 남아 있으면 버린다.
  Future<void> releaseLeftoverToken() async {
    if (await _hasLeftoverToken()) await (_releasing = _releaseToken());
  }

  Future<bool> _hasLeftoverToken() async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(tokenReleasedKey) ?? false);
  }

  Future<void> _releaseToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(tokenReleasedKey, false);
      await _messaging.deleteToken().timeout(const Duration(seconds: 30));
      await prefs.setBool(tokenReleasedKey, true);
    } catch (e) {
      AppLogger.w('[CommunityNotification][FCM] 토큰을 버리지 못했어요: $e');
    }
  }

  void dispose() {
    unawaited(_tokenRefreshSubscription?.cancel());
    _tokenRefreshSubscription = null;
    _currentUserId = null;
    _currentToken = null;
  }

  Future<void> _syncToken({
    required String userId,
    required String token,
    String? previousUserId,
    String? previousToken,
  }) async {
    if (previousToken != null &&
        previousToken.isNotEmpty &&
        previousToken != token &&
        previousUserId != null &&
        previousUserId.isNotEmpty) {
      await _firebaseUserService.removeFcmToken(
        uid: previousUserId,
        token: previousToken,
      );
    }

    await _firebaseUserService.addFcmToken(uid: userId, token: token);
    if (_currentUserId != userId) return;
    _currentToken = token;
    AppLogger.d(
      '[CommunityNotification][FCM] token synced uid=$userId tokenLength=${token.length}',
    );
  }

  void _startTokenRefreshListener() {
    _tokenRefreshSubscription ??= _messaging.onTokenRefresh.listen(
      (token) async {
        final userId = _currentUserId;
        if (userId == null || userId.isEmpty) return;
        if (token == _currentToken) return;

        try {
          await _syncToken(userId: userId, token: token);
        } catch (e) {
          AppLogger.e(
            '[CommunityNotification][FCM] token refresh sync failed',
            error: e,
          );
        }
      },
    );
  }
}
