// 긴 문장을 따라 말하다 숨을 쉴 때(손님 눈 목록 45 '포3', 12-27).
//
// 안드로이드 인식기는 말이 잠깐만 끊겨도 끝나는데, 전에는 거기서 못 맞춘 것이
// 되어 처음부터 다시 말해야 했다. 또 문장 길이와 상관없이 15초면 마이크가 꺼졌다.
//
// 실행: flutter test test/core/speech/speech_practice_breath_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/core/speech/speech_match.dart';

class _Recognizer implements PhraseRecognizer {
  int starts = 0, stops = 0;
  bool works = true;
  Duration opening = Duration.zero;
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
    if (opening > Duration.zero) await Future<void>.delayed(opening);
    return works;
  }

  @override
  Future<void> stop() async => stops++;
}

const _phrase = 'I would like to order a coffee and a sandwich, please.';
final _long =
    List.filled(4, 'I would like to order a coffee, please.').join(' ');

void main() {
  late _Recognizer mic;
  late List<PracticeAttemptResult> attempts;

  Future<void> listen(WidgetTester tester, {String phrase = _phrase}) async {
    mic = _Recognizer();
    attempts = [];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SpeechPracticeView(
            phrase: phrase,
            localeId: 'en_US',
            recognizer: mic,
            enabled: true,
            reduceMotion: true,
            onAttempt: attempts.add,
            onBeforeStart: () {},
            onComplete: (_) {},
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
  }

  void on() => expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
  void off() => expect(find.byIcon(Icons.mic_rounded), findsOneWidget);

  testWidgets('숨을 쉬는 사이 끝나면 다시 켜고, 앞에 말한 것에 잇는다', (tester) async {
    await listen(tester);
    mic.onResult('I would like to order');
    mic.onDone(speechEndedEarly);
    await tester.pump();
    expect(mic.starts, 2);
    on();
    expect(attempts, isEmpty);

    // 새 듣기는 새로 들은 말만 준다.
    mic.onResult('a coffee');
    await tester.pump();
    mic.onDone(speechEndedEarly);
    await tester.pump();
    expect(mic.starts, 3);
    mic.onResult('and a sandwich please');
    await tester.pump();
    expect(find.text('100점'), findsOneWidget);
    expect(attempts.single.success, isTrue);
    expect(attempts.single.heard,
        'I would like to order a coffee and a sandwich please');

    // 다음 시도는 처음부터.
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    mic.onResult('a sandwich');
    await tester.pump();
    expect(find.text('100점'), findsNothing);
  });

  testWidgets('다시 켰는데 말이 없으면 앞에 말한 것으로 끝낸다', (tester) async {
    await listen(tester);
    mic.onResult('I would like to order');
    mic.onDone(speechEndedEarly);
    await tester.pump();
    mic.onDone('error_speech_timeout');
    await tester.pump();
    off();
    expect(attempts.single.heard, 'I would like to order');
    expect(attempts.single.success, isFalse);
    expect(find.text('다시 한번 말해볼까요?'), findsOneWidget);
  });

  testWidgets('엉뚱한 말이나 끝까지 말한 것은 기다리지 않고 끝낸다', (tester) async {
    for (final words in [
      'hello',
      'what should I have for lunch today please'
    ]) {
      await listen(tester);
      mic.onResult(words);
      mic.onDone(speechEndedEarly);
      await tester.pump();
      off();
      expect(mic.starts, 1, reason: words);
      expect(attempts.single.success, isFalse, reason: words);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('다시 켜는 사이에 멈추면 켜진 마이크를 끈다', (tester) async {
    await listen(tester);
    mic.onResult('I would like to order');
    mic.opening = const Duration(milliseconds: 300);
    mic.onDone(speechEndedEarly);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    off();
    final stops = mic.stops;
    await tester.pump(const Duration(milliseconds: 300));
    expect(mic.stops, stops + 1);
    await tester.pump(const Duration(seconds: 2));
    off();
    expect(attempts, hasLength(1));
  });

  testWidgets('다시 켜지 못하면 앞에 말한 것으로 끝낸다', (tester) async {
    await listen(tester);
    mic.onResult('I would like to order');
    mic.works = false;
    mic.onDone(speechEndedEarly);
    await tester.pump();
    off();
    expect(attempts.single.heard, 'I would like to order');
  });

  testWidgets('통과선을 넘었어도 끝이 남았으면 숨 쉴 틈을 더 준다', (tester) async {
    await listen(tester);
    mic.onResult('I would like to order a coffee and a sandwich');
    await tester.pump(const Duration(milliseconds: 1600));
    on();
    await tester.pump(const Duration(seconds: 1));
    off();
    expect(attempts.single.success, isTrue);
  });

  testWidgets('긴 문장은 15초가 지나도 듣고, 정한 시간에는 끝난다', (tester) async {
    await listen(tester, phrase: _long);
    mic.onResult('I would like to order a coffee please');
    await tester.pump(const Duration(seconds: 30));
    on();
    await tester.pump(practiceTimeLimit(_long) - const Duration(seconds: 30));
    off();
    expect(mic.stops, 1);
    mic.onDone(null);
    await tester.pump();
    expect(attempts, hasLength(1));
  });

  test('시간은 문장 길이를 따르고 15~50초 사이다', () {
    expect(practiceTimeLimit('Thank you.').inSeconds, 15);
    expect(practiceTimeLimit(_phrase).inSeconds, 18);
    expect(practiceTimeLimit('a' * 200).inSeconds, 50);
    expect(practiceTimeLimit('駅はどこですか?').inSeconds, 15);
    expect(practiceTimeLimit('あ' * 60).inSeconds, 34);
  });

  test('말하다 만 것만 숨 쉬는 중으로 본다', () {
    bool midway(String phrase, String heard, [String locale = 'en_US']) =>
        stoppedMidway(
            phrase, heard, matchSpeech(phrase, heard, locale: locale));
    expect(midway(_phrase, 'I would like'), isTrue);
    expect(midway(_phrase, 'and a sandwich please'), isFalse, reason: '끝을 말했다');
    expect(midway(_phrase, _phrase), isFalse);
    expect(midway(_phrase, ''), isFalse);
    expect(midway('すみません、駅はどこですか?', 'すみません', 'ja_JP'), isTrue);
    expect(midway('すみません、駅はどこですか?', 'すみません駅はどこですか', 'ja_JP'), isFalse);
    expect(midway('我想喝一杯咖啡。', '我想喝', 'zh_CN'), isTrue);
  });
}
