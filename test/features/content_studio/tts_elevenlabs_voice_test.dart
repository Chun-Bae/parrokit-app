// ElevenLabs 목소리: 서버 JSON 읽기와 한국어 설명·출신 표시(정리 잡 반복 245).
//
// 목소리 고르는 시트가 `originLabel`로 거르고 `originFlag`로 국기를 붙이며,
// `personLabel`(나이·성별)을 그 뒤에 잇는다. 깨지면 거르기 목록이 비거나 엉뚱한
// 목소리가 섞이는데 오류는 안 난다.
//
// - JSON: `voice_id`·`voiceId` 둘 다 읽고, 없는 칸은 빈 글·null
// - 사람: 나이·성별을 한 덩이로, 둘 다 모르면 null
// - 출신: 억양이 있으면 억양, 없으면 언어. 국기도 같은 차례
// - **지금 동작(결함 후보)**: 억양 `african`은 이름은 있는데 국기가 없어, 언어
//   `en`이 같이 붙으면 '아프리카식'에 🇺🇸가 붙는다
//
// 실행: flutter test test/features/content_studio/tts_elevenlabs_voice_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';

TtsElevenLabsVoice _v(Map<String, dynamic> labels) =>
    TtsElevenLabsVoice.fromJson(
        {'voice_id': 'v', 'name': 'n', 'labels': labels});

void main() {
  group('JSON', () {
    test('모든 칸을 읽는다', () {
      final v = TtsElevenLabsVoice.fromJson({
        'voice_id': 'abc',
        'name': 'Rachel',
        'category': 'premade',
        'labels': {
          'language': 'en',
          'gender': 'female',
          'age': 'young',
          'accent': 'american',
          'description': 'calm',
          'use_case': 'narration',
        },
      });
      expect([v.id, v.name], ['abc', 'Rachel']);
      expect([v.language, v.gender, v.age, v.accent],
          ['en', 'female', 'young', 'american']);
    });

    test('voiceId도 읽고, voice_id가 먼저다', () {
      expect(TtsElevenLabsVoice.fromJson({'voiceId': 'b'}).id, 'b');
      expect(TtsElevenLabsVoice.fromJson({'voice_id': 'a', 'voiceId': 'b'}).id,
          'a');
    });

    test('없는 칸은 빈 글·null, 라벨이 없어도 넘어지지 않는다', () {
      final v = TtsElevenLabsVoice.fromJson({});
      expect([v.id, v.name], ['', '']);
      expect([v.language, v.gender, v.age, v.accent], everyElement(isNull));
    });
  });

  group('사람', () {
    test('나이와 성별을 한 덩이로 적고, 톤과 용도는 적지 않는다', () {
      expect(
          _v({
            'gender': 'female',
            'age': 'middle_aged',
            'description': 'warm',
            'use_case': 'conversational',
          }).personLabel,
          '중년 여성');
    });

    test('나이나 성별 하나만 있어도 쓴다', () {
      expect(_v({'gender': 'male'}).personLabel, '남성');
      expect(_v({'age': 'old'}).personLabel, '노년');
      expect(_v({'gender': 'non_binary'}).personLabel, '논바이너리');
      expect(_v({'age': 'middle-aged'}).personLabel, '중년');
    });

    test('모르는 값이거나 없으면 null', () {
      expect(_v({'gender': 'robot'}).personLabel, isNull);
      expect(_v({}).personLabel, isNull);
    });
  });

  group('출신', () {
    test('억양이 있으면 억양이 먼저(이름·국기 모두)', () {
      final v = _v({'language': 'en', 'accent': 'british'});
      expect(v.accentLabel, '영국식');
      expect(v.languageLabel, '영어식');
      expect(v.originLabel, '영국식');
      expect(v.originFlag, '🇬🇧');
    });

    test('억양이 없으면 언어로', () {
      final v = _v({'language': 'ja'});
      expect(v.accentLabel, isNull);
      expect(v.originLabel, '일본식');
      expect(v.originFlag, '🇯🇵');
    });

    test('모르는 억양이면 언어로 내려간다', () {
      final v = _v({'language': 'ko', 'accent': 'martian'});
      expect(v.originLabel, '한국식');
      expect(v.originFlag, '🇰🇷');
    });

    test('둘 다 없으면 null', () {
      final v = _v({});
      expect(v.originLabel, isNull);
      expect(v.originFlag, isNull);
    });

    test('지금 동작(결함 후보): 아프리카식에 언어 국기가 붙는다', () {
      final v = _v({'language': 'en', 'accent': 'african'});
      expect(v.originLabel, '아프리카식');
      expect(v.originFlag, '🇺🇸');
      expect(_v({'accent': 'african'}).originFlag, isNull);
    });

    test('이름이 있는 언어 코드는 모두 국기도 있다', () {
      const codes = [
        'ko', 'ja', 'en', 'zh', 'es', 'fr', 'de', 'it', 'pt', 'ru', 'ar', //
        'hi', 'tr', 'nl', 'pl', 'vi', 'id',
      ];
      for (final code in codes) {
        final v = _v({'language': code});
        expect(v.languageLabel, isNotNull, reason: code);
        expect(v.originFlag, isNotNull, reason: code);
      }
    });
  });
}
