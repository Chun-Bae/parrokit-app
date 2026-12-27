// 아직 받지 않은 언어의 음성을 인터넷 없이 들으려 할 때(손님 눈 목록 26 '노2').
//
// 구글 음성은 받지 않은 언어도 '있다'고 답하고 인터넷으로 읽는다. 인터넷이 없으면
// 읽기를 시작한 뒤에 실패만 온다. 전에는 그 실패를 조용히 넘겨서, 듣기를 눌러도
// 아무 일이 없고 반복 단추는 켜진 채 소리가 나지 않았다.
//
// 실행: flutter test test/core/shared/widgets/speak_controls_not_downloaded_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';

const _channel = MethodChannel('flutter_tts');

Future<void> _event(String name, [Object? arguments]) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(MethodCall(name, arguments)),
      (_) {},
    );

void main() {
  late bool installed;

  setUp(() {
    installed = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            _channel,
            (call) async => switch (call.method) {
                  'isLanguageAvailable' => true,
                  'isLanguageInstalled' => installed,
                  _ => 1,
                });
  });

  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null));

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const Scaffold(
          body: SpeakControls(text: '请给我一杯咖啡。', language: '중국어')),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pump();
    await tester.pump();
  }

  Future<void> fail(WidgetTester tester) async {
    await _event('speak.onError', 'Error from TextToSpeech (speak) - -7');
    await tester.pump();
    await tester.pump();
  }

  bool repeatOn(WidgetTester tester) =>
      tester
          .widget<IconButton>(find.byKey(const ValueKey('repeat-text')))
          .isSelected ??
      false;

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('듣기가 실패하면 음성을 못 받았다고 알린다', (tester) async {
    await pump(tester);
    await tapKey(tester, 'speak-text');
    expect(find.text(ttsVoiceNotDownloadedHint), findsNothing);
    await fail(tester);
    expect(find.text(ttsVoiceNotDownloadedHint), findsOneWidget);
  }, variant: android);

  testWidgets('반복 듣기가 실패하면 알리고 반복도 끈다', (tester) async {
    await pump(tester);
    await tapKey(tester, 'repeat-text');
    expect(repeatOn(tester), isTrue);
    await fail(tester);
    expect(find.text(ttsVoiceNotDownloadedHint), findsOneWidget);
    expect(repeatOn(tester), isFalse);
  }, variant: android);

  testWidgets('음성이 있는데 실패하면 다시 눌러 달라고 한다', (tester) async {
    installed = true;
    await pump(tester);
    await tapKey(tester, 'speak-text');
    await fail(tester);
    expect(find.text(ttsFailedHint), findsOneWidget);
  }, variant: android);

  testWidgets('내가 멈춘 뒤에 늦게 온 실패는 알리지 않는다', (tester) async {
    await pump(tester);
    await tapKey(tester, 'repeat-text');
    await tapKey(tester, 'repeat-text');
    await fail(tester);
    expect(find.text(ttsVoiceNotDownloadedHint), findsNothing);
    expect(find.text(ttsFailedHint), findsNothing);
  }, variant: android);

  testWidgets('끝까지 읽은 뒤에 온 실패는 알리지 않는다', (tester) async {
    await pump(tester);
    await tapKey(tester, 'speak-text');
    await _event('speak.onComplete');
    await fail(tester);
    expect(find.text(ttsVoiceNotDownloadedHint), findsNothing);
  }, variant: android);

  testWidgets('아이폰에는 없는 물음이라 묻지 않는다', (tester) async {
    expect(await ttsVoiceNotDownloaded(FlutterTts(), 'zh-CN', android: false),
        isFalse);
    expect(await ttsVoiceNotDownloaded(FlutterTts(), 'zh-CN', android: true),
        isTrue);
  });
}
