import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/content/learning_languages.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_test_pdf.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 단어 시험지 만들기 시트를 연다(2026-12-09, 사용자 요청).
///
/// 보관함 단어 탭이 이미 읽어 둔 단어와 복습 기록을 그대로 받는다.
Future<void> openWordTestMaker(
  BuildContext context, {
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  required String language,
  String topic = '',
  bool missedOnly = false,
}) =>
    showAppSheet<void>(
      context: context,
      builder: (_) => WordTestMakerSheet(
        words: words,
        reviews: reviews,
        initialLanguage: language,
        initialTopic: topic,
        initialFilters: {if (missedOnly) WordTestFilter.missed},
      ),
    );

class WordTestMakerSheet extends StatefulWidget {
  const WordTestMakerSheet({
    super.key,
    required this.words,
    required this.reviews,
    required this.initialLanguage,
    this.initialTopic = '',
    this.initialFilters = const {},
  });

  final List<MyWord> words;
  final Map<String, WordReview> reviews;
  final String initialLanguage;

  /// 단어 탭에서 보던 주제. 비어 있으면 모든 주제다.
  final String initialTopic;

  /// 처음에 켜 둘 조건. 단어 탭에서 틀린 단어를 보다가 열었으면 그것이다.
  final Set<WordTestFilter> initialFilters;

  @override
  State<WordTestMakerSheet> createState() => _WordTestMakerSheetState();
}

enum _Output { print, share }

class _WordTestMakerSheetState extends State<WordTestMakerSheet> {
  late WordTestOptions options = WordTestOptions(
      language: widget.initialLanguage,
      topic: widget.initialTopic,
      filters: widget.initialFilters);
  _Output? busy;

  WordTestOptions _with({
    String? language,
    Set<WordTestFilter>? filters,
    String? topic,
    WordTestDirection? direction,
    int? Function()? count,
    bool? includeAnswerKey,
  }) =>
      WordTestOptions(
        language: language ?? options.language,
        filters: filters ?? options.filters,
        topic: topic ?? options.topic,
        direction: direction ?? options.direction,
        count: count != null ? count() : options.count,
        includeAnswerKey: includeAnswerKey ?? options.includeAnswerKey,
      );

  /// 지난번에 고른 것을 읽어 오기 전에 먼저 만졌는지. 만진 것을 덮지 않는다.
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    WordTestOptionsStore.load(options).then((saved) {
      if (mounted && !_touched) setState(() => options = saved);
    });
  }

  void _set(WordTestOptions next) {
    _touched = true;
    setState(() => options = next);
    WordTestOptionsStore.save(next);
  }

  /// [language]에서 [filter] 하나만 걸었을 때 남는 단어 수. 안 주면 거르지 않는다.
  int _countOf(String language, [WordTestFilter? filter]) => wordTestPool(
          widget.words,
          widget.reviews,
          WordTestOptions(
              language: language, filters: {if (filter != null) filter}),
          DateTime.now())
      .words
      .length;

  List<String> _topicsOf(String language) =>
      wordTopicsIn(widget.words.where((w) => w.language == language));

  /// 언어를 바꾼다. 그 언어에 없는 주제를 걸어 두면 뽑을 단어가 없다.
  void _setLanguage(String language) => _set(_with(
      language: language,
      topic: _topicsOf(language).contains(options.topic) ? null : ''));

  WordTestPool get pool =>
      wordTestPool(widget.words, widget.reviews, options, DateTime.now());

  Future<void> _make(_Output output) async {
    if (busy != null) return;
    final now = DateTime.now();
    final questions = buildWordTestQuestions(pool, options);
    if (questions.isEmpty) return;
    setState(() => busy = output);
    try {
      final fonts = await loadWordTestFonts(
        [
          for (final q in questions) ...[q.prompt, q.answer]
        ],
        language: options.language,
      );
      final bytes = await buildWordTestPdf(
        questions: questions,
        language: options.language,
        now: now,
        fonts: fonts,
        includeAnswerKey: options.includeAnswerKey,
      );
      // 만드는 사이에 창을 내렸으면 그만둔 것이다. 전에는 다른 화면을 보는 중에
      // 공유 창이나 인쇄 창이 튀어나왔다(12-29).
      if (!mounted) return;
      final name = wordTestFileName(options.language, now);
      if (output == _Output.print) {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      } else {
        await _share(bytes, name);
      }
    } on WordTestFontException catch (e) {
      if (mounted) showToast(e.message);
    } catch (e) {
      if (!mounted) return;
      showToast(userErrorMessage(e, fallback: '시험지를 만들지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> _share(Uint8List bytes, String name) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    if (!mounted) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      title: wordTestTitle(options.language),
      sharePositionOrigin: shareOriginOf(context),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final topics = _topicsOf(options.language);
    final current = pool;
    final available = current.words.length;
    final total = _countOf(options.language);
    // 단어가 있는 언어만. 하나뿐이면 고를 것이 없다.
    final languages = [
      for (final l in availableLearningLanguages)
        if (l.label == options.language ||
            widget.words.any((w) => w.language == l.label))
          l
    ];
    // 하나도 안 걸리거나 다 걸리는 조건은 눌러도 '맞는 단어가 없어요'거나 그대로다.
    // 다른 조건과 겹쳐 세지는 않는다 - 하나를 누를 때마다 칩이 사라지면 안 된다.
    final filters = [
      for (final filter in WordTestFilter.values)
        if (options.filters.contains(filter) ||
            switch (_countOf(options.language, filter)) {
              0 => false,
              final count => count < total,
            })
          filter
    ];
    // 단어보다 많은 수는 '모두'와 같다.
    final counts = [
      for (final count in WordTestOptions.countChoices)
        if (count == null || count < available) count
    ];
    final takesAll = !counts.contains(options.count) || options.count == null;
    final questionCount = options.count == null
        ? available
        : (options.count! < available ? options.count! : available);
    final testPages = (questionCount / wordTestQuestionsPerPage).ceil();
    final answerPages = options.includeAnswerKey
        ? (questionCount / wordTestAnswersPerPage).ceil()
        : 0;

    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: context.texts.titleMedium
                      .copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpacing.xs),
              child,
            ],
          ),
        );

    Widget chips<T>(
      List<T> values,
      String Function(T) label,
      bool Function(T) selected,
      void Function(T) onTap, {
      String keyPrefix = '',
      String Function(T)? id,
    }) =>
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final value in values)
              ChoiceChip(
                key: ValueKey('$keyPrefix${(id ?? label)(value)}'),
                label: Text(label(value)),
                selected: selected(value),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onTap(value),
              ),
          ],
        );

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('단어 시험지 만들기',
                      style: context.texts.titleLarge
                          .copyWith(fontWeight: FontWeight.w800)),
                  // 제목 아래에 '모은 단어로 A4 시험지를 만들어 인쇄하거나 파일로
                  // 보내요.'가 있었다. 제목과 아래 두 단추가 하는 말이라 뺐다(군더더기
                  // 덜기, 12-28).
                  if (languages.length > 1)
                    section(
                      '언어',
                      chips<LearningLanguage>(
                        languages,
                        (l) => l.label,
                        (l) => l.label == options.language,
                        (l) => _setLanguage(l.label),
                        keyPrefix: 'word-test-language-',
                      ),
                    ),
                  if (topics.isNotEmpty)
                    section(
                      '주제',
                      chips<String>(
                        ['', ...topics],
                        (t) => t.isEmpty ? '모두' : t,
                        (t) => t == options.topic,
                        (t) => _set(_with(topic: t)),
                        keyPrefix: 'word-test-topic-',
                      ),
                    ),
                  if (filters.isNotEmpty)
                    section(
                      '어떤 단어로',
                      // 아래에 풀이('고른 조건에 모두 맞는 단어만 넣어요.')가 있었다.
                      // 고르면 나타나 창이 밀렸고, 고를 때마다 줄어드는 '모두 N'이
                      // 같은 말을 한다(12-29).
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (final filter in filters)
                            FilterChip(
                              key: ValueKey('word-test-filter-${filter.name}'),
                              label: Text(filter.label),
                              selected: options.filters.contains(filter),
                              // 체크가 끼면 칩이 넓어져 옆 칩이 밀린다.
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) => _set(_with(
                                  filters: toggleWordTestFilter(
                                      options.filters, filter))),
                            ),
                        ],
                      ),
                    ),
                  section(
                    '문제 유형',
                    chips<WordTestDirection>(
                      WordTestDirection.values,
                      (d) => d.label,
                      (d) => d == options.direction,
                      (d) => _set(_with(direction: d)),
                      keyPrefix: 'word-test-direction-',
                    ),
                  ),
                  // 단어가 열 개도 안 되면 모두 내는 것뿐이다. 조건으로 거른 수가
                  // 아니라 그 언어의 단어 수로 정한다 - 칩을 누를 때마다 이 줄이
                  // 나타났다 사라지면 창이 밀린다.
                  if (total > WordTestOptions.countChoices.first!)
                    section(
                      '문제 수',
                      chips<int?>(
                        counts,
                        (c) => c != null
                            ? '$c'
                            : available == 0
                                ? '모두'
                                : '모두 $available',
                        (c) => c == null ? takesAll : c == options.count,
                        (c) => _set(_with(count: () => c)),
                        keyPrefix: 'word-test-count-',
                        id: (c) => c == null ? '모두' : '$c',
                      ),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  SwitchListTile.adaptive(
                    key: const ValueKey('word-test-answer-key'),
                    contentPadding: EdgeInsets.zero,
                    // 아래에 '시험지 뒤에 정답 페이지를 따로 붙여요'가 있었다. 이름이
                    // 같은 말이고, 맨 아래 줄이 '+ 정답 N장'으로 보여 준다.
                    title: const Text('정답지 붙이기'),
                    value: options.includeAnswerKey,
                    onChanged: (v) => _set(_with(includeAnswerKey: v)),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.xs, AppSpacing.lg, AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  available == 0
                      ? '조건에 맞는 단어가 없어요'
                      : '$questionCount문제 · 시험지 $testPages장'
                          '${answerPages > 0 ? ' + 정답 $answerPages장' : ''}',
                  key: const ValueKey('word-test-summary'),
                  textAlign: TextAlign.center,
                  style: context.texts.bodyMedium
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                if (current.withoutMeaning > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      '뜻이 비어 있는 단어 ${current.withoutMeaning}개는 뺐어요',
                      key: const ValueKey('word-test-without-meaning'),
                      textAlign: TextAlign.center,
                      style: muted,
                    ),
                  ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('word-test-share'),
                        onPressed: available == 0 || busy != null
                            ? null
                            : () => _make(_Output.share),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.lg)),
                        ),
                        icon: busy == _Output.share
                            ? const _Spinner()
                            : const Icon(Icons.ios_share_rounded),
                        label: const Text('PDF 보내기'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.icon(
                        key: const ValueKey('word-test-print'),
                        onPressed: available == 0 || busy != null
                            ? null
                            : () => _make(_Output.print),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.lg)),
                        ),
                        icon: busy == _Output.print
                            ? const _Spinner()
                            : const Icon(Icons.print_rounded),
                        label: const Text('인쇄'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
}
