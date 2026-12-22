// 읽는 쪽이 읽기 신호를 가져온다(안드로이드 점검 126, 양쪽 같음).
//
// flutter_tts는 채널 하나를 쓰고 `FlutterTts()`를 만들 때마다 새 것이 그
// 채널의 신호(시작·진행·끝·오류)를 가져간다. 홈 무대는 앱이 켜질 때 만들고
// 문장·단어 상세의 듣기 단추는 열 때마다 만들어서, 상세를 한 번 열면 홈 무대
// '듣기' 모드가 '다 읽었다'를 못 받아 빈 말풍선으로 멈췄고, 닫힌 상세가 그
// 신호를 받아 엉뚱한 문장의 '듣기' 횟수를 올렸다. 읽기 직전에
// `ttsTakeCallbacks`로 신호를 가져온다.
//
// 실행: flutter test test/core/shared/widgets/tts_take_callbacks_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

Future<void> _ttsEvent(String name) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
      (_) {},
    );

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async => call.method == 'isLanguageAvailable' ? true : 1);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  test('나중에 만든 FlutterTts가 있어도 가져온 쪽이 끝 신호를 받는다', () async {
    var stageDone = 0;
    var sheetDone = 0;
    final stage = FlutterTts()..setCompletionHandler(() => stageDone++);
    // 상세 화면을 열면 새 FlutterTts가 생겨 채널 신호를 가져간다.
    FlutterTts().setCompletionHandler(() => sheetDone++);

    ttsTakeCallbacks(stage);
    await _ttsEvent('speak.onComplete');

    expect(stageDone, 1);
    expect(sheetDone, 0, reason: '닫힌 상세가 홈 무대의 끝 신호를 받으면 안 된다');
  });

  testWidgets('듣기 단추는 다른 FlutterTts가 뒤에 생겨도 다 읽은 것을 센다', (tester) async {
    var listened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpeakControls(
          text: 'Where were we?',
          language: '영어',
          onListened: () => listened++,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 홈 무대처럼 다른 곳의 FlutterTts가 뒤에 만들어졌다.
    var otherDone = 0;
    FlutterTts().setCompletionHandler(() => otherDone++);

    await tester.tap(find.byKey(const ValueKey('speak-text')));
    await tester.pumpAndSettle();
    await _ttsEvent('speak.onStart');
    await _ttsEvent('speak.onComplete');
    await tester.pumpAndSettle();

    expect(listened, 1);
    expect(otherDone, 0);
  });
}
