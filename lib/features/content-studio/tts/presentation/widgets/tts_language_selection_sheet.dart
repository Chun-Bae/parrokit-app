import 'package:flutter/material.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';
import 'package:parrokit/features/content-studio/tts/domain/models/tts_language.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';

class TtsLanguageSelectionSheet extends StatefulWidget {
  const TtsLanguageSelectionSheet({super.key, required this.provider});

  final TtsProvider provider;

  @override
  State<TtsLanguageSelectionSheet> createState() =>
      _TtsLanguageSelectionSheetState();
}

class _TtsLanguageSelectionSheetState extends State<TtsLanguageSelectionSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<TtsLanguage> _filteredLanguages = supportedTtsLanguages;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterLanguages(String query) {
    setState(() {
      _filteredLanguages = searchTyping(
              query,
              (has) => [
                    for (final lang in supportedTtsLanguages)
                      if (has(lang.displayName) || has(lang.ttsCode)) lang,
                  ],
              isEmpty: (found) => found.isEmpty) ??
          supportedTtsLanguages;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.8,
      ),
      decoration: BoxDecoration(
        color: context.tokens.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      // 시트는 화면 아래 끝까지 깔린다. 아래 시스템 줄(안드로이드 세 단추 48dp·
      // 아이폰 홈 막대 34pt)을 비우지 않으면 목록 끝 줄이 그 밑에 깔린다
      // (안드로이드 점검 173, 172번 '고르기' 창과 같은 것).
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              // 가로로 눕힌 폰은 한 줄이 아쉽다.
              isShortScreen(context) ? AppSpacing.sm : AppSpacing.xl),
          child: SheetSearchLayout(
            // 손잡이는 앱 테마(showDragHandle)가 그린다. 직접 하나 더 그려 둘이
            // 보였다(아이폰 시뮬레이터, 안드로이드 점검 176).
            head: Center(
              child: Text(
                '언어 고르기',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            field: TextField(
              controller: _searchController,
              onChanged: _filterLanguages,
              decoration: InputDecoration(
                hintText: '언어 검색...',
                prefixIcon: const Icon(Icons.search_rounded),
                // 다른 검색 칸에는 다 있는데 여기만 없었다(12-28).
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        key: const ValueKey('tts-language-search-clear'),
                        tooltip: '지우기',
                        onPressed: () {
                          _searchController.clear();
                          _filterLanguages('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                filled: true,
                fillColor: context.tokens.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                    vertical: 0, horizontal: AppSpacing.md),
              ),
            ),
            // 전에는 찾은 것이 없으면 아무 말 없이 비어 있었다.
            results: _filteredLanguages.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: Text('검색 결과가 없어요.'),
                  )
                : ListView.builder(
                    itemCount: _filteredLanguages.length,
                    itemBuilder: (context, index) {
                      final lang = _filteredLanguages[index];
                      final isSelected =
                          widget.provider.language == lang.ttsCode;

                      return ListTile(
                        title: Text(
                          lang.displayName,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected ? context.tokens.primary : null,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(Icons.check_circle_rounded,
                                color: theme.colorScheme.primary)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        onTap: () {
                          if (widget.provider.language != lang.ttsCode) {
                            widget.provider.updateLanguage(lang.ttsCode);
                            widget.provider.fetchAvailableVoices();
                          }
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
