import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';

/// 답을 글로 적는 게임 한 판(2026-12-10, 사용자 요청: 뜻 그대로 쓰기·스펠링
/// 쓰기). 문제는 만들어서 넘겨받는다.
///
/// 맞는지는 [typedAnswerMatches]가 본다(대소문자·띄어쓰기·문장 부호는 보지
/// 않는다). 모르면 '모르겠어요'로 정답을 보고 넘어간다 — 틀린 것으로 센다.
class WordTypingSheet extends StatefulWidget {
  const WordTypingSheet({
    super.key,
    required this.title,
    required this.questions,
    this.inputHint = '여기에 적어요',
    this.spelling = false,
    this.language = '',
    this.onPlayed,
    this.onWrongAnswer,
    this.onFinished,
  });

  final String title;
  final List<WordTypingQuestion> questions;

  /// 빈 입력 칸에 흐리게 적는 말.
  final String inputHint;

  /// 철자를 적는 게임인지. 켜면 자동 고침·추천 낱말을 끈다(기기가 답을
  /// 고쳐 주면 안 된다). 추천은 영문 자판으로 적을 수 있는 답만 있을 때 끈다
  /// ([_WordTypingSheetState._suggestionsOff]).
  final bool spelling;

  /// 답한 뒤 그 단어를 읽어 줄 언어('영어', '일본어'…).
  final String language;

  /// 문제 하나를 확인할 때마다 그 단어의 id로 부른다(맞든 틀리든). 여는
  /// 쪽이 게임별 푼 횟수를 센다.
  final void Function(String wordId)? onPlayed;

  /// 틀렸을 때 그 단어의 id로 부른다. 여는 쪽이 오늘 복습에 올린다.
  final void Function(String wordId)? onWrongAnswer;

  /// 한 판을 끝까지 했을 때 한 번 부른다. 틀린 문제를 다시 풀어 또 끝나도 다시
  /// 부르지 않는다. 여는 쪽이 경험치를 준다(12-28).
  final VoidCallback? onFinished;

  @override
  State<WordTypingSheet> createState() => _WordTypingSheetState();
}

// 소리를 낼 수 없다는 알림은 시트 안(머리줄 아래)에 적는다.
class _WordTypingSheetState extends State<WordTypingSheet> with NoticeState {
  late List<WordTypingQuestion> queue = widget.questions;
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  int index = 0;

  /// 이번 문제를 맞혔는지. 아직 확인하지 않았으면 null.
  bool? correct;

  /// 이번 문제를 글자 하나 차이로 틀렸는지. 틀렸다고 알릴 때 덧붙인다. 답을
  /// 매길 때마다([_check]·[_giveUp]) 새로 정한다.
  bool close = false;

  /// 틀린 답에서, 정답의 어느 글자를 빠뜨렸거나 다르게 적었는지(정답의 rune
  /// 차례). 정답을 보일 때 그 글자를 짚는다. [close]처럼 답을 매길
  /// 때마다 새로 정한다.
  Set<int> missed = const {};

  /// 뜻이 비슷한 다른 단어를 적어 다시 적게 한 글(손님 눈 목록 25 '저2',
  /// 12-25). 칸의 글이 이것인 동안만 알린다 - 고쳐 적으면 사라진다.
  String _alike = '';

  /// 이번 문제에서 첫 글자 힌트를 봤는지. 다음 문제로 가면 다시 가린다.
  bool hinted = false;

  /// 자판 대신 글자를 눌러 적는지(손님 눈 목록 45 '구3', 12-27). 이 창에서는 켠
  /// 채로 다음 문제에 간다.
  bool picking = false;
  int correctCount = 0;
  final List<WordTypingQuestion> wrong = [];

  /// 이 창에서 풀었다고 이미 알린 단어. 틀린 문제를 다시 풀 때는 또 알리지
  /// 않는다(고르는 게임의 `_played`와 같은 까닭, 2026-12-12).
  final Set<String> _played = {};

  bool get done => index >= queue.length;

  bool _finishTold = false;

  /// 한 문제라도 답했고 아직 끝나지 않았다. 이때 닫으면 한 번 묻는다.
  bool get inProgress => !done && (index > 0 || correct != null);

  @override
  void initState() {
    super.initState();
    _input.addListener(_onTyped);
  }

  @override
  void dispose() {
    _autoNext?.cancel();
    disposeNotice();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  final ScrollController _scroll = ScrollController();

  /// 맞힌 뒤 저절로 다음 문제로 넘기려고 걸어 둔 것([wordGameAutoNextDelay]).
  Timer? _autoNext;

  /// 맞혔으면 잠깐 뒤 다음 문제로 넘긴다(군더더기 덜기, 12-28). 보기 고르는
  /// 게임과 같다: 더 읽을 것이 있거나 화면 읽기를 쓰면 걸지 않는다.
  void _scheduleAutoNext(WordTypingQuestion question) {
    _autoNext?.cancel();
    // 뜻을 하나만 적어 맞혔으면 나머지 뜻까지 적힌 정답을 보여 준다. 읽을 틈을
    // 뺏지 않는다.
    if (question.leavesOutMeaning(_input.text)) return;
    if (MediaQuery.accessibleNavigationOf(context)) return;
    final at = index;
    _autoNext = Timer(wordGameAutoNextDelay, () {
      if (!mounted || correct != true || index != at) return;
      // 그만할지 묻는 창이 떠 있으면 그 뒤에서 넘기지 않는다.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _next();
    });
  }

  // 확인 단추는 적은 것이 있을 때만 켠다.
  void _onTyped() => setState(() {});

  /// 자판의 추천을 끌지. 철자 게임이고, 이 판의 답을 모두 영문 자판으로 적을 수
  /// 있을 때만 끈다(2026-12-12).
  ///
  /// 안드로이드는 '추천 끔'을 받으면 영문 전용 자판을 띄운다 - 일본어·중국어
  /// 답을 아예 못 적는다. 문제마다 바꾸지 않고 판 전체로 정한다: 자판이 붙어
  /// 있는 동안에는 바뀐 설정이 자판으로 넘어가지 않는다.
  bool get _suggestionsOff =>
      widget.spelling &&
      widget.questions.every((q) => typedWithLatinKeys(q.answer));

  void _grade(bool isCorrect) {
    final question = queue[index];
    setState(() {
      correct = isCorrect;
      if (isCorrect) {
        correctCount++;
      } else {
        wrong.add(question);
      }
    });
    // '확인' 자리에 '다음'이 들어선다. 두 번 누르면 정답을 못 보고 넘어갔다.
    SecondTapGuard.hold();
    wordGameHaptic(correct: isCorrect);
    final missedSpoken = wordGameMissedSpoken(question.answer, missed);
    announceWordGame(
        context,
        missedSpoken.isEmpty
            ? _feedbackText(question, isCorrect)
            : '${_feedbackText(question, isCorrect)} · $missedSpoken');
    revealWordGameFeedback(this, _scroll);
    if (_played.add(question.wordId)) widget.onPlayed?.call(question.wordId);
    if (!isCorrect) widget.onWrongAnswer?.call(question.wordId);
    if (isCorrect) _scheduleAutoNext(question);
  }

  /// 매긴 뒤에 알리는 한 줄. 화면에 적고, 화면 읽기에도 같은 말을 한다.
  String _feedbackText(WordTypingQuestion question, bool isCorrect) => isCorrect
      ? question.leavesOutMeaning(_input.text)
          ? '맞았어요! · ${question.answer}'
          : '맞았어요!'
      : close
          ? '거의 맞았어요 · 정답은 ${question.answer}'
          : '정답은 ${question.answer}';

  // 매긴 뒤에는 단추도 자판의 완료도 `_next`로 가지만, 그것은 화면이 다시
  // 그려진 뒤다. 그 사이에 들어온 두 번째 누름('확인'과 '모르겠어요'를 한꺼번에,
  // 버벅이는 화면에서 연달아)은 여기서 막는다 - 막지 않으면 한 문제를 두 번
  // 매긴다. 빈 답은 자판의 완료로 들어올 수 있어 같이 막는다(단추는 꺼져 있다).
  void _check() {
    if (correct != null) return;
    if (_input.text.trim().isEmpty) return;
    final question = queue[index];
    if (question.isAlike(_input.text)) {
      _askAgain(question);
      return;
    }
    close = question.isClose(_input.text);
    missed = question.missedLetters(_input.text);
    _grade(question.accepts(_input.text));
  }

  /// 뜻이 비슷한 다른 단어를 적었다. '큰'을 보고 large를 적은 사람은 틀린 것이
  /// 아니라 묻는 단어를 가릴 수 없었던 것이다. 매기지 않고 첫 글자를 보여 다시
  /// 적게 한다. 적은 글은 골라 두어 바로 적으면 바뀐다.
  void _askAgain(WordTypingQuestion question) {
    setState(() {
      _alike = _input.text;
      hinted = true;
    });
    _input.selection =
        TextSelection(baseOffset: 0, extentOffset: _input.text.length);
    if (!picking) _focus.requestFocus();
    announceWordGame(
        context, '$_alikeText · ${firstLetterHintSpoken(question.answer)}');
    revealWordGameFeedback(this, _scroll);
  }

  void _pickLetters(bool on) {
    setState(() => picking = on);
    on ? _focus.unfocus() : _focus.requestFocus();
  }

  void _type(String text) => _input.value = TextEditingValue(
      text: text, selection: TextSelection.collapsed(offset: text.length));

  /// 글자를 뒤에 붙인다. 골라진 글([_askAgain])이 있으면 자판처럼 그것을 바꾼다.
  /// 화면 읽기는 초점이 글자 단추에 있어 칸이 바뀐 것을 모른다. 지금까지 적은 글을
  /// 말로 알린다.
  void _press(String letter) {
    final TextEditingValue(:text, :selection) = _input.value;
    _type(selection.isValid && !selection.isCollapsed
        ? text.replaceRange(selection.start, selection.end, letter)
        : '$text$letter');
    announceWordGame(context, _input.text);
  }

  void _pressBack() {
    _type(_input.text.characters.skipLast(1).toString());
    announceWordGame(context, _input.text.isEmpty ? '모두 지웠어요' : _input.text);
  }

  /// 눌러 적는 글자판.
  Widget _letters(BuildContext context, List<String> letters) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilterChip(
            key: const ValueKey('word-game-pick-letters'),
            label: const Text('글자 고르기'),
            selected: picking,
            onSelected: _pickLetters,
          ),
          if (picking) ...[
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final letter in letters)
                  OutlinedButton(
                    key: ValueKey('word-game-letter-$letter'),
                    onPressed: () => _press(letter),
                    style: _letterStyle,
                    child: Text(letter, style: context.texts.titleMedium),
                  ),
                IconButton(
                  key: const ValueKey('word-game-letter-back'),
                  tooltip: '한 글자 지우기',
                  onPressed: _input.text.isEmpty ? null : _pressBack,
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
          ],
        ],
      );

  static final ButtonStyle _letterStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 48), padding: EdgeInsets.zero);

  static const String _alikeText = '뜻이 비슷한 다른 단어예요';

  // '모르겠어요' 단추는 매기기 전에만 보인다. 사라지기 전에 한 번 더 눌려도
  // 다시 매기지 않는다.
  void _giveUp() {
    if (correct != null) return;
    close = false;
    missed = const {};
    _grade(false);
  }

  void _next() {
    // 아직 매기지 않은 문제는 넘기지 않는다. '다음'이 두 번 눌리면 한 문제를
    // 건너뛴다.
    if (correct == null) return;
    _autoNext?.cancel();
    setState(() {
      index++;
      correct = null;
      _alike = '';
      hinted = false;
    });
    SecondTapGuard.hold();
    _input.clear();
    // 판이 끝나면 결과를 읽어 준다. 화면 읽기는 새로 뜬 결과를 스스로 읽지 않는다.
    if (done) {
      announceWordGame(context, _resultTitle);
      if (!_finishTold) {
        _finishTold = true;
        widget.onFinished?.call();
      }
      return;
    }
    // 자판을 내려 둔 채 넘어가도 다음 문제에서는 다시 올린다. 글자를 골라 적는
    // 중이면 자판이 글자판을 가리므로 그대로 둔다.
    if (!picking) _focus.requestFocus();
    rewindWordGameScroll(this, _scroll);
  }

  String get _resultTitle => '${queue.length}문제 중 $correctCount개 맞혔어요';

  /// 첫 글자 힌트를 보인다. 화면 읽기에는 가린 표를 하나씩 읽는 대신 말로 알린다.
  void _showHint(WordTypingQuestion question) {
    setState(() => hinted = true);
    announceWordGame(context, firstLetterHintSpoken(question.answer));
  }

  void _retryWrong() {
    // 다시 단추가 두 번 눌리면 둘째 누름은 방금 비운 틀린 목록으로 판을 다시
    // 차려, 풀 문제가 없는 '0문제 중 0개'가 뜬다. 틀린 것이 있을 때만 한다.
    if (wrong.isEmpty) return;
    setState(() {
      queue = List.of(wrong);
      wrong.clear();
      index = 0;
      correctCount = 0;
    });
    // 입력 칸은 새로 뜨면서 스스로 커서를 잡는다(`autofocus`).
  }

  @override
  Widget build(BuildContext context) =>
      WordGameLeaveScope(inProgress: inProgress, child: _sheet(context));

  Widget _sheet(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            (isTightForTyping(context) ? 8 : 16) +
                MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WordGameHeader(
              title: widget.title,
              progressText: done
                  ? '${queue.length} / ${queue.length}'
                  : '${index + 1} / ${queue.length}',
              progress: queue.isEmpty
                  ? 0
                  : (done ? queue.length : index) / queue.length,
              notice: notice,
            ),
            SizedBox(height: wordGameHeaderGap(context)),
            if (done)
              Flexible(
                child: WordGameResultView(
                  title: _resultTitle,
                  note: wrong.isEmpty
                      ? '모두 맞혔어요!'
                      : widget.onWrongAnswer != null
                          ? '틀린 단어는 오늘 복습에 올려 두었어요.'
                          : '틀린 문제를 한 번 더 볼 수 있어요.',
                  perfect: wrong.isEmpty,
                  showIcon: correctCount > 0,
                  rows: [for (final q in wrong) (q.prompt, q.answer)],
                  retryLabel: '틀린 ${wrong.length}문제 다시',
                  // 틀린 것이 없으면 다시 할 것도 없다. 단추는 이것이 있을 때만 선다.
                  onRetry: wrong.isEmpty ? null : _retryWrong,
                ),
              )
            else
              Flexible(child: _question(context, queue[index])),
          ],
        ),
      ),
    );
  }

  Widget _question(BuildContext context, WordTypingQuestion question) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final checked = correct != null;
    final isCorrect = correct == true;
    final last = index == queue.length - 1;
    final letterHint = firstLetterHint(question.answer);

    final prompt = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.tokens.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          WordGameText(question.prompt,
              textKey: const ValueKey('word-game-prompt'),
              textAlign: TextAlign.center,
              style: context.texts.titleLarge
                  .copyWith(fontWeight: FontWeight.w700, height: 1.4)),
          if (question.hint.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            WordGameText(question.hint,
                textKey: const ValueKey('word-game-hint'),
                textAlign: TextAlign.center,
                style: muted),
          ],
          if (hinted) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(letterHint,
                key: const ValueKey('word-game-letter-hint'),
                semanticsLabel: firstLetterHintSpoken(question.answer),
                textAlign: TextAlign.center,
                style: context.texts.titleMedium
                    .copyWith(color: context.tokens.primary, letterSpacing: 3)),
          ],
        ],
      ),
    );
    final field = TextField(
      key: const ValueKey('word-game-input'),
      controller: _input,
      focusNode: _focus,
      autofocus: !picking,
      // 확인한 뒤에는 글을 못 바꾸게만 한다. 읽기 전용으로 두면
      // 자판이 내려갔다가 다음 문제에서 다시 올라온다.
      inputFormatters: [if (checked) const _KeepText()],
      autocorrect: !widget.spelling,
      enableSuggestions: !_suggestionsOff,
      textCapitalization: TextCapitalization.none,
      textInputAction: TextInputAction.done,
      // 자판의 완료로 확인하고 넘어간다. 기본 동작(자판 내리기)
      // 대신 이것만 한다.
      onEditingComplete: () => checked ? _next() : _check(),
      decoration: InputDecoration(
        hintText: widget.inputHint,
        // 매기기 전에는 첫 글자 힌트 단추, 매긴 뒤에는 맞음·틀림.
        suffixIcon: !checked
            ? (letterHint.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey('word-game-hint-button'),
                    tooltip: '첫 글자 보기',
                    onPressed: hinted ? null : () => _showHint(question),
                    icon: Icon(hinted
                        ? Icons.lightbulb_rounded
                        : Icons.lightbulb_outline_rounded),
                  ))
            : Icon(
                isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color:
                    isCorrect ? context.tokens.success : context.tokens.danger),
      ),
    );
    final letters = checked || question.letters.isEmpty
        ? null
        : _letters(context, question.letters);
    final alike = !checked && _alike.isNotEmpty && _input.text == _alike;
    final feedback = WordGameFeedback(
      key: ValueKey('word-game-feedback-row-$index'),
      shown: checked || alike,
      correct: isCorrect,
      neutral: alike,
      text: alike ? _alikeText : _feedbackText(question, isCorrect),
      answer: question.answer,
      // 매기기 전에는 앞 문제의 것이 남아 있다.
      missed: checked ? missed : const {},
      // 매기기 전에 들려주면 답이 들린다.
      say: alike ? '' : question.say,
      language: widget.language,
      onNotice: showNotice,
      // 듣겠다는 사람을 두고 넘어가지 않는다.
      onSay: () => _autoNext?.cancel(),
    );
    final buttons = Row(
      children: [
        if (!checked) ...[
          Expanded(
            child: OutlinedButton(
              key: const ValueKey('word-game-give-up'),
              onPressed: _giveUp,
              // 이 단추는 폭의 3분의 1이라 좁다. 기본 옆 여백(24)으로는 폭
              // 360에서 '모르겠어/요'로 줄이 바뀐다. 여백을 줄이고, 그래도
              // 넘치면(글자를 키웠을 때) 줄여 넣는다.
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.sm)),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('모르겠어요', maxLines: 1, softWrap: false),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          flex: 2,
          child: FilledButton(
            key: const ValueKey('word-game-next'),
            onPressed:
                checked ? _next : (_input.text.trim().isEmpty ? null : _check),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(!checked
                ? '확인'
                : last
                    ? '결과 보기'
                    : '다음'),
          ),
        ),
      ],
    );

    // 가로로 눕힌 폰에서 자판이 올라오면 200dp도 안 남는다. 위아래로 쌓으면
    // 적는 칸이 안 보였다(손님 눈 목록 20 '겨', 12-25). 문제를 왼쪽, 칸과 단추를
    // 오른쪽에 둔다. 자판이 아니라 화면 높이로 정한다 - 자판이 오르내릴 때 칸이
    // 새로 만들어지면 초점을 잃는다.
    if (isShortScreen(context)) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  prompt,
                  const SizedBox(height: AppSpacing.sm),
                  feedback,
                ]),
              ),
            ),
            // 글자를 골라 적을 때는 글자판이 오른쪽을 다 쓴다. 단추는 비어 있는
            // 문제 밑에 둔다(손님 눈 목록 46 '주3', 12-27).
            if (picking) ...[
              const SizedBox(height: AppSpacing.sm),
              buttons,
            ],
          ]),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              field,
              const SizedBox(height: AppSpacing.sm),
              if (letters != null) letters,
              if (!picking) ...[
                if (letters != null) const SizedBox(height: AppSpacing.sm),
                buttons,
              ],
            ]),
          ),
        ),
      ]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            controller: _scroll,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                prompt,
                const SizedBox(height: AppSpacing.md),
                field,
                const SizedBox(height: AppSpacing.sm),
                if (letters != null) letters,
                feedback,
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        buttons,
      ],
    );
  }
}

/// 글을 바꾸지 못하게 한다(확인한 뒤의 입력 칸).
class _KeepText extends TextInputFormatter {
  const _KeepText();

  @override
  TextEditingValue formatEditUpdate(
          TextEditingValue oldValue, TextEditingValue newValue) =>
      oldValue;
}
