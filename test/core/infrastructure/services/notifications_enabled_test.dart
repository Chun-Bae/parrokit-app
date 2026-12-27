// 휴대폰에서 이 앱 알림이 켜져 있는지 묻기(안드로이드 점검 192번).
//
// 더보기 '연습 알림' 줄이 이것으로 '오지 않아요'를 띄운다. 플랫폼마다 묻는
// 이름이 달라, 한쪽이 null이면 그 폰에서만 안내가 조용히 사라진다.
//
// 실행: flutter test test/core/infrastructure/services/notifications_enabled_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  Object? answer;
  late List<String> asked;

  setUp(() {
    asked = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return switch (call.method) {
        'initialize' => true,
        'checkPermissions' || 'areNotificationsEnabled' => answer,
        _ => null,
      };
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('아이폰: 허용·조용히 받기는 켜짐, 거절은 꺼짐, 답이 없으면 모름', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    IOSFlutterLocalNotificationsPlugin.registerWith();

    answer = {'isEnabled': true};
    expect(await LocalNotificationService.notificationsEnabled(), isTrue);
    answer = {'isEnabled': false, 'isProvisionalEnabled': true};
    expect(await LocalNotificationService.notificationsEnabled(), isTrue);
    answer = {'isEnabled': false};
    expect(await LocalNotificationService.notificationsEnabled(), isFalse);
    answer = null;
    expect(await LocalNotificationService.notificationsEnabled(), isNull);
    expect(asked, isNot(contains('areNotificationsEnabled')));
  });

  test('안드로이드: 앱 알림이 켜져 있는지 그대로 답한다', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    answer = true;
    expect(await LocalNotificationService.notificationsEnabled(), isTrue);
    answer = false;
    expect(await LocalNotificationService.notificationsEnabled(), isFalse);
    expect(asked, isNot(contains('checkPermissions')));
  });
}
