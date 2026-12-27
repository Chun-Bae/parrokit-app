// 사람이 누르고 기다리는 저장은 인터넷이 없으면 **실패로 끝나야** 한다.
//
// Firestore의 set·update는 인터넷이 없으면 이어질 때까지 끝나지 않는다. 프로필
// 사진의 '완료'는 영영 돌았고, 공감·차단은 30초 뒤에야 되돌아왔다(손님 눈 목록
// 31 '후2', 12-26).
//
// 실행: flutter test test/core/infrastructure/firestore_write_now_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';
import 'package:parrokit/features/community/notification/data/repositories/community_notification_repository_impl.dart';
import 'package:parrokit/features/community/notification/data/settings/notification_prefs.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

/// 답이 오지 않는 서버.
class _Silent extends FakeFirebaseFirestore {
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) =>
      Completer<T>().future;
}

void main() {
  final silent = _Silent();
  final users = FirebaseUserService(firestore: silent);
  final community = CommunityRepository(firestore: silent);
  final notifications = CommunityNotificationRepositoryImpl(firestore: silent);
  final shared = FirestoreSharedSentenceRepository(firestore: silent);

  final jobs = <String, Future<void> Function()>{
    '프로필 사진': () => users.updateUserPhoto(uid: 'me', photoUrl: 'https://p'),
    '닉네임': () => users.updateUserDisplayName(uid: 'me', newNickname: '앵무'),
    '차단': () => users.blockUser(uid: 'me', blockedUserId: 'bob'),
    '차단 풀기': () => users.unblockUser(uid: 'me', blockedUserId: 'bob'),
    '공감': () => community.toggleLike('p1', 'me', true),
    '스크랩': () => community.toggleScrap('p1', 'me', true),
    '댓글 좋아요': () => community.toggleCommentLike('p1', 'c1', 'me', true),
    '투표': () => community.votePost('p1', 'me', 0),
    '공유 문장 좋아요': () =>
        shared.setLiked(sharedId: 's1', viewerId: 'me', liked: true),
    '공유 취소': () => shared.unpublish(sentenceId: 's1'),
    '알림 읽음': () => notifications.markAsRead(userId: 'me', notificationId: 'n1'),
    '알림 지우기': () =>
        notifications.deleteNotification(userId: 'me', notificationId: 'n1'),
    '알림 모두 읽음': () => notifications.markAllAsRead('me'),
    '알림 모두 지우기': () => notifications.deleteAllNotifications('me'),
    '알림 설정': () => NotificationPrefsRepository(firestore: silent)
        .save('me', const NotificationPrefs(voteEnd: false)),
  };

  setUpAll(() => silent
      .collection('users')
      .doc('me')
      .collection(notificationsCollection)
      .doc('n1')
      .set({'isRead': false, 'createdAt': Timestamp.now()}));

  for (final MapEntry(key: name, value: job) in jobs.entries) {
    test('$name: 인터넷이 없으면 기다리다 실패로 끝난다', () {
      fakeAsync((async) {
        Object? error;
        unawaited(() async {
          try {
            await job();
          } catch (e) {
            error = e;
          }
        }());
        async.elapse(shortCallTimeout + const Duration(seconds: 1));
        expect(error, isNotNull, reason: '끝나지 않는다');
        expect(looksOffline(error!), isTrue,
            reason: '인터넷을 확인하라는 말로 바뀌어야 한다: $error');
      });
    });
  }

  test('이어져 있으면 사진이 그대로 저장된다', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('me').set({'photoUrl': 'old'});
    await FirebaseUserService(firestore: db)
        .updateUserPhoto(uid: 'me', photoUrl: 'new');
    final data = (await db.collection('users').doc('me').get()).data()!;
    expect(data['photoUrl'], 'new');
  });
}
