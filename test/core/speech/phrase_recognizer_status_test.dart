// 음성 인식이 끝났다는 알림(정리 잡 반복 801, `&&`·`||` 바꾸기).
//
// `SpeechToTextRecognizer`는 플러그인 상태가 'done'이나 'notListening'이면
// 듣기가 끝났다고 알린다(`onDone(null)`). 그 상태를 보내 보는 테스트가 없어서
// `status == 'done' || status == 'notListening'`을 `&&`로 바꿔도 다 통과했다 -
// 그러면 끝 알림이 영영 안 와서 따라 말하기 화면이 '듣는 중'에 머문다.
// 플러그인 채널을 흉내 내서 상태를 보낸다.
//
// 실행: flutter test test/core/speech/phrase_recognizer_status_test.dart
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/app_audio_session.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';

const _channel = 'plugin.csdcorp.com/speech_to_text';

Future<void> _status(String status) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      _channel,
      const StandardMethodCodec()
          .encodeMethodCall(MethodCall('notifyStatus', status)),
      (_) {},
    );

/// 플러그인이 보내는 들은 말. 둘째부터는 같은 소리를 달리 들은 후보다.
Future<void> _result(List<String> words, {required bool last}) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      _channel,
      const StandardMethodCodec().encodeMethodCall(MethodCall(
        'textRecognition',
        jsonEncode({
          'alternates': [
            for (final word in words)
              {'recognizedWords': word, 'confidence': -1}
          ],
          'resultType': last ? 2 : 0,
        }),
      )),
      (_) {},
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final realApply = AppAudioSession.apply;
  final done = <String?>[];
  final heard = <(String, List<String>)>[];
  final calls = <String>[];
  final recognizer = SpeechToTextRecognizer();

  setUpAll(() {
    AppAudioSession.apply = (_) async {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_channel), (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'initialize':
        case 'listen':
          return true;
      }
      return null;
    });
  });

  tearDownAll(() {
    AppAudioSession.apply = realApply;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(_channel), null);
  });

  setUp(() async {
    done.clear();
    heard.clear();
    calls.clear();
    final started = await recognizer.start(
      localeId: 'en_US',
      onResult: (text, [others = const []]) => heard.add((text, others)),
      onDone: done.add,
    );
    expect(started, isTrue);
  });

  // 마이크가 꺼졌다는 소식('notListening')에서 끝내면 그 뒤에 오는 마지막 말을
  // 버린다. 끝 낱말이 잘려 점수가 낮게 나왔다(손님 눈 목록 42 '서3', 12-27).
  test('마이크가 꺼진 뒤 마지막 말까지 받고 한 번만 끝낸다', () async {
    await _status('listening');
    expect(done, isEmpty, reason: '듣는 중은 끝이 아니다');
    await _result(['how was your'], last: false);
    await _status('notListening');
    await _status('done');
    expect(done, isEmpty, reason: '마지막 말이 아직 안 왔다');

    await _result(['how was your day', 'how was your date'], last: true);
    expect(heard.last.$1, 'how was your day');
    expect(heard.last.$2, ['how was your date'], reason: '달리 들은 후보도 넘긴다');
    expect(done, [null]);
    await _status('notListening');
    expect(done, [null]);
  });

  // 안드로이드 인식기는 말이 1~2초만 끊겨도 스스로 끝낸다. 플러그인은 그 뒤 4초가
  // 지나야 끝났다고 해서, 그동안 꺼진 마이크에 대고 말했다(목록 45 '포3', 12-27).
  testWidgets('숨 쉬는 사이 끝나면 플러그인을 풀고 바로 알린다', (tester) async {
    await _status('listening');
    await _result(['I would like to'], last: true);
    expect(heard.single.$1, 'I would like to');
    expect(calls.last, 'cancel');
    expect(done, isEmpty, reason: '인식기를 버리는 사이에는 다시 켜지 못한다');
    await tester.pump(SpeechToTextRecognizer.earlyEndGap);
    expect(done, [speechEndedEarly]);
    await _status('notListening');
    await tester.pump(SpeechToTextRecognizer.lastWordsLimit);
    expect(done, [speechEndedEarly]);
  });

  testWidgets('알리기 전에 새로 켰으면 새 듣기를 끝내지 않는다', (tester) async {
    await _status('listening');
    await _result(['I would like to'], last: true);
    final again = <String?>[];
    await recognizer.start(
        localeId: 'en_US',
        onResult: (_, [__ = const []]) {},
        onDone: again.add);
    await tester.pump(const Duration(seconds: 1));
    expect(again, isEmpty);
    expect(done, isEmpty);
    await tester.pump(const Duration(seconds: 10)); // 플러그인의 시계를 보낸다.
  });

  testWidgets('아이폰은 숨을 쉬어도 끝내지 않아 그대로 둔다', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await _status('listening');
    await _result(['I would like to'], last: true);
    await tester.pump(const Duration(seconds: 1));
    debugDefaultTargetPlatformOverride = null;
    expect(done, isEmpty);
    expect(calls, isNot(contains('cancel')));
  });

  testWidgets('마지막 말이 안 와도 끝은 알린다', (tester) async {
    await _status('listening');
    await _status('notListening');
    expect(done, isEmpty);
    await tester.pump(SpeechToTextRecognizer.lastWordsLimit);
    expect(done, [null]);
  });

  // 플러그인은 들은 말 없이 끝나면 'doneNoResult'를 보내고, 감싼 층이 그것을
  // 'done'으로 바꿔 넘긴다(들은 말이 있으면 마지막 결과 뒤에 'done'이 온다).
  test("아무 말도 못 듣고 끝나도('done') 끝났다고 알린다", () async {
    await _status('listening');
    await _status('doneNoResult');
    expect(done, [null]);
  });
}
