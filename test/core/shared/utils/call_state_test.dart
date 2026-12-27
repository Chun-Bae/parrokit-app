// 전화 상태 읽기(손님 눈 목록 24 '머2', 12-25).
//
// 실행: flutter test test/core/shared/utils/call_state_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(CallState.reset);
  tearDown(CallState.reset);

  bool after(int mode) {
    CallState.take(mode);
    return CallState.busy.value;
  }

  test('울릴 때와 통화할 때만 바쁘다', () {
    expect(after(0), isFalse);
    expect(after(1), isTrue);
    expect(after(2), isTrue);
    expect(after(0), isFalse);
  });

  test('다른 앱의 통화도 통화다', () {
    after(0);
    expect(after(3), isTrue);
    expect(after(0), isFalse);
  });

  // 안드로이드 11까지는 바뀌는 순간을 안 알려 준다. 쇼츠는 소리 차례를 안 잡아서
  // 물어보지 않으면 벨 위로 계속 난다(손님 눈 목록 30 '추2', 12-26).
  test('안 알려 주는 폰에서만, 소리를 내는 동안 스스로 묻는다', () async {
    var asked = 0;
    var tells = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('parrokit/call_state'),
            (call) async {
      if (call.method == 'tells') return tells;
      asked++;
      return 1;
    });
    CallState.start();
    await pumpEventQueue();
    asked = 0;
    CallState.glance();
    CallState.glance();
    await pumpEventQueue();
    expect(asked, 1, reason: '2초에 한 번이면 된다');
    expect(CallState.busy.value, isTrue);

    CallState.reset();
    tells = true;
    CallState.start();
    await pumpEventQueue();
    asked = 0;
    CallState.glance();
    await pumpEventQueue();
    expect(asked, 0);
  });

  // 통화 상태를 켜 놓고 안 끄는 앱이 있으면 앵무새가 영영 말을 안 하게 된다.
  test('앱을 켤 때부터 다른 앱의 통화 상태면 통화로 보지 않는다', () {
    expect(after(3), isFalse);
    expect(after(3), isFalse);
    after(0);
    expect(after(3), isTrue);
  });
}
