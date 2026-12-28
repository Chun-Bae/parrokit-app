import 'package:flutter/material.dart';

import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

class LearningLanguagePicker extends StatelessWidget {
  const LearningLanguagePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool compact;

  Future<void> openPicker(BuildContext context) async {
    final selected = await showAppSheet<String>(
      context: context,
      builder: (context) => _LanguagePickerSheet(selected: value),
    );
    if (selected != null && selected != value) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final language = learningLanguageFor(value);
    final colors = Theme.of(context).colorScheme;
    // 화면 읽기에는 '학습 언어 영어' 버튼 하나로 들린다. 전에는 작은 꼴에서
    // 국기와 '영어'만 들렸고 버튼이라는 말도 없었다(12-25).
    return Semantics(
        container: true,
        button: true,
        label: '학습 언어 ${language.label}',
        child: Material(
          color: compact
              ? colors.surface
              : colors.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            onTap: () => openPicker(context),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: ExcludeSemantics(
                child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? AppSpacing.sm : AppSpacing.md,
                vertical: compact ? AppSpacing.sm : AppSpacing.md,
              ),
              child: Row(
                mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Text(language.flag, style: context.texts.headlineSmall),
                  const SizedBox(width: AppSpacing.sm),
                  if (!compact)
                    Text(
                      '학습 언어',
                      style: context.texts.bodySmall
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                  if (!compact) const Spacer(),
                  Text(
                    language.label,
                    style: context.texts.bodyLarge,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            )),
          ),
        ));
  }
}

/// 언어를 누르면 바로 바뀌며 닫힌다.
///
/// 전에는 언어가 셋뿐인데 '언어 검색' 칸이 있었고, 제목 밑에 '앵무새가 말하고
/// 기록할 언어를 골라 주세요.'라고 적었다. 단어 추가 창이나 보관함에서 열어도 같은
/// 말이 나왔다. 둘 다 뺐다(군더더기 덜기, 12-29). 언어가 한 화면을 넘으면 그때
/// 검색 칸을 되살린다.
class _LanguagePickerSheet extends StatelessWidget {
  const _LanguagePickerSheet({required this.selected});

  final String selected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final short = isShortScreen(context);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          2, // 드래그 핸들 바로 아래라 눈금보다 좁게 둔다
          AppSpacing.xl,
          short ? AppSpacing.sm : AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '학습 언어',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            SizedBox(height: short ? AppSpacing.sm : AppSpacing.lg),
            // 눕힌 폰이나 큰 글씨에서는 밀어서 본다.
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: availableLearningLanguages.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: AppSpacing.xs),
                itemBuilder: (context, index) {
                  final language = availableLearningLanguages[index];
                  final selected = language.label == this.selected;
                  // 고른 줄의 바탕은 목록 밖의 판에 그려져, 밀면 제목 밑까지
                  // 삐져나왔다. 줄마다 제 판을 준다.
                  return Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        onTap: () => Navigator.pop(context, language.label),
                        tileColor: selected
                            ? colors.primaryContainer.withValues(alpha: 0.65)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        leading: Text(language.flag,
                            style: context.texts.headlineMedium),
                        title: Text(
                          language.label,
                          style: context.texts.bodyLarge
                              .copyWith(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(language.nativeLabel),
                        trailing: selected
                            ? Icon(Icons.check_circle_rounded,
                                color: colors.primary)
                            : null,
                      ));
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
