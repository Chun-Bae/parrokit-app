// 알림 화면 상태: 로그인·켜고 끄기·새로고침·읽음·지우기와 실패 말(정리 잡 반복 236).
//
// `community_notification_provider.dart`는 131줄 중 31줄이 안 돌았다. 계정이 바뀌는 사이의
// 경합은 `community_notification_provider_test.dart`가 묶었다.
//
// 묶는 약속:
// - 같은 계정이면 아무것도 안 함 / 로그아웃하면 **앞 계정의 기기 토큰을 지우고** 알림을 비움 /
//   로그인하면 토큰을 맞추되, 화면이 켜지기 전에는 불러오지 않음
// - 켜기는 한 번만 불러오고, 끄면 실시간 구독을 끊어 늦게 온 목록을 버림
// - 새로고침·처음 불러오기·실시간 받기가 실패하면 '불러오지 못했어요'
// - 읽음·전체 읽음·지우기·전체 지우기: 성공하면 true와 **앞서 남은 빨간 안내를 치움**,
//   실패하면 false와 그 일의 말, 빈 id면 부르지 않고 false
//
// 실행: flutter test test/features/community/notification/notification_provider_actions_test.dart
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/domain/repositories/community_notification_repository.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_all_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/delete_notification_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/fetch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_all_notifications_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/mark_notification_read_usecase.dart';
import 'package:parrokit/features/community/notification/domain/usecases/watch_notifications_usecase.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';

const _loadFail = '알림을 불러오지 못했어요. 잠시 뒤 다시 해 주세요.';
const _readFail = '읽음으로 바꾸지 못했어요. 잠시 뒤 다시 해 주세요.';
const _deleteFail = '알림을 지우지 못했어요. 잠시 뒤 다시 해 주세요.';

class _Repo extends Fake implements CommunityNotificationRepository {
  List<CommunityNotificationItem> list = [];
  Object? failFetch;
  Object? failWrite;
  final calls = <String>[];
  final stream = StreamController<List<CommunityNotificationItem>>.broadcast();

  Future<void> _write(String call) async {
    calls.add(call);
    if (failWrite != null) throw failWrite!;
  }

  @override
  Future<List<CommunityNotificationItem>> fetchNotifications(
      String userId) async {
    calls.add('fetch $userId');
    if (failFetch != null) throw failFetch!;
    return list;
  }

  @override
  Stream<List<CommunityNotificationItem>> watchNotifications(String userId) =>
      stream.stream;

  @override
  Future<void> markAsRead(
          {required String userId, required String notificationId}) =>
      _write('read $userId $notificationId');

  @override
  Future<void> markAllAsRead(String userId) => _write('readAll $userId');

  @override
  Future<void> deleteNotification(
          {required String userId, required String notificationId}) =>
      _write('delete $userId $notificationId');

  @override
  Future<void> deleteAllNotifications(String userId) =>
      _write('deleteAll $userId');
}

class _Messaging extends Fake implements FirebaseMessagingService {
  final calls = <String>[];
  @override
  Future<void> syncUserToken(String userId) async {
    calls.add('sync $userId');
    if (syncError != null) throw syncError!;
  }

  Object? syncError;
  @override
  Future<void> clearUserToken(String userId) async =>
      calls.add('clear $userId');
  @override
  Future<void> requestPermission() async => calls.add('ask');
  @override
  void dispose() => calls.add('dispose');
}

CommunityNotificationItem _item(String id, {bool read = false}) =>
    CommunityNotificationItem(
      id: id,
      recipientUserId: 'a',
      notificationType: 'comment',
      boardType: 'board',
      postId: 'p',
      actorId: 'x',
      title: 't',
      body: 'b',
      isRead: read,
      createdAt: DateTime(2026, 12, 2),
    );

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late _Repo repo;
  late _Messaging messaging;
  late CommunityNotificationProvider p;

  setUp(() {
    repo = _Repo();
    messaging = _Messaging();
    p = CommunityNotificationProvider(
      watchNotificationsUseCase: WatchNotificationsUseCase(repo),
      fetchNotificationsUseCase: FetchNotificationsUseCase(repo),
      markNotificationReadUseCase: MarkNotificationReadUseCase(repo),
      markAllNotificationsReadUseCase: MarkAllNotificationsReadUseCase(repo),
      deleteNotificationUseCase: DeleteNotificationUseCase(repo),
      deleteAllNotificationsUseCase: DeleteAllNotificationsUseCase(repo),
      messagingService: messaging,
    );
  });

  group('로그인·로그아웃', () {
    test('로그인하면 토큰을 맞추되 켜기 전에는 불러오지 않고, 같은 계정이면 그대로', () async {
      p.syncUser('a');
      p.syncUser('a');
      await _settle();
      expect(messaging.calls, ['sync a']);
      expect(repo.calls, isEmpty);
    });

    test('로그아웃하면 앞 계정의 토큰을 지우고 알림을 비운다', () async {
      repo.list = [_item('n1')];
      p.syncUser('a');
      await p.activate();
      expect(p.hasNotifications, isTrue);
      p.syncUser(null);
      await _settle();
      expect(messaging.calls, ['sync a', 'ask', 'clear a', 'dispose']);
      expect(p.hasNotifications, isFalse);
      expect(p.isLoading, isFalse);
    });

    test('처음부터 로그아웃이면 지울 토큰이 없다', () async {
      p.syncUser('');
      await _settle();
      expect(messaging.calls, ['dispose']);
    });
  });

  // 앱을 켤 때마다 도는 일이라 던지면 Crashlytics에 앱이 넘어진 것으로 쌓인다.
  test('토큰을 못 맞춰도 던지지 않고, 허락은 알림 화면을 열 때만 묻는다', () async {
    messaging.syncError = Exception('SERVICE_NOT_AVAILABLE');
    p.syncUser('a');
    await _settle();
    expect(messaging.calls, ['sync a']);
    await p.activate();
    expect(messaging.calls, ['sync a', 'ask']);
  });

  group('켜기·끄기', () {
    test('로그인 전에는 켜지 않고, 두 번 켜도 한 번만 불러온다', () async {
      await p.activate();
      expect(repo.calls, isEmpty);
      p.syncUser('a');
      await p.activate();
      await p.activate();
      expect(repo.calls, ['fetch a']);
    });

    test('끄면 실시간 구독을 끊어 늦게 온 목록을 버린다', () async {
      repo.list = [_item('n1')];
      p.syncUser('a');
      await p.activate();
      await p.deactivate();
      expect(repo.stream.hasListener, isFalse);
      repo.stream.add([_item('late')]);
      await _settle();
      expect(p.notifications.map((n) => n.id), ['n1']);
      expect(p.isLoading, isFalse);
    });

    test('켜진 채 계정을 바꾸면 새 계정을 바로 불러온다', () async {
      p.syncUser('a');
      await p.activate();
      p.syncUser('b');
      await _settle();
      expect(repo.calls, ['fetch a', 'fetch b']);
    });
  });

  group('불러오기 실패', () {
    test('처음 불러오기가 실패하면 안내를 남기고 로딩을 끈다', () async {
      repo.failFetch = Exception('boom');
      p.syncUser('a');
      await p.activate();
      expect(p.errorMessage, _loadFail);
      expect(p.isLoading, isFalse);
    });

    // 전에는 처음 읽기가 실패하면 실시간 받기도 안 붙어, 인터넷이 돌아와도
    // 나갔다 와야 보였다(손님 눈 목록 28 '포2').
    test('처음 불러오기가 실패해도 실시간으로 들어오면 목록이 찬다', () async {
      repo.failFetch = Exception('unavailable');
      p.syncUser('a');
      await p.activate();
      expect(p.loadFailed, isTrue);
      expect(p.failedOffline, isTrue);

      repo.stream.add([_item('n1')]);
      await _settle();
      expect(p.notifications, hasLength(1));
      expect(p.loadFailed, isFalse);
      expect(p.errorMessage, isNull);
    });

    test('보던 목록이 있으면 새로고침이 실패해도 못 불러온 화면이 아니다', () async {
      repo.list = [_item('n1')];
      p.syncUser('a');
      await p.activate();
      repo.failFetch = Exception('unavailable');
      await p.refresh();
      expect(p.loadFailed, isFalse);
      expect(p.errorMessage, isNotNull);
    });

    test('실시간 받기가 실패해도 안내를 남긴다', () async {
      p.syncUser('a');
      await p.activate();
      repo.stream.addError(Exception('perm'));
      await _settle();
      expect(p.errorMessage, _loadFail);
      expect(p.isLoading, isFalse);
    });

    test('새로고침: 성공하면 목록을 바꾸고 안내를 지우고, 실패하면 안내', () async {
      p.syncUser('a');
      await p.activate();
      repo.failFetch = Exception('boom');
      await p.refresh();
      expect(p.errorMessage, _loadFail);
      repo.failFetch = null;
      repo.list = [_item('n1'), _item('n2', read: true)];
      await p.refresh();
      expect(p.errorMessage, isNull);
      expect(p.unreadCount, 1);
      expect(p.isLoading, isFalse);
    });

    test('로그인 전 새로고침은 부르지 않는다', () async {
      await p.refresh();
      expect(repo.calls, isEmpty);
    });
  });

  group('읽음·지우기', () {
    setUp(() async {
      p.syncUser('a');
      await p.activate();
      repo.calls.clear();
    });

    test('성공하면 true, 앞서 남은 안내를 치운다', () async {
      repo.failWrite = Exception('boom');
      await p.markAsRead('n1');
      expect(p.errorMessage, _readFail);
      repo.failWrite = null;
      expect(await p.markAsRead('n1'), isTrue);
      expect(p.errorMessage, isNull);
      expect(await p.markAllAsRead(), isTrue);
      expect(await p.deleteNotification('n1'), isTrue);
      expect(await p.deleteAllNotifications(), isTrue);
      expect(repo.calls, [
        'read a n1',
        'read a n1',
        'readAll a',
        'delete a n1',
        'deleteAll a',
      ]);
    });

    test('실패하면 false와 그 일의 말', () async {
      repo.failWrite = Exception('boom');
      expect(await p.markAllAsRead(), isFalse);
      expect(p.errorMessage, _readFail);
      expect(await p.deleteNotification('n1'), isFalse);
      expect(p.errorMessage, _deleteFail);
      expect(await p.deleteAllNotifications(), isFalse);
      expect(p.errorMessage, _deleteFail);
    });

    test('빈 알림 id나 로그아웃이면 부르지 않고 false', () async {
      expect(await p.markAsRead(''), isFalse);
      expect(await p.deleteNotification(''), isFalse);
      p.syncUser(null);
      expect(await p.markAllAsRead(), isFalse);
      expect(await p.deleteAllNotifications(), isFalse);
      expect(repo.calls, isEmpty);
    });
  });

  test('닫으면 구독을 끊고 메시지 서비스를 정리한다', () async {
    p.syncUser('a');
    await p.activate();
    p.dispose();
    expect(repo.stream.hasListener, isFalse);
    expect(messaging.calls.last, 'dispose');
  });
}
