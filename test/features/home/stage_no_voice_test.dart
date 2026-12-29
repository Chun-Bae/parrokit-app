// 무대에서 그 언어 음성이 기기에 없을 때(5차 367).
//
// 전에는 아무 말 없이 돌아와서, 듣기를 켜도 앵무새가 소리를 내지 않는 것이
// 고장인지 기기에 음성이 없는 것인지 알 수 없었다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart'
    show ttsNoVoiceHint, ttsVoiceNotDownloadedHint, voiceDownloadLabel;
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    StageMemory.forgetAll();
    SharedPreferences.setMockInitialValues(
        {'parrokit.speaking.auto_listen.v1.guest': false});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: '안녕하세요!');
    // 이 기기에는 영어 음성이 없다고 답한다.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
            (call) async => call.method == 'isLanguageAvailable' ? false : 1);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), null);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: scaffoldMessengerKey,
      home: const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body:
              SingleChildScrollView(child: StagePreviewScreen(embedded: true)),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> turnOnListening(WidgetTester tester) async {
    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('음성이 없으면 까닭을 알린다', (tester) async {
    await open(tester);
    await turnOnListening(tester);
    expect(find.text(ttsNoVoiceHint), findsOneWidget);

    // 받는 화면으로 바로 갈 수 있다(손님 눈 목록 43 '터3', 12-27).
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(systemSettingsChannel, (call) async {
      opened.add(call.method);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(systemSettingsChannel, null));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text(voiceDownloadLabel));
    expect(opened, ['openVoiceDownload']);
  });

  testWidgets('다음 문장으로 넘어가도 되풀이하지 않고, 듣기를 다시 켜면 또 알린다', (tester) async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'See you.', translation: '또 봐요.');
    await open(tester);
    await turnOnListening(tester);
    expect(find.text(ttsNoVoiceHint), findsOneWidget);

    // 첫 안내를 치우고 다음 문장으로 넘긴다.
    scaffoldMessengerKey.currentState!.removeCurrentSnackBar();
    await tester.pump();
    expect(find.text(ttsNoVoiceHint), findsNothing);

    await tester.tap(find.byTooltip('다음 문장'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(ttsNoVoiceHint), findsNothing);

    await tester.tap(find.byTooltip('듣기 모드 끄기'));
    await tester.pump();
    await turnOnListening(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(ttsNoVoiceHint), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 구글 음성은 받지 않은 언어도 '있다'고 답하고, 인터넷이 없으면 읽기를 시작한
  // 뒤에 실패만 온다. 전에는 앵무새가 입만 움직이고 까닭을 말하지 않았다(손님 눈
  // 목록 26 '노2', 12-25).
  testWidgets('음성을 아직 못 받아 읽기에 실패하면 한 번 알린다', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'),
            (call) async => switch (call.method) {
                  'isLanguageAvailable' => true,
                  'isLanguageInstalled' => false,
                  _ => 1,
                });
    Future<void> fail() async {
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(const MethodCall(
            'speak.onError', 'Error from TextToSpeech (speak) - -7')),
        (_) {},
      );
      await tester.pump();
      await tester.pump();
    }

    await open(tester);
    await turnOnListening(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(ttsVoiceNotDownloadedHint), findsNothing);
    await fail();
    expect(find.text(ttsVoiceNotDownloadedHint), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
