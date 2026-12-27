import 'package:flutter/material.dart';

import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';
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

class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({required this.selected});

  final String selected;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

/// 목록이 차지할 수 있는 화면 높이 비율.
const _listHeightRatio = 0.48;

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  late final TextEditingController searchController;
  String query = '';

  @override
  void initState() {
    super.initState();
    searchController = TextEditingController()
      ..addListener(() {
        if (mounted) setState(() => query = searchController.text.trim());
      });
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final languages = searchTyping(
            query,
            (has) => availableLearningLanguages
                .where((language) => has(language.searchTerms))
                .toList(growable: false),
            isEmpty: (found) => found.isEmpty) ??
        availableLearningLanguages;
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          2, // 드래그 핸들 바로 아래라 눈금보다 좁게 둔다
          AppSpacing.xl,
          isShortScreen(context) ? AppSpacing.sm : AppSpacing.xl,
        ),
        child: SheetSearchLayout(
          fill: false,
          headGap: isShortScreen(context) ? AppSpacing.sm : AppSpacing.lg,
          head: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '학습 언어',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '앵무새가 말하고 기록할 언어를 골라 주세요.',
                style: context.texts.bodySmall
                    .copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
          field: TextField(
            controller: searchController,
            decoration: InputDecoration(
              hintText: '언어 검색',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '검색어 지우기',
                      onPressed: searchController.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          results: ConstrainedBox(
            constraints: BoxConstraints(
              // 검색창과 안내 문구가 함께 보이도록 화면의 절반 아래로 묶는다.
              maxHeight: MediaQuery.sizeOf(context).height * _listHeightRatio,
            ),
            child: languages.isEmpty
                // '프랑스어'를 찾은 사람에게 '검색 결과가 없어요'라고만 하면
                // 못 배우는 것인지 잘못 찾은 것인지 알 수 없다('후3', 12-27).
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                        child: Text(
                      '${[
                        for (final one in availableLearningLanguages) one.label
                      ].join(', ')}를 배울 수 있어요.',
                      textAlign: TextAlign.center,
                    )),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: languages.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.xs),
                    itemBuilder: (context, index) {
                      final language = languages[index];
                      final selected = language.label == widget.selected;
                      // 고른 줄의 바탕은 목록 밖의 판에 그려져, 밀면 검색 칸
                      // 밑까지 삐져나왔다. 줄마다 제 판을 준다.
                      return Material(
                          type: MaterialType.transparency,
                          child: ListTile(
                            onTap: () => Navigator.pop(context, language.label),
                            tileColor: selected
                                ? colors.primaryContainer
                                    .withValues(alpha: 0.65)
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
                                : const Icon(Icons.chevron_right_rounded),
                          ));
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
