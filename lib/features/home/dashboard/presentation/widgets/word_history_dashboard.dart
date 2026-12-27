import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/widgets/keyboard_focus_ring.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart'
    show showWordDetails;
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';

/// 홈의 '내 단어 기록'(사용자 요청 2026-12-02: "내 문장 기록 말고 단어 기록도
/// 한눈에"). '내 문장 기록' 카드 바로 아래, 같은 모양이다.
///
/// 숫자 셋(모은 단어·오늘 복습·익힌 단어), 익숙함 막대, 최근 모은 단어 셋.
/// 오늘 복습할 단어가 있으면 보관함과 **같은 복습 창**을 바로 연다
/// (`openWordReview`, 여는 자리는 그 함수 하나).
class WordHistoryDashboard extends StatefulWidget {
  const WordHistoryDashboard({
    super.key,
    required this.accountId,
    required this.language,
    this.onViewAll,
    this.onLoaded,
  });

  /// 단어를 새로 읽었을 때.
  final VoidCallback? onLoaded;
  final String accountId;
  final String language;
  final VoidCallback? onViewAll;

  @override
  State<WordHistoryDashboard> createState() => _WordHistoryDashboardState();
}

/// 단어의 익숙함. 복습 기록으로 정한다.
enum WordFamiliarity {
  /// 아직 한 번도 복습하지 않았다.
  fresh('새 단어'),

  /// 복습했지만 간격이 아직 짧다.
  learning('익히는 중'),

  /// 맞히고 맞혀 다음 복습이 [masteredIntervalDays]일 넘게 뒤다.
  mastered('익힘');

  const WordFamiliarity(this.label);
  final String label;
}

/// 다음 복습이 이만큼(일) 넘게 벌어지면 익힌 단어로 본다.
///
/// 복습 간격은 1 → 3 → 7 → 14일쯤으로 벌어진다(`WordReviewStore`). 두 주를
/// 넘겨도 기억한다면 익힌 것으로 본다.
const int masteredIntervalDays = 14;

WordFamiliarity familiarityOf(WordReview? review) {
  if (review == null || review.lastReviewedAt == null) {
    return WordFamiliarity.fresh;
  }
  if (review.step > 0 && review.intervalOrFromStep >= masteredIntervalDays) {
    return WordFamiliarity.mastered;
  }
  return WordFamiliarity.learning;
}

/// 카드가 보여 줄 숫자. 화면 없이 셀 수 있게 따로 둔다.
@immutable
class WordHistorySummary {
  const WordHistorySummary({
    required this.total,
    required this.due,
    required this.counts,
    required this.recent,
  });

  factory WordHistorySummary.build(
    List<MyWord> words,
    Map<String, WordReview> reviews, {
    required DateTime now,
    int recentCount = 3,
  }) {
    final counts = {for (final f in WordFamiliarity.values) f: 0};
    for (final word in words) {
      final f = familiarityOf(reviews[word.id]);
      counts[f] = counts[f]! + 1;
    }
    // 넣은 날이 있으면 최근 것부터, 없으면 저장된 차례의 뒤쪽이 최근이다
    // (보관함 단어 탭도 뒤집어서 보여 준다).
    final ordered = List<MyWord>.of(words.reversed);
    if (ordered.every((w) => w.addedAt != null)) {
      ordered.sort((a, b) => b.addedAt!.compareTo(a.addedAt!));
    }
    return WordHistorySummary(
      total: words.length,
      due: dueFrom(words: words, reviews: reviews, now: now),
      counts: counts,
      recent: ordered.take(recentCount).toList(growable: false),
    );
  }

  final int total;
  final DueWords due;
  final Map<WordFamiliarity, int> counts;
  final List<MyWord> recent;

  bool get isEmpty => total == 0;
  int get mastered => counts[WordFamiliarity.mastered] ?? 0;
}

class _WordHistoryDashboardState extends State<WordHistoryDashboard>
    with NewDayOnResume {
  WordHistorySummary? summary;
  Map<String, WordReview> reviews = const {};

  @override
  void initState() {
    super.initState();
    // 단어를 넣거나 지우거나 복습하면 오른다(복습 기록도 이 값을 올린다).
    MyWordStore.revision.addListener(load);
    load();
  }

  @override
  void dispose() {
    MyWordStore.revision.removeListener(load);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant WordHistoryDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId ||
        oldWidget.language != widget.language) {
      load();
    }
  }

  @override
  void onNewDay(DateTime before) => load();

  Future<void> load() async {
    final accountId = widget.accountId;
    final language = widget.language;
    try {
      await for (final all
          in MyWordStore.loadInSteps(accountId, empty: summary == null)) {
        final words = all.where((w) => w.language == language).toList();
        final loaded = await WordReviewStore.loadAll(accountId);
        if (!mounted ||
            accountId != widget.accountId ||
            language != widget.language) {
          return;
        }
        setState(() {
          reviews = loaded;
          summary =
              WordHistorySummary.build(words, loaded, now: DateTime.now());
        });
        widget.onLoaded?.call();
      }
    } catch (_) {
      // 기록을 못 읽으면 빈 상태로 보여 준다.
      if (mounted) {
        setState(() => summary =
            WordHistorySummary.build(const [], const {}, now: DateTime.now()));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final data = summary;
    return Container(
      key: const ValueKey('word-history-dashboard'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('내 단어 기록',
                  style: context.texts.headlineSmall
                      .copyWith(color: palette.ink, letterSpacing: -0.4))),
          if (widget.onViewAll != null)
            TextButton(
                onPressed: widget.onViewAll,
                child: Text('전체 보기', style: TextStyle(color: palette.muted))),
        ]),
        const SizedBox(height: 12),
        if (data == null)
          const SizedBox(
              height: 80, child: Center(child: CircularProgressIndicator()))
        else if (data.isEmpty)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('아직 모은 단어가 없어요. 문장에서 단어를 저장하면 여기에 모여요.',
                  style: context.texts.labelMedium
                      .copyWith(color: palette.muted, height: 1.5)))
        else ...[
          Row(children: [
            // 가운데에 '오늘 복습' 수가 있었다. 바로 아래 단추가 같은 수를
            // 적어서 뺐다(군더더기 덜기, 12-27).
            _Stat(label: '모은 단어', value: '${data.total}'),
            _Stat(label: '익힌 단어', value: '${data.mastered}'),
          ]),
          const SizedBox(height: 18),
          _FamiliarityBar(counts: data.counts),
          if (!data.due.isEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('word-history-review'),
                onPressed: () => openWordReview(context,
                    accountId: widget.accountId, due: data.due),
                icon: const Icon(Icons.style_rounded, size: 18),
                label: Text('오늘 복습 ${data.due.count}개'),
              ),
            ),
          ],
          if (data.recent.isNotEmpty) ...[
            const SizedBox(height: 20),
            Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('최근 모은 단어',
                    style: context.texts.bodySmall
                        .copyWith(color: palette.muted))),
            for (final word in data.recent)
              _WordRow(
                word: word,
                familiarity: familiarityOf(reviews[word.id]),
                onTap: () => showWordDetails(context,
                    word: word, accountId: widget.accountId),
              ),
          ],
        ],
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return Expanded(
        child: Column(children: [
      // 많이 쌓이면 '12340회'가 두 줄로 갈라져 옆 칸과 높이가 어긋났다(손님 눈
      // 목록 26 고2, 12-25). 한 줄로 두고, 모자라면 줄인다.
      // 높이는 그대로 둬서 옆 칸과 이름 줄이 어긋나지 않게 한다.
      Container(
        height: MediaQuery.textScalerOf(context)
                .scale(context.texts.headlineSmall.fontSize!) *
            (context.texts.headlineSmall.height ?? 1.3),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              maxLines: 1,
              style: context.texts.headlineSmall.copyWith(color: palette.ink)),
        ),
      ),
      const SizedBox(height: 2),
      Text(label,
          style: context.texts.labelSmall.copyWith(color: palette.muted)),
    ]));
  }
}

Color familiarityColor(BuildContext context, WordFamiliarity f) {
  final palette = HomeTokens.of(context);
  return switch (f) {
    WordFamiliarity.fresh => palette.mastery[0],
    WordFamiliarity.learning => palette.mastery[1],
    WordFamiliarity.mastered => palette.mastery[2],
  };
}

class _FamiliarityBar extends StatelessWidget {
  const _FamiliarityBar({required this.counts});
  final Map<WordFamiliarity, int> counts;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
              height: 10,
              child: Row(children: [
                for (final f in WordFamiliarity.values.reversed)
                  if ((counts[f] ?? 0) > 0)
                    Expanded(
                        flex: counts[f]!,
                        child: ColoredBox(color: familiarityColor(context, f))),
              ]))),
      const SizedBox(height: 8),
      Wrap(spacing: 14, runSpacing: 4, children: [
        for (final f in WordFamiliarity.values.reversed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: familiarityColor(context, f),
                    shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('${f.label} ${counts[f] ?? 0}',
                style: context.texts.labelSmall.copyWith(color: palette.muted)),
          ]),
      ]),
    ]);
  }
}

class _WordRow extends StatelessWidget {
  const _WordRow(
      {required this.word, required this.familiarity, required this.onTap});
  final MyWord word;
  final WordFamiliarity familiarity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    // 문장 기록의 줄과 같다 — 카드 바탕색에 초점 덮개가 깔려 안 보였다.
    return KeyboardFocusRing(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Semantics(
          button: true,
          child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Container(
                        width: 4,
                        height: 34,
                        decoration: BoxDecoration(
                            color: familiarityColor(context, familiarity),
                            borderRadius:
                                BorderRadius.circular(AppRadius.track))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(word.word,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.bodyMedium
                                  .copyWith(color: palette.ink)),
                          if (word.meaning.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(word.meaning,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.texts.labelSmall
                                    .copyWith(color: palette.muted)),
                          ],
                        ])),
                    Text(familiarity.label,
                        style: context.texts.labelSmall.copyWith(
                            color: familiarity == WordFamiliarity.fresh
                                ? palette.muted
                                : familiarity == WordFamiliarity.learning
                                    ? palette.primary
                                    : palette.good)),
                  ])))),
    );
  }
}
