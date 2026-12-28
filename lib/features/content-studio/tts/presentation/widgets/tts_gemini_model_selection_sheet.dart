import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';
import 'package:parrokit/features/content-studio/shared/studio_colors.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_gemini_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

class TtsGeminiModelSelectionSheet extends StatelessWidget {
  const TtsGeminiModelSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  Widget build(BuildContext context) => StudioChoiceSheet<TtsGeminiModel>(
        title: '모델 고르기',
        items: geminiModels,
        nameOf: (model) => model.name,
        descriptionOf: (model) => model.description,
        isSelected: (model, _) =>
            provider.modelId == model.id ||
            // 예전엔 'gemini-2.5-flash'와 비교해 기본 모델에 체크가 안 붙었다.
            (provider.modelId == null && model.id == defaultGeminiTtsModelId),
        accent: StudioColors.geminiPurple,
        onPick: (model) => provider.updateModelId(model.id),
      );
}
