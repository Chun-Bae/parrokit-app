// 화면을 보지 않고 따라 말하는 사람(손님 눈 목록 50 '프3', 12-27).
//
// 마이크 단추가 두 번 읽혔고, 말한 뒤 몇 점인지 알려 주는 소리가 없었다.
//
// 실행: flutter test test/core/speech/speech_practice_screen_reader_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  int starts = 0;
  late void Function(String, [List<String>]) onResult;
  late void Function(String?) onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text, [List<String> others]) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    starts++;
    this.onResult = onResult;
    this.onDone = onDone;
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  late _Recognizer mic;

  Future<void> open(WidgetTester tester,
      {bool auto = false, bool enabled = true}) async {
    mic = _Recognizer();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpeechPracticeView(
          phrase: 'See you at noon',
          localeId: 'en_US',
          recognizer: mic,
          enabled: enabled,
          autoListen: auto,
          reduceMotion: true,
          onAttempt: (_) {},
          onBeforeStart: () {},
          onComplete: (_) {},
        ),
      ),
    ));
    await tester.pump();
  }

  /// 누를 수 있다고 읽히는 것들의 이름.
  List<String> buttons(WidgetTester tester) => [
        for (final node in find.semantics
            .byPredicate((node) => node.flagsCollection.isButton)
            .evaluate())
          node.label.isEmpty ? node.tooltip : node.label,
      ];

  SemanticsNode message(WidgetTester tester) =>
      tester.getSemantics(find.byKey(const ValueKey('speech-message')));

  testWidgets('마이크 단추는 한 번만 읽히고, 두 번 두드리면 켜진다', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(buttons(tester), ['마이크를 누르고 따라 말하기', '따라 말하기 완료']);

    tester.semantics.tap(find.semantics.byLabel('마이크를 누르고 따라 말하기'));
    await tester.pump();
    expect(mic.starts, 1);
    expect(buttons(tester), ['음성 인식 중지', '따라 말하기 완료']);
    semantics.dispose();
  });

  testWidgets('자동으로 듣는 화면의 다시 하기도 한 번만 읽힌다', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, auto: true);
    expect(buttons(tester), ['처음부터 다시 말하기', '따라 말하기 완료']);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  testWidgets('못 누를 때는 못 누른다고 읽힌다', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, enabled: false);
    final node = find.semantics.byLabel('마이크를 누르고 따라 말하기').evaluate().single;
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    semantics.dispose();
  });

  testWidgets('끝나면 점수와 함께 말해 준다', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    mic.onResult('see you at noon');
    await tester.pump();

    expect(message(tester).label, startsWith('100점. 잘했어요!'));
    expect(message(tester).flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  testWidgets('곧 다시 들을 때의 안내는 소리 내지 않는다', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, auto: true);
    // 자동으로 켜질 때까지.
    for (var i = 0; i < 40 && mic.starts == 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(mic.starts, 1);
    mic.onResult('see');
    mic.onDone(null);
    await tester.pump();

    expect(find.textContaining('다시 한번 말해볼까요?'), findsOneWidget);
    expect(message(tester).flagsCollection.isLiveRegion, isFalse,
        reason: '그 말이 다시 켜진 마이크에 들어간다');
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });
}
