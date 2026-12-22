// 휴대폰 알림 허락을 '허용했는지'로 바꾸기(정리 잡 반복 519).
//
// 알림 설정 화면은 이 값으로 '휴대폰에서 알림이 꺼져 있어요' 상자를 띄운다.
// 전에는 FCM에 묻는 함수 안에 있어 테스트가 닿지 못했다. 틀리면 켜 둔
// 사람에게 꺼졌다고 하거나(임시 허락), 아직 묻지도 않은 사람에게 꺼졌다고 한다.
//
// 실행: flutter test test/features/community/notification/os_push_allowed_test.dart
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/notification/presentation/notification_settings_screen.dart';

void main() {
  test('거절했으면 꺼짐, 아직 안 물었으면 모름', () {
    expect(osPushAllowedFor(AuthorizationStatus.denied), isFalse);
    expect(osPushAllowedFor(AuthorizationStatus.notDetermined), isNull);
  });

  test('허락과 임시 허락은 켜짐', () {
    expect(osPushAllowedFor(AuthorizationStatus.authorized), isTrue);
    expect(osPushAllowedFor(AuthorizationStatus.provisional), isTrue);
  });

  // 안드로이드의 '다시 묻지 않기'(deniedPermanently)가 `_ => true`에 걸려
  // 켜짐으로 읽혀, 영구히 거절한 사람에게 '휴대폰에서 알림이 꺼져 있어요'
  // 상자가 안 떴다(반복 519 노트의 결함 후보 — 안드로이드 점검 99번에서
  // 에뮬레이터로 확인하고 뒤집음, 12-21).
  test('영구 거절은 꺼짐으로 본다', () {
    expect(osPushAllowedFor(AuthorizationStatus.deniedPermanently), isFalse);
  });

  test('상태는 다섯 가지다(새로 생기면 어떻게 볼지 정해야 한다)', () {
    expect(AuthorizationStatus.values, hasLength(5));
  });

  // FCM에 묻는 쪽(아이폰)은 플랫폼이 있어야 돌아서 테스트가 못 닿는다. 그쪽이
  // 이 함수를 거치는지만 글자로 본다. 안드로이드 길은
  // `test/features/community/os_push_settings_test.dart`가 본다.
  test('FCM에 물은 답을 이 함수로 바꾼다', () {
    final source = File(
            'lib/features/community/notification/presentation/notification_settings_screen.dart')
        .readAsStringSync();
    expect(source,
        contains('static Future<bool?> _askFcm() => askOsPushAllowed();'));
    final at = source.indexOf('Future<bool?> askOsPushAllowed(');
    expect(at, greaterThan(0));
    final body = source.substring(at, source.indexOf('\n}\n', at));
    expect(body, contains('return osPushAllowedFor(status);'));
    expect(body, isNot(contains('switch')));
  });
}
