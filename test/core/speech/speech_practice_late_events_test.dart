// 따라 말하기 화면: 듣기를 멈춘 뒤 늦게 온 인식 소식은 버린다(정리 잡 반복 650).
//
// 인식기 소식(결과·끝·소리 크기)마다 `if (!mounted || !listening) return;`이
// 있는데, 테스트는 듣는 중에만 소식을 줘서 `||`를 `&&`로 바꿔도 통과했다.
// 그러면 마이크를 눌러 멈춘 뒤 늦게 온 결과가 들은 말·점수를 바꾸고, 늦게 온
// '끝'이 같은 시도를 한 번 더 기록한다.
// 또 기록의 점수는 손으로 넘긴 0점일 때만 비운다(`manual && score == 0`).
// 그 `&&`를 `||`로 바꾸면 스스로 들은 0점 시도도 점수 없음으로 남는다.
//
// 실행: flutter test test/core/speech/speech_practice_late_events_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  void Function(String, [List<String>])? onResult;
  void Function(String?)? onDone;
  void Function(double)? onLevel;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text, [List<String> others]) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    this.onResult = onResult;
    this.onDone = onDone;
    this.onLevel = onLevel;
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  late _Recognizer recognizer;
  late List<PracticeAttemptResult> attempts;

  Future<void> startListening(WidgetTester tester) async {
    recognizer = _Recognizer();
    attempts = [];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpeechPracticeView(
          phrase: 'Hello there!',
          localeId: 'en_US',
          recognizer: recognizer,
          enabled: true,
          reduceMotion: true,
          onAttempt: attempts.add,
          onBeforeStart: () {},
          onComplete: (_) {},
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
  }

  Future<void> tapMic(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
  }

  /// 마이크를 눌러 끄고, 마지막 말을 기다리는 시간까지 보낸다.
  Future<void> stopByHand(WidgetTester tester) async {
    await tapMic(tester);
    await tester.pump(const Duration(milliseconds: 1600));
  }

  // 말을 마치자마자 끄면 끝 낱말은 끈 뒤에 온다(손님 눈 목록 42 '서3', 12-27).
  testWidgets('끈 바로 뒤에 온 마지막 말까지 점수에 넣는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    await tapMic(tester);
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget,
        reason: '누르는 즉시 꺼진 모양이다');
    expect(attempts, isEmpty);

    recognizer.onResult!('hello there');
    await tester.pump();
    expect(find.text('100점'), findsOneWidget);
    expect(attempts.single.success, isTrue);
    recognizer.onDone!(null);
    await tester.pump(const Duration(seconds: 2));
    expect(attempts, hasLength(1));
  });

  testWidgets('기다리는 사이 또 누르면 그 시도를 끝내고 새로 듣는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    await tapMic(tester);
    await tapMic(tester);
    expect(attempts.single.heard, 'hello');
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget,
        reason: '앞 시도의 시계가 새 듣기를 끝내지 않는다');
  });

  testWidgets('한참 뒤에 온 결과는 들은 말·점수를 바꾸지 않는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    await stopByHand(tester);

    recognizer.onResult!('hello there');
    await tester.pump();
    expect(find.text('hello there'), findsNothing);
    expect(find.text('100점'), findsNothing);
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('멈춘 뒤 늦게 온 끝 소식은 시도를 한 번 더 적지 않는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    await stopByHand(tester);
    expect(attempts, hasLength(1));

    recognizer.onDone!(null);
    recognizer.onLevel!(0.9);
    await tester.pump();
    expect(attempts, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('스스로 들은 시도는 0점이어도 점수를 0으로 적는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('zzz');
    await tester.pump();
    recognizer.onDone!(null);
    await tester.pump();
    expect(attempts.single.manual, isFalse);
    expect(attempts.single.success, isFalse);
    expect(attempts.single.score, 0);
  });

  // 체크(손으로 넘기기)는 듣는 중이면 손으로 넘긴 성공 하나를 적고, 이미 적힌
  // 시도(듣기가 끝난 뒤)는 다시 적지 않는다(`attemptStart != null || score == 0`).
  // `==`로 바꿔도 통과했다(정리 잡 반복 698) - 그러면 듣는 중 체크가 손 넘김으로
  // 안 적히고, 끝난 시도를 한 번 더 적는다.
  testWidgets('듣는 중 체크는 손으로 넘긴 성공 하나로 적는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('complete-repeat')));
    await tester.pump();
    expect(attempts, hasLength(1));
    expect(attempts.single.manual, isTrue);
    expect(attempts.single.success, isTrue);
  });

  testWidgets('듣기가 끝나 적힌 시도는 체크를 눌러도 다시 적지 않는다', (tester) async {
    await startListening(tester);
    recognizer.onResult!('hello');
    await tester.pump();
    recognizer.onDone!(null);
    await tester.pump();
    expect(attempts, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('complete-repeat')));
    await tester.pump();
    expect(attempts, hasLength(1));
  });
}
