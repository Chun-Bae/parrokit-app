// 광고 단위 ID 고르기(안드로이드 점검 76번, 12-21).
//
// 출시판은 출시용 ID, 개발판은 테스트 ID를 쓴다. 안드로이드·아이폰이 서로
// 뒤바뀌거나 출시판이 테스트 ID를 쓰면 광고 수익이 0인 채로 아무도 모른다.
// 플랫폼·빌드를 바꿔 끼워 네 갈래를 다 본다.
//
// 실행: flutter test test/core/infrastructure/ad_unit_id_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/ad_service.dart';

void main() {
  const env = {
    'A_PROD': 'android-prod',
    'I_PROD': 'ios-prod',
    'A_TEST': 'android-test',
    'I_TEST': 'ios-test',
  };

  String pick(
          {required bool release, bool android = false, bool ios = false}) =>
      resolveAdUnitId(
        androidProd: 'A_PROD',
        iosProd: 'I_PROD',
        androidTest: 'A_TEST',
        iosTest: 'I_TEST',
        release: release,
        android: android,
        ios: ios,
        env: env,
      );

  test('출시판은 플랫폼에 맞는 출시용 ID를 쓴다', () {
    expect(pick(release: true, android: true), 'android-prod');
    expect(pick(release: true, ios: true), 'ios-prod');
  });

  test('개발판은 플랫폼에 맞는 테스트 ID를 쓴다', () {
    expect(pick(release: false, android: true), 'android-test');
    expect(pick(release: false, ios: true), 'ios-test');
  });

  test('휴대폰이 아니거나 키가 없으면 빈 값이다', () {
    expect(pick(release: true), '');
    expect(
      resolveAdUnitId(
        androidProd: 'NONE',
        iosProd: 'NONE',
        androidTest: 'NONE',
        iosTest: 'NONE',
        release: true,
        android: true,
        env: env,
      ),
      '',
    );
  });
}
