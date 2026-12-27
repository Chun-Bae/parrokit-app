import 'package:flutter/material.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/text_language.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';

/// 적은 글이 고른 언어와 다르면 그 언어로 바꾸는 단추를 띄운다(12-26).
///
/// 영어를 고른 채 일본어를 적어도 아무 말이 없어서, 그대로 담으면 영어 목소리로
/// 읽고 영어 복습에 섞였다. 맞게 골랐으면 자리도 차지하지 않는다.
class SwitchLanguageChips extends StatelessWidget {
  const SwitchLanguageChips({
    super.key,
    required this.text,
    required this.language,
    required this.onChanged,
  });

  final TextEditingController text;
  final String language;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: text,
        builder: (context, _) {
          final names = likelyLanguages(text.text, language: language);
          if (names.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final name in names)
                  ActionChip(
                    key: ValueKey('switch-language-$name'),
                    avatar: ExcludeSemantics(
                        child: Text(learningLanguageFor(name).flag)),
                    label: Text('$name로 바꾸기'),
                    onPressed: () => onChanged(name),
                  ),
              ],
            ),
          );
        },
      );
}
