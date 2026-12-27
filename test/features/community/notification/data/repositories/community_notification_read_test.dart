// 알림 목록 읽기와 실패 말(정리 잡 반복 230).
//
// `community_notification_repository_impl.dart`는 쓰기(읽음·삭제)만 묶여 있어 111줄 중 38줄이
// 안 돌았다. 목록 읽기(지켜보기·한 번 읽기), 빈 사용자 id 문턱, 저장소가 넘어질 때의 말을 묶는다.
//
// 묶는 약속:
// - 목록은 새 알림부터
// - 사용자 id가 비면 **Firestore에 닿지 않고** 빈 것으로 끝난다(쓰기도 마찬가지)
// - 한 번 읽기가 넘어지면 빈 목록, 쓰기가 넘어지면 사람 말로 던진다
//
// 실행: flutter test test/features/community/notification/data/repositories/community_notification_read_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/community/notification/data/repositories/community_notification_repository_impl.dart';

/// 무엇을 부르든 넘어지는 Firestore. 부른 수를 센다.
class _Broken extends Fake implements FirebaseFirestore {
  int touches = 0;
  Never _boom() {
    touches++;
    throw StateError('unavailable');
  }

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _boom();
  @override
  WriteBatch batch() => _boom();
  @override
  Future<T> runTransaction<T>(TransactionHandler<T> transactionHandler,
          {Duration timeout = const Duration(seconds: 30),
          int maxAttempts = 5}) =>
      _boom();
}

void main() {
  const userId = 'user_1';

  group('목록 읽기', () {
    late FakeFirebaseFirestore firestore;
    late CommunityNotificationRepositoryImpl repo;

    setUp(() async {
      firestore = FakeFirebaseFirestore();
      repo = CommunityNotificationRepositoryImpl(firestore: firestore);
      final col =
          firestore.collection('users').doc(userId).collection('notifications');
      await col.doc('old').set({
        'type': 'comment',
        'isRead': true,
        'createdAt': DateTime(2026, 1, 1),
      });
      await col.doc('new').set({
        'type': 'comment',
        'isRead': false,
        'createdAt': DateTime(2026, 1, 3),
      });
      await col.doc('mid').set({
        'type': 'comment',
        'isRead': false,
        'createdAt': DateTime(2026, 1, 2),
      });
    });

    test('한 번 읽기는 새 알림부터', () async {
      final items = await repo.fetchNotifications(userId);
      expect([for (final i in items) i.id], ['new', 'mid', 'old']);
    });

    test('지켜보기도 새 알림부터, 새로 오면 다시 알린다', () async {
      final seen = <List<String>>[];
      final sub = repo
          .watchNotifications(userId)
          .listen((items) => seen.add([for (final i in items) i.id]));
      await pumpEventQueue();
      await firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .doc('newest')
          .set({'type': 'comment', 'createdAt': DateTime(2026, 1, 4)});
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.first, ['new', 'mid', 'old']);
      expect(seen.last, ['newest', 'new', 'mid', 'old']);
    });
  });

  group('사용자 id가 비면 Firestore에 닿지 않는다', () {
    late _Broken broken;
    late CommunityNotificationRepositoryImpl repo;

    setUp(() {
      broken = _Broken();
      repo = CommunityNotificationRepositoryImpl(firestore: broken);
    });

    test('읽기·지켜보기는 빈 것', () async {
      expect(await repo.fetchNotifications(''), isEmpty);
      expect(await repo.watchNotifications('').toList(), isEmpty);
      expect(broken.touches, 0);
    });

    test('쓰기는 조용히 끝난다(알림 id가 비어도)', () async {
      await repo.markAsRead(userId: '', notificationId: 'n');
      await repo.markAsRead(userId: userId, notificationId: '');
      await repo.markAllAsRead('');
      await repo.deleteNotification(userId: '', notificationId: 'n');
      await repo.deleteNotification(userId: userId, notificationId: '');
      await repo.deleteAllNotifications('');
      expect(broken.touches, 0);
    });
  });

  group('저장소가 넘어지면', () {
    late CommunityNotificationRepositoryImpl repo;

    setUp(
        () => repo = CommunityNotificationRepositoryImpl(firestore: _Broken()));

    // 전에는 빈 목록이라, 못 읽은 것이 '알림이 없어요'가 됐다(손님 눈 목록 28 '포2').
    test('한 번 읽기는 빈 목록이 아니라 던진다', () async {
      await expectLater(repo.fetchNotifications(userId), throwsA(anything));
    });

    // 전에는 '알림을 읽음 처리하지 못했어요.' 같은 말로 바꿔 던져서, 화면이
    // 인터넷이 끊긴 것인지 알 수 없었다. 보일 말은 `notificationErrorText`가
    // 정하므로 여기서는 원래 오류를 넘긴다(손님 눈 목록 31 '후2').
    test('쓰기는 원래 오류를 그대로 던진다', () async {
      final offline = throwsA(predicate((e) => looksOffline(e!)));
      await expectLater(
          repo.markAsRead(userId: userId, notificationId: 'n'), offline);
      await expectLater(repo.markAllAsRead(userId), offline);
      await expectLater(
          repo.deleteNotification(userId: userId, notificationId: 'n'),
          offline);
      await expectLater(repo.deleteAllNotifications(userId), offline);
    });
  });
}
