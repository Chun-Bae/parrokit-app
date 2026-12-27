// 마이크를 허락하지 않은 사람의 따라 말하기(손님 눈 목록 7 '소', 2026-12-24).
//
// 권한이 없으면 '음성 인식을 쓸 수 없어요. 마이크와 음성 인식 권한을 확인하거나…'
// 라는 글만 떴다. 어디서 켜는지는 스스로 찾아야 했다. 이제 그 글 아래에 '설정
// 열기'가 있고, 누르면 휴대폰 설정의 이 앱 화면이 열린다.
//
// 실행: flutter test test/core/speech/speech_no_mic_settings_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/system_settings.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  _Recognizer({required this.starts});

  /// 권한이 없으면 false.
  bool starts;
  int asked = 0;
  void Function(String?)? onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    asked++;
    this.onDone = onDone;
    return starts;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  const openButton = ValueKey('speech-open-settings');

  Future<void> pumpView(
    WidgetTester tester,
    _Recognizer recognizer, {
    Future<bool> Function()? openSettings,
    bool autoListen = false,
  }) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SpeechPracticeView(
            phrase: 'Hello there!',
            localeId: 'en_US',
            recognizer: recognizer,
            enabled: true,
            autoListen: autoListen,
            reduceMotion: true,
            onAttempt: (_) {},
            onBeforeStart: () {},
            onComplete: (_) {},
            openSettings: openSettings,
          ),
        ),
      ));

  testWidgets('마이크를 못 쓰면 까닭과 함께 설정 열기를 보여 주고, 누르면 설정을 연다', (tester) async {
    var opened = 0;
    await pumpView(tester, _Recognizer(starts: false), openSettings: () async {
      opened++;
      return true;
    });
    expect(find.byKey(openButton), findsNothing);

    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();

    expect(find.text(speechUnavailableMessage), findsOneWidget);
    expect(find.widgetWithText(TextButton, '설정 열기'), findsOneWidget);
    await tester.tap(find.byKey(openButton));
    await tester.pump();
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  // 설정에서 마이크를 켜고 와도 '쓸 수 없어요'가 그대로 있고, 스스로 듣던 화면은
  // 멈춘 채였다(손님 눈 목록 34 '미2', 12-26).
  testWidgets('설정에 다녀오면 막혔다는 글을 치우고 다시 스스로 듣는다', (tester) async {
    final recognizer = _Recognizer(starts: false);
    await pumpView(tester, recognizer,
        openSettings: () async => true, autoListen: true);
    await tester.pump(const Duration(seconds: 3));
    expect(recognizer.asked, 1);
    expect(find.text(speechUnavailableMessage), findsOneWidget);

    await tester.tap(find.byKey(openButton));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    recognizer.starts = true;
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(find.text(speechUnavailableMessage), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(recognizer.asked, 2);
    expect(find.byKey(openButton), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('그냥 못 알아들었을 때는 설정 열기를 보여 주지 않는다', (tester) async {
    final recognizer = _Recognizer(starts: true);
    await pumpView(tester, recognizer);
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    recognizer.onDone?.call(null);
    await tester.pump();

    expect(find.byKey(const ValueKey('speech-message')), findsOneWidget);
    expect(find.byKey(openButton), findsNothing);
  });

  group('휴대폰 설정의 이 앱 화면 열기', () {
    const channel = MethodChannel('test/app_settings');
    final calls = <String>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return true;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('안드로이드는 채널로 연다', () async {
      final launched = <Uri>[];
      final opened = await openAppSystemSettings(
        android: true,
        channel: channel,
        launch: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(opened, isTrue);
      expect(calls, ['openAppSettings']);
      expect(launched, isEmpty);
    });

    test('아이폰은 app-settings: 주소로 연다', () async {
      final launched = <Uri>[];
      final opened = await openAppSystemSettings(
        android: false,
        channel: channel,
        launch: (uri) async {
          launched.add(uri);
          return true;
        },
      );
      expect(opened, isTrue);
      expect(launched, [Uri.parse('app-settings:')]);
      expect(calls, isEmpty);
    });

    test('받는 쪽이 없거나 못 열면 false다(앱이 죽지 않는다)', () async {
      const missing = MethodChannel('test/none');
      expect(await openAppSystemSettings(android: true, channel: missing),
          isFalse);
      expect(
          await openAppSystemSettings(
              android: false, launch: (_) async => throw StateError('x')),
          isFalse);
    });

    test('안드로이드 쪽이 같은 이름을 받는다', () {
      final kotlin = File('android/app/src/main/kotlin/com/bull/parrokit/'
              'MainActivity.kt')
          .readAsStringSync();
      expect(kotlin, contains('"openAppSettings"'));
      expect(kotlin, contains('ACTION_APPLICATION_DETAILS_SETTINGS'));
    });
  });
}
