import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

/// 커뮤니티 푸시가 가리키는 글을 보던 화면 위에 연다. 시스템이 띄운 알림(FCM)과 앱이
/// 스스로 띄운 알림이 함께 쓴다.
///
/// [notificationId]가 있으면 알림 화면에서도 읽은 것으로 바꾼다. 전에는 알림을 눌러
/// 글을 다 읽고 나와도 종에 빨간 숫자가 그대로였다(손님 눈 목록 28 '호2').
Future<void> openPushRoute(String route, {String? notificationId}) async {
  final context = await _navigatorContext();
  if (context == null || !context.mounted) return;
  if (notificationId != null && notificationId.isNotEmpty) {
    unawaited(context
        .read<CommunityNotificationProvider?>()
        ?.markAsRead(notificationId, quiet: true));
  }
  openCommunityPost(context, route);
}

/// [route]의 글을 연다. 이미 그 글을 보고 있으면 한 겹 더 열지 않고 그 자리에서 새로
/// 받는다. 두 겹이면 뒤로를 눌러도 같은 글이 또 나온다.
void openCommunityPost(BuildContext context, String route) {
  final provider = context.read<CommunityProvider?>();
  final postId = communityPostIdOf(route);
  final here =
      GoRouter.of(context).routerDelegate.currentConfiguration.lastOrNull;
  final alreadyOpen = here?.matchedLocation == route;
  if (!alreadyOpen) unawaited(context.push(route));
  if (provider == null || postId == null) return;

  final userId = context.read<UserProvider?>()?.currentUser?.id;
  if (!alreadyOpen) {
    unawaited(provider.refreshPostIfLoaded(postId));
  } else if (provider.posts.any((post) => post.id == postId)) {
    unawaited(provider.refreshPostIfLoaded(postId));
    unawaited(
        provider.fetchComments(postId, currentUserId: userId, quiet: true));
  } else {
    unawaited(provider.retryPost(postId, userId: userId));
  }
}

/// '/community/board/abc'에서 'abc'. 글을 가리키는 길이 아니면 null.
String? communityPostIdOf(String route) {
  final parts = Uri.tryParse(route)?.pathSegments ?? const [];
  if (parts.length != 3 || !route.startsWith('${AppRoutes.communityPath}/')) {
    return null;
  }
  return parts.last.isEmpty ? null : parts.last;
}

/// 앱을 켜는 중이면 화면이 올라올 때까지 기다린다. 안 기다리면 알림을 눌렀는데 홈만
/// 열린다.
Future<BuildContext?> _navigatorContext() async {
  for (var i = 0; i < 100; i++) {
    final context = rootNavigatorKey.currentContext;
    if (context != null) return context;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return null;
}
