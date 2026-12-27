// 읽어 줄 글에서 이모지를 뺀다(손님 눈 목록 25 '처2', 12-25).
//
// 엔진이 이모지의 이름을 읽어, 'Good job 😀🎉👍❤️'를 3초 동안 읽었다.
//
// 실행: flutter test test/core/shared/widgets/tts_spoken_text_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/core/speech/speech_match.dart';

void main() {
  test('이모지와 그림 글자는 읽지 않는다', () {
    for (final (text, spoken) in [
      ('Good job 😀🎉👍❤️', 'Good job'),
      ('Hi 👋🏽 there', 'Hi there'),
      ('My family 👨‍👩‍👧‍👦 is big', 'My family is big'),
      ('Go 🇰🇷!', 'Go !'),
      ('🏴󠁧󠁢󠁥󠁮󠁧󠁿 England', 'England'),
      ('♪ Let it go ♪', 'Let it go'),
      ('사랑해♥♡', '사랑해'),
      ('今日は☀️です。', '今日は です。'),
      ('Press 5️⃣ now', 'Press 5 now'),
    ]) {
      final got = ttsSpokenText(text);
      expect(got.replaceAll(RegExp(r'\s+'), ' ').trim(), spoken, reason: text);
      expect(got.length, text.length, reason: '말풍선은 글자 자리에 맞춰 펼친다: $text');
    }
  });

  test('글과 부호는 그대로 읽는다', () {
    for (final text in [
      'I’m so happy … “Really?” she said — it’s 50% off!',
      'Parrokit™ © 2026 #1 *star* C++ \$5 → €4',
      '何時ですか？「三時」です。〜ね',
      '你好，世界！《书》',
    ]) {
      expect(ttsSpokenText(text), text);
    }
  });

  test('이모지뿐인 글은 그대로 읽는다', () {
    expect(ttsSpokenText('😀🎉'), '😀🎉');
  });

  test('이모지가 있어도 바르게 말하면 만점이다', () {
    for (final (target, heard) in [
      ('Hi ❤️', 'hi'),
      ('Go 👨‍👩‍👧‍👦', 'go'),
      ('Press 5️⃣', 'press 5'),
      ('Good job 😀🎉👍❤️', 'Good job'),
    ]) {
      expect(speechMatchScore(target, heard), 1, reason: target);
    }
  });
}
