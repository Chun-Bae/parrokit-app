// 망이 없어 음성 인식이 끝났을 때(안드로이드 점검 91번, 12-21).
//
// 안드로이드는 기기 안 인식 모델이 없으면 망이 있어야 듣는다. 그때 오는
// `error_network`도 '다시 한번 말해볼까요?'로 혼자 몇 번 다시 듣고 실패한
// 시도로 적었다. 망 탓이라고 알리고, 적지도 다시 듣지도 않는지 본다.
// 말이 없어서 끝난 것(오류 없음)은 전처럼 다시 묻는다.
//
// 실행: flutter test test/core/speech/speech_network_error_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  int starts = 0;
  void Function(String?)? onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    starts++;
    this.onDone = onDone;
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  late _Recognizer recognizer;
  late List<PracticeAttemptResult> attempts;

  Future<void> listen(WidgetTester tester) async {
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
          autoListen: true,
          onAttempt: attempts.add,
          onBeforeStart: () {},
          onComplete: (_) {},
        ),
      ),
    ));
    // 내 차례라 잠깐 뒤 스스로 듣는다.
    await tester.pump(const Duration(milliseconds: 600));
    expect(recognizer.starts, 1);
  }

  for (final error in speechNetworkErrors) {
    testWidgets('$error 면 망 탓이라고 알리고 적지도 다시 듣지도 않는다', (tester) async {
      await listen(tester);
      recognizer.onDone!(error);
      await tester.pump();
      expect(find.textContaining(speechOfflineMessage), findsOneWidget);
      expect(attempts, isEmpty);
      await tester.pump(const Duration(seconds: 3));
      expect(recognizer.starts, 1);
    });
  }

  // 안드로이드 구글 인식기는 그 언어 모델이 없으면 언어 오류를 준다. 다시
  // 들어도 똑같다(106번).
  for (final error in speechLanguageErrors) {
    testWidgets('$error 면 언어를 못 듣는다고 알리고 적지도 다시 듣지도 않는다', (tester) async {
      await listen(tester);
      recognizer.onDone!(error);
      await tester.pump();
      expect(find.textContaining(speechLanguageMessage), findsOneWidget);
      expect(attempts, isEmpty);
      await tester.pump(const Duration(seconds: 3));
      expect(recognizer.starts, 1);
    });
  }

  testWidgets('말이 없어 끝나면 전처럼 실패로 적고 다시 듣는다', (tester) async {
    await listen(tester);
    recognizer.onDone!(null);
    await tester.pump();
    expect(find.textContaining(speechOfflineMessage), findsNothing);
    expect(attempts.single.success, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(recognizer.starts, 2);
  });
}
