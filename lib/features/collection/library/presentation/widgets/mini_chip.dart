import 'package:flutter/material.dart';
import 'package:parrokit/core/content/typed_tags.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';

class MiniChip extends StatelessWidget {
  const MiniChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        tagLabel(label),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: cs.onSecondaryContainer.withValues(alpha: 0.8),
            ),
      ),
    );
  }
}

/// 목록 한 줄에 놓는 태그. [maxShownTags]개를 넘으면 나머지 수를 적는다.
List<Widget> tagMiniChips(BuildContext context, List<String> names) => [
      for (final name in names.take(maxShownTags)) MiniChip(label: name),
      if (names.length > maxShownTags)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            '+${names.length - maxShownTags}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
    ];
