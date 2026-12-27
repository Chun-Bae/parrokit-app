import 'package:flutter/material.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/word_search_url.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';

/// '웹에서 찾기' 단추와 어디서 찾을지 고르는 칩(2026-12-03).
///
/// 단어 추가 시트에만 있던 것을 단어 고치기 시트에서도 쓰게 한 곳으로 뺐다
/// (사용자 요청). 패롯이 들지 않는다. 고른 사이트는 앱 설정에 남는다.
class WordWebSearchRow extends StatefulWidget {
  const WordWebSearchRow({
    super.key,
    required this.language,
    required this.word,
    this.onNeedsWord,
    this.onOpen,
  });

  /// 어느 언어의 사전을 열지.
  final String language;

  /// 지금 칸에 적힌 낱말. 누를 때마다 읽는다.
  final String Function() word;

  /// 낱말을 안 적고 눌렀을 때. 시트 안에 까닭을 적을 자리를 준다.
  final VoidCallback? onNeedsWord;

  /// 사전을 열기 직전에. 앞서 적은 '낱말을 먼저 적어 주세요'를 지울 자리다.
  final VoidCallback? onOpen;

  @override
  State<WordWebSearchRow> createState() => _WordWebSearchRowState();
}

class _WordWebSearchRowState extends State<WordWebSearchRow> {
  void _open() {
    final word = widget.word().trim();
    if (word.isEmpty) {
      widget.onNeedsWord?.call();
      return;
    }
    widget.onOpen?.call();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => WebDocumentScreen(
          title: wordSearchTitle(word),
          url: wordSearchUrl(
            language: widget.language,
            word: word,
            site: AppConfig.wordSearchSite,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 두 칸이 줄을 꽉 채운다(2026-12-09, 사용자 요청). 키·굴림을 맞추고,
    // 찾기는 옅은 파랑, 고르기는 옅은 회색으로 나눈다.
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
    );
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            key: const ValueKey('search-word-web'),
            // 단어가 없으면 흐리게 둔다(2026-12-09, 사용자 요청). 채우기
            // 단추와 같다.
            onPressed: widget.word().trim().isEmpty ? null : _open,
            style: FilledButton.styleFrom(
              backgroundColor: cs.primary.withValues(alpha: 0.10),
              foregroundColor: context.tokens.primary,
              shape: shape,
              minimumSize: const Size.fromHeight(_rowHeight),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.travel_explore_rounded, size: 18),
            label: const Text('웹에서 찾기'),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: PopupMenuButton<WordSearchSite>(
            key: const ValueKey('word-search-site'),
            tooltip: '어디서 찾을지 고르기',
            initialValue: AppConfig.wordSearchSite,
            shape: shape,
            position: PopupMenuPosition.under,
            onSelected: (site) {
              setState(() => AppConfig.wordSearchSite = site);
              AppConfig.saveToPrefs();
            },
            itemBuilder: (context) => [
              for (final site in WordSearchSite.values)
                PopupMenuItem<WordSearchSite>(
                  key: ValueKey('word-search-site-${site.name}'),
                  value: site,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(wordSearchSiteLabel(site, widget.language)),
                      ),
                      if (site == AppConfig.wordSearchSite)
                        Icon(Icons.check_rounded, size: 18, color: cs.primary),
                    ],
                  ),
                ),
            ],
            child: Semantics(
              button: true,
              child: Container(
                height: _rowHeight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: ShapeDecoration(
                  color: context.tokens.surfaceContainerHigh,
                  shape: shape,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.public_rounded,
                        size: 18, color: cs.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        AppConfig.wordSearchSite.label,
                        key: const ValueKey('word-search-site-label'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.labelLarge
                            .copyWith(color: cs.onSurface),
                      ),
                    ),
                    Icon(Icons.expand_more_rounded,
                        size: 20, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 두 칸의 키. 아래 입력칸보다 낮게 둔다.
const double _rowHeight = 44;
