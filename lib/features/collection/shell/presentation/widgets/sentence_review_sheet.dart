import 'package:flutter/material.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/review_batch.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/pronunciation_line.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/review_split.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_arrange.dart';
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

  /// 문장을 가리고 소리로만 떠올린다. 켜면 문장마다 스스로 한 번 읽어 준다
  /// (손님 눈 목록 45 '조3', 12-27). 창을 닫으면 꺼진다 - 켜 둔 채로 두면 다음에
  /// 조용한 곳에서 열자마자 소리가 난다.
  bool hideText = false;

  /// 뜻을 보고 흩어진 낱말로 문장을 만든다. 소리도 자판도 안 쓴다(목록 45 '호3',
  /// 12-27). 글자를 가리는 것과는 하나만 켠다.
  bool arranging = false;

  /// 순서를 맞춰서 펼쳐졌다.
  bool solved = false;

  void _solve() {
    setState(() {
      solved = true;
      revealed = true;
    });
    // 같은 자리에 답 단추가 들어선다.
    SecondTapGuard.hold();
  }

  /// 폰을 눕히거나 세우면 내용과 단추가 놓이는 자리가 바뀐다. 이 열쇠가 있으면 하던
  /// 것이 따라간다. 없으면 놓은 조각이 다 사라지고 소리가 처음부터 또 난다(손님 눈
  /// 목록 46 '주3', 12-27). 문장이 바뀌면 새로 만든다.
  Key _kept(String what) =>
      _keys['$what-$round-$index-${queue[index].id}'] ??= GlobalKey();
  final Map<String, GlobalKey> _keys = {};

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
      revealed = solved = false;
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
      revealed = solved = false;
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
      solved = false;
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
      revealed = solved = false;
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
      revealed = solved = false;
      round = 0;
    });
  }

  String get _meaning => queue[index].translation.isEmpty
      ? '뜻을 아직 적지 않았어요'
      : queue[index].translation;

  Widget _sentence(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        if (solved) ...[
          Icon(Icons.check_circle_rounded,
              key: const ValueKey('sentence-review-solved'),
              color: Theme.of(context).colorScheme.primary,
              semanticLabel: arrangeSolvedSpoken),
          const SizedBox(height: 8),
        ],
        Text(queue[index].text,
            key: const ValueKey('sentence-review-text'),
            textAlign: TextAlign.center,
            style: context.texts.titleLarge),
      ]);

  /// 듣기와 연습 방법 칩, 소리를 못 낼 때의 알림.
  List<Widget> _controls(BuildContext context) => [
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            SpeakControls(
              // 가리기를 켜면 새로 만들어 바로 한 번 읽는다.
              key: _kept('speak-$hideText'),
              text: queue[index].text,
              language: queue[index].language,
              speakKey: const ValueKey('speak-review-sentence'),
              showRepeat: false,
              autoPlay: hideText,
              // 소리를 못 낼 때 알림은 시트 안에 띄운다(2026-12-14).
              onNotice: showNotice,
            ),
            // 눕힌 폰에서 답을 고를 때는 문장이 보일 자리로 쓴다.
            if (!revealed || !isShortScreen(context)) ...[
              FilterChip(
                key: const ValueKey('sentence-review-hide-text'),
                label: const Text('글자 가리기'),
                selected: hideText,
                onSelected: (on) => setState(() {
                  hideText = on;
                  if (on) arranging = false;
                }),
              ),
              FilterChip(
                key: const ValueKey('sentence-review-arrange'),
                label: const Text('순서 맞추기'),
                selected: arranging,
                onSelected: (on) => setState(() {
                  arranging = on;
                  if (on) hideText = false;
                }),
              ),
            ],
          ],
        ),
        if (notice case final shown?)
          ReviewSheetNotice(
              text: shown,
              onTap: hideNotice,
              noticeKey: const ValueKey('sentence-review-notice')),
      ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final done = index >= queue.length;
    // 눕힌 폰에서 조각을 맞출 때는 듣기와 칩을 단추 쪽으로 옮긴다. 조각 밑에 두면
    // 누를 조각이 하나도 안 보였다(손님 눈 목록 46 '주3', 12-27).
    final beside = arranging && !revealed && isShortScreen(context);
    final controls = done ? const <Widget>[] : _controls(context);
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
                        child: hideText && !revealed
                            ? Icon(Icons.headphones_rounded,
                                key: const ValueKey('sentence-review-hidden'),
                                size: 40,
                                semanticLabel: '문장을 가렸어요',
                                color: colors.onSurfaceVariant)
                            : SingleChildScrollView(
                                child: arranging && !revealed
                                    ? SentenceArrange(
                                        key: _kept('arrange'),
                                        text: queue[index].text,
                                        language: queue[index].language,
                                        meaning: _meaning,
                                        whole: _sentence(context),
                                        onSolved: _solve,
                                      )
                                    : _sentence(context),
                              ),
                      ),
                      if (!beside) ...controls,
                    ], actions: [
                      if (beside) ...controls,
                      // 순서를 맞출 때는 뜻이 조각 위에 있다. 긴 문장의 조각이 이
                      // 자리까지 쓴다.
                      if (revealed || !arranging)
                        ReviewAnswerSlot(
                          child: revealed
                              ? ReviewAnswer(children: [
                                  Text(_meaning,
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
                                                    color: colors
                                                        .onSurfaceVariant)),
                                      ),
                                    ),
                                ])
                              : Center(
                                  heightFactor: 1,
                                  child: Text('뜻을 떠올려 보세요',
                                      style: context.texts.bodyMedium.copyWith(
                                          color: colors.onSurfaceVariant)),
                                ),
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
                            child: Text(arranging ? '정답 보기' : '뜻 보기'),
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
