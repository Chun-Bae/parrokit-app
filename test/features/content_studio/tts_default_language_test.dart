// 음성 만들기를 열면 배우는 말로 시작한다(5차 360).

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';

void main() {
  tearDown(() => AppConfig.homeLanguage = '영어');

  test('처음 고르는 언어는 고른 학습 언어다', () {
    expect(defaultTtsLanguageCode, 'en-US');
    AppConfig.homeLanguage = '일본어';
    expect(defaultTtsLanguageCode, 'ja-JP');
    AppConfig.homeLanguage = '중국어';
    expect(getLanguageByTtsCode(defaultTtsLanguageCode).mlKitCode, 'zh');
  });

  test('그 언어가 음성 목록에 있어야 한다', () {
    expect(supportedTtsLanguages.map((l) => l.ttsCode),
        contains(defaultTtsLanguageCode));
  });

  test('음성 목록은 배우는 말을 모두 담는다', () {
    final voices = supportedTtsLanguages.map((l) => l.mlKitCode).toSet();
    for (final learning in availableLearningLanguages) {
      expect(voices, contains(learning.code), reason: learning.label);
    }
  });

  // 저장된 코드로 언어를 찾는다. 모르는 코드(옛 값·빈 글)면 목록의 첫
  // 언어(한국어)로 - 화면과 미리 듣기 글이 이것을 쓴다(정리 잡 반복 455).
  group('getLanguageByTtsCode', () {
    test('아는 코드면 그 언어', () {
      for (final language in supportedTtsLanguages) {
        expect(getLanguageByTtsCode(language.ttsCode), same(language),
            reason: language.ttsCode);
      }
    });

    test('모르는 코드면 첫 언어(한국어)', () {
      expect(supportedTtsLanguages.first.ttsCode, 'ko-KR');
      for (final code in ['', 'xx-XX', 'en', 'EN-US']) {
        expect(getLanguageByTtsCode(code), same(supportedTtsLanguages.first),
            reason: code);
      }
    });
  });
}
