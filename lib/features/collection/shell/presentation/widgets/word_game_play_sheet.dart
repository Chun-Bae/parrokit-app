import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_match_record.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/parrot_level_grant.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_match_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_typing_sheet.dart';

/// 단어 게임을 연다: 고르기 시트를 띄우고, 고르면 그 게임을 시작한다
/// (2026-12-10, 사용자 요청). **여는 자리는 이 함수 하나다.**
///
/// [words]는 지금 보고 있는 언어의 단어고, [topic]은 단어 탭에서 보던 주제다.
/// [missedOnly]면 틀린 단어만 내는 것으로 연다. [onAddWord]는 단어가 모자라 할 수
/// 있는 게임이 없을 때 '단어 추가'가 여는 것이다.
///
/// 틀린 단어는 오늘 복습할 것으로 당긴다(2026-12-10, 사용자 결정). 기한만
/// 당기고 등급은 그대로 둔다(`WordReviewStore.bringForward`).
Future<void> openWordGames(
  BuildContext context, {
  required String accountId,
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  required String language,
  String topic = '',
  bool missedOnly = false,
  VoidCallback? onAddWord,
}) async {
  // 복습 기록은 **지금 적혀 있는 것**으로 본다(2026-12-12). [reviews]는 단어 탭이
  // 마지막으로 읽은 것이다. 앞 판을 닫으면 탭이 다시 읽는데, 그 사이에(로그인
  // 계정은 서버에서 단어를 받는 동안) 게임을 또 열면 앞 판에서 적은 것 - 푼
  // 횟수와 당긴 기한 - 이 빠져 있다. 그러면 방금 푼 단어가 '가장 덜 푼 단어'로
  // 또 나온다.
  final latest = await _latestReviews(accountId, reviews);
  if (!context.mounted) return;
  final start = await openWordGamePicker(context,
      words: words,
      reviews: latest,
      language: language,
      topic: topic,
      missedOnly: missedOnly,
      onAddWord: onAddWord);
  if (start == null || !context.mounted) return;
  // 판을 하는 동안 적는 것들. **적을 때마다 알리지 않고 판을 닫을 때 한 번
  // 알린다**(2026-12-12): 알림이 가면 단어 탭과 홈이 단어와 기록을 전부 다시
  // 읽고, 로그인 계정은 서버에서 단어 전체를 다시 받는다. 답 하나마다 알리면
  // 열 문제짜리 한 판에 그 일이 열 번에서 스무 번 일어났다.
  final writes = <Future<bool>>[];
  final missed = <String>{};
  void onWrong(String wordId) {
    missed.add(wordId);
    writes
      ..add(WordReviewStore.countGameMiss(accountId, wordId, notify: false))
      ..add(WordReviewStore.bringForward(accountId, wordId, notify: false));
  }

  // 단어마다 이 게임을 몇 번 풀었는지 센다(2026-12-10, 사용자 요청).
  void onPlayed(String wordId) =>
      writes.add(WordReviewStore.countGamePlay(accountId, wordId,
          game: start.game.name,
          // 짝 맞추기는 틀린 뒤 짝을 지을 때 부른다. 맞힌 것으로 안 센다.
          right: !missed.remove(wordId),
          notify: false));
  // 한 판을 끝까지 했는지. 끝까지 했으면 닫힌 뒤에 경험치를 준다(12-28).
  var finished = false;
  void onFinished() => finished = true;
  final title = start.game.title;
  // 짝 맞추기는 지난 가장 빠른 기록과 견준다. 적어 둔 것을 먼저 읽는다.
  final pairs = start.cards.length ~/ 2;
  final best = start.cards.isEmpty
      ? null
      : await WordMatchRecordStore.load(
          accountId: accountId, language: language, pairs: pairs);
  if (!context.mounted) return;
  await showAppSheet<void>(
    context: context,
    // 끌어 닫기를 끈다. 끌어 닫으면 '그만할까요?'를 거치지 않고 하던 판이
    // 사라진다(`WordGameLeaveScope` 참고). 닫는 길은 머리줄의 X와 결과 화면의 단추다.
    dismissible: false,
    builder: (_) {
      // 게임의 꼴(짝 맞추기·쓰기·고르기)에 맞는 화면을 띄운다.
      if (start.cards.isNotEmpty) {
        return WordMatchSheet(
          title: title,
          cards: start.cards,
          onPlayed: onPlayed,
          onWrongAnswer: onWrong,
          onFinished: onFinished,
          bestSeconds: best,
          onBest: (seconds) => WordMatchRecordStore.save(
              accountId: accountId,
              language: language,
              pairs: pairs,
              seconds: seconds),
        );
      }
      if (start.typing.isNotEmpty) {
        return WordTypingSheet(
          title: title,
          questions: start.typing,
          language: language,
          inputHint: start.game.inputHint,
          spelling: start.game == WordGame.typeSpelling,
          onPlayed: onPlayed,
          onWrongAnswer: onWrong,
          onFinished: onFinished,
        );
      }
      return WordGamePlaySheet(
        title: title,
        questions: start.questions,
        language: language,
        onPlayed: onPlayed,
        onWrongAnswer: onWrong,
        onFinished: onFinished,
      );
    },
  );
  // 판이 닫혔다. 적던 것이 다 적히기를 기다렸다가, 바뀐 것이 있으면 한 번
  // 알린다 - 단어 탭의 D-day와 오늘 복습할 단어 수가 그때 바뀐다.
  final written = await Future.wait(writes);
  if (written.contains(true)) WordReviewStore.notifyChanged();
  if (finished && context.mounted) await _grantGameXp(context, accountId);
}

/// 게임 한 판을 끝낸 경험치. 창이 닫힌 뒤라 알림이 가리지 않는다. 오늘 몫을 다
/// 썼으면 아무것도 하지 않는다.
Future<void> _grantGameXp(BuildContext context, String accountId) async {
  final got = await grantWordActivityXp(accountId, wordGameXp);
  if (got.gain <= 0) return;
  final level = got.level;
  if (level == null) {
    showToast(xpEarnedText(got.gain));
    return;
  }
  showToast('${xpEarnedText(got.gain)} · ${parrotLevelUpText(level)}',
      hold: true);
  if (context.mounted) await grantLevelRewards(context, accountId);
}

/// 지금 적혀 있는 복습 기록. 읽지 못하면 [known](단어 탭이 마지막으로 읽은
/// 것)으로 한다 - 게임은 그대로 열린다.
Future<Map<String, WordReview>> _latestReviews(
    String accountId, Map<String, WordReview> known) async {
  try {
    return await WordReviewStore.loadAll(accountId);
  } catch (_) {
    return known;
  }
}

/// 보기 가운데 하나를 고르는 게임 한 판. 문제는 만들어서 넘겨받는다.
class WordGamePlaySheet extends StatefulWidget {
  const WordGamePlaySheet({
    super.key,
    required this.title,
    required this.questions,
    this.language = '',
    this.onPlayed,
    this.onWrongAnswer,
    this.onFinished,
    this.random,
  });

  final String title;
  final List<WordGameQuestion> questions;

  /// 틀린 문제를 다시 풀 때 보기를 섞는 데 쓴다. 테스트에서 차례를 정해 넣는다.
  final Random? random;

  /// 듣는 문제를 읽어 줄 언어('영어', '일본어'…).
  final String language;

  /// 문제 하나에 답할 때마다 그 단어의 id로 부른다(맞든 틀리든). 여는 쪽이
  /// 게임별 푼 횟수를 센다.
  final void Function(String wordId)? onPlayed;

  /// 틀린 답을 골랐을 때 그 단어의 id로 부른다. 여는 쪽이 그 단어를 오늘
  /// 복습에 올린다. 있으면 결과 화면이 올려 두었다고 알린다.
  final void Function(String wordId)? onWrongAnswer;

  /// 한 판을 끝까지 했을 때 한 번 부른다. 틀린 문제를 다시 풀어 또 끝나도 다시
  /// 부르지 않는다. 여는 쪽이 경험치를 준다(12-28).
  final VoidCallback? onFinished;

  @override
  State<WordGamePlaySheet> createState() => _WordGamePlaySheetState();
}

// 소리를 낼 수 없다는 알림은 시트 안(머리줄 아래)에 적는다. 토스트는 시트
// 뒤에 깔려 보이지 않는다.
class _WordGamePlaySheetState extends State<WordGamePlaySheet>
    with NoticeState {
  late List<WordGameQuestion> queue = widget.questions;

  @override
  void dispose() {
    _autoNext?.cancel();
    disposeNotice();
    _scroll.dispose();
    super.dispose();
  }

  final ScrollController _scroll = ScrollController();

  /// 맞힌 뒤 저절로 다음 문제로 넘기려고 걸어 둔 것([wordGameAutoNextDelay]).
  Timer? _autoNext;

  /// 맞혔으면 잠깐 뒤 다음 문제로 넘긴다. 더 읽을 것이 있으면 걸지 않는다.
  void _scheduleAutoNext(WordGameQuestion question) {
    _autoNext?.cancel();
    // 답한 뒤에 새로 보이는 것(채워진 예문, 들은 단어의 글자, 덧붙인 말)이
    // 있으면 읽을 틈을 뺏지 않는다. 그래서 '뜻 고르기'와 맞는 짝의 OX에서만
    // 저절로 넘어간다.
    if (question.reveal.isNotEmpty ||
        question.hintReveal.isNotEmpty ||
        question.rightNote.isNotEmpty) {
      return;
    }
    // 화면 읽기는 '맞았어요'를 읽는 도중에 화면이 바뀌면 끊긴다.
    if (MediaQuery.accessibleNavigationOf(context)) return;
    final at = index;
    _autoNext = Timer(wordGameAutoNextDelay, () {
      if (!mounted || picked == null || index != at) return;
      // 그만할지 묻는 창이 떠 있으면 그 뒤에서 넘기지 않는다.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _next();
    });
  }

  int index = 0;

  /// 이번 문제에서 고른 보기. 아직 안 골랐으면 null.
  int? picked;
  int correctCount = 0;

  /// 이번 판에서 틀린 문제.
  final List<WordGameQuestion> wrong = [];

  /// 이 창에서 풀었다고 이미 알린 단어. **틀린 문제를 다시 풀 때는 또 알리지
  /// 않는다**(2026-12-12). 푼 횟수가 적은 단어부터 내므로, 다시 풀 때마다 세면
  /// 틀렸던 단어가 맞힌 단어보다 뒤로 밀린다 - 맞힌 단어는 넷째에서 여섯째
  /// 판에 다시 나오는데 틀렸던 단어는 일곱째 판 뒤에야 나왔다.
  final Set<String> _played = {};

  bool get done => index >= queue.length;

  bool _finishTold = false;
  void _tellFinished() {
    if (_finishTold) return;
    _finishTold = true;
    widget.onFinished?.call();
  }

  /// 한 문제라도 답했고 아직 끝나지 않았다. 이때 닫으면 한 번 묻는다.
  bool get inProgress => !done && (index > 0 || picked != null);

  // 답한 뒤에는 보기 칸이 꺼지지만, 꺼지는 것은 화면이 다시 그려진 뒤다. 그
  // 사이에 들어온 두 번째 누름(두 손가락, 버벅이는 화면)은 여기서 막는다 -
  // 막지 않으면 한 문제가 두 번 세어진다.
  void _pick(int choice) {
    if (picked != null) return;
    final question = queue[index];
    setState(() {
      picked = choice;
      if (choice == question.answerIndex) {
        correctCount++;
      } else {
        wrong.add(question);
      }
    });
    wordGameHaptic(correct: choice == question.answerIndex);
    final isCorrect = choice == question.answerIndex;
    announceWordGame(
        context,
        isCorrect && question.rightNote.isNotEmpty
            ? '${_feedbackText(question, true)} · ${question.rightNote}'
            : _feedbackText(question, isCorrect));
    revealWordGameFeedback(this, _scroll);
    if (_played.add(question.wordId)) widget.onPlayed?.call(question.wordId);
    if (choice != question.answerIndex) {
      widget.onWrongAnswer?.call(question.wordId);
    }
    if (isCorrect) _scheduleAutoNext(question);
  }

  void _next() {
    // 같은 까닭으로, 아직 답하지 않은 문제는 넘기지 않는다. '다음'이 두 번
    // 눌리면 한 문제를 건너뛴다.
    if (picked == null) return;
    _autoNext?.cancel();
    setState(() {
      index++;
      picked = null;
    });
    SecondTapGuard.hold();
    // 판이 끝나면 결과를 읽어 준다. 화면 읽기는 새로 뜬 결과를 스스로 읽지 않는다.
    if (done) {
      announceWordGame(context, _resultTitle);
      _tellFinished();
    }
    rewindWordGameScroll(this, _scroll);
  }

  String get _resultTitle => '${queue.length}문제 중 $correctCount개 맞혔어요';

  /// 틀린 문제만 모아 한 판 더 한다.
  void _retryWrong() {
    // 다시 단추가 두 번 눌리면 둘째 누름은 방금 비운 틀린 목록으로 판을 다시
    // 차려, 풀 문제가 없는 '0문제 중 0개'가 뜬다. 틀린 것이 있을 때만 한다.
    if (wrong.isEmpty) return;
    // 보기의 자리를 섞는다. 같은 자리에 두면 방금 표시된 정답의 자리를
    // 기억해서 고른다(2026-12-13).
    final random = widget.random ?? Random();
    setState(() {
      queue = [for (final one in wrong) one.withShuffledChoices(random)];
      wrong.clear();
      index = 0;
      correctCount = 0;
    });
  }

  @override
  Widget build(BuildContext context) =>
      WordGameLeaveScope(inProgress: inProgress, child: _sheet(context));

  Widget _sheet(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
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
              Flexible(child: _result())
            else
              Flexible(child: _question(context, queue[index])),
          ],
        ),
      ),
    );
  }

  Widget _question(BuildContext context, WordGameQuestion question) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final answered = picked != null;
    final isCorrect = picked == question.answerIndex;
    final last = index == queue.length - 1;

    final prompt = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.tokens.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          if (question.speak.isNotEmpty) ...[
            // 문제가 바뀌면 새로 만들어 그 단어를 스스로 읽게 한다.
            SpeakControls(
              key: ValueKey('word-game-speak-$index'),
              text: question.speak,
              language: widget.language,
              speakKey: const ValueKey('word-game-speak'),
              showRepeat: false,
              autoPlay: true,
              onNotice: showNotice,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          ConstrainedBox(
            // 듣는 문제는 답한 뒤 글이 커진다. 자리를 미리 잡아
            // 화면이 밀리지 않게 한다.
            constraints:
                BoxConstraints(minHeight: question.speak.isNotEmpty ? 34 : 0),
            child: Center(
              heightFactor: 1,
              child: WordGameText(
                // 답한 뒤에는 빈칸을 채운 글(듣는 문제는 그
                // 단어)을 보여 준다.
                answered && question.reveal.isNotEmpty
                    ? question.reveal
                    : question.prompt.isNotEmpty
                        ? question.prompt
                        : '소리를 듣고 골라요',
                textKey: const ValueKey('word-game-prompt'),
                textAlign: TextAlign.center,
                style: !answered && question.prompt.isEmpty
                    ? muted
                    : context.texts.titleLarge
                        .copyWith(fontWeight: FontWeight.w700, height: 1.4),
              ),
            ),
          ),
          if (question.hint.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            WordGameText(
                // 해석에서 그 단어를 비웠으면, 답한 뒤에는 채운
                // 해석을 보인다(예문의 빈칸도 그때 채워진다).
                answered && question.hintReveal.isNotEmpty
                    ? question.hintReveal
                    : question.hint,
                textKey: const ValueKey('word-game-hint'),
                textAlign: TextAlign.center,
                style: muted),
          ],
        ],
      ),
    );
    final choices = <Widget>[
      for (final (i, choice) in question.choices.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpacing.sm),
        _ChoiceTile(
          key: ValueKey('word-game-choice-$i'),
          text: choice,
          state: !answered
              ? _ChoiceState.idle
              : i == question.answerIndex
                  ? _ChoiceState.correct
                  : i == picked
                      ? _ChoiceState.wrong
                      : _ChoiceState.dimmed,
          onTap: answered ? null : () => _pick(i),
        ),
      ],
    ];
    final feedback = WordGameFeedback(
      key: ValueKey('word-game-feedback-row-$index'),
      shown: answered,
      correct: isCorrect,
      text: _feedbackText(question, isCorrect),
      say: question.say,
      language: widget.language,
      onNotice: showNotice,
      // 듣겠다는 사람을 두고 넘어가지 않는다.
      onSay: () => _autoNext?.cancel(),
    );
    final next = SizedBox(
      width: double.infinity,
      child: FilledButton(
        key: const ValueKey('word-game-next'),
        onPressed: answered ? _next : null,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Text(last ? '결과 보기' : '다음'),
      ),
    );

    // 가로로 눕힌 폰은 낮아서, 위아래로 쌓으면 보기 넷 가운데 하나둘만 보였다
    // (손님 눈 목록 20 '겨', 12-25). 보기를 오른쪽에 따로 둔다.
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
            const SizedBox(height: AppSpacing.sm),
            next,
          ]),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: choices),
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
                ...choices,
                const SizedBox(height: AppSpacing.sm),
                feedback,
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        next,
      ],
    );
  }

  /// 답한 뒤에 알리는 한 줄. 화면에 적고, 화면 읽기에도 같은 말을 한다.
  String _feedbackText(WordGameQuestion question, bool isCorrect) => isCorrect
      ? '맞았어요!'
      : question.wrongNote.isNotEmpty
          ? question.wrongNote
          : '정답은 ${question.answer}';

  Widget _result() => WordGameResultView(
        title: _resultTitle,
        note: wrong.isEmpty
            ? '모두 맞혔어요!'
            : widget.onWrongAnswer != null
                ? '틀린 단어는 오늘 복습에 올려 두었어요.'
                : '틀린 문제를 한 번 더 볼 수 있어요.',
        perfect: wrong.isEmpty,
        showIcon: correctCount > 0,
        rows: [
          for (final q in wrong)
            q.recap ?? (q.reveal.isNotEmpty ? q.reveal : q.prompt, q.answer),
        ],
        retryLabel: '틀린 ${wrong.length}문제 다시',
        // 틀린 것이 없으면 다시 할 것도 없다. 단추는 이것이 있을 때만 선다.
        onRetry: wrong.isEmpty ? null : _retryWrong,
      );
}

enum _ChoiceState { idle, correct, wrong, dimmed }

/// 답한 뒤 화면 읽기가 보기 칸에 덧붙여 읽는 말.
const String wordGameChoiceCorrectSpoken = '정답';
const String wordGameChoiceWrongSpoken = '틀린 답';

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    super.key,
    required this.text,
    required this.state,
    required this.onTap,
  });

  final String text;
  final _ChoiceState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = context.tokens;
    final (background, border, foreground, icon) = switch (state) {
      _ChoiceState.idle => (
          cs.surface,
          tokens.divider,
          cs.onSurface,
          null as IconData?
        ),
      _ChoiceState.correct => (
          tokens.successSoft,
          tokens.success,
          cs.onSurface,
          Icons.check_circle_rounded
        ),
      _ChoiceState.wrong => (
          tokens.dangerSoft,
          tokens.danger,
          cs.onSurface,
          Icons.cancel_rounded
        ),
      _ChoiceState.dimmed => (
          cs.surface,
          tokens.dividerSubtle,
          cs.onSurfaceVariant,
          null as IconData?
        ),
    };

    // 정답·틀린 답은 색과 그림으로만 보인다. 화면 읽기에는 말로 알린다.
    return Semantics(
      button: true,
      enabled: onTap != null,
      value: switch (state) {
        _ChoiceState.correct => wordGameChoiceCorrectSpoken,
        _ChoiceState.wrong => wordGameChoiceWrongSpoken,
        _ => null,
      },
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(color: border, width: 1.5),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                Expanded(
                  child: WordGameText(text,
                      style: context.texts.titleMedium
                          .copyWith(color: foreground, height: 1.3)),
                ),
                if (icon != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(icon,
                      size: 22,
                      color: state == _ChoiceState.correct
                          ? tokens.success
                          : tokens.danger),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
