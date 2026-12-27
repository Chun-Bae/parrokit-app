import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:parrokit/core/shared/utils/firestore_write_now.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/list_query.dart';
import 'package:parrokit/features/community/notification/data/models/community_notification_model.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/domain/repositories/community_notification_repository.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';
import 'package:parrokit/data/models/user.dart';

class CommunityNotificationRepositoryImpl
    implements CommunityNotificationRepository {
  final FirebaseFirestore _firestore;

  CommunityNotificationRepositoryImpl({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _collection(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection(notificationsCollection);
  }

  DocumentReference<Map<String, dynamic>> _userDoc(String userId) {
    return _firestore.collection('users').doc(userId);
  }

  @override
  Stream<List<CommunityNotificationItem>> watchNotifications(String userId) {
    if (userId.isEmpty) {
      return const Stream<List<CommunityNotificationItem>>.empty();
    }

    return _collection(userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        // 인터넷이 끊긴 채 기기에도 남은 것이 없으면 '없다'가 아니라 모르는 것이다.
        .where((s) => s.docs.isNotEmpty || !s.metadata.isFromCache)
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => CommunityNotificationModel.fromJson(
                  id: doc.id,
                  json: doc.data(),
                ),
              )
              .toList(),
        );
  }

  @override
  Future<List<CommunityNotificationItem>> fetchNotifications(
      String userId) async {
    if (userId.isEmpty) return const [];

    try {
      final snapshot = await _collection(userId)
          .orderBy('createdAt', descending: true)
          .getList();

      return snapshot.docs
          .map(
            (doc) => CommunityNotificationModel.fromJson(
              id: doc.id,
              json: doc.data(),
            ),
          )
          .toList();
    } catch (e) {
      AppLogger.e(
        '[CommunityNotification][Repository] fetch failed userId=$userId',
        error: e,
      );
      // 전에는 빈 목록을 돌려줘서, 못 읽은 것이 '알림이 없어요'가 됐다.
      rethrow;
    }
  }

  @override
  Future<void> markAsRead({
    required String userId,
    required String notificationId,
  }) async {
    if (userId.isEmpty || notificationId.isEmpty) return;

    try {
      await _firestore.transactNow((transaction) async {
        final notificationRef = _collection(userId).doc(notificationId);
        final userRef = _userDoc(userId);
        final notificationSnap = await transaction.get(notificationRef);
        if (!notificationSnap.exists) return;

        final notificationData = notificationSnap.data() ?? const {};
        final isRead = notificationData[isReadField] as bool? ?? false;
        if (isRead) return;

        transaction.set(
            notificationRef,
            {
              isReadField: true,
              'readAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
        transaction.set(
            userRef,
            {
              unreadNotificationCountField: FieldValue.increment(-1),
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
      });
    } catch (e) {
      AppLogger.e(
        '[CommunityNotification][Repository] markAsRead failed userId=$userId notificationId=$notificationId',
        error: e,
      );
      // 원래 오류를 그대로 넘긴다. 다른 말로 바꿔 던지면 화면이 인터넷이 끊긴
      // 것인지 알 수 없다. 보일 말은 `notificationErrorText`가 정한다.
      rethrow;
    }
  }

  /// Firestore에 한 번에 보낼 수 있는 쓰기 개수 상한.
  ///
  /// 넘기면 통째로 거절된다. 알림이 쌓인 사용자가 "전체 읽음"이나 "전체 삭제"를
  /// 영영 못 하게 되므로 나눠서 보낸다. 배치(`batch`)는 인터넷이 없으면 이어질
  /// 때까지 끝나지 않아, 눌러도 아무 말이 없었다(손님 눈 목록 31 '후2').
  static const int _maxBatchWrites = 500;

  Future<void> _clearUnreadCount(String userId) =>
      _firestore.mergeNow(_userDoc(userId), {
        unreadNotificationCountField: 0,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> markAllAsRead(String userId) async {
    if (userId.isEmpty) return;

    try {
      final unreadSnapshot =
          await _collection(userId).where(isReadField, isEqualTo: false).get();

      final docs = unreadSnapshot.docs;
      if (docs.isEmpty) return;

      for (var i = 0; i < docs.length; i += _maxBatchWrites) {
        final end = (i + _maxBatchWrites).clamp(0, docs.length);
        await _firestore.transactNow((transaction) async {
          for (final doc in docs.sublist(i, end)) {
            transaction.update(doc.reference, {
              isReadField: true,
              'readAt': FieldValue.serverTimestamp(),
            });
          }
        });
      }

      // 카운터는 전부 성공한 뒤에 0으로 맞춘다. 중간에 실패하면 카운터가
      // 실제보다 많은 쪽으로 남는데, 적은 쪽으로 남는 것보다 낫다 —
      // 음수가 되면 배지가 아예 안 보인다.
      await _clearUnreadCount(userId);
    } catch (e) {
      AppLogger.e(
        '[CommunityNotification][Repository] markAllAsRead failed userId=$userId',
        error: e,
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteNotification({
    required String userId,
    required String notificationId,
  }) async {
    if (userId.isEmpty || notificationId.isEmpty) return;

    try {
      await _firestore.transactNow((transaction) async {
        final notificationRef = _collection(userId).doc(notificationId);
        final userRef = _userDoc(userId);
        final notificationSnap = await transaction.get(notificationRef);
        if (!notificationSnap.exists) return;

        final notificationData = notificationSnap.data() ?? const {};
        final isRead = notificationData[isReadField] as bool? ?? false;

        transaction.delete(notificationRef);
        if (!isRead) {
          transaction.set(
              userRef,
              {
                unreadNotificationCountField: FieldValue.increment(-1),
                'updatedAt': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true));
        }
      });
    } catch (e) {
      AppLogger.e(
        '[CommunityNotification][Repository] deleteNotification failed userId=$userId notificationId=$notificationId',
        error: e,
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteAllNotifications(String userId) async {
    if (userId.isEmpty) return;

    try {
      final snapshot = await _collection(userId).get();
      final docs = snapshot.docs;
      if (docs.isEmpty) return;

      for (var i = 0; i < docs.length; i += _maxBatchWrites) {
        final end = (i + _maxBatchWrites).clamp(0, docs.length);
        await _firestore.transactNow((transaction) async {
          for (final doc in docs.sublist(i, end)) {
            transaction.delete(doc.reference);
          }
        });
      }

      await _clearUnreadCount(userId);
    } catch (e) {
      AppLogger.e(
        '[CommunityNotification][Repository] deleteAllNotifications failed userId=$userId',
        error: e,
      );
      rethrow;
    }
  }
}
