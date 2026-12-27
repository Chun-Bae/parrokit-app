import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_pick_sheet.dart';

/// 자막 한 줄에서 모르는 단어를 골라 내 단어로 담는 창.
///
/// 전에는 쇼츠나 클립을 보다 모르는 단어를 만나도 담을 길이 없어, 외워 두었다가
/// 보관함에서 손으로 적어야 했다(손님 눈 목록 35 '키2', 12-26). 고르는 칩과 그
/// 뒤의 흐름은 문장 상세의 '단어 저장'과 같다.
class LineWordsSheet extends StatefulWidget {
  const LineWordsSheet({
    super.key,
    required this.accountId,
    required this.language,
    required this.text,
    required this.translation,
  });

  final String accountId;
  final String language;

  /// 자막 줄의 원문과 해석. 담는 단어의 예문이 된다.
  final String text;
  final String translation;

  @override
  State<LineWordsSheet> createState() => _LineWordsSheetState();
}

class _LineWordsSheetState extends State<LineWordsSheet>
    with NoticeState<LineWordsSheet> {
  List<String> _saved = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadSaved());
  }

  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final words =
          await MyWordStore.loadForSoon(widget.accountId, widget.language);
      if (!mounted) return;
      setState(() => _saved = [for (final word in words) word.word.trim()]);
    } catch (_) {/* 표시만 없고 저장은 그대로 된다. */}
  }

  Future<void> _save(String word) async {
    final picked = await pickAndSaveWord(
      context,
      accountId: widget.accountId,
      language: widget.language,
      word: word,
      text: widget.text,
      translation: widget.translation,
    );
    if (!mounted || picked == null) return;
    showNotice(
      picked.message,
      action: addMeaningAction(
        context,
        accountId: widget.accountId,
        word: picked.word,
        text: widget.text,
        translation: widget.translation,
        onDone: showNotice,
      ),
    );
    await _loadSaved();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final translation = widget.translation.trim();
    final message = notice;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.text, style: context.texts.titleLarge),
            if (translation.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(translation,
                  style: context.texts.bodyMedium
                      .copyWith(color: colors.onSurfaceVariant)),
            ],
            const SizedBox(height: 18),
            // 자막은 문장보다 길 때가 많아, 문장 상세(12개)보다 넉넉히 보여 준다.
            TextWordPicks(
              text: widget.text,
              language: widget.language,
              limit: 40,
              wholeWhenSingle: true,
              onPick: _save,
              saved: _saved,
            ),
            // 토스트는 창 뒤에 깔려 안 보인다. 창 안에 적는다.
            if (message != null) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: hideNotice,
                child: Container(
                  key: const ValueKey('line-words-notice'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: colors.inverseSurface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Text(message,
                          style: context.texts.bodyMedium
                              .copyWith(color: colors.onInverseSurface)),
                    ),
                    NoticeActionButton(noticeAction, onTap: hideNotice),
                  ]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
