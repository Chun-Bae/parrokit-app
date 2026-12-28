import 'package:flutter/material.dart';
import 'package:parrokit/features/content-studio/shared/studio_choice_sheet.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/features/content-studio/video/presentation/video_provider.dart';

class VideoModelSelectionSheet extends StatelessWidget {
  const VideoModelSelectionSheet({super.key, required this.provider});

  final VideoProvider provider;

  @override
  Widget build(BuildContext context) => StudioChoiceSheet<VideoGenerationModel>(
        title: '영상 만들 모델 고르기',
        items: veo31Models,
        nameOf: (model) => model.name,
        descriptionOf: (model) => model.description,
        isSelected: (model, _) => provider.model == model.id,
        accent: Theme.of(context).colorScheme.primary,
        onPick: (model) => provider.updateModel(model.id),
      );
}
