import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

class TtsGeminiVoiceSelectionSheet extends StatelessWidget {
  const TtsGeminiVoiceSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  Widget build(BuildContext context) => StudioChoiceSheet<TtsGeminiVoice>(
        title: '목소리 고르기',
        items: geminiVoices,
        nameOf: (voice) => voice.name,
        descriptionOf: (voice) => voice.description,
        // Gemini의 경우 기본값이 비어있을 수 있으므로 빈 값이면 첫 번째를 선택한 것으로 간주
        isSelected: (voice, index) =>
            provider.voiceId == voice.id ||
            (provider.voiceId.isEmpty && index == 0),
        accent: StudioColors.geminiPurple,
        onPick: (voice) => provider.updateVoiceId(voice.id),
      );
}
