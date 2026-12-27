// 챗봇이 보낸 것을 음성·영상 만들기 칸에 채우는 일(정리 잡 반복 395).
//
// 전에는 허브 화면 `build` 안의 콜백에 마흔 줄로 들어 있어 한 줄도 테스트가
// 안 돌았다. 함수로 꺼내 그대로 묶는다. 틀리면 챗봇이 만든 글이 음성 칸에
// 안 들어가거나, 고른 목소리·엔진이 조용히 다른 것으로 바뀐다.
//
// 실행: flutter test test/features/content_studio/chatbot_action_apply_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/content-studio/hub/presentation/chatbot_action_apply.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';

class _Wallet extends Fake implements UserProvider {
  @override
  int get coins => 100;
}

class _Video extends ChangeNotifier implements VideoProvider {
  final calls = <String>[];

  @override
  void updateScenePrompt(String newPrompt) => calls.add('prompt:$newPrompt');

  @override
  void updateRatio(String newRatio) => calls.add('ratio:$newRatio');

  @override
  void updateDialogue(String newDialogue) => calls.add('script:$newDialogue');

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late TtsProvider tts;

  setUp(() => tts = TtsProvider(userProvider: _Wallet()));
  tearDown(() => tts.dispose());

  group('음성 탭', () {
    test('실려 온 글·언어·엔진을 채우고, 지어낸 목소리는 넣지 않는다', () {
      applyChatbotVoiceAction(tts, {
        'text': 'Good morning.',
        'language': 'ja-JP',
        'provider': 'elevenlabs',
        'voiceId': 'rachel',
      });

      expect(tts.text, 'Good morning.');
      expect(tts.language, 'ja-JP');
      expect(tts.providerType, TtsProviderType.elevenlabs);
      // 챗봇은 목소리 목록을 모른다. 없는 이름을 넣으면 만들 때 실패한다.
      expect(tts.voiceId, isEmpty);
    });

    test('언어 코드가 조금 달라도 같은 언어로 맞추고, 모르는 언어면 그대로 둔다', () {
      for (final (sent, kept) in [
        ('en', 'en-US'),
        ('en-GB', 'en-US'),
        ('zh-CN', 'cmn-CN'),
        ('cmn-CN', 'cmn-CN'),
        ('ja', 'ja-JP'),
        ('tlh', 'ja-JP'),
      ]) {
        applyChatbotVoiceAction(tts, {'language': sent});
        expect(tts.language, kept, reason: sent);
      }
    });

    test('적어 둔 글을 덮었을 때만 그 글을 돌려준다', () {
      expect(applyChatbotVoiceAction(tts, {'text': '하나'}), isNull);
      expect(applyChatbotVoiceAction(tts, {'text': '하나'}), isNull);
      expect(applyChatbotVoiceAction(tts, {'text': '둘'}), '하나');
      expect(applyChatbotVoiceAction(tts, {'language': 'en-US'}), isNull);
    });

    test('실려 온 칸만 바꾸고 나머지는 그대로 둔다', () {
      tts.updateLanguage('ko-KR');
      tts.updateProviderType(TtsProviderType.elevenlabs);
      final voiceBefore = tts.voiceId;

      applyChatbotVoiceAction(tts, {'text': 'Only text.'});

      expect(tts.text, 'Only text.');
      expect(tts.language, 'ko-KR');
      expect(tts.providerType, TtsProviderType.elevenlabs);
      expect(tts.voiceId, voiceBefore);
    });

    test('실려 온 것이 없으면 아무것도 안 바꾼다', () {
      tts.updateText('그대로');
      applyChatbotVoiceAction(tts, null);
      applyChatbotVoiceAction(tts, const {});

      expect(tts.text, '그대로');
      expect(tts.providerType, TtsProviderType.google);
    });

    // 전에는 'elevenlabs'가 아니면 무엇이든 Google이 됐다(반복 395에서 찾음).
    test("엔진 이름 'gemini'는 Gemini로, 모르는 이름은 Google로 둔다", () {
      applyChatbotVoiceAction(tts, {'provider': 'gemini'});
      expect(tts.providerType, TtsProviderType.gemini);

      applyChatbotVoiceAction(tts, {'provider': 'google'});
      expect(tts.providerType, TtsProviderType.google);

      tts.updateProviderType(TtsProviderType.elevenlabs);
      applyChatbotVoiceAction(tts, {'provider': 'unknown'});
      expect(tts.providerType, TtsProviderType.google);
    });

    // 전에는 통째로 버려서 '추가하기'를 눌러도 칸이 비어 있었다(12-26).
    test('글이 한도를 넘으면 한도까지 채운다(음성 쪽 규칙)', () {
      applyChatbotVoiceAction(tts, {'text': 'a' * 10000});
      expect(tts.text, 'a' * maxTtsTextLength);
    });
  });

  group('영상 탭', () {
    test('실려 온 장면·비율·대사를 그 순서로 채운다', () {
      final video = _Video();
      applyChatbotVideoAction(video, {
        'prompt': 'a cat on a sofa',
        'ratio': '9:16',
        'script': 'A cat sleeps.',
      });

      expect(video.calls,
          ['prompt:a cat on a sofa', 'ratio:9:16', 'script:A cat sleeps.']);
    });

    test('실려 온 칸만 바꾼다', () {
      final video = _Video();
      applyChatbotVideoAction(video, {'script': 'Only words.'});

      expect(video.calls, ['script:Only words.']);
    });

    test('실려 온 것이 없으면 아무것도 안 바꾼다', () {
      final video = _Video();
      applyChatbotVideoAction(video, null);
      applyChatbotVideoAction(video, const {});

      expect(video.calls, isEmpty);
    });
  });

  test('허브는 챗봇이 보낸 것을 이 함수로만 채운다', () {
    final code = File(
            'lib/features/content-studio/hub/presentation/content_studio_hub_screen.dart')
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');
    expect(code, contains('applyChatbotVoiceAction('));
    expect(code, contains('applyChatbotVideoAction('));
    for (final setter in [
      'updateText(',
      'updateLanguage(',
      'updateVoiceId(',
      'updateScenePrompt(',
      'updateDialogue(',
      'updateRatio(',
    ]) {
      expect(code, isNot(contains(setter)), reason: setter);
    }
  });
}
