// 따라 말하기 화면에서 점수가 딱 통과선(0.8)일 때(정리 잡 반복 600).
//
// `score >= speechPassScore`가 화면에 다섯 번 나온다. 테스트는 100점이나
// 한참 낮은 점수만 줘서 `>=`를 `>`로 바꿔도 다 통과했다 - 그러면 딱 80점을
// 받은 사람이 통과를 못 하고, 기록에도 실패로 남는다.
// 목표 'Hello there!'는 정리하면 10글자라 'hello the'(8글자 일치)가 딱 0.8이다.
//
// 실행: flutter test test/core/speech/speech_pass_boundary_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/core/speech/speech_match.dart';

class _Recognizer implements PhraseRecognizer {
  void Function(String)? onResult;
  void Function(String?)? onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    this.onResult = onResult;
    this.onDone = onDone;
    return true;
  }

  @override
  Future<void> stop() async {}
}

const _passMessage = '잘했어요! 체크를 누르면 다음 문장으로 넘어가요.';

void main() {
  late _Recognizer recognizer;
  late List<PracticeAttemptResult> attempts;

  Future<void> listenAndHear(WidgetTester tester) async {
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
    recognizer.onResult!('hello the');
    await tester.pump();
  }

  test('고른 말이 딱 0.8점이다', () {
    expect(speechMatchScore('Hello there!', 'hello the'), speechPassScore);
  });

  testWidgets('딱 80점이면 잠깐 조용한 뒤 통과로 끝낸다', (tester) async {
    await listenAndHear(tester);
    expect(find.text('80점'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.text(_passMessage), findsOneWidget);
    expect(attempts.single.success, isTrue);
  });

  testWidgets('딱 80점에서 듣기가 끝나도 통과다', (tester) async {
    await listenAndHear(tester);
    recognizer.onDone!(null);
    await tester.pump();
    expect(find.text(_passMessage), findsOneWidget);
    expect(attempts.single.success, isTrue);
  });

  testWidgets('딱 80점에서 마이크를 눌러 멈춰도 성공으로 기록한다', (tester) async {
    await listenAndHear(tester);
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    // 끈 뒤에 오는 마지막 말을 잠깐 기다렸다가 점수를 매긴다.
    await tester.pump(const Duration(milliseconds: 1600));
    expect(attempts.single.success, isTrue);
    expect(attempts.single.score, speechPassScore);
    expect(find.text(_passMessage), findsOneWidget);
  });
}
