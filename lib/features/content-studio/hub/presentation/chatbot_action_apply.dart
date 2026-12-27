import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';

/// 챗봇이 음성 탭으로 보낸 것을 음성 만들기 칸에 채운다(정리 잡 반복 395).
///
/// 전에는 허브 화면의 `build` 안, 챗봇 단추의 콜백에 마흔 줄로 들어 있었다.
/// 화면을 띄우지 않고는 볼 수 없어 한 줄도 테스트가 안 돌았다. 하는 일은
/// 그대로 옮겼다 — 실려 온 칸만 바꾼다. 엔진 이름은 'elevenlabs'·'gemini'만
/// 알아듣고 나머지는 Google로 둔다(전에는 'gemini'도 Google이 됐다 — 서버의
/// 챗봇 답 꼴은 엔진 이름을 글로 받는다, 2026-12-03 고침).
///
/// 적어 둔 글을 덮었으면 그 글을 돌려준다. 되돌릴 수 있게 하려는 것이다.
/// 전에는 '추가하기'를 누르면 적던 글이 말없이 사라졌다(12-26).
String? applyChatbotVoiceAction(TtsProvider tts, Map<String, dynamic>? data) {
  if (data == null) return null;
  final before = tts.text;
  if (data['text'] != null) {
    tts.updateText(data['text'] as String);
  }
  // 모델이 지어낸 언어 코드('en', 'en-GB')를 그대로 두면 언어 칸이 비고 만들 때
  // 실패한다. 같은 언어로 맞추고, 모르는 언어면 고른 것을 둔다.
  final language = data['language'];
  if (language is String) {
    final spoken = language.split('-').first.toLowerCase();
    final known = supportedTtsLanguages.where((l) =>
        l.ttsCode == language ||
        l.mlKitCode == spoken ||
        l.ttsCode.startsWith('$spoken-'));
    if (known.isNotEmpty) tts.updateLanguage(known.first.ttsCode);
  }
  if (data['provider'] != null) {
    final type = switch (data['provider']) {
      'elevenlabs' => TtsProviderType.elevenlabs,
      'gemini' => TtsProviderType.gemini,
      _ => TtsProviderType.google,
    };
    tts.updateProviderType(type);
  }
  // 목소리 이름(voiceId)은 넣지 않는다. 챗봇은 목소리 목록을 몰라 지어낸 이름을
  // 보내고, 그대로 두면 만들 때 실패한다.
  return before.trim().isNotEmpty && tts.text != before ? before : null;
}

/// 챗봇이 영상 탭으로 보낸 것을 영상 만들기 칸에 채운다(정리 잡 반복 395).
///
/// 장면(`prompt`)·화면 비율(`ratio`)·대사(`script`) 가운데 실려 온 것만 바꾼다.
void applyChatbotVideoAction(VideoProvider video, Map<String, dynamic>? data) {
  if (data == null) return;
  if (data['prompt'] != null) {
    video.updateScenePrompt(data['prompt'] as String);
  }
  if (data['ratio'] != null) {
    video.updateRatio(data['ratio'] as String);
  }
  if (data['script'] != null) {
    video.updateDialogue(data['script'] as String);
  }
}
