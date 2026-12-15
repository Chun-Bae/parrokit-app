// 읽어 주기 단추의 반복 듣기·음성 없음·실패(정리 잡 반복 509).
//
// 끝까지 들은 횟수는 `speak_listen_count_test`가 본다. 남은 것: 반복 듣기는
// 다 읽고 0.7초 쉰 뒤 다시 읽고, 끄면 멈추고 더 읽지 않는다. 그 언어 음성이
// 기기에 없으면 알리고 반복도 끈다. 읽다 터지면 '읽는 중' 표시를 거둔다.
// 언어 이름은 기기 음성 코드로 바꾸고, 모르는 언어는 영어로 읽는다.
//
// 실행: flutter test test/core/shared/widgets/speak_controls_repeat_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

const _channel = MethodChannel('flutter_tts');

Future<void> _event(String name) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
      (_) {},
    );

void main() {
  late List<String> calls;
  late bool voiceAvailable;
  late bool speakFails;

  setUp(() {
    calls = [];
    voiceAvailable = true;
    speakFails = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'isLanguageAvailable':
          return voiceAvailable;
        case 'setLanguage':
          calls.add('setLanguage ${call.arguments}');
          return 1;
        case 'speak':
          calls.add('speak ${call.arguments}');
          if (speakFails) throw PlatformException(code: 'TTS');
          return 1;
        case 'stop':
          calls.add('stop');
          return 1;
      }
      return 1;
    });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  Future<void> pump(WidgetTester tester,
      {String text = 'Where were we?', String language = '영어'}) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: Scaffold(body: SpeakControls(text: text, language: language)),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
    await tester.pump();
  }

  int speaks() => calls.where((c) => c.startsWith('speak ')).length;

  bool repeatOn(WidgetTester tester) => tester
      .widget<IconButton>(find.byKey(const ValueKey('repeat-text')))
      .isSelected!;

  // 듣고 고르는 단어 게임이 쓴다(2026-12-10). 뜨자마자 한 번 읽고, 켜지 않으면
  // 전처럼 눌러야 읽는다.
  group('스스로 읽기', () {
    testWidgets('켜 두면 뜨자마자 한 번 읽는다', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body:
                SpeakControls(text: 'nervous', language: '영어', autoPlay: true)),
      ));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.startsWith('speak ')).toList(),
          ['speak nervous']);
      expect(calls, contains('setLanguage en-US'));
    });

    testWidgets('켜지 않으면 누르기 전에는 읽지 않는다', (tester) async {
      await pump(tester);
      expect(speaks(), 0);
    });
  });

  group('반복 듣기', () {
    testWidgets('다 읽고 0.7초 쉰 뒤 다시 읽는다', (tester) async {
      await pump(tester);
      await tapKey(tester, 'repeat-text');
      expect(repeatOn(tester), isTrue);
      expect(speaks(), 1);

      await _event('speak.onComplete');
      await tester.pump(speakRepeatGap - const Duration(milliseconds: 50));
      expect(speaks(), 1, reason: '쉬는 동안은 읽지 않는다');
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(speaks(), 2);
    });

    testWidgets('끄면 멈추고, 그 뒤 다 읽었다는 알림이 와도 더 읽지 않는다', (tester) async {
      await pump(tester);
      await tapKey(tester, 'repeat-text');
      await tapKey(tester, 'repeat-text');
      expect(repeatOn(tester), isFalse);
      expect(calls.last, 'stop');

      await _event('speak.onComplete');
      await tester.pump(speakRepeatGap * 2);
      expect(speaks(), 1);
    });

    testWidgets('쉬는 동안 끄면 기다리던 다시 읽기도 취소한다', (tester) async {
      await pump(tester);
      await tapKey(tester, 'repeat-text');
      await _event('speak.onComplete');
      await tester.pump(const Duration(milliseconds: 100));
      await tapKey(tester, 'repeat-text');
      await tester.pump(speakRepeatGap * 2);
      expect(speaks(), 1);
    });
  });

  testWidgets('그 언어 음성이 없으면 알리고 읽지 않으며 반복도 끈다', (tester) async {
    voiceAvailable = false;
    await pump(tester);
    await tapKey(tester, 'repeat-text');
    expect(find.text(ttsNoVoiceHint), findsOneWidget);
    expect(speaks(), 0);
    expect(repeatOn(tester), isFalse);
  });

  testWidgets('읽다 터지면 읽는 중 표시를 거둔다', (tester) async {
    await pump(tester);
    IconButton speak() =>
        tester.widget<IconButton>(find.byKey(const ValueKey('speak-text')));
    // 앞 소리가 읽히는 중(네이티브가 시작했다고 알렸다)에 반복을 켠다.
    await _event('speak.onStart');
    await tester.pump();
    expect(speak().isSelected, isTrue);
    speakFails = true;
    await tapKey(tester, 'repeat-text'); // 읽기 시도 → 터짐
    expect(calls.last, 'speak Where were we?');
    // 반복을 끄면 듣기 단추가 다시 보인다. 터졌을 때 '읽는 중'을 거두지
    // 않았으면 여기서 '듣기 멈추기'로 남는다.
    await tapKey(tester, 'repeat-text');
    expect(speak().isSelected, isFalse);
    expect(speak().tooltip, '듣기');
  });

  for (final (language, locale) in [
    ('일본어', 'ja-JP'),
    ('중국어', 'zh-CN'),
    (' 일본어 ', 'ja-JP'),
    ('스페인어', 'en-US'),
  ]) {
    testWidgets('$language은 $locale로 읽는다', (tester) async {
      await pump(tester, language: language);
      await tapKey(tester, 'speak-text');
      expect(calls, contains('setLanguage $locale'));
    });
  }

  testWidgets('읽을 글이 비면 아무것도 하지 않는다', (tester) async {
    await pump(tester, text: '   ');
    await tapKey(tester, 'speak-text');
    expect(speaks(), 0);
  });

  // 듣기 단추는 '한 번 듣기'로 읽는 중일 때만 켜진 색이다. 반복 중이면 반복
  // 단추가 켜지고 듣기 단추는 평소대로다. 색(`style`)을 아무도 안 봐서
  // `_speaking && !_repeating`을 `||`로 바꿔도 통과했다(정리 잡 반복 648) -
  // 그러면 쉬고 있을 때도 듣기 단추가 켜진 색으로 보인다.
  testWidgets('듣기 단추는 한 번 듣기로 읽는 동안에만 켜진 색이다', (tester) async {
    ButtonStyle? speakStyle() => tester
        .widget<IconButton>(find.byKey(const ValueKey('speak-text')))
        .style;

    await pump(tester);
    expect(speakStyle(), isNull, reason: '쉬는 중');

    await tapKey(tester, 'speak-text');
    await _event('speak.onStart');
    await tester.pump();
    expect(speakStyle(), isNotNull, reason: '한 번 듣기로 읽는 중');
    // 툴팁도 같은 때에만 '듣기 멈추기'다(정리 잡 반복 764, 부정 빼기).
    expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('speak-text')))
            .tooltip,
        '듣기 멈추기');

    await _event('speak.onComplete');
    await tester.pump();
    expect(speakStyle(), isNull, reason: '다 읽음');

    await tapKey(tester, 'repeat-text');
    await _event('speak.onStart');
    await tester.pump();
    expect(speakStyle(), isNull, reason: '반복으로 읽는 중');
    await tapKey(tester, 'repeat-text');
  });

  // 기기가 읽기를 취소했다거나 실패했다고 알려 와도 '읽는 중' 표시를 거둔다
  // (정리 잡 반복 793, 참·거짓 뒤집기). 그 두 알림을 보내 보는 테스트가 없어서
  // `_setSpeaking(false)`를 `true`로 바꿔도 다 통과했다 - 그러면 소리는 멈췄는데
  // 듣기 단추가 '듣기 멈추기'로 남는다.
  for (final event in ['speak.onCancel', 'speak.onError']) {
    testWidgets('$event이 오면 듣기 단추가 다시 듣기다', (tester) async {
      IconButton speak() =>
          tester.widget<IconButton>(find.byKey(const ValueKey('speak-text')));
      await pump(tester);
      await tapKey(tester, 'speak-text');
      await _event('speak.onStart');
      await tester.pump();
      expect(speak().tooltip, '듣기 멈추기');

      await _event(event);
      await tester.pump();
      expect(speak().isSelected, isFalse);
      expect(speak().tooltip, '듣기');
    });
  }
}
