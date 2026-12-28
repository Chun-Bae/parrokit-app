// 많이 연습한 문장 순위. 홈 맨 아래, 학습 캘린더 다음에 둔다.
//
// 전에는 이 자리에 날짜별 '학습 그래프'가 있었다. 캘린더와 같은 기록을 한 번 더
// 그린 것이라 빼고, 문장마다 센 횟수를 보여 주는 이 카드로 바꿨다(사용자 요청
// 2026-12-28).

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart'
    show showSentenceDetails;

/// 순위 한 줄.
typedef MostPracticed = ({
  DefaultConversationSentence sentence,
  int practiced,
  int listened,
});

/// 따라 말하기와 듣기를 더해 많은 순서로 [limit]개. 같으면 따라 말하기가 많은 쪽이
/// 먼저다. 한 번도 하지 않은 문장은 넣지 않는다.
List<MostPracticed> mostPracticedSentences(
  List<DefaultConversationSentence> sentences,
  Map<String, SentenceActivity> activities, {
  int limit = 5,
}) {
  final ranked = <MostPracticed>[
    for (final sentence in sentences)
      if (activities[sentence.id] case final activity?
          when activity.practiceCount + activity.listenCount > 0)
        (
          sentence: sentence,
          practiced: activity.practiceCount,
          listened: activity.listenCount,
        ),
  ]..sort((a, b) {
      final total = (b.practiced + b.listened) - (a.practiced + a.listened);
      return total != 0 ? total : b.practiced - a.practiced;
    });
  return ranked.take(limit).toList(growable: false);
}

class MostPracticedCard extends StatefulWidget {
  const MostPracticedCard({
    super.key,
    required this.accountId,
    required this.language,
  });

  final String accountId;
  final String language;

  @override
  State<MostPracticedCard> createState() => _MostPracticedCardState();
}

class _MostPracticedCardState extends State<MostPracticedCard> {
  List<MostPracticed> ranked = const [];

  @override
  void initState() {
    super.initState();
    SentenceActivityStore.activityRevision.addListener(load);
    load();
  }

  @override
  void dispose() {
    SentenceActivityStore.activityRevision.removeListener(load);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MostPracticedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId ||
        oldWidget.language != widget.language) {
      ranked = const [];
      load();
    }
  }

  Future<void> load() async {
    final (accountId, language) = (widget.accountId, widget.language);
    try {
      await for (final all
          in MySentenceStore.loadInSteps(accountId, empty: ranked.isEmpty)) {
        final activities = await SentenceActivityStore.loadAll(accountId);
        if (!mounted ||
            accountId != widget.accountId ||
            language != widget.language) {
          return;
        }
        setState(() => ranked = mostPracticedSentences([
              for (final s in all)
                if (s.language == language) s
            ], activities));
      }
    } catch (_) {
      // 못 읽으면 보이던 대로 둔다. 다음에 읽을 때 다시 본다.
    }
  }

  void _open(DefaultConversationSentence sentence) =>
      showSentenceDetails(context,
          sentence: sentence, accountId: widget.accountId);

  @override
  Widget build(BuildContext context) {
    // 기록이 없으면 카드를 두지 않는다. 바로 위 '내 문장 기록'이 이미 알린다.
    if (ranked.isEmpty) return const SizedBox.shrink();
    final palette = HomeTokens.of(context);
    final most = ranked.first.practiced + ranked.first.listened;
    final label = context.texts.labelSmall.copyWith(color: palette.muted);
    final practiceColor = palette.primary;
    final listenColor = palette.mastery[1];

    Widget legend(Color color, String text) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(text, style: label),
        ]);

    return Padding(
      padding: const EdgeInsets.only(top: 30),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppRadius.xxl),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('많이 연습한 문장',
              style: context.texts.headlineSmall
                  .copyWith(color: palette.ink, letterSpacing: -0.4)),
          const SizedBox(height: 10),
          for (final item in ranked)
            KeyboardFocusRing(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Semantics(
                button: true,
                label: '${item.sentence.text}, 따라 말하기 ${item.practiced}번, '
                    '듣기 ${item.listened}번',
                excludeSemantics: true,
                // 아래를 가렸으니 누르기를 직접 준다. 없으면 화면 읽기로 안 열린다.
                onTap: () => _open(item.sentence),
                child: InkWell(
                  key: ValueKey('most-practiced-${item.sentence.id}'),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => _open(item.sentence),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(item.sentence.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.texts.bodyMedium
                                        .copyWith(color: palette.ink))),
                            const SizedBox(width: 12),
                            Text('${item.practiced + item.listened}번',
                                style: label),
                          ]),
                          const SizedBox(height: 6),
                          FractionallySizedBox(
                            widthFactor:
                                (item.practiced + item.listened) / most,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: SizedBox(
                                height: 10,
                                // 색 칸은 자식이 없어 늘려 주지 않으면 높이가 0이다.
                                child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (item.practiced > 0)
                                        Expanded(
                                            flex: item.practiced,
                                            child: ColoredBox(
                                                color: practiceColor)),
                                      if (item.listened > 0)
                                        Expanded(
                                            flex: item.listened,
                                            child:
                                                ColoredBox(color: listenColor)),
                                    ]),
                              ),
                            ),
                          ),
                        ]),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 14, runSpacing: 4, children: [
            legend(practiceColor, '따라 말하기'),
            legend(listenColor, '듣기'),
          ]),
        ]),
      ),
    );
  }
}
