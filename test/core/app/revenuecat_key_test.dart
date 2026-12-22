// RevenueCat 키를 `.env`에서 고르는 일(안드로이드 점검, adb가 끊긴 동안).
//
// flutter_dotenv 6은 따옴표 안에 글자가 한 개 이상 있어야 따옴표를 벗긴다.
// `.env`의 `REVENUECAT_ANDROID_API_KEY=""`는 빈 값이 아니라 `""` 두 글자로
// 읽혀서, 빈 키 검사를 지나 안드로이드 출시판이 그 글자로 RevenueCat을 켰다
// (모든 호출이 잘못된 키로 실패). 따옴표만 있는 값은 키가 없는 것으로 본다.
//
// 실행: flutter test test/core/app/revenuecat_key_test.dart
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/bootstrap/steps/revenuecat_step.dart';

void main() {
  test('flutter_dotenv는 빈 따옴표를 두 글자로 읽는다(이 테스트가 깨지면 패키지가 바뀐 것)', () {
    final env = DotEnv()
      ..loadFromString(envString: 'A=""\nB=\nC="appl_x"\nD=\'\'');
    expect(env.env['A'], '""');
    expect(env.env['B'], '');
    expect(env.env['C'], 'appl_x');
    expect(env.env['D'], "''");
  });

  test('따옴표만 있거나 비었으면 키가 없는 것으로 본다', () {
    expect(usableRevenueCatKey(null), isNull);
    expect(usableRevenueCatKey(''), isNull);
    expect(usableRevenueCatKey('   '), isNull);
    expect(usableRevenueCatKey('""'), isNull);
    expect(usableRevenueCatKey("''"), isNull);
  });

  test('진짜 키는 앞뒤 빈칸만 걷고 그대로 쓴다', () {
    expect(usableRevenueCatKey('goog_abc123'), 'goog_abc123');
    expect(usableRevenueCatKey(' appl_xyz '), 'appl_xyz');
  });
}
