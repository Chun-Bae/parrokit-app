import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_goal_text.dart';
import 'package:parrokit/core/content/progress_cloud_sync.dart';
import 'package:parrokit/core/content/review_batch.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';
import 'package:parrokit/features/home/dashboard/presentation/learning_hub_text.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/starter_sentences_sheet.dart';

/// 학습하기 화면 맨 위의 '오늘 할 것'. 누르면 고르는 것 없이 바로 시작한다.
///
/// 홈의 '학습하기'는 '오늘 목표 · 따라 말하기 0 / 5번' 바로 옆에 있는데, 누르면
/// 영상을 고르는 길만 있고 그 학습은 목표에도 안 셌다. 하루 5분만 쓰는 사람은
/// 무엇부터 할지 알 수 없었다(손님 눈 목록 48 '므3', 12-27).
class TodayStudyList extends StatefulWidget {
  const TodayStudyList({
    super.key,
    required this.accountId,
    required this.language,
    required this.onFollow,
    required this.onLanguagePicked,
  });

  final String accountId;
  final String language;

  /// 홈 무대로 돌아가 따라 말하기를 켠다.
  final VoidCallback onFollow;

  /// 첫 문장을 고르며 다른 언어를 골랐을 때.
  final ValueChanged<String> onLanguagePicked;

  @override
  State<TodayStudyList> createState() => _TodayStudyListState();
}

class _TodayStudyListState extends State<TodayStudyList> with NewDayOnResume {
  /// 이 언어에 담아 둔 문장이 있는지. 없으면 따라 말할 것이 없다.
  bool hasSentences = false;

  /// 이 언어에 정말 하나도 없는지. 읽는 중이거나 서버에 못 물었으면 false.
  bool needsFirst = false;

  /// 오늘 따라 말한 수. 새 폰이 서버 기록을 아직 못 받았으면 null.
  int? practiced;
  int goal = 1;
  List<DefaultConversationSentence> sentences = const [];
  Map<String, WordReview> sentenceReviews = const {};
  DueWords words = const DueWords.none();
  Timer? _soon;

  final _changes = Listenable.merge([
    SentenceActivityStore.revision,
    SentenceReviewStore.revision,
    MyWordStore.revision,
    PracticeCalendar.revision,
  ]);

  @override
  void initState() {
    super.initState();
    _changes.addListener(_loadSoon);
    unawaited(_load());
  }

  @override
  void dispose() {
    _soon?.cancel();
    _changes.removeListener(_loadSoon);
    super.dispose();
  }

  @override
  void didUpdateWidget(TodayStudyList old) {
    super.didUpdateWidget(old);
    if (old.language == widget.language && old.accountId == widget.accountId) {
      return;
    }
    unawaited(_load());
  }

  @override
  void onNewDay(DateTime before) => unawaited(_load());

  /// 복습은 한 장마다 알린다. 몰아서 한 번만 센다.
  void _loadSoon() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), () => unawaited(_load()));
  }

  Future<void> _load() async {
    final id = widget.accountId;
    final language = widget.language;
    try {
      final now = DateTime.now();
      final all = await MySentenceStore.loadCached(id);
      final mine = [
        for (final s in all)
          if (s.language == language) s
      ];
      final reviews = await SentenceReviewStore.loadAll(id);
      final due = dueFrom(words: [
        for (final w in await MyWordStore.loadCached(id))
          if (w.language == language) w
      ], reviews: await WordReviewStore.loadAll(id), now: now);
      final calendar = await PracticeCalendar.load(id);
      // 받아 둔 것이 통째로 비었으면, 새 폰이 아직 못 받은 것일 수 있어 묻는다.
      final needed = mine.isEmpty &&
          (all.isNotEmpty || await MySentenceStore.confirmedEmpty(id) == true);
      if (!mounted || language != widget.language || id != widget.accountId) {
        return;
      }
      setState(() {
        hasSentences = mine.isNotEmpty;
        needsFirst = needed;
        sentences = SentenceReviewStore.dueSentences(mine, reviews, now);
        sentenceReviews = reviews;
        words = due;
        goal = calendar.dailyGoal;
        practiced = calendar.total == 0 &&
                ProgressCloudSync.instance.waiting.value == id
            ? null
            : calendar.counts[PracticeCalendar.dateKey(now)] ?? 0;
      });
    } catch (_) {/* 못 읽으면 아래의 영상 학습만 보인다. */}
  }

  Future<void> _pickFirst() async {
    final picked = await openStarterSentences(context,
        accountId: widget.accountId, language: widget.language);
    if (picked == null || !mounted) return;
    if (picked != widget.language) widget.onLanguagePicked(picked);
    await _load();
  }

  /// '359개 · 20개씩'. 한 번에 다 하는 것이 아님을 먼저 알린다.
  static String _reviewCount(int count) => nextReviewBatch(count) < count
      ? '$count개 · $reviewBatchSize개씩'
      : '$count개';

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final done = (practiced ?? 0) >= goal;
    final rows = [
      // 이 언어에 담은 문장이 없으면 이것부터다. 전에는 '오늘 할 것'이 통째로
      // 안 나와, 언어를 바꾼 사람에게 영상 고르기만 보였다(손님 눈 목록 49 '츠3',
      // 12-27).
      if (needsFirst)
        _row(
          key: 'today-first',
          icon: Icons.add_rounded,
          title: firstSentencesLabel,
          count: widget.language,
          onTap: () => unawaited(_pickFirst()),
        ),
      if (hasSentences)
        _row(
          key: 'today-follow',
          icon: Icons.record_voice_over_rounded,
          title: '따라 말하기',
          count:
              practiced == null ? '' : '$practiced / $goal$practiceCountUnit',
          done: done,
          onTap: widget.onFollow,
        ),
      if (sentences.isNotEmpty)
        _row(
          key: 'today-sentences',
          icon: Icons.format_quote_rounded,
          title: '문장 복습',
          count: _reviewCount(sentences.length),
          onTap: () => openSentenceReview(context,
              accountId: widget.accountId,
              due: sentences,
              reviews: sentenceReviews),
        ),
      if (!words.isEmpty)
        _row(
          key: 'today-words',
          icon: Icons.spellcheck_rounded,
          title: '단어 복습',
          count: _reviewCount(words.count),
          onTap: () =>
              openWordReview(context, accountId: widget.accountId, due: words),
        ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(learningHubTodayTitle,
          style: context.texts.titleLarge.copyWith(color: palette.ink)),
      const SizedBox(height: 12),
      Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        // 눕힌 폰과 태블릿은 나란히 둔다. 쌓으면 눕힌 폰에서 첫 줄만 보인다.
        child: LayoutBuilder(builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          return box.maxWidth >= 620 * scale
              ? Row(children: [for (final r in rows) Expanded(child: r)])
              : Column(children: rows);
        }),
      ),
      const SizedBox(height: 30),
    ]);
  }

  Widget _row({
    required String key,
    required IconData icon,
    required String title,
    required String count,
    required VoidCallback onTap,
    bool done = false,
  }) {
    final palette = HomeTokens.of(context);
    return ListTile(
      key: ValueKey(key),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      leading: Icon(done ? Icons.check_circle_rounded : icon,
          semanticLabel: done ? '완료' : null,
          color: done ? palette.good : palette.primary),
      title: Text(title,
          style: TextStyle(color: palette.ink, fontWeight: FontWeight.w700)),
      subtitle: count.isEmpty
          ? null
          : Text(count,
              style: context.texts.bodySmall
                  .copyWith(color: done ? palette.good : palette.muted)),
      trailing: Icon(Icons.play_arrow_rounded, color: palette.primary),
      onTap: onTap,
    );
  }
}
