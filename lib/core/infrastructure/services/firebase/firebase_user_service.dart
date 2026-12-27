import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/legal_links.dart';
import 'package:parrokit/core/shared/utils/firestore_write_now.dart';
import 'package:parrokit/core/shared/utils/request_id.dart';
import 'package:parrokit/core/shared/utils/remote_call_timeout.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
// lib/services/firebase_user_service.dart

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/infrastructure/services/firebase/migrations/coins_to_parrots_migration.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';

class FirebaseUserService {
  final FirebaseFirestore _firestore;
  final FirebaseFunctions? _functions;
  final CoinsToParrotsMigration _coinsToParrotsMigration;

  FirebaseUserService({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _functions = functions,
        _coinsToParrotsMigration = CoinsToParrotsMigration();

  /// 테스트에서 Firestore만 넣어 만들 때 Functions를 미리 잡지 않도록 늦게 연다.
  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  /// 처음 들어온 사람의 문서를 만든다. **이미 있으면 아무것도 쓰지 않는다.**
  ///
  /// 전에는 merge set으로 늘 썼다. 그런데 이 값들은 merge로도 덮어쓰는
  /// 값이다 - 있는 문서에 닿으면 `parrots`가 0이 되고, `blockedUserIds`와
  /// `fcmTokens`가 빈 배열이 되고, 안 읽은 알림 수가 0으로 돌아간다.
  /// 부르는 쪽은 모두 '문서를 못 읽었으면'에서 부르는데, 그 읽기는
  /// `catch (_)`로 묶여 있어서 **잠깐 네트워크가 끊긴 것도 문서가 없는
  /// 것으로 보였다.** 그 길로 들어오면 가진 패롯과 차단 목록이 날아갔다.
  ///
  /// 서버 전용 칸(parrots 등)은 2026-11-25에 firestore.rules로 막혔으므로
  /// 지금은 저 길이 permission-denied로 끝난다. 날아가지는 않지만 로그인이
  /// 깨진다. 만들 때만 쓰면 둘 다 안 생긴다.
  Future<void> initUserDocument({
    required String uid,
    required String email,
    String? photoUrl,
  }) async {
    final docRef = _firestore.collection('users').doc(uid);

    final snapshot = await docRef.get();
    if (snapshot.exists) return;

    await docRef.set({
      'email': email,
      if (photoUrl != null) 'photoUrl': photoUrl,
      'createdAt': FieldValue.serverTimestamp(),
      // 가입할 때 로그인·가입 화면의 동의 안내(LegalConsentNotice)를 지나왔다.
      // 언제, 어느 판에 동의했는지 남긴다(2026-12-15, 출시 점검 A1).
      'termsAgreedAt': FieldValue.serverTimestamp(),
      'termsVersion': appTermsVersion,
      'parrots': 0,
      unreadNotificationCountField: 0,
      'blockedUserIds': <String>[],
      'fcmTokens': <String>[],
      'isPremium': false,
      'lastPurchaseAt': null,
    });
  }

  Future<Map<String, dynamic>?> getUserMeta(String uid) async {
    final snap = await _firestore.collection('users').doc(uid).get();
    return snap.data();
  }

  /// 서버에 있는 패롯에 [delta]를 더하고, 반영된 뒤의 패롯·크래커를 돌려준다.
  ///
  /// 전에는 updateUserEconomy가 앱에 캐시된 패롯·크래커 값을 서버에 그대로
  /// 덮어썼다. 크래커는 다른 경로로도 바뀐다. 질문을 올리면 서버 트랜잭션이
  /// 깎고, 남이 내 답변을 채택하면 서버에서 올라간다. 그 변화가 캐시에 반영되기
  /// 전에 광고 보상이나 결제로 패롯이 바뀌면, 옛 크래커 값이 서버를 덮어써서
  /// 받은 보상이 사라지거나 쓴 크래커가 되살아났다. 이제 패롯만 서버 값 기준으로
  /// 바꾸고 크래커는 건드리지 않는다.
  Future<({int parrots, int crackers})> addParrots({
    required String uid,
    required int delta,
  }) async {
    final ref = _firestore.collection('users').doc(uid);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data() ?? const <String, dynamic>{};
      final parrots = ((data['parrots'] as num?)?.toInt() ?? 0) + delta;
      final crackers = (data['crackers'] as num?)?.toInt() ?? 0;
      transaction.update(ref, {
        'parrots': parrots,
        'coins': FieldValue.delete(),
        'lastPurchaseAt': FieldValue.serverTimestamp(),
      });
      return (parrots: parrots, crackers: crackers);
    });
  }

  /// 크래커를 [delta]만큼 더한다(연습 보상). 패롯은 건드리지 않는다.
  ///
  /// 지금은 앱이 자기 문서의 크래커를 쓸 수 있어서 여기서 더한다. 고쳐 쓸 수
  /// 있다는 뜻이므로, 제대로 막으려면 서버 함수로 옮겨야 한다(5차 505).
  Future<({int parrots, int crackers})> addCrackers({
    required String uid,
    required int delta,
  }) async {
    final ref = _firestore.collection('users').doc(uid);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data() ?? const <String, dynamic>{};
      final parrots = (data['parrots'] as num?)?.toInt() ?? 0;
      final crackers = ((data['crackers'] as num?)?.toInt() ?? 0) + delta;
      transaction.update(ref, {'crackers': crackers});
      return (parrots: parrots, crackers: crackers);
    });
  }

  /// 패롯과 크래커를 바꾼다. 환율과 잔액 확인은 서버(exchangeCurrency 함수)가
  /// 한다. 전에는 앱이 빼는 양과 넣는 양을 정해 직접 썼다.
  /// [amount]는 빼는 쪽의 수량이다.
  ///
  /// [requestId]는 **부르는 쪽이 만들어 넘긴다**(6차 반복 44). 여기서
  /// 만들면 다시 누를 때마다 값이 달라져 서버 장부 키(`exchange_{requestId}`)가
  /// 매번 새것이 되고, 멱등 장치가 아무 일도 안 한다. 호출이 시간 초과로
  /// 끊겼는데 서버에서는 이미 바뀐 경우, 다시 누르면 두 번 환전된다.
  Future<({int parrots, int crackers})> exchangeCurrency({
    required int amount,
    required bool isParrotsToCrackers,
    required String requestId,
  }) async {
    try {
      final result = await _callables.httpsCallable('exchangeCurrency').call({
        'direction':
            isParrotsToCrackers ? 'parrotsToCrackers' : 'crackersToParrots',
        'amount': amount,
        requestIdField: requestId,
      }).timeout(shortCallTimeout);
      final data = Map<String, dynamic>.from(result.data as Map);
      return (
        parrots: (data['parrots'] as num).toInt(),
        crackers: (data['crackers'] as num).toInt(),
      );
    } on FirebaseFunctionsException catch (e) {
      // 서버 문구("보유하신 패롯이 부족합니다." 등)를 화면에 그대로 보여준다.
      throw Exception(e.message ?? exchangeFailedMessage);
    }
  }

  Future<void> updateUserPhoto({
    required String uid,
    required String? photoUrl,
  }) async {
    final userRef = _firestore.collection('users').doc(uid);
    await _firestore.transactNow((transaction) async {
      transaction.update(userRef, {
        'photoUrl': photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> updateUserDisplayName({
    required String uid,
    required String? newNickname,
    String? oldNickname,
  }) async {
    // 닉네임 관리를 위해 기존 메서드 업그레이드
    if (newNickname == null || newNickname.isEmpty) return;

    final userRef = _firestore.collection('users').doc(uid);
    final newNickRef = _firestore.collection('nicknames').doc(newNickname);
    // 옛 이름의 선점 문서. '/'가 든 이름은 문서로 둘 수 없어 선점된 적도 없다.
    final oldNickRef =
        oldNickname != newNickname && canReserveNickname(oldNickname)
            ? _firestore.collection('nicknames').doc(oldNickname)
            : null;

    // 트랜잭션으로 묶는다. 전에는 WriteBatch였는데, 배치는 읽지 않고 쓰기만
    // 하므로 "이미 남이 쓰는 닉네임인지"를 볼 수 없었다. 화면이 미리
    // isNicknameAvailable로 확인하긴 하지만, 그 사이에 다른 사람이 같은
    // 닉네임을 선점하면 batch.set이 그대로 덮어썼다. nicknames 컬렉션은
    // 중복을 막으려고 두는 것인데 그 목적이 무너진다.
    await _firestore.transactNow((transaction) async {
      final existing = await transaction.get(newNickRef);
      if (existing.exists) {
        final ownerUid = existing.data()?['uid'] as String?;
        // 내 닉네임을 그대로 다시 저장하는 건 통과시킨다.
        if (ownerUid != null && ownerUid != uid) {
          throw Exception('이미 사용 중인 닉네임이에요.');
        }
      }

      // 옛 이름이 **내가 선점한 것일 때만** 푼다(손님 눈 목록 31 '느2'). 구글·
      // 카카오·네이버·애플이 준 이름으로 들어온 사람은 그 이름을 선점한 적이
      // 없다. 전에는 확인 없이 지웠는데, 규칙은 없는 문서나 남의 문서를 지우는
      // 것을 거절하므로 저장이 통째로 막혀 **이름을 영영 못 바꿨다.**
      final old = oldNickRef == null ? null : await transaction.get(oldNickRef);
      final ownsOldNickname = old?.data()?['uid'] == uid;

      // 1. 유저 문서 업데이트 (lastNicknameChangedAt 기록)
      transaction.update(userRef, {
        displayNameField: newNickname,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastNicknameChangedAt': FieldValue.serverTimestamp(),
      });

      // 2. 새 닉네임 선점 (nicknames 컬렉션)
      transaction.set(newNickRef, {
        'uid': uid,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. 기존 닉네임 해제 (nicknames 컬렉션)
      if (oldNickRef != null && ownsOldNickname) {
        transaction.delete(oldNickRef);
      }
    });
  }

  Future<void> blockUser({
    required String uid,
    required String blockedUserId,
  }) async {
    final userRef = _firestore.collection('users').doc(uid);

    await _firestore.transactNow((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) {
        throw Exception('유저 정보를 찾을 수 없습니다.');
      }

      transaction.update(userRef, {
        'blockedUserIds': FieldValue.arrayUnion([blockedUserId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> addFcmToken({
    required String uid,
    required String token,
  }) async {
    if (token.isEmpty) return;

    await _firestore.collection('users').doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> removeFcmToken({
    required String uid,
    required String token,
  }) async {
    if (token.isEmpty) return;

    await _firestore.collection('users').doc(uid).set({
      'fcmTokens': FieldValue.arrayRemove([token]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<int> syncUnreadNotificationCount({required String uid}) async {
    final unreadSnapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection(notificationsCollection)
        .where(isReadField, isEqualTo: false)
        .get();

    final unreadCount = unreadSnapshot.docs.length;

    await _firestore.collection('users').doc(uid).set({
      unreadNotificationCountField: unreadCount,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return unreadCount;
  }

  Future<void> unblockUser({
    required String uid,
    required String blockedUserId,
  }) async {
    final userRef = _firestore.collection('users').doc(uid);

    await _firestore.transactNow((transaction) async {
      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) {
        throw Exception('유저 정보를 찾을 수 없습니다.');
      }

      transaction.update(userRef, {
        'blockedUserIds': FieldValue.arrayRemove([blockedUserId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// 닉네임 중복 확인 (이미 해당 문서가 있으면 누군가 사용 중)
  Future<bool> isNicknameAvailable(String nickname) async {
    if (nickname.isEmpty) return false;
    final doc = await _firestore.collection('nicknames').doc(nickname).get();
    return !doc.exists;
  }

  Future<AppUser?> loadUserDocument({required String uid}) async {
    final snap = await _firestore.collection('users').doc(uid).get().timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TimeoutException('loadUserDocument timeout'));
    if (!snap.exists) {
      return null;
    }

    final data = snap.data()!;
    return _coinsToParrotsMigration.buildAppUser(uid: uid, data: data);
  }

  /// 남의 공개 프로필(이름·사진). 없으면 null(2026-12-15).
  ///
  /// 남의 `users/{uid}`는 이제 못 읽는다(email·fcmTokens가 있다). 글쓴이
  /// 이름·사진, 차단 목록처럼 **남을 보여 주는 자리는 모두 이것을 쓴다.**
  /// [loadUserDocument]는 내 문서 전용이다.
  ///
  /// 없으면 계정이 지워진 사람이다 — 서버가 사람 문서를 지울 때 프로필도
  /// 같이 지운다.
  Future<AppUser?> loadPublicProfile({required String uid}) async {
    final snap = await _firestore
        .collection(publicProfilesCollection)
        .doc(uid)
        .get()
        .timeout(const Duration(seconds: 5),
            onTimeout: () =>
                throw TimeoutException('loadPublicProfile timeout'));
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return publicProfileUser(uid, data);
  }

  /// 닉네임으로 공개 프로필을 찾는다. 차단 목록 화면에서 닉네임을 적어
  /// 막을 때 쓴다. 전에는 `users`를 닉네임으로 조회했다.
  Future<AppUser?> loadPublicProfileByDisplayName(String displayName) async {
    if (displayName.isEmpty) return null;
    final snapshot = await _firestore
        .collection(publicProfilesCollection)
        .where(displayNameField, isEqualTo: displayName)
        .limit(1)
        .get();
    if (snapshot.docs.isEmpty) return null;
    final doc = snapshot.docs.first;
    return publicProfileUser(doc.id, doc.data());
  }

  Future<void> deleteUserDocument({required String uid}) async {
    await _firestore.collection('users').doc(uid).delete();
  }

  /// 탈퇴를 서버에 맡긴다(5차).
  ///
  /// 서버가 닉네임 → 문서와 하위 컬렉션 → Auth 계정 순으로 지운다. 계정이
  /// 맨 마지막이라 중간에 끊겨도 계정은 살아 있고, 다시 부르면 이미 지워진
  /// 것은 건너뛰고 이어서 끝낸다. 그래서 실패하면 **그냥 다시 부르면 된다.**
  ///
  /// 기다림은 generateCallTimeout(60초)을 쓴다. 하위 문서가 많으면
  /// shortCallTimeout(15초)으로는 멀쩡한 삭제가 접힌다.
  Future<void> deleteAccount() async {
    await _callables
        .httpsCallable('deleteAccount')
        .call(<String, dynamic>{}).timeout(generateCallTimeout);
  }

  /// 닉네임 선점을 푼다. 내가 쓰던 것일 때만 지운다.
  ///
  /// 탈퇴할 때 이걸 안 하면 nicknames 문서가 영영 남는다. isNicknameAvailable은
  /// 그 문서가 있는지만 보므로, **탈퇴한 계정의 닉네임은 아무도 다시 쓸 수 없다.**
  /// 본인이 다시 가입해도 못 쓴다.
  Future<void> releaseNickname({
    required String uid,
    required String? nickname,
  }) async {
    if (!canReserveNickname(nickname)) return;

    final ref = _firestore.collection('nicknames').doc(nickname);
    final snap = await ref.get();
    if (!snap.exists) return;

    // 남이 이미 가져간 닉네임이면 건드리지 않는다.
    final ownerUid = snap.data()?['uid'] as String?;
    if (ownerUid != null && ownerUid != uid) return;

    await ref.delete();
  }

  Future<AppUser?> loadUserDocumentByNickname(String nickname) async {
    if (nickname.isEmpty) return null;

    final nicknameSnap =
        await _firestore.collection('nicknames').doc(nickname).get();
    if (!nicknameSnap.exists) {
      return null;
    }

    final data = nicknameSnap.data();
    final uid = data?['uid'] as String?;
    if (uid == null || uid.isEmpty) {
      return null;
    }

    return loadUserDocument(uid: uid);
  }

  Future<AppUser?> loadUserDocumentByDisplayName(String displayName) async {
    if (displayName.isEmpty) return null;

    final snapshot = await _firestore
        .collection('users')
        .where(displayNameField, isEqualTo: displayName)
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) {
      return null;
    }

    final doc = snapshot.docs.first;
    final data = doc.data();
    return _coinsToParrotsMigration.buildAppUser(uid: doc.id, data: data);
  }

  Stream<AppUser?> watchUserDocument({required String uid}) {
    if (uid.isEmpty) {
      return Stream<AppUser?>.value(null);
    }

    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .asyncMap((snap) async {
      if (!snap.exists) {
        return null;
      }

      final data = snap.data()!;
      return _coinsToParrotsMigration.buildAppUser(uid: uid, data: data);
    });
  }
}

/// 공개 프로필 문서 하나를 사람으로 바꾼다. 이름과 사진만 있다.
///
/// 재화·차단 목록 같은 칸은 공개 프로필에 없으므로 비워 둔다. 남의 것을
/// 보여 주는 자리만 쓰므로 그 칸을 읽는 곳은 없다.
AppUser publicProfileUser(String uid, Map<String, dynamic> data) {
  String? text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  return AppUser(
    id: uid,
    displayName: text(data[displayNameField]),
    photoUrl: text(data['photoUrl']),
    parrots: 0,
    crackers: 0,
  );
}
