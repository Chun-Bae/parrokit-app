// 따라 말하기가 자꾸 틀리게 알아들을 때(손님 눈 목록 42 '서3', 12-27).
//
// - 휴대폰이 준 다른 후보가 맞으면 맞은 것으로 본다
// - 안 들린 것과 다르게 들린 것을 따로 말한다
// - 잇달아 안 맞으면 체크로 넘어가는 길을 알린다
// - 체크를 누르면 여러 번 가운데 가장 잘한 점수가 남는다
// - 체크는 말했거나 끝낸 뒤에만 꽉 찬다
//
// 실행: flutter test test/core/speech/speech_practice_misheard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  late void Function(String, [List<String>]) onResult;
  late void Function(String?) onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text, [List<String> others]) onResult,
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

void main() {
  late _Recognizer recognizer;
  late List<PracticeAttemptResult> attempts;
  late List<double?> completes;

  Future<void> show(WidgetTester tester, {bool hasNext = true}) async {
    recognizer = _Recognizer();
    attempts = [];
    completes = [];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SpeechPracticeView(
          phrase: 'Their house is new.',
          localeId: 'en_US',
          recognizer: recognizer,
          enabled: true,
          reduceMotion: true,
          hasNext: hasNext,
          onAttempt: attempts.add,
          onBeforeStart: () {},
          onComplete: completes.add,
        ),
      ),
    ));
  }

  /// 마이크를 켜고 [text]로 들린 채 끝난다. null이면 아무 말도 안 들렸다.
  Future<void> say(WidgetTester tester, String? text,
      {List<String> others = const [], String? error}) async {
    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    if (text != null) recognizer.onResult(text, others);
    recognizer.onDone(error);
    await tester.pump();
  }

  String? message(WidgetTester tester) {
    final found = find.byKey(const ValueKey('speech-message'));
    return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
  }

  Future<void> check(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('complete-repeat')));
    await tester.pump();
  }

  // 꽉 찬 파란 체크가 처음부터 있어서 이미 끝낸 문장처럼 보였다(아이폰, 12-28).
  testWidgets('체크는 말했거나 끝낸 뒤에만 꽉 찬다', (tester) async {
    IconData? icon() => tester
        .widget<Icon>(find.descendant(
            of: find.byKey(const ValueKey('complete-repeat')),
            matching: find.byType(Icon)))
        .icon;
    await show(tester);
    expect(icon(), Icons.check_circle_outline_rounded);
    // 아무 말도 안 들렸으면 아직 빈 체크다.
    await say(tester, null);
    expect(icon(), Icons.check_circle_outline_rounded);
    await say(tester, 'their house is new');
    expect(icon(), Icons.check_circle_rounded);

    // 말하지 않고 눌러 끝내도 끝난 것으로 보인다.
    await tester.pumpWidget(const SizedBox.shrink());
    await show(tester);
    expect(icon(), Icons.check_circle_outline_rounded);
    await check(tester);
    expect(completes, [null]);
    expect(icon(), Icons.check_circle_rounded);
  });

  testWidgets('첫 후보가 틀려도 다른 후보가 맞으면 통과다', (tester) async {
    await show(tester);
    await say(tester, 'the ferris is snow',
        others: ['their house is new', 'there how is new']);
    expect(attempts.single.success, isTrue);
    expect(attempts.single.score, 1);
    expect(find.text('their house is new'), findsOneWidget,
        reason: '점수를 준 말을 내가 말한 것으로 보인다');
  });

  testWidgets('더 나은 후보가 없으면 첫 후보를 그대로 보인다', (tester) async {
    await show(tester);
    await say(tester, 'their house', others: ['good morning', '']);
    expect(attempts.single.heard, 'their house');
  });

  testWidgets('안 들렸으면 틀렸다고 하지 않고 크게 말하라고 한다', (tester) async {
    await show(tester);
    await say(tester, null, error: 'error_speech_timeout');
    expect(message(tester), speechSilentMessage);
    await say(tester, null);
    expect(message(tester), speechSilentMessage);
    // 다른 앱이 마이크를 쥔 것 같은 까닭은 목소리 탓이 아니다.
    await say(tester, null, error: 'error_busy');
    expect(message(tester), isNot(speechSilentMessage));
  });

  testWidgets('두 번째부터는 체크로 넘어가는 길을 알리고, 맞추면 다시 센다', (tester) async {
    await show(tester);
    await say(tester, 'good morning');
    expect(message(tester), '다시 한번 말해볼까요?');
    await say(tester, 'good evening');
    expect(message(tester), '다시 한번 말해볼까요? 체크를 누르면 다음 문장으로 넘어가요.');
    await say(tester, 'their house is new');
    await say(tester, 'good morning');
    expect(message(tester), '다시 한번 말해볼까요?');
  });

  testWidgets('문장이 하나뿐인 상세에서는 다음 문장을 말하지 않는다', (tester) async {
    await show(tester, hasNext: false);
    await say(tester, 'their house is new');
    expect(message(tester), '잘했어요! 체크를 누르면 연습으로 남아요.');
    await say(tester, null, error: 'error_network');
    expect(message(tester), '인터넷이 끊겨 듣지 못했어요. 체크를 누르면 연습으로 남아요.');
    await say(tester, 'a');
    await say(tester, 'b');
    expect(message(tester), isNot(contains('다음 문장')));
  });

  testWidgets('다시 말해 더 못했어도 체크하면 가장 잘한 점수가 남는다', (tester) async {
    await show(tester);
    await say(tester, 'their house is');
    final top = attempts.single.score!;
    expect(top, greaterThan(0.7));
    await say(tester, 'the');
    expect(attempts.last.score, lessThan(top));
    await check(tester);
    expect(completes, [top]);

    // 남긴 뒤에는 새로 센다.
    await say(tester, 'the');
    await check(tester);
    expect(completes.last, attempts.last.score);
  });
}
