import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

/// 읽을 언어 고르기. 일곱 줄이 한눈에 다 보여 검색 칸은 두지 않는다.
class TtsLanguageSelectionSheet extends StatelessWidget {
  const TtsLanguageSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  Widget build(BuildContext context) => StudioChoiceSheet<TtsLanguage>(
        title: '언어 고르기',
        items: supportedTtsLanguages,
        nameOf: (language) => language.name,
        isSelected: (language, _) => provider.language == language.ttsCode,
        accent: Theme.of(context).colorScheme.primary,
        onPick: (language) {
          // 같은 언어를 다시 고르면 골라 둔 목소리를 그대로 둔다.
          if (provider.language == language.ttsCode) return;
          provider.updateLanguage(language.ttsCode);
          provider.fetchAvailableVoices();
        },
      );
}
