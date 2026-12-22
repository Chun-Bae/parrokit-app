// 커뮤니티 알림 설정의 '휴대폰 알림 꺼짐' 안내와 '휴대폰 설정 열기'
// (안드로이드 점검 99번, 12-21).
//
// - firebase_messaging은 안드로이드에서 두 번째 거절부터 '영구 거절'(3)을
//   돌려주는데 다트 쪽 변환표에 그 값이 없어 '모름'이 됐다. 꺼져 있는데
//   안내가 안 떴다. 안드로이드는 앱 알림이 켜졌는지 직접 본다.
// - '휴대폰 설정 열기'는 아이폰 전용 `app-settings:` 주소만 써서 안드로이드에선
//   아무것도 못 열었다. 안드로이드는 MainActivity 채널로 연다.
//
// 실행: flutter test test/features/community/os_push_settings_test.dart
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/features/community/notification/presentation/notification_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('휴대폰 알림이 켜졌는지', () {
    test('안드로이드는 FCM이 모른다고 해도 앱 알림 꺼짐을 그대로 읽는다', () async {
      final allowed = await askOsPushAllowed(
        android: true,
        androidEnabled: () async => false,
        fcmStatus: () async => AuthorizationStatus.notDetermined,
      );
      expect(allowed, isFalse);
    });

    test('아이폰은 FCM 상태로 읽는다', () async {
      expect(
          await askOsPushAllowed(
              android: false,
              fcmStatus: () async => AuthorizationStatus.denied),
          isFalse);
      expect(
          await askOsPushAllowed(
              android: false,
              fcmStatus: () async => AuthorizationStatus.authorized),
          isTrue);
    });
  });

  group('휴대폰 설정 열기', () {
    const channel = MethodChannel('test/system_settings');
    final calls = <String>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('안드로이드는 채널로 앱 알림 설정을 연다', () async {
      final launched = <Uri>[];
      final opened = await openAppNotificationSettings(
        android: true,
        channel: channel,
        launch: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(opened, isTrue);
      expect(calls, ['openNotificationSettings']);
      expect(launched, isEmpty);
    });

    test('아이폰은 app-settings: 주소로 연다', () async {
      final launched = <Uri>[];
      final opened = await openAppNotificationSettings(
        android: false,
        channel: channel,
        launch: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(opened, isTrue);
      expect(launched.single.toString(), 'app-settings:');
      expect(calls, isEmpty);
    });

    test('채널이 없으면 false라 안내 글로 넘어간다', () async {
      const missing = MethodChannel('test/none');
      expect(await openAppNotificationSettings(android: true, channel: missing),
          isFalse);
    });
  });
}
