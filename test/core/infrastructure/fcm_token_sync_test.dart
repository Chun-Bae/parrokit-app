// 푸시 토큰을 사람 문서에 적고 지우는 길(정리 잡 반복 636).
//
// `FirebaseMessagingService`를 만드는 테스트가 하나도 없었다. 반복 630의 논리 연결
// 점검에서 이 파일의 변이가 '잡혔다'고 나온 것은 테스트가 아니라 컴파일 실패
// (`+0 -5`) 덕이었다. 계정을 바꿀 때 옛 토큰을 지우는 조건(`_syncToken`)은 줄 끝에
// `&&`가 와서 점검에 걸리지도 않았다.
//
// - 처음 들어오면 그 사람 문서에 토큰을 적는다
// - 다른 사람으로 들어오며 토큰이 바뀌면 옛 사람 문서에서 옛 토큰을 지운다
// - 허락은 묻지 않고, 거절했어도 적는다. 토큰을 못 받으면 적지 않는다
// - 로그아웃(`clearUserToken`)은 기기의 토큰을 버린다(문서는 서버가 치운다)
// - 토큰이 새로 나오면 지금 사람 문서에 더한다
//
// 실행: flutter test test/core/infrastructure/fcm_token_sync_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Settings implements NotificationSettings {
  _Settings(this.authorizationStatus);
  @override
  final AuthorizationStatus authorizationStatus;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 쓰는 것만 이름으로 받는다. 서명이 판마다 달라 `noSuchMethod`로 둔다.
class _Messaging implements FirebaseMessaging {
  String? token = 't1';
  Object? tokenError;
  AuthorizationStatus status = AuthorizationStatus.authorized;
  final refresh = StreamController<String>.broadcast();
  int asked = 0;
  int deleted = 0;
  Object? deleteError;
  Completer<void>? deleteGate;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    switch (invocation.memberName) {
      case #requestPermission:
        asked++;
        return Future.value(_Settings(status));
      case #getNotificationSettings:
        return Future.value(_Settings(status));
      case #deleteToken:
        deleted++;
        if (deleteError != null) return Future<void>.error(deleteError!);
        return (deleteGate?.future ?? Future<void>.value())
            .then((_) => token = 'new$deleted');
      case #setForegroundNotificationPresentationOptions:
        return Future<void>.value();
      case #getToken:
        if (tokenError != null) return Future<String?>.error(tokenError!);
        return Future.value(token);
      case #onTokenRefresh:
        return refresh.stream;
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  late FakeFirebaseFirestore firestore;
  late _Messaging messaging;
  late FirebaseMessagingService service;

  setUp(() {
    SharedPreferences.setMockInitialValues(
        {FirebaseMessagingService.tokenReleasedKey: true});
    firestore = FakeFirebaseFirestore();
    messaging = _Messaging();
    service = FirebaseMessagingService(
      messaging: messaging,
      firebaseUserService: FirebaseUserService(firestore: firestore),
    );
  });

  tearDown(() => service.dispose());

  Future<List<Object?>?> tokensOf(String uid) async {
    final doc = await firestore.collection('users').doc(uid).get();
    return (doc.data()?['fcmTokens'] as List?)?.cast<Object?>();
  }

  test('처음 들어오면 그 사람 문서에 토큰을 적는다', () async {
    await service.syncUserToken('u1');
    expect(await tokensOf('u1'), ['t1']);
  });

  test('다른 사람으로 들어오며 토큰이 바뀌면 옛 사람 문서에서 옛 토큰을 지운다', () async {
    await service.syncUserToken('u1');
    messaging.token = 't2';
    await service.syncUserToken('u2');
    expect(await tokensOf('u1'), isEmpty);
    expect(await tokensOf('u2'), ['t2']);
  });

  // 지금 동작: 토큰이 그대로면 옛 사람 문서에도 남는다. 로그아웃은
  // `clearUserToken`이 토큰을 버려 끊는다(알림 쪽이 사람이 비면 부른다).
  test('지금 동작: 토큰이 같으면 옛 사람 문서의 토큰을 지우지 않는다', () async {
    await service.syncUserToken('u1');
    await service.syncUserToken('u2');
    expect(await tokensOf('u1'), ['t1']);
    expect(await tokensOf('u2'), ['t1']);
  });

  // 거절이면 안 적던 때는, 휴대폰 설정에서 알림을 켜도 앱을 새로 켜기 전까지
  // 푸시가 안 왔다(안드로이드 점검 195번).
  test('허락을 묻지 않고, 거절한 사람도 토큰을 적는다', () async {
    messaging.status = AuthorizationStatus.denied;
    await service.syncUserToken('u1');
    expect(await tokensOf('u1'), ['t1']);
    expect(messaging.asked, 0);

    await service.requestPermission();
    expect(messaging.asked, 1);
  });

  test('글을 올린 뒤에는 아직 안 물었을 때만 묻는다', () async {
    for (final decided in [
      AuthorizationStatus.authorized,
      AuthorizationStatus.provisional,
      AuthorizationStatus.denied,
    ]) {
      messaging.status = decided;
      await service.requestPermissionIfUndecided();
    }
    expect(messaging.asked, 0);

    messaging.status = AuthorizationStatus.notDetermined;
    await service.requestPermissionIfUndecided();
    expect(messaging.asked, 1);
  });

  test('토큰을 못 받으면 아무것도 적지 않고, 늦게 나오면 그때 적는다', () async {
    messaging.token = null;
    await service.syncUserToken('u1');
    expect(await tokensOf('u1'), isNull);

    messaging.token = '';
    await service.syncUserToken('u1');
    expect(await tokensOf('u1'), isNull);

    messaging.refresh.add('late');
    await pumpEventQueue();
    expect(await tokensOf('u1'), ['late']);
  });

  test('빈 id로는 적지 않는다', () async {
    await service.syncUserToken('');
    expect((await firestore.collection('users').get()).docs, isEmpty);
  });

  // 전에는 문서에서 지우려 했는데 이미 로그아웃한 뒤라 규칙에 늘 막혔고, 앞
  // 계정의 알림이 계속 왔다(안드로이드 점검 195번).
  test('로그아웃하면 기기의 토큰을 버리고, 빈 id면 그대로', () async {
    await service.clearUserToken('');
    expect(messaging.deleted, 0);

    await service.syncUserToken('u1');
    await service.clearUserToken('u1');
    expect(messaging.deleted, 1);
  });

  test('버리는 사이 다른 계정으로 들어오면 버린 뒤 새 토큰을 적는다', () async {
    await service.syncUserToken('u1');
    messaging.deleteGate = Completer<void>();
    final clearing = service.clearUserToken('u1');
    final syncing = service.syncUserToken('u2');
    await pumpEventQueue();
    expect(await tokensOf('u2'), isNull);

    messaging.deleteGate!.complete();
    await Future.wait([clearing, syncing]);
    expect(await tokensOf('u2'), ['new1']);
  });

  test('인터넷 없이 로그아웃해 못 버렸으면 다음에 들어올 때 다시 버린다', () async {
    await service.syncUserToken('u1');
    messaging.deleteError = Exception('SERVICE_NOT_AVAILABLE');
    await service.clearUserToken('u1');

    // 그사이 앱이 꺼졌다 켜져도 잊지 않는다.
    messaging.deleteError = null;
    service.dispose();
    service = FirebaseMessagingService(
      messaging: messaging,
      firebaseUserService: FirebaseUserService(firestore: firestore),
    );
    await service.syncUserToken('u2');
    expect(messaging.deleted, 2);
    expect(await tokensOf('u2'), ['new2']);
  });

  // 195번을 고치기 전에는 로그아웃해도 앞 계정 문서에 토큰이 남았다. 새 판이 처음
  // 켜질 때 한 번 버려야 앞 계정의 알림이 그친다(안드로이드 점검 198번).
  test('예전 판에서 올라온 기기는 토큰을 한 번만 새로 받는다', () async {
    SharedPreferences.setMockInitialValues({});
    await service.syncUserToken('u1');
    expect(messaging.deleted, 1);
    expect(await tokensOf('u1'), ['new1']);

    await service.syncUserToken('u1');
    expect(messaging.deleted, 1);
  });

  test('로그아웃한 채 켜도 남은 토큰을 한 번 버린다', () async {
    SharedPreferences.setMockInitialValues({});
    await service.releaseLeftoverToken();
    await service.releaseLeftoverToken();
    expect(messaging.deleted, 1);
  });

  test('토큰을 받는 사이 로그아웃하면 떠난 계정에 적지 않는다', () async {
    final syncing = service.syncUserToken('u1');
    await service.clearUserToken('u1');
    await syncing;
    expect(await tokensOf('u1'), isNull);
  });

  test('토큰이 새로 나오면 지금 사람 문서에 더한다', () async {
    await service.syncUserToken('u1');
    messaging.refresh.add('t3');
    await pumpEventQueue();
    expect(await tokensOf('u1'), ['t1', 't3']);
  });

  // 반복 694: 같음 검사 둘을 뒤집어도 위 테스트가 통과했다.
  // - 아이폰에서 APNs 토큰이 아직 없으면(`apns-token-not-set`) 조용히 넘어가고,
  //   다른 Firebase 오류는 던진다. `!=`면 거꾸로 된다
  test('APNs 토큰이 아직 없으면 조용히 넘어가고 다른 오류는 던진다', () async {
    messaging.tokenError =
        FirebaseException(plugin: 'messaging', code: 'apns-token-not-set');
    await service.syncUserToken('u1');
    expect(await tokensOf('u1'), isNull);

    messaging.tokenError =
        FirebaseException(plugin: 'messaging', code: 'unknown');
    await expectLater(
        service.syncUserToken('u1'), throwsA(isA<FirebaseException>()));
  });

  // - 지금 사람이 로그아웃하면 지금 사람을 비운다(`_currentUserId == userId`).
  //   `!=`면 남아 있어서, 로그아웃 뒤에 새로 나온 토큰이 떠난 계정에 붙는다
  test('로그아웃한 뒤 새로 나온 토큰은 떠난 계정에 붙지 않는다', () async {
    await service.syncUserToken('u1');
    await service.clearUserToken('u1');
    messaging.refresh.add('t9');
    await pumpEventQueue();
    expect(await tokensOf('u1'), isNot(contains('t9')));
  });
}
