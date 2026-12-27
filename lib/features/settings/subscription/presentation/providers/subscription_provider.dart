// 지금 사람의 구독 단계를 들고 있는 곳.
//
// 정하는 것은 서버다(users/{uid}.subscription). 앱은 그 문서를 지켜보기만
// 한다. 서버에 아직 값이 없으면 RevenueCat이 들고 있는 entitlement를 쓰고,
// 그것도 없으면 무료로 본다(5차).

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_state.dart';
import 'package:parrokit/features/settings/subscription/domain/subscription_tier.dart';

class SubscriptionProvider extends ChangeNotifier {
  SubscriptionProvider({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;
  bool _disposed = false;

  SubscriptionState _server = SubscriptionState.free;
  bool _serverLoaded = false;

  /// RevenueCat이 들고 있는 entitlement로 본 상태. 아직 모르면 null.
  SubscriptionState? _revenueCat;

  SubscriptionState get state => resolveSubscription(
        server: _serverLoaded ? _server : null,
        revenueCat: _revenueCat,
      );

  SubscriptionTier get tier => state.tier;
  bool get isSubscribed => state.isActive;

  /// 서버가 센 저장 용량(바이트). 아직 모르면 null.
  ///
  /// 앱이 자기 기기의 목록을 더해 보여 주던 값과 달리, 이것은 서버가
  /// Storage 트리거로 센 값이다. 한도를 따지는 쪽도 서버다(5차).
  int? get storageUsedBytes => _storageUsedBytes;
  int? _storageUsedBytes;

  /// 로그인한 사람이 바뀌면 지켜보는 문서도 바꾼다.
  void syncUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _server = SubscriptionState.free;
    _serverLoaded = false;
    _storageUsedBytes = null;
    if (uid == null || uid.isEmpty) {
      _notify();
      return;
    }
    _sub = _firestore.collection('users').doc(uid).snapshots().listen(
      (snapshot) {
        final storage = snapshot.data()?['storage'];
        final used = storage is Map ? storage['usedBytes'] : null;
        _storageUsedBytes = used is num ? used.toInt() : null;
        final map = snapshot.data()?['subscription'];
        _server = subscriptionFromServer(
            map is Map ? Map<String, dynamic>.from(map) : null);
        // 문서는 있는데 subscription 칸이 없으면 서버가 아직 정하지 않은
        // 것이다. 그때는 RevenueCat 값을 쓴다.
        _serverLoaded = map is Map;
        _notify();
      },
      onError: (Object error) {
        AppLogger.w('[Subscription] 구독 상태를 읽지 못했어요: $error');
        _serverLoaded = false;
        _notify();
      },
    );
  }

  /// RevenueCat에서 받은 활성 entitlement 이름들.
  void applyEntitlements(Set<String> active) {
    _revenueCat = subscriptionFromEntitlements(active);
    _notify();
  }

  /// 지난번에 '돈 낸 사람이 잠겼다'를 적었는지. 같은 것을 되풀이해 적지 않는다.
  bool _loggedLockedOut = false;

  void _notify() {
    _recordLockedOut();
    if (_disposed) return;
    notifyListeners();
  }

  /// 서버는 '구독 아님'인데 스토어는 구독 중일 때 기록을 남긴다(6차 반복 54).
  ///
  /// 전에는 이 꼴을 알 길이 **사용자가 말해 주는 것뿐**이었다(6차 5번).
  /// `AppLogger.e`라 출시 빌드에서 Crashlytics까지 올라간다. 상태만 적는다 —
  /// 누구인지는 적지 않는다.
  ///
  /// 화면 동작은 바꾸지 않는다. 서버를 먼저 보는 것은 5차의 결정이다.
  void _recordLockedOut() {
    final lockedOut = subscriptionLockedOut(
      server: _serverLoaded ? _server : null,
      revenueCat: _revenueCat,
    );
    if (!lockedOut) {
      _loggedLockedOut = false;
      return;
    }
    if (_loggedLockedOut) return;
    _loggedLockedOut = true;
    AppLogger.e(
      '[Subscription] 돈 낸 사람이 잠겼다: 서버는 '
      '${_server.tier.name}/${_server.status.name}인데 '
      '스토어는 ${_revenueCat?.tier.name}이라고 한다. 웹훅을 놓친 것으로 보인다',
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
