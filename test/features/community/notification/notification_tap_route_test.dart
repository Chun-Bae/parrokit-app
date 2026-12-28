// 커뮤니티 알림을 누르면 읽음으로 하고 그 글로 간다(정리 잡 반복 516).
//
// 밀어서 지우기는 `notification_swipe_delete_test`가 본다. 남은 것: 누르면 먼저
// 읽음으로 적고 글이 있는 게시판(게시판·질문·투표)의 글 화면으로 간다.
// 서버 푸시와 같은 길(`communityViewPathOf`)이라 한쪽만 바뀌면 알림을 눌러
// 엉뚱한 화면이 뜬다. 읽음 적기가 실패해도 글로는 간다. 지우면 알린다.
//
// 실행: flutter test test/features/community/notification/notification_tap_route_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/domain/repositories/community_notification_repository.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_all_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_notification_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/fetch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_all_notifications_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_notification_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/watch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/notification/presentation/sections/community_notification_list_section.dart';

class _Repo extends Fake implements CommunityNotificationRepository {
  _Repo(this.items);

  List<CommunityNotificationItem> items;
  bool markFails = false;

  /// 서버가 읽음 처리에 답하지 않는다.
  bool markHangs = false;
  final marked = <String>[];
  final _stream = StreamController<List<CommunityNotificationItem>>.broadcast();

  @override
  Future<List<CommunityNotificationItem>> fetchNotifications(String userId) =>
      Future.value(items);

  @override
  Stream<List<CommunityNotificationItem>> watchNotifications(String userId) =>
      _stream.stream;

  @override
  Future<void> markAsRead({
    required String userId,
    required String notificationId,
  }) async {
    if (markFails) throw Exception('network');
    if (markHangs) return Completer<void>().future;
    marked.add(notificationId);
  }

  @override
  Future<void> deleteNotification({
    required String userId,
    required String notificationId,
  }) async {
    items = items.where((e) => e.id != notificationId).toList();
    _stream.add(items);
  }
}

class _Messaging extends Fake implements FirebaseMessagingService {
  @override
  Future<void> syncUserToken(String userId) async {}
  @override
  Future<void> clearUserToken(String userId) async {}
  @override
  Future<void> requestPermission() async {}
  @override
  void dispose() {}
}

CommunityNotificationItem _item(String id, String boardType) =>
    CommunityNotificationItem(
      id: id,
      recipientUserId: 'u1',
      notificationType: 'comment',
      boardType: boardType,
      postId: 'post-$id',
      actorId: 'x',
      title: '알림 $id',
      body: '내용 $id',
      isRead: false,
      createdAt: DateTime(2026, 11, 17),
    );

void main() {
  late _Repo repo;
  late CommunityNotificationProvider vm;
  late List<String> pushed;

  Future<void> open(WidgetTester tester, List<CommunityNotificationItem> items,
      {bool markFails = false}) async {
    repo = _Repo(items)..markFails = markFails;
    vm = CommunityNotificationProvider(
      watchNotificationsUseCase: WatchNotificationsUseCase(repo),
      fetchNotificationsUseCase: FetchNotificationsUseCase(repo),
      markNotificationReadUseCase: MarkNotificationReadUseCase(repo),
      markAllNotificationsReadUseCase: MarkAllNotificationsReadUseCase(repo),
      deleteNotificationUseCase: DeleteNotificationUseCase(repo),
      deleteAllNotificationsUseCase: DeleteAllNotificationsUseCase(repo),
      messagingService: _Messaging(),
    );
    addTearDown(vm.dispose);
    vm.syncUser('u1');
    await vm.activate();
    pushed = [];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
            body: AnimatedBuilder(
              animation: vm,
              builder: (_, __) =>
                  CommunityNotificationListSection(provider: vm),
            ),
          ),
        ),
      ],
      // 글 화면은 이 테스트 밖이다. 어디로 가려 했는지만 적는다.
      errorBuilder: (_, state) {
        pushed.add(state.uri.toString());
        return const Scaffold(body: Text('글 화면'));
      },
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey, routerConfig: router));
    await tester.pumpAndSettle();
  }

  for (final boardType in ['board', 'question', 'vote']) {
    testWidgets('$boardType 알림을 누르면 읽음으로 하고 그 글 화면으로 간다', (tester) async {
      await open(tester, [_item('n1', boardType)]);
      await tester.tap(find.text('알림 n1'));
      await tester.pumpAndSettle();
      expect(repo.marked, ['n1']);
      expect(pushed.last, AppRoutes.communityViewPathOf(boardType, 'post-n1'));
      expect(find.text('글 화면'), findsOneWidget);
    });
  }

  testWidgets('읽음 적기가 실패해도 글로는 간다', (tester) async {
    await open(tester, [_item('n1', 'board')], markFails: true);
    await tester.tap(find.text('알림 n1'));
    await tester.pumpAndSettle();
    expect(repo.marked, isEmpty);
    expect(pushed.last, AppRoutes.communityViewPathOf('board', 'post-n1'));
  });

  // 전에는 답을 기다렸다가 열어서, 그동안 또 누르면 글이 두 겹 열렸다
  // (손님 눈 목록 24 '버2', 12-25).
  testWidgets('읽음 적기에 답이 없어도 글은 바로 열린다', (tester) async {
    await open(tester, [_item('n1', 'board')]);
    repo.markHangs = true;
    await tester.tap(find.text('알림 n1'));
    await tester.pumpAndSettle();
    expect(find.text('글 화면'), findsOneWidget);
  });

  testWidgets('여럿이면 누른 알림의 글로 간다', (tester) async {
    await open(tester, [_item('n1', 'board'), _item('n2', 'question')]);
    await tester.tap(find.text('알림 n2'));
    await tester.pumpAndSettle();
    expect(repo.marked, ['n2']);
    expect(pushed.last, AppRoutes.communityViewPathOf('question', 'post-n2'));
  });

  testWidgets('밀어서 지우면 글로 가지 않고 줄만 사라진다', (tester) async {
    await open(tester, [_item('n1', 'board')]);
    await tester.drag(find.text('알림 n1'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('알림 n1'), findsNothing);
    expect(pushed, isEmpty);
  });
}
