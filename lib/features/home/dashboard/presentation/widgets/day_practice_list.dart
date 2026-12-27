import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart'
    show showSentenceDetails;

/// 학습 캘린더에서 고른 날에 따라 말한 문장들. 누르면 문장 상세가 열린다.
///
/// 전에는 '12월 20일 · 3 / 5번'까지만 나와, 지난주에 연습한 그 문장을 다시 찾을
/// 길이 없었다(손님 눈 목록 50 '기3', 12-27).
class DayPracticeList extends StatefulWidget {
  const DayPracticeList({
    super.key,
    required this.accountId,
    required this.day,
  });

  final String accountId;
  final DateTime day;

  /// 처음에 보여 줄 줄 수. 나머지는 '더 보기'로 편다.
  static const int short = 5;

  @override
  State<DayPracticeList> createState() => _DayPracticeListState();
}

class _DayPracticeListState extends State<DayPracticeList> {
  List<(DefaultConversationSentence, double?)> _rows = const [];
  int _gone = 0;
  bool _all = false;

  @override
  void initState() {
    super.initState();
    PracticeLogStore.revision.addListener(_load);
    SentenceActivityStore.revision.addListener(_load);
    unawaited(_load());
  }

  @override
  void dispose() {
    PracticeLogStore.revision.removeListener(_load);
    SentenceActivityStore.revision.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(DayPracticeList old) {
    super.didUpdateWidget(old);
    if (old.day == widget.day && old.accountId == widget.accountId) return;
    _all = false;
    unawaited(_load());
  }

  Future<void> _load() async {
    final id = widget.accountId;
    final day = widget.day;
    try {
      final practiced = practicedOn(await PracticeLogStore.load(id), day);
      final mine = {
        for (final s in await MySentenceStore.loadCached(id)) s.id: s,
      };
      if (!mounted || id != widget.accountId || day != widget.day) return;
      setState(() {
        _rows = [
          for (final MapEntry(key: sentence, value: best) in practiced.entries)
            if (mine[sentence] case final found?) (found, best),
        ];
        // 하나도 못 읽었으면 지운 것이 아니라 아직 못 받은 것이다.
        _gone = mine.isEmpty ? 0 : practiced.length - _rows.length;
      });
    } catch (_) {/* 못 읽으면 횟수만 보인다. */}
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final small = context.texts.labelSmall.copyWith(color: palette.muted);
    final hidden = _all ? 0 : _rows.length - DayPracticeList.short;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_rows.isNotEmpty) const SizedBox(height: 8),
        for (final (sentence, best)
            in _all ? _rows : _rows.take(DayPracticeList.short))
          KeyboardFocusRing(
            borderRadius: BorderRadius.circular(AppRadius.md),
            // 줄이 하나뿐인 날에는 이 줄이 캘린더 카드와 한 덩이로 합쳐져, 화면
            // 읽기가 카드 전체를 단추 하나로 읽었다(아이폰에서 봄, 12-27).
            child: Semantics(
              container: true,
              button: true,
              child: InkWell(
                key: ValueKey('day-practice-${sentence.id}'),
                onTap: () => showSentenceDetails(context,
                    sentence: sentence, accountId: widget.accountId),
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(sentence.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.bodyMedium
                                    .copyWith(color: palette.ink)),
                            if (sentence.translation.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(sentence.translation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small),
                            ],
                          ],
                        ),
                      ),
                      if (best != null && best > 0) ...[
                        const SizedBox(width: 12),
                        Text('${(best * 100).round()}점',
                            style: context.texts.labelSmall
                                .copyWith(color: palette.ink)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (hidden > 0)
          TextButton(
            key: const ValueKey('day-practice-more'),
            onPressed: () => setState(() => _all = true),
            child: Text('$hidden개 더 보기'),
          ),
        if (_gone > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('지운 문장 $_gone개',
                key: const ValueKey('day-practice-gone'), style: small),
          ),
      ],
    );
  }
}
