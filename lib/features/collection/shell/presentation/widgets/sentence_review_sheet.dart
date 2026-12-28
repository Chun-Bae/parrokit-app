import 'package:flutter/material.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/review_batch.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/pronunciation_line.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/review_split.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart'
    show
        ReviewButtonLabel,
        ReviewNextBatchButton,
        ReviewSheetNotice,
        wordReviewProgress;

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
}) async {
  final writes = <Future<void>>[];
  await showAppSheet<void>(
    context: context,
    builder: (_) => SentenceReviewSheet(
      accountId: accountId,
      sentences: due,
      reviews: reviews,
      writes: writes,
    ),
  );
  // 단어 복습처럼 닫을 때 한 번 알린다. 답마다 알리면 되돌린 답이 그 사이 서버로
  // 올라간다.
  if (writes.isEmpty) return;
  await Future.wait(writes);
  SentenceReviewStore.book.notifyChanged();
}

class SentenceReviewSheet extends StatefulWidget {
  const SentenceReviewSheet({
    super.key,
    required this.accountId,
    required this.sentences,
    this.reviews = const {},
    this.writes,
  });

  final String accountId;
  final List<DefaultConversationSentence> sentences;
  final Map<String, WordReview> reviews;

  /// 이 창에서 알림 없이 쓴 기록. 연 쪽이 닫힌 뒤 한 번 알린다. 없으면 답마다
  /// 알린다.
  final List<Future<void>>? writes;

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

  /// 이번 판에서 볼 문장. 많으면 한 판씩 끊는다(`review_batch.dart`).
  late List<DefaultConversationSentence> queue;

  /// 이번 판에 들지 못한 문장. '더 하기'를 누르면 여기서 다음 판을 뗀다.
  late List<DefaultConversationSentence> rest;

  @override
  void initState() {
    super.initState();
    final first = splitReviewBatch(widget.sentences);
    queue = first.batch;
    rest = first.rest;
  }

  late final Map<String, WordReview> reviews = {...widget.reviews};
  int index = 0;
  bool revealed = false;
  int knownCount = 0;
  int round = 0;

  /// 이번 바퀴에서 '다시'를 고른 문장.
  final List<DefaultConversationSentence> again = [];

  /// 이번 바퀴에서 한 답. 뒤에서부터 되돌린다.
  final List<ReviewStep<DefaultConversationSentence>> steps = [];

  void answer(ReviewRating rating) {
    final sentence = queue[index];
    final step = ReviewStep(sentence, rating);
    step.written = SentenceReviewStore.record(widget.accountId, sentence.id,
        rating: rating,
        notify: widget.writes == null,
        onBefore: (before) => step.before = before).then((next) {
      if (mounted) setState(() => reviews[sentence.id] = next);
    });
    widget.writes?.add(step.written);
    setState(() {
      steps.add(step);
      if (rating == ReviewRating.again) {
        again.add(sentence);
      } else {
        knownCount++;
      }
      index++;
      revealed = false;
    });
    SecondTapGuard.hold();
  }

  /// 답하지 않고 이 문장을 복습에서 뺀다.
  void leaveOut() {
    final sentence = queue[index];
    final step = ReviewStep(sentence, null);
    step.written = SentenceReviewStore.book.setResting(
        widget.accountId, sentence.id, true,
        notify: widget.writes == null,
        onBefore: (before) => step.before = before);
    widget.writes?.add(step.written);
    setState(() {
      steps.add(step);
      index++;
      revealed = false;
    });
    SecondTapGuard.hold();
  }

  /// 방금 한 답을 없던 일로 하고 그 문장의 답을 다시 고르게 한다.
  Future<void> undo() async {
    final step = steps.removeLast();
    setState(() {
      if (step.rating == ReviewRating.again) {
        again.removeLast();
      } else if (step.rating != null) {
        knownCount--;
      }
      index--;
      revealed = true;
    });
    SecondTapGuard.hold();
    final id = step.item.id;
    final restored = step.written.then((_) => SentenceReviewStore.book.restore(
        widget.accountId, id, step.before,
        notify: widget.writes == null));
    widget.writes?.add(restored);
    await restored;
    if (!mounted) return;
    setState(() =>
        step.before == null ? reviews.remove(id) : reviews[id] = step.before!);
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
      steps.clear();
      index = 0;
      knownCount = 0;
      revealed = false;
      round++;
    });
  }

  /// 다음 판으로 간다. '다시' 고른 채 넘어가면 그 문장은 맨 뒤로 보낸다 - 기한이
  /// 오늘 그대로라 빠뜨리면 안 된다.
  void nextBatch() {
    setState(() {
      final next = splitReviewBatch([...rest, ...again]);
      queue = next.batch;
      rest = next.rest;
      again.clear();
      steps.clear();
      index = 0;
      knownCount = 0;
      revealed = false;
      round = 0;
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
            ReviewHeader(
              title: round == 0 ? '오늘 문장 복습' : "'다시' 고른 문장",
              titleKey: const ValueKey('sentence-review-title'),
              count: '${done ? queue.length : index + 1} / ${queue.length}',
              closeKey: const ValueKey('close-sentence-review'),
              onUndo: steps.isEmpty ? null : undo,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: wordReviewProgress(index: index, total: queue.length),
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
            const SizedBox(height: 24),
            Flexible(
              child: done
                  ? ReviewSplit(gap: 20, content: [
                      Icon(Icons.check_circle_rounded,
                          size: 48, color: colors.primary),
                      const SizedBox(height: 12),
                      Text(
                          round > 0
                              ? '다시 본 문장까지 끝냈어요'
                              : rest.isEmpty
                                  ? '오늘 문장 복습을 마쳤어요'
                                  : '${queue.length}개를 마쳤어요',
                          key: const ValueKey('sentence-review-done'),
                          style: context.texts.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                          reviewTally(
                              known: knownCount,
                              again: again.length,
                              total: queue.length,
                              left: rest.length),
                          key: const ValueKey('sentence-review-tally'),
                          style: context.texts.bodySmall
                              .copyWith(color: colors.onSurfaceVariant)),
                    ], actions: [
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
                      if (rest.isNotEmpty) ...[
                        ReviewNextBatchButton(
                          key: const ValueKey('sentence-review-next-batch'),
                          count: nextReviewBatch(rest.length + again.length),
                          primary: again.isEmpty,
                          onPressed: nextBatch,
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
                    ])
                  : ReviewSplit(gap: 8, content: [
                      // 문장은 200자까지라 작은 폰에서는 열 줄이 넘는다. 창 안이 내려가지
                      // 않아 답 단추가 화면 밖으로 밀렸다(손님 눈 목록 8 '구', 12-24).
                      // 문장 자리만 줄어들며 내려가게 하고 단추는 늘 보이게 둔다.
                      Flexible(
                        child: SingleChildScrollView(
                          child: Text(queue[index].text,
                              key: const ValueKey('sentence-review-text'),
                              textAlign: TextAlign.center,
                              style: context.texts.titleLarge),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SpeakControls(
                        key: ValueKey('review-speak-${queue[index].id}'),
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
                            noticeKey:
                                const ValueKey('sentence-review-notice')),
                    ], actions: [
                      ReviewAnswerSlot(
                        child: revealed
                            ? ReviewAnswer(children: [
                                Text(
                                    queue[index].translation.isEmpty
                                        ? '뜻을 아직 적지 않았어요'
                                        : queue[index].translation,
                                    key: const ValueKey(
                                        'sentence-review-meaning'),
                                    textAlign: TextAlign.center,
                                    style: context.texts.bodyLarge),
                                if (queue[index].pronunciation.isNotEmpty)
                                  PronunciationLine(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(queue[index].pronunciation,
                                          textAlign: TextAlign.center,
                                          style: context.texts.bodySmall
                                              .copyWith(
                                                  color:
                                                      colors.onSurfaceVariant)),
                                    ),
                                  ),
                              ])
                            // 뜻을 보기 전에는 '뜻을 떠올려 보세요'라고 적혀 있었다.
                            // 아래 '뜻 보기' 단추가 이미 그 말이라 자리만 둔다
                            // (군더더기 덜기, 12-28).
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 16),
                      if (!revealed)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonal(
                            key: const ValueKey('reveal-sentence'),
                            onPressed: () {
                              setState(() => revealed = true);
                              // 같은 자리에 답 단추가 들어선다.
                              SecondTapGuard.hold();
                            },
                            style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48)),
                            child: const Text('뜻 보기'),
                          ),
                        )
                      else
                        Row(children: [
                          for (final (rating, label, key) in [
                            (ReviewRating.again, '다시', 'sentence-review-again'),
                            (
                              ReviewRating.known,
                              '알아요',
                              'sentence-review-known'
                            ),
                            (ReviewRating.easy, '쉬워요', 'sentence-review-easy'),
                          ]) ...[
                            if (rating != ReviewRating.again)
                              const SizedBox(width: 8),
                            Expanded(
                              // 단추와 아래 글을 한 마디로 읽힌다('알아요, 내일').
                              // 단어 복습과 같다.
                              child: Semantics(
                                  container: true,
                                  button: true,
                                  label: '$label, ${nextLabelFor(rating)}',
                                  onTap: () => answer(rating),
                                  excludeSemantics: true,
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        rating == ReviewRating.known
                                            ? FilledButton(
                                                key: ValueKey(key),
                                                onPressed: () => answer(rating),
                                                style: FilledButton.styleFrom(
                                                    padding:
                                                        reviewButtonPadding,
                                                    minimumSize:
                                                        const Size.fromHeight(
                                                            48)),
                                                child: ReviewButtonLabel(label))
                                            : OutlinedButton(
                                                key: ValueKey(key),
                                                onPressed: () => answer(rating),
                                                style: OutlinedButton.styleFrom(
                                                    padding:
                                                        reviewButtonPadding,
                                                    minimumSize:
                                                        const Size.fromHeight(
                                                            48)),
                                                child:
                                                    ReviewButtonLabel(label)),
                                        const SizedBox(height: 4),
                                        Text(nextLabelFor(rating),
                                            key: ValueKey(
                                                'sentence-review-next-$label'),
                                            style: context.texts.labelSmall
                                                .copyWith(
                                                    color: colors
                                                        .onSurfaceVariant)),
                                      ])),
                            ),
                          ],
                        ]),
                      ReviewRestButton(onPressed: leaveOut),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}
