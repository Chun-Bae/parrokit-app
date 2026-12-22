// 따라 말하기 안내 글 자리(안드로이드 점검 2026-12-20).
//
// '다시 한번 말해볼까요?' 같은 안내가 생겼다 사라질 때마다(다시 들을 때마다)
// 그 아래 카드가 위아래로 들썩였다. 두 줄 자리를 늘 잡아 두어 높이가 그대로다.
//
// 실행: flutter test test/core/speech/speech_message_slot_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';

class _Recognizer implements PhraseRecognizer {
  void Function(String?)? onDone;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onResult,
    required void Function(String? error) onDone,
    void Function(double level)? onLevel,
  }) async {
    this.onDone = onDone;
    return true;
  }

  @override
  Future<void> stop() async {}
}

void main() {
  testWidgets('안내 글이 있든 없든 따라 말하기 칸 높이가 같다', (tester) async {
    final recognizer = _Recognizer();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SpeechPracticeView(
            phrase: 'Hello there!',
            localeId: 'en_US',
            recognizer: recognizer,
            enabled: true,
            reduceMotion: true,
            onAttempt: (_) {},
            onBeforeStart: () {},
            onComplete: (_) {},
          ),
        ),
      ),
    ));
    await tester.pump();
    final view = find.byType(SpeechPracticeView);
    final before = tester.getSize(view).height;
    expect(find.byKey(const ValueKey('speech-message')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('preview-microphone')));
    await tester.pump();
    recognizer.onDone?.call(null); // 아무 말 없이 끝남 → 안내 글이 뜬다
    await tester.pump();

    expect(find.byKey(const ValueKey('speech-message')), findsOneWidget);
    expect(tester.getSize(view).height, before);
  });
}
