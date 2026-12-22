import 'package:flutter/material.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart'
    show ReviewButtonLabel, ReviewSheetNotice, wordReviewProgress;

/// 문장 복습 창을 연다(사용자 요청 2026-12-02: "문장도 단어처럼 복습").
///
/// 단어 복습과 같은 흐름이다 - 문장을 보고 뜻을 떠올린 뒤 '뜻 보기', 그다음
/// 다시/알아요/쉬워요. 고를 때마다 다음에 나올 날을 적어 두고, 간격은 단어와
/// **같은 규칙(SM-2)**으로 벌어진다(`SentenceReviewStore`).
///
/// 단어 복습과 달리 **크래커·XP를 주지 않는다**. 문장은 따라 말하기로 이미
/// 보상을 받으므로, 같은 문장에서 두 번 받지 않게 했다(줄지 말지는 사용자 몫).
Future<void> openSentenceReview(
  BuildContext context, {
  required String accountId,
  required List<DefaultConversationSentence> due,
  Map<String, WordReview> reviews = const {},
}) =>
    showAppSheet<void>(
      context: context,
      builder: (_) => SentenceReviewSheet(
        accountId: accountId,
        sentences: due,
        reviews: reviews,
      ),
    );

class SentenceReviewSheet extends StatefulWidget {
  const SentenceReviewSheet({
    super.key,
    required this.accountId,
    required this.sentences,
    this.reviews = const {},
  });

  final String accountId;
  final List<DefaultConversationSentence> sentences;
  final Map<String, WordReview> reviews;

  @override
  State<SentenceReviewSheet> createState() => _SentenceReviewSheetState();
}

class _SentenceReviewSheetState extends State<SentenceReviewSheet>
    with NoticeState<SentenceReviewSheet> {
  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  late List<DefaultConversationSentence> queue = widget.sentences;
  late final Map<String, WordReview> reviews = {...widget.reviews};
  int index = 0;
  bool revealed = false;
  int knownCount = 0;
  int round = 0;

  /// 이번 바퀴에서 '다시'를 고른 문장.
  final List<DefaultConversationSentence> again = [];

  Future<void> answer(ReviewRating rating) async {
    final sentence = queue[index];
    setState(() {
      if (rating == ReviewRating.again) {
        again.add(sentence);
      } else {
        knownCount++;
      }
      index++;
      revealed = false;
    });
    final next = await SentenceReviewStore.record(widget.accountId, sentence.id,
        rating: rating);
    if (mounted) setState(() => reviews[sentence.id] = next);
  }

  /// 이 답을 고르면 며칠 뒤에 다시 나오는지.
  String nextLabelFor(ReviewRating rating) {
    if (index >= queue.length) return '';
    return WordReviewStore.intervalLabel(
        WordReviewStore.previewInterval(reviews[queue[index].id], rating));
  }

  void reviewAgain() {
    setState(() {
      queue = List.of(again);
      again.clear();
      index = 0;
      knownCount = 0;
      revealed = false;
      round++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final done = index >= queue.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Text(round == 0 ? '오늘 문장 복습' : "'다시' 고른 문장",
                  key: const ValueKey('sentence-review-title'),
                  style: context.texts.titleLarge),
              const Spacer(),
              Text(
                  done
                      ? '${queue.length} / ${queue.length}'
                      : '${index + 1} / ${queue.length}',
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant)),
              IconButton(
                key: const ValueKey('close-sentence-review'),
                tooltip: '닫기',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: wordReviewProgress(index: index, total: queue.length),
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            const SizedBox(height: 24),
            if (done) ...[
              Icon(Icons.check_circle_rounded, size: 48, color: colors.primary),
              const SizedBox(height: 12),
              Text(round == 0 ? '오늘 문장 복습을 마쳤어요' : '다시 본 문장까지 끝냈어요',
                  key: const ValueKey('sentence-review-done'),
                  style: context.texts.titleMedium),
              const SizedBox(height: 4),
              Text('알아요 $knownCount개 · 다시 ${queue.length - knownCount}개',
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant)),
              const SizedBox(height: 20),
              if (again.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('sentence-review-again-round'),
                    onPressed: reviewAgain,
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: Text("'다시' 고른 ${again.length}개 한 번 더"),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const ValueKey('finish-sentence-review'),
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const Text('닫기'),
                ),
              ),
            ] else ...[
              Text(queue[index].text,
                  key: const ValueKey('sentence-review-text'),
                  textAlign: TextAlign.center,
                  style: context.texts.titleLarge),
              const SizedBox(height: 8),
              SpeakControls(
                key: ValueKey('sentence-review-speak-${queue[index].id}'),
                text: queue[index].text,
                language: queue[index].language,
                speakKey: const ValueKey('speak-review-sentence'),
                showRepeat: false,
                // 소리를 못 낼 때 알림은 시트 안에 띄운다(2026-12-14).
                onNotice: showNotice,
              ),
              if (notice case final shown?)
                ReviewSheetNotice(
                    text: shown,
                    onTap: hideNotice,
                    noticeKey: const ValueKey('sentence-review-notice')),
              const SizedBox(height: 8),
              SizedBox(
                height: 96,
                child: revealed
                    ? Column(children: [
                        Text(
                            queue[index].translation.isEmpty
                                ? '뜻을 아직 적지 않았어요'
                                : queue[index].translation,
                            key: const ValueKey('sentence-review-meaning'),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodyLarge),
                        if (queue[index].pronunciation.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(queue[index].pronunciation,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.bodySmall
                                  .copyWith(color: colors.onSurfaceVariant)),
                        ],
                      ])
                    : Center(
                        child: Text('뜻을 떠올려 보세요',
                            style: context.texts.bodyMedium
                                .copyWith(color: colors.onSurfaceVariant)),
                      ),
              ),
              const SizedBox(height: 16),
              if (!revealed)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    key: const ValueKey('reveal-sentence'),
                    onPressed: () => setState(() => revealed = true),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48)),
                    child: const Text('뜻 보기'),
                  ),
                )
              else
                Row(children: [
                  for (final (rating, label, key) in [
                    (ReviewRating.again, '다시', 'sentence-review-again'),
                    (ReviewRating.known, '알아요', 'sentence-review-known'),
                    (ReviewRating.easy, '쉬워요', 'sentence-review-easy'),
                  ]) ...[
                    if (rating != ReviewRating.again) const SizedBox(width: 8),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        rating == ReviewRating.known
                            ? FilledButton(
                                key: ValueKey(key),
                                onPressed: () => answer(rating),
                                style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48)),
                                child: ReviewButtonLabel(label))
                            : OutlinedButton(
                                key: ValueKey(key),
                                onPressed: () => answer(rating),
                                style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48)),
                                child: ReviewButtonLabel(label)),
                        const SizedBox(height: 4),
                        Text(nextLabelFor(rating),
                            key: ValueKey('sentence-review-next-$label'),
                            style: context.texts.labelSmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ]),
                    ),
                  ],
                ]),
            ],
          ],
        ),
      ),
    );
  }
}
