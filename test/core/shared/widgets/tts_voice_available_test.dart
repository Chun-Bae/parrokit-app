// 그 언어 음성이 기기에 있는지 묻는 도우미(안드로이드 점검 125).
//
// 안드로이드 TTS 엔진은 따로 도는 앱이라, 죽어 있으면 첫 물음이 다시
// 붙이면서 '없음'을 돌려준다. 그대로 믿으면 영어 음성이 있는데도 '이 언어의
// 음성이 기기에 없어요.'가 뜨고, 홈 무대는 그 답을 기억해 그 언어로 다시
// 읽지 않았다(에뮬레이터에서 엔진이 죽은 뒤 첫 '듣기'로 봄). 안드로이드만
// 잠깐 쉬고 다시 묻는다.
//
// 연결이 아예 '없음'으로 정리됐으면 기다려도 다시 붙지 않는다(점검 131).
// 앱을 내린 사이 엔진이 죽으면 앱을 다시 켤 때까지 아무것도 못 읽었다. 다시
// 묻기 전에 기본 엔진으로 새로 붙인다.
//
// 실행: flutter test test/core/shared/widgets/tts_voice_available_test.dart
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

void main() {
  Future<dynamic> Function() answers(List<dynamic> replies, List<int> asked) =>
      () async {
        asked.add(1);
        return replies[asked.length - 1];
      };

  test('안드로이드에서 엔진이 다시 붙어 두 번째에 있다고 하면 있는 것으로 본다', () async {
    final asked = <int>[];
    final ok = await ttsVoiceAvailable(answers([false, true], asked),
        android: true, retryGap: Duration.zero);
    expect(ok, isTrue);
    expect(asked.length, 2);
  });

  test('안드로이드에서 끝까지 없다고 하면 없는 것으로 본다', () async {
    final asked = <int>[];
    final ok = await ttsVoiceAvailable(answers([false, false, false], asked),
        android: true, retryGap: Duration.zero);
    expect(ok, isFalse);
    expect(asked.length, 3);
  });

  test('처음부터 있다고 하면 다시 묻지 않는다', () async {
    final asked = <int>[];
    final ok = await ttsVoiceAvailable(answers([true], asked),
        android: true, retryGap: Duration.zero);
    expect(ok, isTrue);
    expect(asked.length, 1);
  });

  test('아이폰은 첫 답을 그대로 믿는다(기다리지 않는다)', () async {
    final asked = <int>[];
    final ok = await ttsVoiceAvailable(answers([false, true], asked),
        android: false, retryGap: Duration.zero);
    expect(ok, isFalse);
    expect(asked.length, 1);
  });

  test('안드로이드에서 없다고 하면 다시 묻기 전에 엔진에 새로 붙는다', () async {
    final asked = <int>[];
    var rebinds = 0;
    final ok = await ttsVoiceAvailable(answers([false, true], asked),
        android: true, rebind: () async => rebinds++, retryGap: Duration.zero);
    expect(ok, isTrue);
    expect(rebinds, 1);
  });

  test('처음부터 있거나 아이폰이면 새로 붙지 않는다', () async {
    var rebinds = 0;
    await ttsVoiceAvailable(answers([true], <int>[]),
        android: true, rebind: () async => rebinds++, retryGap: Duration.zero);
    await ttsVoiceAvailable(answers([false], <int>[]),
        android: false, rebind: () async => rebinds++, retryGap: Duration.zero);
    expect(rebinds, 0);
  });

  group('ttsRebindEngine', () {
    late List<MethodCall> calls;
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      resetTtsRebindForTest();
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
              (call) async {
        calls.add(call);
        if (call.method == 'getDefaultEngine') return 'com.google.android.tts';
        return 1;
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null));

    test('안드로이드는 기본 엔진을 다시 골라 붙이고 빠르기를 다시 넣는다', () async {
      await ttsRebindEngine(FlutterTts(), speechRate: 0.45, android: true);
      expect(calls.map((c) => c.method),
          ['getDefaultEngine', 'setEngine', 'setSpeechRate']);
      expect(calls[1].arguments, 'com.google.android.tts');
      expect(calls[2].arguments, 0.45);
    });

    // 플러그인 setEngine은 옛 연결을 닫지 않는다. 음성이 정말 없는 언어에서
    // 누를 때마다 붙으면 연결이 쌓였다(안드로이드 점검 검토).
    test('한 번 붙인 뒤 잠깐은 다시 붙지 않는다', () async {
      var clock = DateTime(2026, 12, 22, 10);
      DateTime now() => clock;
      await ttsRebindEngine(FlutterTts(),
          speechRate: 0.45, android: true, now: now);
      final first = calls.length;
      clock = clock.add(const Duration(seconds: 5));
      await ttsRebindEngine(FlutterTts(),
          speechRate: 0.45, android: true, now: now);
      expect(calls.length, first, reason: '쉬는 동안은 붙지 않는다');
      clock = clock.add(ttsRebindCooldown);
      await ttsRebindEngine(FlutterTts(),
          speechRate: 0.45, android: true, now: now);
      expect(calls.length, greaterThan(first));
    });

    test('아이폰은 아무것도 하지 않는다', () async {
      await ttsRebindEngine(FlutterTts(), speechRate: 0.45, android: false);
      expect(calls, isEmpty);
    });
  });
}
