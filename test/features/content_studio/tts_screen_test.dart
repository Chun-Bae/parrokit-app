// 음성 만들기 화면(정리 잡 반복 394).
//
// 글을 적고 엔진·목소리를 골라 음성을 만드는 화면이다(`tts_screen` 720줄,
// 282줄 가운데 하나만 돌았다). 화면의 상태(`TtsProvider`)는 이미 묶여 있지만
// 화면이 그것을 제대로 잇는지는 본 적이 없다 — 예상 패롯이 고른 엔진의 값인지,
// 모자랄 때 누르기 전에 알리는지, 만드는 동안 단추가 꺼지는지.
//
// 가짜 없이 진짜 `TtsProvider`를 쓰고 서버만 흉내 낸다. 음성을 실제로 만든 뒤의
// 일(듣기·자막으로 보내기)은 소리 플레이어가 있어야 해서 여기서는 안 본다.
//
// 실행: flutter test test/features/content_studio/tts_screen_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/content/parrot_cost_text.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_hub_provider.dart';
import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/data/repositories/tts_voice_cache.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/usecases/generate_tts_usecase.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/screens/tts_screen.dart';
import 'package:parrokit/features/content-studio/tts/presentation/tts_provider_text.dart';
import 'package:parrokit/features/content-studio/tts/presentation/widgets/tts_slider_preview.dart';

class _Wallet extends ChangeNotifier implements UserProvider {
  _Wallet(this.coins);

  @override
  AppUser? get currentUser => null;

  @override
  int coins;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

class _Server implements TtsGenerationRepository {
  final calls = <Map<String, Object?>>[];
  Object? failWith;
  Completer<String>? hold;
  bool voicesFail = false;
  int voiceCalls = 0;
  List<Map<String, dynamic>> voices = const [];

  @override
  Future<String> generateTts({
    required String text,
    required String language,
    TtsProviderType provider = TtsProviderType.google,
    String? voiceId,
    String? modelId,
    double? speakingRate,
    double? pitch,
    ElevenLabsVoiceSettings? elevenLabsSettings,
    bool serverCharge = false,
    void Function(int chargedParrots)? onCharged,
  }) async {
    calls.add({
      'text': text,
      'language': language,
      'provider': provider,
      'voiceId': voiceId,
      'serverCharge': serverCharge,
    });
    if (failWith != null) throw failWith!;
    return hold!.future;
  }

  @override
  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async {
    voiceCalls++;
    if (voicesFail) throw StateError('INTERNAL 목록 못 읽음');
    return voices;
  }
}

/// ElevenLabs 목소리 목록만 주는 서버(캐시를 채울 때 쓴다).
class _ElevenVoices implements TtsRemoteDataSource {
  @override
  Future<List<Map<String, dynamic>>> listElevenLabsVoices() async => [
        {'voice_id': 'v-rachel', 'name': 'Rachel', 'category': 'premade'},
      ];

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late _Server server;
  late _Wallet wallet;
  late TtsProvider tts;
  late StudioHubProvider hub;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    wallet = _Wallet(100);
    tts =
        TtsProvider(userProvider: wallet, useCase: GenerateTtsUseCase(server));
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: wallet),
        ChangeNotifierProvider<TtsProvider>.value(value: tts),
        ChangeNotifierProvider<StudioHubProvider>(
            create: (_) => hub = StudioHubProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const Scaffold(body: TtsScreen()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  // `FilledButton.icon`은 FilledButton의 하위 꼴이라 byType으로는 안 잡힌다.
  final anyFilledButton = find.byWidgetPredicate((w) => w is FilledButton);

  FilledButton makeButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.ancestor(of: find.text('음성 만들기'), matching: anyFilledButton));

  const sentence = 'Could you give me a hand with this box, please?';

  group('처음 열었을 때', () {
    testWidgets('글이 비어 있어 단추가 꺼져 있고 까닭을 적는다', (tester) async {
      await open(tester);

      expect(find.text('읽을 글'), findsOneWidget);
      expect(find.text('0 / $maxTtsTextLength'), findsOneWidget);
      expect(find.text(ttsNeedsTextMessage), findsOneWidget);
      // 적기 전에는 얼마가 드는지부터 알린다(12-26).
      expect(find.text('$googleTtsCharsPerParrot자에 1 패롯'), findsOneWidget);
      expect(makeButton(tester).onPressed, isNull);
      expect(find.byKey(const ValueKey('tts-short-line')), findsNothing);
      // 만든 음성이 없으면 그것으로 할 일도 없다.
      expect(find.text('만든 음성으로 할 일'), findsNothing);
    });

    testWidgets('Google Cloud가 골라져 있고 그 설명과 설정이 보이며, 목소리 목록을 한 번 읽는다',
        (tester) async {
      await open(tester);

      expect(tts.providerType, TtsProviderType.google);
      expect(
          find.text(ttsProviderBlurb(TtsProviderType.google)), findsOneWidget);
      expect(find.byKey(const ValueKey('google_options')), findsOneWidget);
      expect(find.text('언어'), findsOneWidget);
      expect(find.text('기본 목소리'), findsOneWidget);
      expect(server.voiceCalls, 1);
    });
  });

  group('글을 적으면', () {
    testWidgets('글자 수와 예상 패롯이 바뀌고 단추가 켜진다', (tester) async {
      await open(tester);
      await type(tester, sentence);

      expect(tts.text, sentence);
      expect(
          find.text('${sentence.length} / $maxTtsTextLength'), findsOneWidget);
      expect(tts.estimatedCost, greaterThan(0));
      expect(find.text('예상 ${tts.estimatedCost} 패롯'), findsOneWidget);
      expect(find.text(ttsNeedsTextMessage), findsNothing);
      expect(makeButton(tester).onPressed, isNotNull);
    });

    testWidgets('빈칸뿐이면 단추는 꺼진 그대로다', (tester) async {
      await open(tester);
      await type(tester, '     ');

      expect(makeButton(tester).onPressed, isNull);
      expect(find.text(ttsNeedsTextMessage), findsOneWidget);
    });

    testWidgets('글자 수 한도는 $maxTtsTextLength자다', (tester) async {
      await open(tester);

      expect(tester.widget<TextField>(find.byType(TextField).first).maxLength,
          maxTtsTextLength);
    });
  });

  group('엔진 고르기', () {
    testWidgets('엔진을 바꾸면 그 엔진의 설명과 설정으로 바뀐다', (tester) async {
      await open(tester);

      await tapText(tester, 'ElevenLabs');
      expect(tts.providerType, TtsProviderType.elevenlabs);
      expect(find.text(ttsProviderBlurb(TtsProviderType.elevenlabs)),
          findsOneWidget);
      expect(find.byKey(const ValueKey('elevenlabs_options')), findsOneWidget);
      expect(find.byKey(const ValueKey('google_options')), findsNothing);
      expect(find.text('모델'), findsOneWidget);

      await tapText(tester, 'Gemini');
      expect(tts.providerType, TtsProviderType.gemini);
      expect(
          find.text(ttsProviderBlurb(TtsProviderType.gemini)), findsOneWidget);
      expect(find.byKey(const ValueKey('gemini_options')), findsOneWidget);
      expect(find.text('목소리'), findsOneWidget);
    });

    testWidgets('예상 패롯은 고른 엔진의 값이다(Google이 가장 적고 ElevenLabs가 가장 많다)',
        (tester) async {
      await open(tester);
      await type(tester, sentence * 3);

      final costs = <TtsProviderType, int>{};
      for (final (name, type) in [
        ('Google Cloud', TtsProviderType.google),
        ('Gemini', TtsProviderType.gemini),
        ('ElevenLabs', TtsProviderType.elevenlabs),
      ]) {
        await tapText(tester, name);
        costs[type] = tts.estimatedCost;
        expect(find.text('예상 ${tts.estimatedCost} 패롯'), findsOneWidget,
            reason: name);
      }
      expect(costs[TtsProviderType.google]!,
          lessThan(costs[TtsProviderType.gemini]!));
      expect(costs[TtsProviderType.gemini]!,
          lessThan(costs[TtsProviderType.elevenlabs]!));
    });
  });

  group('패롯이 모자랄 때', () {
    testWidgets('누르기 전에 몇 개가 더 있어야 하는지 적는다', (tester) async {
      wallet.coins = 0;
      await open(tester);
      await type(tester, sentence);

      final line = parrotShortfallLine(cost: tts.estimatedCost, coins: 0);
      expect(line, isNotNull);
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('tts-short-line')))
              .data,
          line);
    });

    testWidgets('넉넉하면 그 줄이 없다', (tester) async {
      await open(tester);
      await type(tester, sentence);

      expect(find.byKey(const ValueKey('tts-short-line')), findsNothing);
    });

    testWidgets('그래도 누르면 서버를 부르지 않는다', (tester) async {
      wallet.coins = 0;
      await open(tester);
      await type(tester, sentence);
      await tester.tap(find.text('음성 만들기'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(server.calls, isEmpty);
      expect(tts.isGenerating, isFalse);
    });
  });

  group('음성 만들기를 누르면', () {
    testWidgets('적은 글·언어·엔진을 서버에 보내고(서버가 패롯을 깎는다), 만드는 동안 단추가 꺼진다',
        (tester) async {
      server.hold = Completer<String>();
      await open(tester);
      await type(tester, sentence);
      await tester.tap(find.text('음성 만들기'));
      await tester.pump();

      expect(server.calls, hasLength(1));
      expect(server.calls.single, {
        'text': sentence,
        'language': tts.language,
        'provider': TtsProviderType.google,
        // 안 골랐으면 서버가 기본 목소리를 고르게 비워 보낸다.
        'voiceId': null,
        'serverCharge': true,
      });
      expect(tts.isGenerating, isTrue);
      expect(makeButton(tester).onPressed, isNull);
      expect(
          find.descendant(
              of: anyFilledButton,
              matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);

      // 만드는 동안 또 눌러도 한 번만 간다.
      await tester.tap(find.text('음성 만들기'), warnIfMissed: false);
      await tester.pump();
      expect(server.calls, hasLength(1));
    });

    testWidgets('고른 엔진으로 보낸다', (tester) async {
      server.hold = Completer<String>();
      await open(tester);
      await type(tester, sentence);
      await tapText(tester, 'Gemini');
      await tester.tap(find.text('음성 만들기'));
      await tester.pump();

      expect(server.calls.single['provider'], TtsProviderType.gemini);
    });

    testWidgets('못 만들면 까닭을 적고 단추가 다시 켜진다', (tester) async {
      server.failWith = StateError('INTERNAL 서버 넘어짐');
      await open(tester);
      await type(tester, sentence);
      await tester.tap(find.text('음성 만들기'));
      await tester.pumpAndSettle();

      expect(tts.errorMessage, isNotNull);
      expect(find.text(tts.errorMessage!), findsOneWidget);
      expect(makeButton(tester).onPressed, isNotNull);
      expect(find.text('만든 음성으로 할 일'), findsNothing);
    });
  });

  group('목소리 설정', () {
    // 고른 목소리의 성별은 목록에서 이름으로 찾아 붙인다(정리 잡 반복 454).
    testWidgets('고른 목소리는 목록의 성별을 붙여 짧게 적고, 목록에 없으면 이름 끝만', (tester) async {
      server.voices = const [
        {'name': 'en-US-Wavenet-A', 'ssmlGender': 'FEMALE'},
        {'name': 'en-US-Wavenet-B', 'ssmlGender': 'MALE'},
      ];
      await open(tester);
      // 안 골랐어도 실제로 읽을 목소리를 적는다.
      expect(tts.voiceId, isEmpty);
      expect(find.text('여성 A'), findsOneWidget);
      expect(find.text('기본 목소리'), findsNothing);

      tts.updateVoiceId('en-US-Wavenet-B');
      await tester.pumpAndSettle();
      expect(find.text('남성 B'), findsOneWidget);

      tts.updateVoiceId('en-US-Wavenet-A');
      await tester.pumpAndSettle();
      expect(find.text('여성 A'), findsOneWidget);

      tts.updateVoiceId('en-US-Wavenet-Z');
      await tester.pumpAndSettle();
      expect(find.text('Z'), findsOneWidget);
    });

    testWidgets('언어 줄을 누르면 언어 고르기 창이 뜬다', (tester) async {
      await open(tester);
      await tapText(tester, '언어');

      expect(find.text('언어 고르기'), findsOneWidget);
    });

    testWidgets('Gemini의 모델·목소리 줄은 제 고르기 창을 띄운다', (tester) async {
      await open(tester);
      await tapText(tester, 'Gemini');

      await tapText(tester, '모델');
      expect(find.text('모델 고르기'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await tapText(tester, '목소리');
      expect(find.text('목소리 고르기'), findsOneWidget);
    });

    testWidgets('ElevenLabs의 모델 줄은 제 고르기 창을 띄운다', (tester) async {
      await open(tester);
      await tapText(tester, 'ElevenLabs');
      await tapText(tester, '모델');

      expect(find.text('모델 고르기'), findsOneWidget);
    });

    testWidgets('목소리 목록을 못 읽으면 그렇게 적고, 그래도 만들 수 있다고 알린다', (tester) async {
      server.voicesFail = true;
      await open(tester);

      expect(tts.voicesFailed, isTrue);
      expect(find.text('목록을 불러오지 못했어요'), findsOneWidget);
      expect(find.text(ttsDefaultVoiceNotice), findsOneWidget);
    });
  });

  group('자세한 설정', () {
    /// 그 이름의 미끄럼 막대 오른쪽 끝을 누른다.
    Future<void> slideToMax(WidgetTester tester, String label) async {
      final slider = find.ancestor(
          of: find.text(label), matching: find.byType(TtsSliderPreview));
      final track = tester.getRect(
          find.descendant(of: slider, matching: find.byType(GestureDetector)));
      await tester.tapAt(Offset(track.right - 0.01, track.center.dy));
      await tester.pumpAndSettle();
    }

    testWidgets('접혀 있다가 누르면 Google의 속도·높낮이 막대가 나오고, 움직이면 그 값이 바뀐다',
        (tester) async {
      await open(tester);
      expect(find.text('속도'), findsNothing);

      await tapText(tester, '자세한 설정');
      expect(find.text('속도'), findsOneWidget);
      expect(find.text('목소리 높낮이'), findsOneWidget);

      await slideToMax(tester, '속도');
      expect(tts.speakingRate, closeTo(4.0, 1e-3));
      await slideToMax(tester, '목소리 높낮이');
      expect(tts.pitch, closeTo(20.0, 1e-2));
    });

    testWidgets('ElevenLabs는 막대 셋과 또렷하게 키우기 스위치가 나온다', (tester) async {
      await open(tester);
      await tapText(tester, 'ElevenLabs');
      await tapText(tester, '자세한 설정');

      for (final label in ['또박또박 말하기', '목소리 닮기', '감정 살리기', '또렷하게 키우기']) {
        expect(find.text(label), findsOneWidget);
      }
      await slideToMax(tester, '또박또박 말하기');
      expect(tts.elevenLabsStability, closeTo(1.0, 1e-3));
      await slideToMax(tester, '목소리 닮기');
      expect(tts.elevenLabsSimilarityBoost, closeTo(1.0, 1e-3));
      await slideToMax(tester, '감정 살리기');
      expect(tts.elevenLabsStyle, closeTo(1.0, 1e-3));

      final before = tts.elevenLabsUseSpeakerBoost;
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tts.elevenLabsUseSpeakerBoost, !before);
    });
  });

  // 만든 뒤에 할 일과 허브에 알리기(정리 잡 반복 486).
  group('만든 뒤', () {
    Future<void> generate(WidgetTester tester, String path) async {
      server.hold = Completer<String>();
      await open(tester);
      await type(tester, sentence);
      await tester.tap(find.text('음성 만들기'));
      await tester.pump();
      server.hold!.complete(path);
      await tester.pumpAndSettle();
    }

    testWidgets('할 일 칸이 나오고, 클립 만들기는 그 파일을 자막 쪽으로 넘긴다', (tester) async {
      await generate(tester, '/tmp/made.mp3');
      expect(find.text('만든 음성으로 할 일'), findsOneWidget);
      expect(hub.pendingCaptionFilePath, isNull);

      await tester.tap(find.byKey(const ValueKey('tts-make-clip')));
      await tester.pump();
      expect(hub.pendingCaptionFilePath, '/tmp/made.mp3');
    });

    testWidgets("만든 뒤에도 '음성 만들기'로 바로 다시 만든다", (tester) async {
      await generate(tester, '/tmp/made.mp3');
      server.hold = Completer<String>();
      await tester.ensureVisible(find.text('음성 만들기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('음성 만들기'));
      await tester.pump();
      server.hold!.complete('/tmp/again.mp3');
      await tester.pumpAndSettle();
      expect(tts.generatedFilePath, '/tmp/again.mp3');
    });

    testWidgets('허브에는 글을 적거나 만든 음성이 있을 때만 있다고 알린다', (tester) async {
      await open(tester);
      expect(hub.hasUnsavedWork, isFalse);
      await type(tester, sentence);
      expect(hub.hasUnsavedWork, isTrue);
      await type(tester, '   ');
      expect(hub.hasUnsavedWork, isFalse, reason: '빈칸뿐이면 없는 것');
    });
  });

  // ElevenLabs·Gemini의 목소리·모델 줄에 보이는 이름(정리 잡 반복 487).
  // 고른 것이 목록에 없을 때 무엇을 보이는지가 안 돌았다.
  group('엔진별 목소리 이름표', () {
    testWidgets('ElevenLabs: 안 골랐으면 기본, 아직 모르면 고른 목소리, 목록에 있으면 이름',
        (tester) async {
      await open(tester);
      await tapText(tester, 'ElevenLabs');
      Finder inEleven(String text) => find.descendant(
          of: find.byKey(const ValueKey('elevenlabs_options')),
          matching: find.text(text));
      expect(inEleven('기본 목소리'), findsOneWidget);

      tts.updateVoiceId('v-rachel');
      await tester.pumpAndSettle();
      // 목록을 아직 안 읽었으면(이 파일에서 처음) 뜻 모를 id 대신 이렇게 적는다.
      expect(TtsVoiceCache().elevenLabsVoices, isNull);
      expect(inEleven('고른 목소리'), findsOneWidget);

      await tester.runAsync(
          () => TtsVoiceCache().fetchElevenLabsVoicesIfNeeded(_ElevenVoices()));
      // 다시 그리게 한 번 바꿨다 되돌린다.
      tts.updateVoiceId('');
      tts.updateVoiceId('v-rachel');
      await tester.pumpAndSettle();
      expect(inEleven('Rachel'), findsOneWidget);

      tts.updateVoiceId('v-gone');
      await tester.pumpAndSettle();
      expect(inEleven('고른 목소리'), findsOneWidget, reason: '목록에 없는 것');

      // 안 골랐으면 고르기 창이 체크해 두는 첫 목소리이고, 그대로 서버에 보낸다.
      tts.updateVoiceId('');
      await tester.pumpAndSettle();
      expect(inEleven('Rachel'), findsOneWidget);
      server.hold = Completer<String>();
      await type(tester, sentence);
      await tester.tap(find.text('음성 만들기'));
      await tester.pump();
      expect(server.calls.single['voiceId'], 'v-rachel');
    });

    testWidgets('Gemini: 안 골랐으면 Aoede, 모르는 목소리·모델은 목록의 첫 것', (tester) async {
      await open(tester);
      await tapText(tester, 'Gemini');
      Finder inGemini(String text) => find.descendant(
          of: find.byKey(const ValueKey('gemini_options')),
          matching: find.text(text));
      expect(inGemini('Aoede'), findsOneWidget);

      tts.updateVoiceId('Puck');
      await tester.pumpAndSettle();
      expect(inGemini('Puck'), findsOneWidget);

      tts.updateVoiceId('Nobody');
      tts.updateModelId('no-such-model');
      await tester.pumpAndSettle();
      expect(inGemini(geminiVoices.first.name), findsOneWidget);
      expect(inGemini(geminiModels.first.name), findsOneWidget);
    });
  });

  // 화면 밖에서 바뀐 것을 따르는 곳(정리 잡 반복 488).
  group('바깥 변화 따르기', () {
    // 도우미가 대본을 넣으면(chatbot_action_apply → tts.updateText) 입력칸이
    // 그 글로 바뀌고 커서는 끝에 간다. 안 따르면 대본을 넣었는데 칸이 빈다.
    testWidgets('글이 바깥에서 바뀌면 입력칸이 그 글로 바뀌고 커서는 끝에 간다', (tester) async {
      await open(tester);
      tts.updateText('Script from the assistant');
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.controller!.text, 'Script from the assistant');
      expect(field.controller!.selection,
          const TextSelection.collapsed(offset: 25));
      expect(makeButton(tester).onPressed, isNotNull, reason: '이제 만들 수 있다');
    });

    // 목록이 비어 있을 때 목소리 줄을 누르면 다시 읽으며 창을 연다(실패 뒤에도).
    testWidgets('목소리 목록이 비었으면 목소리 줄을 누를 때 다시 읽는다', (tester) async {
      server.voicesFail = true;
      await open(tester);
      final before = server.voiceCalls;
      server.voicesFail = false;

      await tester.tap(find.text('목소리'));
      await tester.pumpAndSettle();
      expect(server.voiceCalls, before + 1);
    });

    testWidgets('목소리 목록이 있으면 누를 때 다시 읽지 않는다', (tester) async {
      server.voices = const [
        {'name': 'en-US-Wavenet-A', 'ssmlGender': 'FEMALE'},
      ];
      await open(tester);
      final before = server.voiceCalls;
      await tester.tap(find.text('목소리'));
      await tester.pumpAndSettle();
      expect(server.voiceCalls, before);
    });
  });
}
