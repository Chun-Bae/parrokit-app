import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/content-studio/tts/domain/validators/tts_validator.dart';

/// 챗봇이 써 준 글 가운데 음성으로 만들 것을 고른다. 고른 글을 차례대로 이어
/// 돌려주고, 그만두면 null이다.
///
/// 여러 사람의 대화는 한 사람의 말이 한 줄로 나뉘어 온다. 전에는 하나만 고를
/// 수 있어 대화를 통째로 넣을 길이 없었다(12-26).
Future<String?> showScriptRecommendationSheet(
  BuildContext context,
  List<String> scripts,
) async {
  if (scripts.isEmpty) return null;

  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final chosen = <int>{0};
  String joined() => [
        for (var i = 0; i < scripts.length; i++)
          if (chosen.contains(i)) scripts[i],
      ].join('\n');

  return showAppSheet<String>(
    context: context,
    builder: (BuildContext sheetContext) {
      return StatefulBuilder(builder: (context, setState) {
        final length = joined().length;
        final fits = length > 0 && length <= maxTtsTextLength;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '어떤 글을 넣을까요?',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.5,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: scripts.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final isSelected = chosen.contains(index);
                        return MergeSemantics(
                          child: Semantics(
                            // 적지 않으면 아이폰에서 못 고르는 것으로 읽힌다.
                            enabled: true,
                            checked: isSelected,
                            child: InkWell(
                              onTap: () => setState(() => isSelected
                                  ? chosen.remove(index)
                                  : chosen.add(index)),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.md),
                                  border: Border.all(
                                    color: isSelected
                                        ? context.tokens.primary
                                        : (context.tokens.dividerSubtle),
                                    width: isSelected ? 2 : 1,
                                  ),
                                  color: isSelected
                                      ? context.tokens.primary
                                          .withValues(alpha: 0.1)
                                      : (isDark
                                          ? context.tokens.surfaceContainer
                                          : context.tokens.surface),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isSelected
                                          ? Icons.check_box_rounded
                                          : Icons
                                              .check_box_outline_blank_rounded,
                                      color: isSelected
                                          ? context.tokens.primary
                                          : (context.tokens.textTertiary),
                                      size: 20,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        scripts[index],
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: context.tokens.textPrimary,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '$length / $maxTtsTextLength자',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: length > maxTtsTextLength
                        ? theme.colorScheme.error
                        : context.tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('취소'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: fits
                            ? () => Navigator.of(sheetContext).pop(joined())
                            : null,
                        child: const Text('넣기'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      });
    },
  );
}
