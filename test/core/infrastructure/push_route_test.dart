// 커뮤니티 푸시를 누르면 그 글로 간다(5차 379).
//
// 서버는 오래전부터 routePath를 함께 보내는데 앱이 읽지 않았다. 그래서
// 알림을 눌러도 앱만 열리고 보던 화면 그대로였다.
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';

void main() {
  test('앱 안의 길이면 그 길을 돌려준다', () {
    expect(pushRoute({'routePath': '/community/board/abc'}),
        '/community/board/abc');
  });

  test('비었거나 없으면 옮기지 않는다', () {
    expect(pushRoute(null), isNull);
    expect(pushRoute({}), isNull);
    expect(pushRoute({'routePath': ''}), isNull);
    expect(pushRoute({'routePath': '   '}), isNull);
  });

  test('바깥 주소나 이상한 값은 받지 않는다', () {
    expect(pushRoute({'routePath': 'https://example.com'}), isNull);
    expect(pushRoute({'routePath': '//example.com'}), isNull);
    expect(pushRoute({'routePath': 'community/board/abc'}), isNull);
  });

  test('누른 알림의 길로 옮긴다', () {
    final moved = <String>[];
    FirebaseMessagingService.go = (route, _) => moved.add(route);
    addTearDown(() => FirebaseMessagingService.go = (_, __) {});

    FirebaseMessagingService.handleOpened(
        const RemoteMessage(data: {'routePath': '/community/question/q1'}));
    expect(moved, ['/community/question/q1']);

    FirebaseMessagingService.handleOpened(const RemoteMessage(data: {}));
    FirebaseMessagingService.handleOpened(null);
    expect(moved.length, 1);
  });

  test('어느 알림을 눌렀는지도 넘긴다', () {
    final ids = <String?>[];
    final realGo = FirebaseMessagingService.go;
    FirebaseMessagingService.go = (_, noticeId) => ids.add(noticeId);
    addTearDown(() => FirebaseMessagingService.go = realGo);

    for (final id in ['comment_p1_c1_me', '  ', null]) {
      FirebaseMessagingService.handleOpened(RemoteMessage(data: {
        'routePath': '/community/board/p1',
        if (id != null) 'notificationId': id,
      }));
    }
    expect(ids, ['comment_p1_c1_me', null, null]);
  });

  test('앱이 켜질 때 누름을 듣는다', () {
    final service = File(
            'lib/core/infrastructure/services/firebase/firebase_messaging_service.dart')
        .readAsStringSync();
    expect(service, contains('onMessageOpenedApp'));
    expect(service, contains('getInitialMessage'));

    final bootstrap =
        File('lib/core/app/bootstrap/bootstrap.dart').readAsStringSync();
    expect(bootstrap, contains('listenForNotificationTaps'));
    expect(bootstrap, contains('releaseLeftoverToken'));
  });

  // 읽는 곳이 알림 화면(종)뿐이면 종을 안 누른 사람은 푸시 토큰이 없다
  // (안드로이드 점검 195번).
  test('앱을 켜면 푸시 토큰을 맞추는 공급자를 만든다', () {
    expect(File('lib/core/app/app.dart').readAsStringSync(),
        contains('context.read<CommunityNotificationProvider>()'));
  });

  test('서버가 보내는 값 이름과 같다', () {
    final fn =
        File('functions/src/communityNotifications.ts').readAsStringSync();
    expect(fn, contains('routePath: payload.routePath'));
    expect(fn, contains('notificationId: buildNotificationId(payload)'));
  });
}
