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
    WordTestOrder? order,
    int? Function()? count,
    bool? includeAnswerKey,
  }) =>
      WordTestOptions(
        language: language ?? options.language,
        filters: filters ?? options.filters,
        topic: topic ?? options.topic,
        direction: direction ?? options.direction,
        order: order ?? options.order,
        count: count != null ? count() : options.count,
        includeAnswerKey: includeAnswerKey ?? options.includeAnswerKey,
      );

  void _set(WordTestOptions next) => setState(() => options = next);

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
    final questions = buildWordTestQuestions(pool, widget.reviews, options);
    if (questions.isEmpty) return;
    // 공유 시트를 아이패드에서 띄울 자리. await 앞에서 잡아 둔다.
    final box = context.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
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
      final name = wordTestFileName(options.language, now);
      if (output == _Output.print) {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: name);
      } else {
        await _share(bytes, name, origin);
      }
    } on WordTestFontException catch (e) {
      showToast(e.message);
    } catch (e) {
      showToast(userErrorMessage(e, fallback: '시험지를 만들지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  Future<void> _share(Uint8List bytes, String name, Rect? origin) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      title: wordTestTitle(options.language),
      sharePositionOrigin: origin,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final topics = _topicsOf(options.language);
    final current = pool;
    final available = current.words.length;
    final questionCount = options.count == null
        ? available
        : (options.count! < available ? options.count! : available);
    final testPages = (questionCount / wordTestQuestionsPerPage).ceil();
    final answerPages = options.includeAnswerKey
        ? (questionCount / wordTestAnswersPerPage).ceil()
        : 0;

    Widget section(String title, Widget child, {String? hint}) => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: context.texts.titleMedium
                      .copyWith(fontWeight: FontWeight.w700)),
              if (hint != null) ...[
                const SizedBox(height: 2),
                Text(hint, style: muted),
              ],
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
    }) =>
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final value in values)
              ChoiceChip(
                key: ValueKey('$keyPrefix${label(value)}'),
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
                  section(
                    '언어',
                    chips<LearningLanguage>(
                      availableLearningLanguages,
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
                  section(
                    '어떤 단어로',
                    // 아무것도 안 골랐을 때의 풀이('고르지 않으면 모든 단어에서
                    // 뽑아요…')는 뺐다. 맨 아래 '맞는 단어 N개'가 같은 것을 수로
                    // 보여 준다(군더더기 덜기, 12-28). 고른 뒤의 한마디는 여럿이
                    // '모두' 맞아야 한다는 것이라 남긴다.
                    hint: options.filters.isEmpty
                        ? null
                        : '고른 조건에 모두 맞는 단어만 넣어요.',
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final filter in WordTestFilter.values)
                          FilterChip(
                            key: ValueKey('word-test-filter-${filter.name}'),
                            label: Text(filter.label),
                            selected: options.filters.contains(filter),
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => _set(_with(
                                filters: toggleWordTestFilter(
                                    options.filters, filter))),
                          ),
                      ],
                    ),
                  ),
                  section(
                    '문제 꼴',
                    chips<WordTestDirection>(
                      WordTestDirection.values,
                      (d) => d.label,
                      (d) => d == options.direction,
                      (d) => _set(_with(direction: d)),
                      keyPrefix: 'word-test-direction-',
                    ),
                  ),
                  section(
                    '고르는 순서',
                    chips<WordTestOrder>(
                      WordTestOrder.values,
                      (o) => o.label,
                      (o) => o == options.order,
                      (o) => _set(_with(order: o)),
                      keyPrefix: 'word-test-order-',
                    ),
                  ),
                  section(
                    '문제 수',
                    chips<int?>(
                      WordTestOptions.countChoices,
                      (c) => c == null ? '모두' : '$c',
                      (c) => c == options.count,
                      (c) => _set(_with(count: () => c)),
                      keyPrefix: 'word-test-count-',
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
                          '${answerPages > 0 ? ' + 정답 $answerPages장' : ''}'
                          ' (맞는 단어 $available개)',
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
