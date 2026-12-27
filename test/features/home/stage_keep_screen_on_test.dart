// 홈 앵무새의 '듣기'와 '따라 말하기'는 손을 안 대고 쓴다. 폰이 정한 시간에 화면이
// 꺼지면 앵무새도 마이크도 멈췄다(손님 눈 목록 30 '우2', 12-26 에뮬레이터).
//
// 실행: flutter test test/features/home/stage_keep_screen_on_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recognizer implements PhraseRecognizer {
  void Function(String text)? say;
  void Function(String? error)? done;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    say = onResult;
    done = onDone;
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  const tts = MethodChannel('flutter_tts');
  const state = MethodChannel('parrokit/call_state');
  const screen = MethodChannel('parrokit/screen_on');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final sent = <Object?>[];

  setUp(() async {
    StageMemory.forgetAll();
    sent.clear();
    CallState.reset();
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: '안녕하세요!');
    messenger.setMockMethodCallHandler(
        tts, (call) async => call.method == 'isLanguageAvailable' ? true : 1);
    messenger.setMockMethodCallHandler(state, (call) async => 0);
    messenger.setMockMethodCallHandler(screen, (call) async {
      sent.add(call.arguments);
      return null;
    });
  });
  tearDown(() {
    KeepScreenOn.reset();
    CallState.reset();
    for (final channel in [tts, state, screen]) {
      messenger.setMockMethodCallHandler(channel, null);
    }
  });

  Future<void> run(WidgetTester tester, Duration time) async {
    for (var i = 0; i < time.inMilliseconds ~/ 300; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> show(WidgetTester tester, [_Recognizer? recognizer]) async {
    KeepScreenOn.start();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StagePreviewScreen(
              embedded: true, recognizer: recognizer ?? _Recognizer()),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String tooltip) async {
    await tester.ensureVisible(find.byTooltip(tooltip));
    await tester.tap(find.byTooltip(tooltip));
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    KeepScreenOn.reset();
    CallState.reset();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('홈을 열어 두기만 하면 켜 두지 않는다', (tester) async {
    await show(tester);
    await run(tester, const Duration(seconds: 9));
    expect(sent, isEmpty);
    await close(tester);
  });

  testWidgets("'듣기'를 켜면 켜 두고, 멈추거나 듣기를 끄거나 나가면 놓는다", (tester) async {
    await show(tester);
    await press(tester, '듣기 모드 켜기');
    expect(sent, [true]);
    await run(tester, const Duration(seconds: 9));
    expect(sent, [true], reason: '문장이 넘어가는 동안에도 그대로');

    await press(tester, '말하기 일시 정지');
    expect(sent, [true, false]);
    await press(tester, '말하기 재개');
    expect(sent, [true, false, true]);
    await press(tester, '듣기 모드 끄기');
    expect(sent, [true, false, true, false]);
    await press(tester, '듣기 모드 켜기');
    expect(sent.last, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(sent.last, isFalse);
    await close(tester);
  });

  testWidgets("'따라 말하기'는 내 차례를 기다리는 동안에도 켜 둔다", (tester) async {
    final recognizer = _Recognizer();
    await show(tester, recognizer);
    await press(tester, '따라 말하기 모드 켜기');
    expect(sent, [true]);
    for (var i = 0; i < 60 && recognizer.say == null; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(recognizer.say, isNotNull);
    await run(tester, const Duration(seconds: 6));
    expect(sent, [true]);
    await close(tester);
  });
}
