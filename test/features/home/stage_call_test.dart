// 전화가 울리거나 통화하는 동안 앵무새는 말도 듣기도 하지 않는다
// (손님 눈 목록 24 '머2', 12-25).
//
// 전화를 팝업으로 받으면 앱이 앞에 그대로 있어서, 벨소리와 통화 위로 계속 말했다.
//
// 실행: flutter test test/features/home/stage_call_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/utils/call_state.dart';
import 'package:parrokit/core/shared/utils/earphone_buttons.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recognizer implements PhraseRecognizer {
  int starts = 0;
  int stops = 0;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    starts++;
    return true;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  const tts = MethodChannel('flutter_tts');
  const state = MethodChannel('parrokit/call_state');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String> calls;
  late int mode;

  setUp(() async {
    StageMemory.forgetAll();
    calls = [];
    mode = 0;
    CallState.reset();
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: '안녕하세요!');
    messenger.setMockMethodCallHandler(tts, (call) async {
      calls.add(call.method);
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
    messenger.setMockMethodCallHandler(state, (call) async => mode);
  });
  tearDown(() {
    CallState.reset();
    messenger.setMockMethodCallHandler(tts, null);
    messenger.setMockMethodCallHandler(state, null);
  });

  Future<void> run(WidgetTester tester, Duration time) async {
    for (var i = 0; i < time.inMilliseconds ~/ 300; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> show(WidgetTester tester, _Recognizer recognizer) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StagePreviewScreen(embedded: true, recognizer: recognizer),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    CallState.reset();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('전화가 울리면 말을 멈추고, 끊으면 다시 말한다', (tester) async {
    await show(tester, _Recognizer());
    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await run(tester, const Duration(seconds: 3));
    expect(calls, contains('speak'));

    mode = 1;
    CallState.take(mode);
    await tester.pump();
    expect(calls.last, 'stop');
    calls.clear();
    await run(tester, const Duration(seconds: 6));
    mode = 2;
    await run(tester, const Duration(seconds: 12));
    expect(calls, isNot(contains('speak')), reason: '받은 뒤에도 말하지 않는다');

    // 끝났다는 알림이 없어도 다시 물어 안다.
    mode = 0;
    await run(tester, const Duration(seconds: 6));
    expect(calls, contains('speak'));
    await close(tester);
  });

  // 지하철에서 이어폰이 빠지면 앵무새가 스피커로 그대로 말했다(손님 눈 목록 27
  // '조2', 12-26).
  testWidgets('이어폰이 빠지면 말을 멈추고, 재생을 누를 때까지 기다린다', (tester) async {
    await show(tester, _Recognizer());
    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    await run(tester, const Duration(seconds: 3));
    expect(calls, contains('speak'));

    EarphoneButtons.unplug();
    await tester.pump();
    expect(calls.last, 'stop');
    calls.clear();
    await run(tester, const Duration(seconds: 9));
    expect(calls, isNot(contains('speak')));

    await tester.ensureVisible(find.byTooltip('말하기 재개'));
    await tester.tap(find.byTooltip('말하기 재개'));
    await run(tester, const Duration(seconds: 3));
    expect(calls, contains('speak'));
    await close(tester);
  });

  testWidgets('따라 말하기로 듣는 중이면 마이크를 끄고, 끊으면 이어서 듣는다', (tester) async {
    final recognizer = _Recognizer();
    await show(tester, recognizer);
    await tester.ensureVisible(find.byTooltip('따라 말하기 모드 켜기'));
    await tester.tap(find.byTooltip('따라 말하기 모드 켜기'));
    for (var i = 0; i < 60 && recognizer.starts == 0; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(recognizer.starts, 1);
    await tester.pump();

    mode = 1;
    CallState.take(mode);
    await run(tester, const Duration(seconds: 6));
    expect((recognizer.starts, recognizer.stops), (1, 1));

    mode = 0;
    await run(tester, const Duration(seconds: 4));
    expect(recognizer.starts, 2);
    await close(tester);
  });
}
