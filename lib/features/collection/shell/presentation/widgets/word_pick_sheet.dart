import 'package:flutter/material.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/sentence_words.dart';
import 'package:parrokit/core/content/word_game.dart' show blankOutWord;
import 'package:parrokit/core/content/word_split.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/utils/wait_once.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';

import 'notice_state.dart';
import 'word_collection_preview.dart' show AddWordSheet, wordAddResultText;

/// 글 [text]에서 고른 [word]를 내 단어로 저장한다. [text]가 예문으로 붙는다.
/// [word]가 비어 있으면 직접 적는다. 알릴 말을 돌려주고, 그만두면 null이다. 내
/// 단어에 예문으로 더했으면 그 단어도 준다([addMeaningAction]).
///
/// [topic]은 그 문장의 주제다. 새 단어에 미리 골라 둔다. 문장 상세와 클립 보기의
/// 자막 줄이 함께 쓴다.
Future<({String message, MyWord? word})?> pickAndSaveWord(
  BuildContext context, {
  required String accountId,
  required String language,
  required String word,
  required String text,
  required String translation,
  String sourceSentenceId = '',
  String topic = '',
}) async {
  // 늘 어느 단어에 넣을지 묻는다(2026-12-03, 사용자 요청). 규칙으로 짐작한
  // 어형(projections → projection)은 추천으로 두고, 'drove'처럼 짐작하지
  // 못하는 것은 내 단어에서 찾게 한다. 자동으로 바꾸지 않는다.
  final found = await waitOnce(
      'save-word',
      () async => (
            words: await MyWordStore.loadForSoon(accountId, language),
            tokens: await pickableWords(text,
                language: language, limit: 60, repeats: true),
          ));
  if (!context.mounted || found == null) return null;
  final choice = await showAppSheet<Object>(
    context: context,
    builder: (_) => WordPickSheet(
      picked: word,
      words: found.words,
      language: language,
      text: text,
      tokens: found.tokens,
    ),
  );
  if (!context.mounted || choice == null) return null;
  if (choice is! MyWord) {
    word = (choice as _NewWord).word;
  } else {
    final added = await MyWordStore.addExample(
      accountId,
      choice.id,
      WordExample(
        text: text,
        translation: translation,
        sourceSentenceId: sourceSentenceId,
      ),
    );
    return (
      message: added
          ? "'${choice.word}'에 예문을 더했어요."
          : choice.examples.any((e) => e.text.trim() == text.trim())
              ? '이미 같은 예문이 있어요.'
              : choice.examples.length >= examplesMaxCount
                  ? examplesFullMessage
                  : saveFailedMessage,
      word: choice,
    );
  }

  final result = await showAppSheet(
    context: context,
    builder: (_) => AddWordSheet(
      accountId: accountId,
      language: language,
      initialWord: word,
      example: text,
      exampleTranslation: translation,
      sourceSentenceId: sourceSentenceId,
      topic: topicForNewWord(topic),
    ),
  );
  return result == null
      ? null
      : (message: wordAddResultText(result), word: null);
}

/// 예문을 더한 [word]에 이 문장에서 쓰인 뜻도 더하는 단추. 뜻 칸이 다 찼으면 없다.
NoticeAction? addMeaningAction(
  BuildContext context, {
  required String accountId,
  required MyWord? word,
  required String text,
  required String translation,
  required void Function(String message) onDone,
}) {
  if (word == null || _meaningRoom(word) < 1) return null;
  return (
    label: addMeaningLabel,
    onTap: () async {
      final more = await showDialog<String>(
        context: context,
        builder: (_) =>
            _AddMeaningDialog(word: word, text: text, translation: translation),
      );
      if (more == null || !context.mounted) return;
      final joined = await MyWordStore.addMeaning(accountId, word.id, more);
      onDone(joined == null ? saveFailedMessage : '${word.word} · $joined');
    },
  );
}

const String addMeaningLabel = '뜻 더하기';

/// 뜻 칸에 더 적을 수 있는 글자 수. 사이에 ', '가 든다.
int _meaningRoom(MyWord word) => meaningMaxLength - word.meaning.length - 2;

class _AddMeaningDialog extends StatefulWidget {
  const _AddMeaningDialog({
    required this.word,
    required this.text,
    required this.translation,
  });

  final MyWord word;
  final String text;
  final String translation;

  @override
  State<_AddMeaningDialog> createState() => _AddMeaningDialogState();
}

class _AddMeaningDialogState extends State<_AddMeaningDialog> {
  final _more = TextEditingController();

  /// 폰을 돌려 배치가 바뀌어도 적던 글과 자판이 그대로 있게 한다.
  final _field = GlobalKey();

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  void _save() {
    final more = _more.text.trim();
    if (more.isNotEmpty) Navigator.pop(context, more);
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.texts.bodySmall
        .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final meaning = widget.word.meaning.trim();
    final translation = widget.translation.trim();
    final word =
        meaning.isEmpty ? widget.word.word : '${widget.word.word} · $meaning';
    final field = TextField(
      key: _field,
      controller: _more,
      autofocus: true,
      maxLength: _meaningRoom(widget.word),
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _save(),
      inputFormatters: const [PastedLineJoiner(join: joinPastedMeanings)],
      decoration: filledInputDecoration(context, label: '더할 뜻')
          .copyWith(counterText: ''),
    );
    final buttons = [
      TextButton(
          onPressed: () => Navigator.pop(context), child: const Text('취소')),
      FilledButton(
        key: const ValueKey('add-meaning-save'),
        onPressed: _more.text.trim().isEmpty ? null : _save,
        child: const Text('저장'),
      ),
    ];
    // 가로로 눕힌 폰은 자판이 뜨면 120dp쯤만 남아, 단추를 밑에 두면 적는 칸이
    // 안 보였다. 한 줄에 둔다.
    if (isShortScreen(context)) {
      return AlertDialog(
        key: const ValueKey('add-meaning'),
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 4),
        contentPadding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
        content: SizedBox(
          width: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium),
              const SizedBox(height: 10),
              Row(spacing: 8, children: [Expanded(child: field), ...buttons]),
            ],
          ),
        ),
      );
    }
    return AlertDialog(
      key: const ValueKey('add-meaning'),
      scrollable: true,
      title: Text(word, maxLines: 3, overflow: TextOverflow.ellipsis),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 이 문장에서 어떤 뜻인지 보면서 적는다.
          Text(widget.text, style: context.texts.bodyMedium),
          if (translation.isNotEmpty) Text(translation, style: muted),
          const SizedBox(height: 14),
          field,
        ],
      ),
      actions: buttons,
    );
  }
}

/// 문장에서 단어를 고르면 늘 뜨는 창(2026-12-03, 사용자 요청).
///
/// 전에는 단어장에 같거나 규칙으로 짐작한 어형(projections → projection)이
/// 있을 때만 물었다. 'drove'처럼 불규칙으로 바뀌는 낱말은 짐작하지 못해
/// 'drive'가 있어도 묻지 않고 새 단어를 만들었다. 이제는 늘 띄우고 내 단어를
/// 찾게 한다. 짐작한 단어는 검색 아래에 '추천'으로 둔다. 새로 만들기는 늘 있다.
class WordPickSheet extends StatefulWidget {
  const WordPickSheet({
    super.key,
    required this.picked,
    required this.words,
    required this.language,
    this.text = '',
    this.tokens = const [],
  });

  /// 문장에서 고른 낱말. '직접 추가'면 비어 있다.
  final String picked;

  /// 이 언어의 내 단어 전부.
  final List<MyWord> words;

  final String language;

  /// 고른 낱말이 있던 글과 그 낱말들. 더 골라 'give up' 같은 숙어로 묶는다.
  final String text;
  final List<String> tokens;

  @override
  State<WordPickSheet> createState() => _WordPickSheetState();
}

class _WordPickSheetState extends State<WordPickSheet> {
  final _query = TextEditingController();
  final _pickedChip = GlobalKey();

  /// [WordPickSheet.tokens]에서 고른 자리들.
  late Set<int> _on = {if (_pickedAt >= 0) _pickedAt};

  /// 처음에 고른 낱말의 자리. 없으면 -1.
  late final int _pickedAt = widget.tokens
      .indexWhere((t) => t.toLowerCase() == widget.picked.trim().toLowerCase());

  /// 담을 말. 자리를 고르지 않았으면 처음에 고른 낱말이다.
  late String _word = widget.picked.trim();
  late List<MyWord> _suggested = _relatedTo(_word);

  @override
  void initState() {
    super.initState();
    // 긴 자막은 고른 낱말이 줄 밖에 있다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _pickedChip.currentContext;
      if (chip == null || !chip.mounted) return;
      Scrollable.of(chip)
          .position
          .ensureVisible(chip.findRenderObject()!, alignment: 0.5);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// 묶을 낱말이 있는지. 이미 담은 숙어를 눌러 열었으면 없다.
  bool get _canJoin =>
      widget.tokens.length > 1 && (_word.isEmpty || _on.isNotEmpty);

  List<MyWord> _relatedTo(String word) =>
      MyWordStore.relatedWordsIn(widget.words,
          language: widget.language, word: word);

  void _toggle(int at) {
    final next = _on.contains(at) ? _on.difference({at}) : {..._on, at};
    // 낱말을 눌러 열었으면 하나는 남긴다.
    if (next.isEmpty && widget.picked.trim().isNotEmpty) return;
    final word = joinPickedWords(widget.text, widget.tokens, next);
    if (word.length > wordMaxLength) return;
    setState(() {
      _on = next;
      _word = word;
      _suggested = _relatedTo(word);
    });
  }

  /// 찾은 단어. 낱말이나 뜻에 든 글자로, 보관함 찾기와 같게 견준다.
  List<MyWord> get _found =>
      searchTyping(
          _query.text,
          (has) => [
                for (final w in widget.words)
                  if (has(w.word) || has(w.meaning)) w,
              ],
          isEmpty: (found) => found.isEmpty) ??
      const [];

  /// 글의 낱말들. 눌러서 이어 고른다.
  Widget _joinRow() => SingleChildScrollView(
        key: const ValueKey('word-pick-join'),
        scrollDirection: Axis.horizontal,
        child: Row(spacing: 6, children: [
          for (final (i, token) in widget.tokens.indexed)
            KeyedSubtree(
              key: i == _pickedAt ? _pickedChip : null,
              child: FilterChip(
                key: ValueKey('word-pick-join-$i'),
                label: Text(token),
                selected: _on.contains(i),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => _toggle(i),
              ),
            ),
        ]),
      );

  Widget _row(MyWord word) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: OutlinedButton(
        key: ValueKey('same-word-pick-${word.id}'),
        onPressed: () => Navigator.pop(context, word),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(44),
          alignment: Alignment.centerLeft,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                word.meaning.trim().isEmpty
                    ? word.word
                    : '${word.word} · ${word.meaning}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text('예문 ${word.examples.length}',
                style: context.texts.labelSmall
                    .copyWith(color: colors.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final picked = _word;
    final searching = _query.text.trim().isNotEmpty;
    // 자판이 뜨면 찾는 중이다. 작은 폰은 찾은 단어가 보일 자리가 모자란다.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final found = _found;
    final muted =
        context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant);
    return SafeArea(
      key: const ValueKey('same-word-dialog'),
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        // 가로로 눕힌 폰은 자판이 뜨면 제목·칸·단추만으로 자리가 넘쳤다(12-25).
        child: SheetSearchLayout(
          fill: false,
          head: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              picked.isEmpty ? '어느 단어에 넣을까요?' : "'$picked' 어디에 넣을까요?",
              style: context.texts.titleLarge,
            ),
            Visibility(
              visible: !typing,
              maintainState: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Text('내 단어에 이 문장을 예문으로 더하거나, 새 단어로 만들어요.', style: muted),
                  if (_canJoin) ...[const SizedBox(height: 8), _joinRow()],
                ],
              ),
            ),
          ]),
          field: TextField(
            key: const ValueKey('word-pick-search'),
            controller: _query,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: filledInputDecoration(
              context,
              label: '내 단어에서 찾기',
              hint: '예: drive',
            ).copyWith(
              prefixIcon: const Icon(Icons.search_rounded),
              // 다른 검색 칸에는 다 있는데 여기만 없었다. 찾는 단어가 없으면
              // 한 글자씩 지워야 추천으로 돌아갔다(12-28).
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(
                      key: const ValueKey('word-pick-search-clear'),
                      tooltip: '지우기',
                      onPressed: () => setState(_query.clear),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          results: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (searching) ...[
                  if (found.isEmpty)
                    Text('찾는 단어가 없어요.',
                        key: const ValueKey('word-pick-none'), style: muted)
                  else
                    for (final w in found) _row(w),
                ] else ...[
                  Text('추천',
                      key: const ValueKey('word-pick-suggested'),
                      style: context.texts.labelMedium
                          .copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  if (_suggested.isEmpty)
                    Text('비슷한 단어를 못 찾았어요. 직접 찾아보세요.',
                        key: const ValueKey('word-pick-no-suggestion'),
                        style: muted)
                  else
                    for (final w in _suggested) _row(w),
                ],
              ],
            ),
          ),
          footer: FilledButton(
            key: const ValueKey('same-word-add-new'),
            onPressed: () => Navigator.pop(context, _NewWord(picked)),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(picked.isEmpty ? '새 단어 만들기' : "'$picked' 새로 만들기"),
          ),
        ),
      ),
    );
  }
}

/// '새로 만들기'를 골랐다. [word]는 그때 고른 말이다.
class _NewWord {
  const _NewWord(this.word);

  final String word;
}

/// 글 [text]를 낱말로 나눠 [WordPickRow]로 보여 준다. 문장 상세와 클립의 자막 줄이
/// 함께 쓴다. 일본어·중국어는 기기에 물어 나누므로 한 박자 늦게 온다.
class TextWordPicks extends StatefulWidget {
  const TextWordPicks({
    super.key,
    required this.text,
    required this.language,
    required this.onPick,
    this.saved = const [],
    this.limit = 12,
    this.wholeWhenSingle = false,
  });

  final String text;
  final String language;
  final ValueChanged<String> onPick;

  /// 이 언어의 내 단어들.
  final List<String> saved;
  final int limit;

  /// 'Wait'처럼 한 낱말뿐인 글도 그 낱말을 보여 줄지.
  final bool wholeWhenSingle;

  @override
  State<TextWordPicks> createState() => _TextWordPicksState();
}

class _TextWordPicksState extends State<TextWordPicks> {
  List<String> _words = const [];

  /// 담아 둔 낱말(소문자)과, 이 글에 나오는 담아 둔 숙어.
  Set<String> _saved = const {};
  List<String> _phrases = const [];

  @override
  void initState() {
    super.initState();
    _split();
    _mark();
  }

  void _mark() {
    _saved = {for (final word in widget.saved) word.toLowerCase()};
    final chips = {for (final word in _words) word.toLowerCase()};
    final spaced = !needsWordSplit(widget.text);
    _phrases = [
      for (final word in widget.saved)
        if (!chips.contains(word.toLowerCase()) &&
            (spaced ? word.contains(' ') : chips.any(word.contains)) &&
            blankOutWord(widget.text, word, language: widget.language) != null)
          word,
    ];
  }

  @override
  void didUpdateWidget(TextWordPicks old) {
    super.didUpdateWidget(old);
    final moved = old.text != widget.text || old.language != widget.language;
    if (moved) _split();
    if (moved || !identical(old.saved, widget.saved)) _mark();
  }

  void _split() {
    if (!needsWordSplit(widget.text)) {
      _words = _orWhole(sentenceWords(widget.text, limit: widget.limit));
      return;
    }
    _words = const [];
    final text = widget.text;
    pickableWords(text, language: widget.language, limit: widget.limit)
        .then((words) {
      if (mounted && text == widget.text) {
        setState(() {
          _words = _orWhole(words);
          _mark();
        });
      }
    });
  }

  List<String> _orWhole(List<String> words) =>
      words.isEmpty && widget.wholeWhenSingle ? [widget.text] : words;

  @override
  Widget build(BuildContext context) => WordPickRow(
        words: [..._words, ..._phrases],
        onPick: widget.onPick,
        saved: _saved,
      );
}

class WordPickRow extends StatelessWidget {
  const WordPickRow({
    super.key,
    required this.words,
    required this.onPick,
    this.saved = const {},
  });

  final List<String> words;
  final ValueChanged<String> onPick;

  /// 내 단어에 이미 있는 낱말(소문자). 그 칩에는 체크를 단다.
  final Set<String> saved;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('word-pick-row'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('단어 저장',
            style: context.texts.labelMedium
                .copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final token in words)
              if (saved.contains(token.toLowerCase()))
                ActionChip(
                  key: ValueKey('pick-word-$token'),
                  avatar: Icon(Icons.check_rounded,
                      key: ValueKey('pick-word-saved-$token'),
                      size: 16,
                      // 주 색은 어두운 화면의 이 바탕에서 안 보였다(대비 1.9).
                      color: colors.onPrimaryContainer),
                  label: Text(token, semanticsLabel: '$token, 내 단어에 있음'),
                  backgroundColor: colors.primaryContainer,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onPick(token),
                )
              else
                ActionChip(
                  key: ValueKey('pick-word-$token'),
                  label: Text(token),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onPick(token),
                ),
            ActionChip(
              key: const ValueKey('pick-word-custom'),
              avatar: const Icon(Icons.add_rounded, size: 16),
              // 단어 탭 칩과 같은 말로(5차). 예전 '직접 입력'.
              label: const Text('직접 추가'),
              visualDensity: VisualDensity.compact,
              onPressed: () => onPick(''),
            ),
          ],
        ),
      ],
    );
  }
}
