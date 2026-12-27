// 내 목소리를 다시 들어 보고 싶은 사람(손님 눈 목록 50 '흐3', 12-27).
//
// 틀리면
// - 녹음하는 동안 따라 말하기가 마이크를 뺏어 빈 녹음이 된다
// - 듣던 연습이 '못 말한 시도'로 적힌다
// - 창을 닫아도 녹음이 계속되거나 목소리 파일이 폰에 남는다
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/core/speech/my_voice.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/my_voice_row.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Voice implements MyVoice {
  MyVoiceStart answer = MyVoiceStart.ok;
  bool keeps = true;
  double loud = -12;
  final log = <String>[];
  Completer<bool>? playing;

  @override
  Future<MyVoiceStart> record() async {
    log.add('녹음');
    return answer;
  }

  @override
  Future<bool> stopRecording() async {
    log.add('녹음 끝');
    return keeps;
  }

  @override
  Future<double> level() async => loud;

  @override
  Future<bool> play() {
    log.add('내 목소리');
    return (playing = Completer<bool>()).future;
  }

  @override
  Future<void> stopPlaying() async {
    final now = playing;
    playing = null;
    if (now != null && !now.isCompleted) {
      log.add('멈춤');
      now.complete(false);
    }
  }

  void end() => playing!.complete(true);

  @override
  Future<void> dispose() async => log.add('지움');
}

void main() {
  late _Voice voice;
  late List<bool> holds;
  late Completer<bool> original;
  late int settings;
  late int originals;

  setUp(() {
    voice = _Voice();
    holds = [];
    settings = originals = 0;
  });

  Future<void> pump(WidgetTester tester, {bool here = true}) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: MyVoiceRow(
            here: here,
            voice: voice,
            playOriginal: () {
              originals++;
              return (original = Completer<bool>()).future;
            },
            onRecording: (on) async => holds.add(on),
            openSettings: () async {
              settings++;
              return true;
            },
          ),
        ),
      ));

  Finder key(String name) => find.byKey(ValueKey('my-voice-$name'));

  Future<void> tap(WidgetTester tester, String name) async {
    await tester.tap(key(name));
    await tester.pump();
    await tester.pump();
  }

  Future<void> recordOnce(WidgetTester tester) async {
    await tap(tester, 'record');
    await tester.pump(const Duration(milliseconds: 300));
    await tap(tester, 'stop');
  }

  testWidgets('녹음하고, 원래 소리 다음에 내 목소리를 듣는다', (tester) async {
    await pump(tester);
    await tap(tester, 'record');
    expect([...holds, ...voice.log], [true, '녹음']);
    expect(find.text('0:00'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        tester.widget<LinearProgressIndicator>(key('level')).value, isPositive);
    await tap(tester, 'stop');
    expect([...holds, ...voice.log], [true, false, '녹음', '녹음 끝']);
    expect(key('message'), findsNothing);

    await tap(tester, 'compare');
    expect((originals, voice.log.last), (1, '녹음 끝'));
    expect(find.text('멈추기'), findsOneWidget);
    original.complete(true);
    await tester.pump();
    expect(voice.log.last, '내 목소리');
    voice.end();
    await tester.pump();
    await tester.pump();
    expect(find.text('멈추기'), findsNothing);
  });

  testWidgets('원래 소리를 멈추면 내 목소리도 나지 않는다', (tester) async {
    await pump(tester);
    await recordOnce(tester);
    await tap(tester, 'compare');
    original.complete(false);
    await tester.pump();
    expect(voice.log, isNot(contains('내 목소리')));
    expect(find.text('멈추기'), findsNothing);

    // 듣는 중에 다시 눌러 멈춘 뒤, 늦게 온 끝이 내 목소리를 켜지 않는다.
    await tap(tester, 'compare');
    await tap(tester, 'compare');
    original.complete(true);
    await tester.pump();
    expect(voice.log, isNot(contains('내 목소리')));
  });

  testWidgets('다른 소리가 나면 내 목소리를 멈춘다', (tester) async {
    await pump(tester);
    await recordOnce(tester);
    await tap(tester, 'play');
    expect(voice.log.last, '내 목소리');
    await AudioFocus.instance.claim();
    await tester.pump();
    expect(voice.log.last, '멈춤');
    expect(find.text('내 목소리'), findsOneWidget);
  });

  testWidgets('마이크를 허락하지 않았으면 설정을 열어 준다', (tester) async {
    voice.answer = MyVoiceStart.denied;
    await pump(tester);
    await tap(tester, 'record');
    expect(holds, [true, false]);
    expect(find.text(myVoiceDeniedMessage), findsOneWidget);
    await tester.tap(key('settings'));
    expect(settings, 1);
    voice.answer = MyVoiceStart.ok;
    await tap(tester, 'record');
    expect(key('settings'), findsNothing);
    expect(key('stop'), findsOneWidget);
  });

  testWidgets('조용하면 알리되 들을 수는 있고, 너무 짧으면 다시 녹음하게 둔다', (tester) async {
    voice.loud = -60;
    await pump(tester);
    await recordOnce(tester);
    expect(find.text(speechSilentMessage), findsOneWidget);
    expect(key('play'), findsOneWidget);

    voice.keeps = false;
    await tap(tester, 'again');
    await tap(tester, 'stop');
    expect(find.text(myVoiceShortMessage), findsOneWidget);
    expect(key('record'), findsOneWidget);
  });

  testWidgets('위에 창이 뜨거나 앱을 나가거나 1분이 지나면 멈추고, 담은 것은 남는다', (tester) async {
    await pump(tester);
    await tap(tester, 'record');
    await pump(tester, here: false);
    await tester.pump();
    expect(voice.log.last, '녹음 끝');
    expect(key('play'), findsOneWidget);

    await pump(tester);
    await tap(tester, 'again');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(voice.log.where((one) => one == '녹음 끝'), hasLength(2));

    await tap(tester, 'again');
    await tester.pump(const Duration(seconds: 59));
    expect(find.text('0:59'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(voice.log.where((one) => one == '녹음 끝'), hasLength(3));
    expect(key('play'), findsOneWidget);
  });

  testWidgets('창을 닫으면 녹음을 끝내고 목소리를 지운다', (tester) async {
    await pump(tester);
    await tap(tester, 'record');
    await tester.pumpWidget(const SizedBox());
    expect(voice.log, ['녹음', '녹음 끝', '지움']);
  });

  testWidgets('좁은 폰에서 글자를 키워도 단추 셋이 한 줄에 선다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    await recordOnce(tester);
    expect(tester.takeException(), isNull);
    final y = tester.getCenter(key('compare')).dy;
    expect(tester.getCenter(key('play')).dy, y);
    expect(tester.getCenter(key('again')).dy, y);
  });

  test('목소리는 임시 자리에 하나만 두고, 닫으면 지운다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory.systemTemp.createTempSync('my_voice');
    addTearDown(() => dir.deleteSync(recursive: true));
    PathProviderPlatform.instance = _Temp(dir.path);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PhoneMyVoice.channel, (call) async {
      if (call.method != 'start') return true;
      File(call.arguments as String).writeAsStringSync('소리');
      return 'ok';
    });
    addTearDown(
        () => messenger.setMockMethodCallHandler(PhoneMyVoice.channel, null));
    final phone = PhoneMyVoice();
    expect(await phone.record(), MyVoiceStart.ok);
    expect(await phone.stopRecording(), isTrue);
    expect(dir.listSync().single.path, '${dir.path}/my_voice.m4a');
    await phone.dispose();
    expect(dir.listSync(), isEmpty);
  });

  testWidgets('듣던 연습은 실패로 적지 않고 끈다', (tester) async {
    final attempts = <PracticeAttemptResult>[];
    final mic = _Recognizer();
    Future<void> practice({required bool recording}) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SpeechPracticeView(
              phrase: 'Hello there!',
              localeId: 'en_US',
              recognizer: mic,
              enabled: !recording,
              here: !recording,
              reduceMotion: true,
              onAttempt: attempts.add,
              onBeforeStart: () {},
              onComplete: (_) {},
            ),
          ),
        ));
    await practice(recording: false);
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    await practice(recording: true);
    await tester.pump();
    expect(find.byIcon(Icons.stop_rounded), findsNothing);
    expect(attempts, isEmpty);
    expect(mic.stops, 1);
  });

  group('원래 소리 한 번', () {
    const channel = MethodChannel('flutter_tts');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late bool hasVoice;

    setUp(() {
      hasVoice = true;
      messenger.setMockMethodCallHandler(channel,
          (call) async => call.method == 'isLanguageAvailable' ? hasVoice : 1);
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<void> event(String name) => messenger.handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(MethodCall(name)),
        (_) {});

    Future<GlobalKey<SpeakControlsState>> open(WidgetTester tester) async {
      final key = GlobalKey<SpeakControlsState>();
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SpeakControls(
                  key: key,
                  text: 'Where were we?',
                  language: '영어',
                  onNotice: (_) {}))));
      await tester.pumpAndSettle();
      return key;
    }

    testWidgets('끝까지 읽으면 true, 멈추면 false', (tester) async {
      final controls = await open(tester);
      bool? heard;
      unawaited(controls.currentState!.playOnce().then((v) => heard = v));
      await tester.pump();
      await event('speak.onStart');
      await tester.pump();
      expect(heard, isNull);
      await event('speak.onComplete');
      await tester.pump();
      expect(heard, isTrue);

      unawaited(controls.currentState!.playOnce().then((v) => heard = v));
      await tester.pump();
      await event('speak.onStart');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('speak-text')));
      await tester.pump();
      expect(heard, isFalse);
    });

    testWidgets('이 언어 음성이 없으면 기다리지 않는다', (tester) async {
      final controls = await open(tester);
      hasVoice = false;
      bool? heard;
      unawaited(controls.currentState!.playOnce().then((v) => heard = v));
      await tester.pumpAndSettle();
      expect(heard, isFalse);
    });
  });
}

class _Temp extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  _Temp(this.path);
  final String path;

  @override
  Future<String?> getTemporaryPath() async => path;
}

class _Recognizer implements PhraseRecognizer {
  int stops = 0;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async =>
      true;

  @override
  Future<void> stop() async => stops++;
}
