// 음성 만들기를 처음 써 보는 사람(손님 눈 목록 33 '흐2', 12-26).
//
// - 영어·한국어·일본어 말고는 '기본 목소리'로 한 번도 만들 수 없었다
// - 언어가 영어인 채 한국어 글을 만들면 패롯은 들고 못 쓸 소리가 나왔다
// - 이모지가 든 긴 글을 붙여 넣으면 칸이 말없이 비었다
// - 앱이 꺼지면 글만 남고 고른 목소리와 만든 음성은 사라졌다
//
// 실행: flutter test test/features/content_studio/tts_first_visit_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_layout.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_google_models.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/usecases/generate_tts_usecase.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/tts/presentation/screens/tts_screen.dart';
import 'package:parrokit/features/content-studio/tts/presentation/voice_choice_store.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', parrots: 100);
  @override
  int get coins => 100;
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

class _Server implements TtsGenerationRepository {
  final sent = <({String language, String? voiceId})>[];
  final asked = <String>[];
  bool voicesFail = false;
  String made = '/tmp/made.mp3';

  static const voices = {
    'cmn-CN': [
      'cmn-CN-Wavenet-A',
      'cmn-CN-Standard-D',
      'cmn-CN-Standard-A',
      'cmn-CN-Chirp3-HD-A',
    ],
    'fr-FR': ['fr-FR-Standard-G', 'fr-FR-Standard-F'],
    'en-US': ['en-US-Standard-C', 'en-US-Wavenet-A'],
    'ko-KR': ['ko-KR-Standard-A'],
  };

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
    sent.add((language: language, voiceId: voiceId));
    return made;
  }

  @override
  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async {
    asked.add(languageCode);
    if (voicesFail) throw StateError('목록 실패');
    return [
      for (final name in voices[languageCode] ?? const <String>[])
        {'name': name, 'ssmlGender': 'FEMALE'},
    ];
  }
}

void main() {
  late _Server server;
  late TtsProvider tts;

  TtsProvider newProvider() =>
      TtsProvider(userProvider: _User(), useCase: GenerateTtsUseCase(server));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    tts = newProvider();
  });

  group('기본 목소리', () {
    test('안 골랐으면 목록의 자연스러운 목소리를 보낸다', () async {
      tts
        ..updateText('你好')
        ..updateLanguage('cmn-CN');
      await tts.fetchAvailableVoices();
      await tts.generateTts();
      expect(server.sent.single,
          (language: 'cmn-CN', voiceId: 'cmn-CN-Wavenet-A'));
      expect(tts.voiceId, isEmpty, reason: '고른 것으로 남기지는 않는다');
      expect(tts.googleVoiceInUse, 'cmn-CN-Wavenet-A',
          reason: '화면이 적는 목소리와 보낸 목소리가 같다');
    });

    test('목록을 아직 안 받았으면 받아서 고른다', () async {
      tts
        ..updateText('Bonjour')
        ..updateLanguage('fr-FR');
      await tts.generateTts();
      expect(server.asked, ['fr-FR']);
      expect(server.sent.single.voiceId, 'fr-FR-Standard-F');
    });

    test('영어도 목록을 받았으면 자연스러운 목소리를 보낸다', () async {
      tts
        ..updateText('Hello')
        ..updateLanguage('en-US');
      await tts.fetchAvailableVoices();
      await tts.generateTts();
      expect(server.sent.single.voiceId, 'en-US-Wavenet-A');
    });

    test('목록이 없어도 서버가 아는 언어는 비워 보내고 새로 묻지 않는다', () async {
      tts
        ..updateText('Hello')
        ..updateLanguage('en-US');
      await tts.generateTts();
      expect(server.sent.single.voiceId, isNull);
      expect(server.asked, isEmpty);
    });

    test('목록을 못 받아도 만들기는 한다', () async {
      server.voicesFail = true;
      tts
        ..updateText('你好')
        ..updateLanguage('cmn-CN');
      await tts.generateTts();
      expect(server.sent.single.voiceId, isNull);
    });

    test('앱과 서버가 아는 언어가 같다', () {
      final source = File('functions/src/ttsVoice.ts').readAsStringSync();
      for (final language in supportedTtsLanguages) {
        final code = language.ttsCode;
        expect(source.contains('"$code-Standard-A"'),
            serverKnowsDefaultVoice(code),
            reason: code);
      }
    });
  });

  test('언어를 바꾸면 옛 언어의 목소리를 비운다(목록을 못 받아도)', () async {
    tts
      ..updateLanguage('en-US')
      ..updateVoiceId('en-US-Wavenet-A')
      ..updateLanguage('ko-KR');
    expect(tts.voiceId, isEmpty);
  });

  group('글에 맞는 언어', () {
    List<String> fits(String text, String code) =>
        [for (final l in ttsLanguagesFor(text, ttsCode: code)) l.name];

    test('영어 목소리에 한국어·일본어·한자 글', () {
      expect(fits('오늘 날씨가 참 좋네요.', 'en-US'), ['한국어']);
      expect(fits('水をください。', 'en-US'), ['일본어']);
      expect(fits('你好', 'en-US'), ['중국어', '일본어']);
    });

    test('한국어 목소리에 영어 글', () {
      expect(fits('Could you give me a hand?', 'ko-KR'), ['영어']);
    });

    test('맞거나 알 수 없으면 아무 말 안 한다', () {
      expect(fits('Hola, encantado de conocerte.', 'es-ES'), isEmpty);
      expect(fits('Hola, encantado de conocerte.', 'en-US'), isEmpty);
      expect(fits('你好', 'ja-JP'), isEmpty);
      expect(
          fits('오늘 배울 표현은 “Could you give me a hand?”예요.', 'en-US'), isEmpty);
      expect(fits('OK', 'ko-KR'), isEmpty);
      expect(fits('', 'ko-KR'), isEmpty);
      expect(fits('123 😀', 'ko-KR'), isEmpty);
    });
  });

  group('긴 글', () {
    test('이모지가 든 긴 글도 한도까지 받고, 이모지를 반으로 자르지 않는다', () {
      tts.updateText('😀${'a' * 300}');
      expect(tts.text, '😀${'a' * (maxTtsTextLength - 2)}');
      tts.updateText('${'a' * (maxTtsTextLength - 1)}😀끝');
      expect(tts.text, 'a' * (maxTtsTextLength - 1));
    });
  });

  group('고른 것 남기기', () {
    test('엔진마다 고른 것이 그대로 돌아온다', () {
      tts
        ..updateLanguage('ja-JP')
        ..updateVoiceId('ja-JP-Wavenet-B')
        ..updateSpeakingRate(1.5)
        ..updatePitch(-3)
        ..updateProviderType(TtsProviderType.gemini)
        ..updateVoiceId('Kore');
      final saved = jsonDecode(jsonEncode(tts.choices)) as Map<String, dynamic>;

      final next = newProvider()..applyChoices(saved);
      expect(next.providerType, TtsProviderType.gemini);
      expect(next.voiceId, 'Kore');
      expect(next.language, 'ja-JP');
      next.updateProviderType(TtsProviderType.google);
      expect(next.voiceId, 'ja-JP-Wavenet-B');
      expect(next.speakingRate, 1.5);
      expect(next.pitch, -3);
    });

    test('모르는 엔진·언어·모델은 처음 값으로 둔다', () {
      tts.applyChoices({
        'provider': 'gone',
        'language': 'xx-XX',
        'gemini': {'modelId': 'gone', 'voiceId': 3},
      });
      expect(tts.providerType, TtsProviderType.google);
      expect(tts.language, defaultTtsLanguageCode);
      tts.updateProviderType(TtsProviderType.gemini);
      expect(tts.modelId, isNull);
      expect(tts.voiceId, isEmpty);
    });

    test('배우는 언어를 바꿨으면 언어와 구글 목소리만 뺀다', () async {
      final before = AppConfig.homeLanguage;
      addTearDown(() => AppConfig.homeLanguage = before);
      AppConfig.homeLanguage = '영어';
      tts
        ..updateVoiceId('en-US-Wavenet-A')
        ..updateSpeakingRate(1.5);
      await saveVoiceChoices('me', tts.choices);
      expect((await loadVoiceChoices('me'))!['language'], tts.language);
      expect(await loadVoiceChoices('other'), isNull);

      AppConfig.homeLanguage = '일본어';
      final saved = (await loadVoiceChoices('me'))!;
      expect(saved.containsKey('language'), isFalse);
      final next = newProvider()..applyChoices(saved);
      expect(next.voiceId, isEmpty);
      expect(next.speakingRate, 1.5);
      expect(next.language, 'ja-JP');
    });
  });

  group('화면', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(440, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider<UserProvider>(create: (_) => _User()),
          ChangeNotifierProvider<TtsProvider>.value(value: tts),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: TtsScreen()),
        ),
      ));
      await tester.pumpAndSettle();
    }

    /// 화면을 닫고 새로 연다(앱이 꺼졌다 켜진 것처럼 상태도 새것).
    Future<void> reopen(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      server = _Server();
      tts = newProvider();
      await open(tester);
    }

    testWidgets('한국어 글을 적으면 한국어로 바꾸기가 뜨고, 누르면 목소리 목록까지 바뀐다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '오늘 날씨가 참 좋네요.');
      await tester.pumpAndSettle();
      await tester.tap(find.text('한국어로 바꾸기'));
      await tester.pumpAndSettle();

      expect(tts.language, 'ko-KR');
      expect(server.asked.last, 'ko-KR');
      expect(find.textContaining('로 바꾸기'), findsNothing);
      expect(find.text('한국어 (ko-KR)'), findsOneWidget);
    });

    testWidgets('글을 보고 읽는 엔진에는 바꾸기를 띄우지 않는다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '오늘 날씨가 참 좋네요.');
      await tester.tap(find.text('Gemini'));
      await tester.pumpAndSettle();
      expect(find.textContaining('로 바꾸기'), findsNothing);
      expect(find.text('60자에 1 패롯'), findsNothing, reason: '적은 뒤에는 예상 값');
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      expect(find.text('60자에 1 패롯'), findsOneWidget);
    });

    testWidgets('긴 글을 붙여 넣으면 한도까지 들어가고 글자 수가 빨개진다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '😀${'a' * 300}');
      await tester.pumpAndSettle();
      final count =
          tester.widget<Text>(find.byKey(const ValueKey('tts-length')));
      expect(count.data, '$maxTtsTextLength / $maxTtsTextLength');
      expect(count.style!.color, AppTheme.light.colorScheme.error);
    });

    testWidgets('쓰다 꺼지면 글과 고른 목소리, 만든 음성이 그대로 돌아온다', (tester) async {
      final file =
          File('${Directory.systemTemp.createTempSync('voice').path}/made.mp3')
            ..writeAsStringSync('소리');
      addTearDown(() => file.parent.deleteSync(recursive: true));
      server.made = file.path;
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '你好');
      tts
        ..updateLanguage('cmn-CN')
        ..updateVoiceId('cmn-CN-Wavenet-A');
      await tester.pumpAndSettle();
      await tester.tap(find.text('음성 만들기'));
      await tester.pumpAndSettle();

      await reopen(tester);

      expect(tts.text, '你好');
      expect(tts.language, 'cmn-CN');
      expect(tts.voiceId, 'cmn-CN-Wavenet-A');
      expect(tts.generatedFilePath, file.path);
      expect(server.sent, isEmpty);
      expect(find.text('만든 음성으로 할 일'), findsOneWidget);
      // 들을 것이 있으니 미리 듣기 칸이 있다.
      expect(find.text('미리 듣기'), findsOneWidget);
      expect(find.text('음성 생성 완료'), findsOneWidget);
    });

    // 만들기 전에는 '미리 듣기' 머리말과 빈 재생 칸('아직 만든 음성이 없어요')이
    // 늘 있었다. 그 자리 때문에 처음 열면 '음성 만들기' 단추가 아래 탭 줄 밑에
    // 깔려 있었다(에뮬레이터, 12-28).
    // 흔한 크기의 폰(360×800)에서 '음성 만들기' 단추가 아래 탭 줄에 반쯤
    // 가려져 있었다 - 빈 글 칸이 일곱 줄 높이였다(에뮬레이터, 12-28).
    testWidgets('360×800 폰에서 처음부터 만들기 단추가 탭 줄 위에 다 보인다', (tester) async {
      await open(tester);
      // 만들기 화면 위쪽 줄(상태 줄 + 제목 줄)을 뺀 높이로 본다.
      tester.view.physicalSize = const Size(360, 800 - 76);
      await tester.pumpAndSettle();

      final make = find.widgetWithText(InkWell, '음성 만들기').last;
      expect(tester.getRect(make).bottom,
          lessThanOrEqualTo(800 - 76 - kStudioSwitchBarSpace));
      expect(
          tester.widget<TextField>(find.byType(TextField).first).minLines, 4);
    });

    testWidgets('만든 음성이 없으면 미리 듣기 칸을 그리지 않는다', (tester) async {
      await open(tester);

      expect(find.text('미리 듣기'), findsNothing);
      expect(find.text('아직 만든 음성이 없어요'), findsNothing);
      expect(find.byKey(const ValueKey('tts-needs-text')), findsOneWidget);
      expect(find.text('음성 만들기'), findsWidgets);
    });

    testWidgets('만든 음성 파일이 없어졌으면 글과 목소리만 돌아온다', (tester) async {
      server.made = '/tmp/parrokit-no-such-voice.mp3';
      await open(tester);
      await tester.enterText(find.byType(TextField).first, 'Hello');
      await tester.pumpAndSettle();
      await tester.tap(find.text('음성 만들기'));
      await tester.pumpAndSettle();
      await reopen(tester);

      expect(tts.text, 'Hello');
      expect(tts.generatedFilePath, isNull);
      expect(find.text('만든 음성으로 할 일'), findsNothing);
      expect(find.text('미리 듣기'), findsNothing);
    });

    testWidgets('한 번 만든 목소리로 다음에 연다. 고르기만 한 것은 남기지 않는다', (tester) async {
      await open(tester);
      tts.updateVoiceId('en-US-Wavenet-A');
      await tester.pumpAndSettle();
      await reopen(tester);
      expect(tts.voiceId, isEmpty);

      tts
        ..updateText('Hello')
        ..updateVoiceId('en-US-Wavenet-A');
      await tts.generateTts();
      await tester.pumpAndSettle();
      // 다 쓰고 비웠다.
      tts.updateText('');
      await tester.pumpAndSettle();
      await reopen(tester);
      expect(tts.text, isEmpty);
      expect(tts.voiceId, 'en-US-Wavenet-A');
      expect(find.text('여성 A'), findsOneWidget);
    });
  });
}
