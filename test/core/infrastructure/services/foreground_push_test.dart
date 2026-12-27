// 앱을 보는 중에 온 커뮤니티 푸시(안드로이드 점검 188번).
//
// 안드로이드 FCM은 앱이 앞에 있으면 알림을 스스로 띄우지 않는다. 아이폰은
// 배너가 뜨는데 안드로이드에서는 댓글·답글 알림이 말없이 사라졌다.
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/practice_reminder.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_messaging_service.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late List<MethodCall> calls;

  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'initialize' ? true : null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));

  Map<Object?, Object?> onlyShown() =>
      calls.singleWhere((c) => c.method == 'show').arguments
          as Map<Object?, Object?>;

  const comment = RemoteMessage(
    messageId: 'm1',
    notification: RemoteNotification(title: '새 댓글', body: '좋은 글이에요'),
    data: {'routePath': '/community/board/abc'},
  );

  // 이 파일의 첫 테스트여야 한다. init은 앱에서 한 번만 돈다.
  test('켜질 때 커뮤니티 채널을 만들어 둔다', () async {
    await LocalNotificationService.init();
    final made =
        calls.singleWhere((c) => c.method == 'createNotificationChannel');
    expect((made.arguments as Map)['id'], communityPushChannel.id);
    expect((made.arguments as Map)['name'], '커뮤니티·공지');
  });

  test('온 글을 그대로, 커뮤니티 채널로 띄운다', () async {
    await FirebaseMessagingService.handleForeground(comment);
    final shown = onlyShown();
    expect([shown['title'], shown['body']], ['새 댓글', '좋은 글이에요']);
    expect((shown['platformSpecifics'] as Map)['channelId'],
        communityPushChannel.id);
  });

  test('누르면 그 글을 보던 화면 위에 연다', () async {
    final pushed = <String>[];
    final went = <String>[];
    final realPush = LocalNotificationService.openPush;
    final realGo = LocalNotificationService.go;
    LocalNotificationService.openPush = (route, _) => pushed.add(route);
    LocalNotificationService.go = went.add;
    addTearDown(() {
      LocalNotificationService.openPush = realPush;
      LocalNotificationService.go = realGo;
    });

    await FirebaseMessagingService.handleForeground(comment);
    LocalNotificationService.handleTap(onlyShown()['payload'] as String?);
    expect(pushed, ['/community/board/abc']);
    expect(went, isEmpty);

    // 연습 알림은 전처럼 홈으로만 간다.
    LocalNotificationService.handleTap(practiceReminderPayload);
    expect(pushed, hasLength(1));
    expect(went, hasLength(1));
  });

  // 운영 공지는 길이 없을 수 있고, 바깥 주소는 앱이 열지 않는다.
  test('열 길이 없으면 알림만 띄우고, 눌러도 화면을 옮기지 않는다', () async {
    for (final data in [
      const <String, dynamic>{},
      const {'routePath': 'https://example.com'},
    ]) {
      calls.clear();
      await FirebaseMessagingService.handleForeground(RemoteMessage(
        messageId: 'm2',
        notification: const RemoteNotification(title: '공지', body: '점검 안내'),
        data: data,
      ));
      expect(onlyShown()['payload'], anyOf(isNull, isEmpty));
    }
    expect(pushRouteForPayload(null), isNull);
    expect(pushRouteForPayload('push_route:https://example.com'), isNull);
    expect(pushRouteForPayload(practiceReminderPayload), isNull);
  });

  // 눌러서 다 읽고 나와도 종에 빨간 숫자가 남아 있었다(손님 눈 목록 28 '호2').
  test('어느 알림인지도 싣는다', () async {
    final opened = <(String, String?)>[];
    final realPush = LocalNotificationService.openPush;
    LocalNotificationService.openPush =
        (route, noticeId) => opened.add((route, noticeId));
    addTearDown(() => LocalNotificationService.openPush = realPush);

    await FirebaseMessagingService.handleForeground(const RemoteMessage(
      messageId: 'm5',
      notification: RemoteNotification(title: '새 댓글', body: '좋은 글이에요'),
      data: {
        'routePath': '/community/vote/v1',
        'notificationId': 'comment_v1_c1_me',
      },
    ));
    LocalNotificationService.handleTap(onlyShown()['payload'] as String?);
    expect(opened, [('/community/vote/v1', 'comment_v1_c1_me')]);

    // 앞 판이 띄워 둔 알림에는 id가 없다.
    LocalNotificationService.handleTap('push_route:/community/board/abc');
    expect(opened.last, ('/community/board/abc', null));
    expect(pushNoticeForPayload(practiceReminderPayload), isNull);
  });

  test('보여 줄 글이 없는 푸시는 띄우지 않는다', () async {
    await FirebaseMessagingService.handleForeground(
        const RemoteMessage(messageId: 'm3', data: {'routePath': '/a'}));
    await FirebaseMessagingService.handleForeground(const RemoteMessage(
        messageId: 'm4', notification: RemoteNotification()));
    expect(calls.where((c) => c.method == 'show'), isEmpty);
  });

  // 연습 알림을 다시 깔 때 그 번호 범위를 모두 지운다. 겹치면 같이 사라진다.
  test('번호가 연습 알림과 겹치지 않고, 푸시마다 다르다', () {
    final ids = {
      for (var i = 0; i < 200; i++) LocalNotificationService.pushIdFor('0:$i%a')
    };
    expect(ids.length, greaterThan(190));
    final reminderEnd =
        LocalNotificationService.practiceIdBase + PracticeReminder.maxPending;
    for (final id in ids) {
      expect(id, greaterThan(reminderEnd));
      expect(id, lessThan(1 << 31)); // 안드로이드 int
    }
  });

  test('안드로이드에서만 앞에서 온 푸시를 듣는다', () {
    final service = File(
            'lib/core/infrastructure/services/firebase/firebase_messaging_service.dart')
        .readAsStringSync();
    expect(
        service,
        matches(RegExp(
            r'if \(Platform\.isAndroid\) \{\s+FirebaseMessaging\.onMessage\.listen\(handleForeground\)')));
  });
}
