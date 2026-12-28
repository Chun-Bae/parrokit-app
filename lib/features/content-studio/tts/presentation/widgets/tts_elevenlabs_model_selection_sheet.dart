import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_elevenlabs_models.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

class TtsElevenLabsModelSelectionSheet extends StatelessWidget {
  const TtsElevenLabsModelSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  Widget build(BuildContext context) => StudioChoiceSheet<TtsElevenLabsModel>(
        title: '모델 고르기',
        items: elevenLabsModels,
        nameOf: (model) => model.name,
        descriptionOf: (model) => model.description,
        isSelected: (model, _) =>
            provider.modelId == model.id ||
            (provider.modelId == null && model.id == defaultElevenLabsModelId),
        accent: context.tokens.secondary,
        onPick: (model) => provider.updateModelId(model.id),
      );
}
