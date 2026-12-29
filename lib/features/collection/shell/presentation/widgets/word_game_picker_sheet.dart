import 'dart:math';

import 'package:flutter/material.dart';

import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/korean_josa.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';

/// 모은 단어로 하는 게임의 종류(2026-12-10, 사용자 요청).
///
/// 게임을 여러 가지 둘 것이라 고르는 목록부터 만들었다. 게임을 만들면
/// [isReady]에서 켜고 [buildWordGameQuestions]에 문제 만드는 길을 잇는다.
/// 켜기 전에는 목록에 '준비 중'으로 보이고, 눌러도 닫히지 않고 시트 안에
/// 준비 중이라고 적는다.
enum WordGame {
  /// 저장해 둔 예문에서 그 단어를 비우고 맞힌다.
  clozeExample(
    title: '예문 빈칸 채우기',
    description: '예문에서 빠진 단어를 맞혀요.',
    icon: Icons.short_text_rounded,
  ),

  /// 단어를 보고 뜻을 넷 중에 고른다.
  meaningChoice(
    title: '뜻 고르기',
    description: '단어를 보고 알맞은 뜻을 골라요.',
    icon: Icons.checklist_rounded,
  ),

  /// 읽어 주는 소리를 듣고 뜻을 고른다. 단어 글은 답한 뒤에 보여 준다.
  listenChoice(
    title: '듣고 고르기',
    description: '소리를 듣고 알맞은 뜻을 골라요.',
    icon: Icons.hearing_rounded,
  ),

  /// 단어와 뜻 한 쌍을 보고 맞는 짝인지 고른다.
  trueFalse(
    title: 'OX 퀴즈',
    description: '단어와 뜻이 맞는 짝인지 골라요.',
    icon: Icons.rule_rounded,
  ),

  /// 단어 카드와 뜻 카드를 짝짓는다.
  matchCards(
    title: '카드 짝 맞추기',
    description: '단어 카드와 뜻 카드를 짝지어요.',
    icon: Icons.style_outlined,
  ),

  /// 단어를 보고 적어 둔 뜻을 그대로 적는다.
  typeMeaning(
    title: '뜻 그대로 쓰기',
    description: '단어를 보고 뜻을 적어요. 하나만 적어도 돼요.',
    icon: Icons.edit_note_rounded,
    inputHint: '뜻을 적어요',
  ),

  /// 뜻을 보고 단어를 철자대로 적는다.
  typeSpelling(
    title: '스펠링 쓰기',
    description: '뜻을 보고 단어를 철자대로 적어요.',
    icon: Icons.keyboard_alt_outlined,
    inputHint: '단어를 적어요',
  );

  const WordGame({
    required this.title,
    required this.description,
    required this.icon,
    this.inputHint = '',
  });

  final String title;
  final String description;
  final IconData icon;

  /// 쓰기 게임의 입력 칸에 흐리게 적는 말. 쓰기 게임이 아니면 빈 글.
  final String inputHint;

  /// 게임 화면이 있어 고를 수 있는지. 게임을 만들면 그 줄을 true로 바꾼다.
  bool get isReady => switch (this) {
        clozeExample => true,
        meaningChoice => true,
        listenChoice => true,
        trueFalse => true,
        matchCards => true,
        typeMeaning => true,
        typeSpelling => true,
      };
}

/// 고른 게임과 그 판에 낼 것. 게임의 꼴에 따라 셋 가운데 하나만 찬다.
@immutable
class WordGameStart {
  const WordGameStart({
    required this.game,
    this.questions = const [],
    this.typing = const [],
    this.cards = const [],
  });

  final WordGame game;

  /// 보기를 고르는 문제(빈칸 채우기·뜻 고르기·듣고 고르기·OX 퀴즈).
  final List<WordGameQuestion> questions;

  /// 답을 적는 문제(뜻 그대로 쓰기·스펠링 쓰기).
  final List<WordTypingQuestion> typing;

  /// 짝 맞추기 카드.
  final List<WordMatchCard> cards;

  /// 낼 것이 하나도 없는지.
  bool get isEmpty => questions.isEmpty && typing.isEmpty && cards.isEmpty;
}

/// 복습할 때가 된 단어의 id. 기한 판단은 복습 창과 같은 곳에서 한다.
Set<String> _dueIdsOf(
  List<MyWord> words,
  Map<String, WordReview> reviews,
  DateTime? now,
) =>
    {
      for (final word
          in dueFrom(words: words, reviews: reviews, now: now).words)
        word.id,
    };

/// [game] 한 판에 낼 것을 만든다. [words]는 한 언어의 단어다.
///
/// [filter]에 맞는 단어만 낸다(2026-12-11, 사용자 요청). 고르는 게임의 틀린
/// 보기는 거르지 않은 [words] 전체에서 뽑는다.
WordGameStart buildWordGameStart(
  WordGame game, {
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  required String language,
  WordGameFilter filter = WordGameFilter.none,
  DateTime? now,
  Random? random,
}) {
  final dueIds = _dueIdsOf(words, reviews, now);
  final asked = filter.apply(words, reviews: reviews, dueIds: dueIds);
  return switch (game) {
    WordGame.clozeExample ||
    WordGame.meaningChoice ||
    WordGame.listenChoice ||
    WordGame.trueFalse =>
      WordGameStart(
        game: game,
        questions: buildWordGameQuestions(game,
            words: words,
            reviews: reviews,
            language: language,
            filter: filter,
            now: now,
            random: random),
      ),
    WordGame.matchCards => WordGameStart(
        game: game,
        cards: buildMatchCards(
            words: asked,
            dueIds: dueIds,
            plays: wordGamePlaysOf(game, reviews),
            random: random),
      ),
    WordGame.typeMeaning => WordGameStart(
        game: game,
        typing: buildMeaningTypingQuestions(
            words: asked,
            pool: words,
            dueIds: dueIds,
            plays: wordGamePlaysOf(game, reviews),
            random: random,
            count: filter.count),
      ),
    WordGame.typeSpelling => WordGameStart(
        game: game,
        typing: buildSpellingQuestions(
            words: asked,
            pool: words,
            dueIds: dueIds,
            plays: wordGamePlaysOf(game, reviews),
            random: random,
            count: filter.count),
      ),
  };
}

/// 보기를 고르는 게임([game])의 문제를 만든다. [words]는 한 언어의 단어다.
/// 낼 것이 없거나 고르는 게임이 아니면 빈 목록.
List<WordGameQuestion> buildWordGameQuestions(
  WordGame game, {
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  required String language,
  WordGameFilter filter = WordGameFilter.none,
  DateTime? now,
  Random? random,
}) {
  // 복습할 때가 된 단어를 먼저 낸다.
  final dueIds = _dueIdsOf(words, reviews, now);
  // 묻는 것은 조건에 맞는 단어만, 틀린 보기는 모은 단어 전체에서.
  final asked = filter.apply(words, reviews: reviews, dueIds: dueIds);
  // 이 게임에서 덜 푼 단어부터 낸다.
  final plays = wordGamePlaysOf(game, reviews);
  return switch (game) {
    WordGame.clozeExample => buildClozeQuestions(
        words: asked,
        pool: words,
        language: language,
        dueIds: dueIds,
        plays: plays,
        random: random,
        count: filter.count,
      ),
    WordGame.meaningChoice => buildMeaningQuestions(
        words: asked,
        pool: words,
        dueIds: dueIds,
        plays: plays,
        random: random,
        count: filter.count,
      ),
    WordGame.listenChoice => buildListenQuestions(
        words: asked,
        pool: words,
        dueIds: dueIds,
        plays: plays,
        random: random,
        count: filter.count,
      ),
    WordGame.trueFalse => buildTrueFalseQuestions(
        words: asked,
        pool: words,
        dueIds: dueIds,
        plays: plays,
        random: random,
        count: filter.count,
      ),
    WordGame.matchCards ||
    WordGame.typeMeaning ||
    WordGame.typeSpelling =>
      const [],
  };
}

/// 단어 id마다 게임 [game]에서 푼 횟수(한 번도 안 푼 단어는 들어 있지 않다).
/// 문제를 만드는 쪽이 이것으로 덜 푼 단어부터 낸다(2026-12-12).
Map<String, int> wordGamePlaysOf(
        WordGame game, Map<String, WordReview> reviews) =>
    {
      for (final entry in reviews.entries)
        if (entry.value.gamePlayCount(game.name) > 0)
          entry.key: entry.value.gamePlayCount(game.name),
    };

/// 낼 문제가 없을 때 시트 안에 적는 말. 무엇이 있으면 되는지 적는다.
String wordGameNoQuestionsMessage(WordGame game, {required int wordCount}) {
  if (wordCount < 2) return '단어가 2개 이상 있어야 게임을 할 수 있어요.';
  return switch (game) {
    WordGame.clozeExample => '예문에 그 단어가 들어 있는 단어가 없어요. 단어에 예문을 더해 보세요.',
    WordGame.meaningChoice ||
    WordGame.listenChoice ||
    WordGame.matchCards =>
      '뜻이 적힌 단어가 2개 이상 있어야 해요.',
    WordGame.trueFalse ||
    WordGame.typeMeaning ||
    WordGame.typeSpelling =>
      '뜻이 적힌 단어가 있어야 해요.',
  };
}

/// 단어가 모자라 게임을 할 수 없을 때 적는 말.
String wordGameLockedMessage(int wordCount) =>
    '단어 $wordGameMinWords개부터 할 수 있어요 · 지금 $wordCount개';

/// 톱니바퀴에서 고른 조건 때문에 낼 것이 없을 때 적는 말.
const String wordGameFilterEmptyMessage = '조건에 맞는 단어가 모자라요.';

/// 준비 중인 게임을 눌렀을 때 시트 안에 적는 말.
String wordGameNotReadyMessage(WordGame game) =>
    '${eunNeun(game.title)} 아직 준비 중이에요.';

/// 단어 게임 고르기 시트를 연다. 고른 게임과 그 문제를 돌려주고, 그냥 닫으면
/// null. [words]는 지금 보고 있는 언어의 단어고, [topic]은 단어 탭에서 보던 주제다.
Future<WordGameStart?> openWordGamePicker(
  BuildContext context, {
  required List<MyWord> words,
  required Map<String, WordReview> reviews,
  required String language,
  String topic = '',
  bool missedOnly = false,
  VoidCallback? onAddWord,
}) =>
    showAppSheet<WordGameStart>(
      context: context,
      builder: (_) => WordGamePickerSheet(
        words: words,
        reviews: reviews,
        language: language,
        topic: topic,
        missedOnly: missedOnly,
        onAddWord: onAddWord,
      ),
    );

class WordGamePickerSheet extends StatefulWidget {
  const WordGamePickerSheet({
    super.key,
    required this.words,
    required this.reviews,
    required this.language,
    this.topic = '',
    this.missedOnly = false,
    this.onAddWord,
    this.games = WordGame.values,
  });

  final List<MyWord> words;
  final Map<String, WordReview> reviews;
  final String language;

  /// 처음에 걸어 둘 주제. 비어 있으면 모든 주제다.
  final String topic;

  /// 처음부터 틀린 단어만 낼지. 단어 탭에서 틀린 단어를 보다가 열었을 때다.
  final bool missedOnly;

  /// 단어가 모자랄 때 이 창을 닫고 단어 추가를 연다.
  final VoidCallback? onAddWord;
  final List<WordGame> games;

  @override
  State<WordGamePickerSheet> createState() => _WordGamePickerSheetState();
}

// 토스트는 시트 뒤에 깔려 보이지 않는다. 준비 중 안내는 시트 안에 적는다.
class _WordGamePickerSheetState extends State<WordGamePickerSheet>
    with NoticeState {
  /// 낼 단어를 거르는 조건. 톱니바퀴에서 바꾸고 모든 게임에 적용한다.
  late WordGameFilter _filter =
      WordGameFilter(topic: widget.topic, missedOnly: widget.missedOnly);
  bool _showSettings = false;
  static const _missedOnlyLabel = '$wordMissedLabel만';

  /// 단어가 모자라 게임을 할 수 없는지.
  bool get _locked => widget.words.length < wordGameMinWords;

  @override
  void initState() {
    super.initState();
    WordGameFilterStore.load().then((saved) {
      final next =
          saved.copyWith(topic: _filter.topic, missedOnly: _filter.missedOnly);
      if (mounted && next != _filter) setState(() => _filter = next);
    });
  }

  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  void _setFilter(WordGameFilter next) {
    setState(() => _filter = next);
    WordGameFilterStore.save(next);
  }

  /// 지금 조건에 맞는 단어 수.
  int get _askedCount => _filter
      .apply(widget.words,
          reviews: widget.reviews,
          dueIds: _dueIdsOf(widget.words, widget.reviews, null))
      .length;

  WordGameStart _startOf(WordGame game, WordGameFilter filter) =>
      buildWordGameStart(
        game,
        words: widget.words,
        reviews: widget.reviews,
        language: widget.language,
        filter: filter,
      );

  // 단어가 모자라 잠긴 동안에는 줄이 눌리지 않아 여기까지 오지 않는다.
  void _pick(WordGame game) {
    if (!game.isReady) {
      showNotice(wordGameNotReadyMessage(game));
      return;
    }
    final start = _startOf(game, _filter);
    if (start.isEmpty) {
      // 조건을 풀면 낼 것이 있는지에 따라 무엇이 모자란지 가려 말한다.
      final filterIsWhy =
          _filter.isActive && !_startOf(game, WordGameFilter.none).isEmpty;
      showNotice(filterIsWhy
          ? wordGameFilterEmptyMessage
          : wordGameNoQuestionsMessage(game, wordCount: widget.words.length));
      return;
    }
    Navigator.of(context).pop(start);
  }

  /// 조건 칸을 접어 둔 동안 걸려 있는 조건. 칩의 ×로 바로 뺀다.
  ///
  /// 조건은 다음에 열 때도 남는다. 전에는 톱니바퀴 색만 달라서, 저번에 걸어 둔 것을
  /// 잊으면 단어가 왜 적은지, 게임이 왜 안 열리는지 알 길이 없었다(손님 눈 목록 35
  /// '티2', 12-26).
  Widget _activeConditions() {
    Widget chip(String id, String label, WordGameFilter without) => InputChip(
          key: ValueKey('word-game-on-$id'),
          label: Text(label),
          // 칩을 누르면 조건 칸을 펼친다. 없으면 화면 읽기가 못 쓰는 단추로 읽는다.
          onPressed: () => setState(() => _showSettings = true),
          deleteButtonTooltipMessage: '$label 조건 빼기',
          onDeleted: () => _setFilter(without),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Wrap(
        key: const ValueKey('word-game-active-conditions'),
        spacing: AppSpacing.sm,
        children: [
          if (_filter.topic.isNotEmpty)
            chip('topic', _filter.topic, _filter.copyWith(topic: '')),
          if (_filter.dueOnly)
            chip('due', '복습할 단어만', _filter.copyWith(dueOnly: false)),
          if (_filter.missedOnly)
            chip('missed', _missedOnlyLabel,
                _filter.copyWith(missedOnly: false)),
          for (final level in _filter.levels.toList()..sort())
            chip('level-$level', 'Lv.$level', _filter.toggleLevel(level)),
        ],
      ),
    );
  }

  /// 톱니바퀴를 누르면 펼치는 조건 칸. 글 없이 스위치 하나와 등급 칩, 문제 수
  /// 칩만 둔다.
  Widget _settings(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 고른 등급은 지금 단어에 없어도 보인다 - 안 보이면 끌 수가 없다.
    final levels = {
      ...wordGameLevelsIn(widget.words, widget.reviews),
      ..._filter.levels,
    }.toList()
      ..sort();
    final topics = wordTopicsIn(widget.words);
    return Container(
      key: const ValueKey('word-game-settings-panel'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            key: const ValueKey('word-game-filter-due'),
            contentPadding: EdgeInsets.zero,
            title: Text('복습할 단어만', style: context.texts.bodyMedium),
            value: _filter.dueOnly,
            onChanged: (on) => _setFilter(_filter.copyWith(dueOnly: on)),
          ),
          if (_filter.missedOnly ||
              widget.words.any((w) => widget.reviews[w.id]?.isMissed ?? false))
            SwitchListTile.adaptive(
              key: const ValueKey('word-game-filter-missed'),
              contentPadding: EdgeInsets.zero,
              title: Text(_missedOnlyLabel, style: context.texts.bodyMedium),
              value: _filter.missedOnly,
              onChanged: (on) => _setFilter(_filter.copyWith(missedOnly: on)),
            ),
          if (topics.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final topic in topics)
                  FilterChip(
                    key: ValueKey('word-game-filter-topic-$topic'),
                    label: Text(topic),
                    selected: _filter.topic == topic,
                    onSelected: (on) =>
                        _setFilter(_filter.copyWith(topic: on ? topic : '')),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          // 등급이 하나뿐이면 골라도 그대로다. 걸어 둔 것이 있으면 끌 수 있게 둔다.
          if (levels.length > 1 || _filter.levels.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final level in levels)
                  FilterChip(
                    key: ValueKey('word-game-filter-level-$level'),
                    label: Text('Lv.$level'),
                    selected: _filter.levels.contains(level),
                    onSelected: (_) => _setFilter(_filter.toggleLevel(level)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          // 한 판의 문제 수. 하나만 고른다.
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final count in wordGameCountOptions)
                ChoiceChip(
                  key: ValueKey('word-game-count-$count'),
                  label: Text('$count문제'),
                  selected: _filter.count == count,
                  onSelected: (_) => _setFilter(_filter.copyWith(count: count)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final notice = this.notice;

    // 알림은 목록 밖 아래에 붙박아 둔다. 목록 끝에 두면 목록이 화면보다 길 때
    // (작은 폰에서 조건 칸을 펼치거나 글자를 키웠을 때) 화면 밖에 떠서, 낼 것이
    // 없는 게임을 눌러도 아무 일도 없는 것처럼 보였다(2026-12-11).
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: _list(context, muted)),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
              child: WordGameText(notice,
                  textKey: const ValueKey('word-game-notice'),
                  textAlign: TextAlign.center,
                  style: muted),
            ),
        ],
      ),
    );
  }

  /// 머리 줄, 조건 칸, 게임 줄들. 화면보다 길면 밀어 본다.
  Widget _list(BuildContext context, TextStyle muted) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text('단어 게임',
                  style: context.texts.titleLarge
                      .copyWith(fontWeight: FontWeight.w800)),
            ),
            // 조건을 걸었으면 낼 단어가 전체에서 몇 개인지 톱니바퀴 옆에 적는다.
            // '1개'만 적었더니 조건을 걸어 둔 것을 잊은 사람은 단어가 사라진 줄
            // 안다(손님 눈 목록 35 '티2', 12-26).
            if (!_locked && _filter.isActive)
              Text('$_askedCount / ${widget.words.length}개',
                  key: const ValueKey('word-game-filter-count'),
                  semanticsLabel: '전체 ${widget.words.length}개 중 $_askedCount개',
                  style: muted),
            if (!_locked)
              IconButton(
                key: const ValueKey('word-game-settings'),
                tooltip: '게임 설정',
                onPressed: () => setState(() => _showSettings = !_showSettings),
                icon: Icon(
                  _filter.isActive
                      ? Icons.settings_rounded
                      : Icons.settings_outlined,
                  color: _filter.isActive ? context.tokens.primary : null,
                ),
              ),
          ]),
          // 잠긴 동안에는 눌리는 줄이 하나도 없다. 창을 닫고 '+'를 찾게 하지
          // 않고 여기서 바로 단어를 넣게 한다(12-29).
          if (_locked)
            Row(children: [
              Expanded(
                child: WordGameText(wordGameLockedMessage(widget.words.length),
                    textKey: const ValueKey('word-game-locked'), style: muted),
              ),
              if (widget.onAddWord case final add?)
                TextButton(
                  key: const ValueKey('word-game-add-word'),
                  onPressed: () {
                    Navigator.of(context).pop();
                    add();
                  },
                  child: const Text('단어 추가'),
                ),
            ]),
          const SizedBox(height: AppSpacing.sm),
          // 잠긴 동안에는 톱니바퀴가 없어 펼쳐질 일이 없다.
          if (_showSettings)
            _settings(context)
          else if (!_locked && _filter.isActive)
            _activeConditions(),
          for (final (index, game) in widget.games.indexed) ...[
            if (index > 0) const SizedBox(height: AppSpacing.sm),
            _GameTile(game: game, enabled: !_locked, onTap: () => _pick(game)),
          ],
        ],
      ),
    );
  }
}

class _GameTile extends StatelessWidget {
  const _GameTile({
    required this.game,
    required this.onTap,
    this.enabled = true,
  });

  final WordGame game;
  final VoidCallback onTap;

  /// 꺼 두면 흐리게 보이고 눌리지 않는다(단어가 모자랄 때).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ready = game.isReady && enabled;
    final foreground = ready ? cs.onSurface : cs.onSurfaceVariant;

    return Semantics(
        container: true,
        button: true,
        enabled: enabled,
        child: Material(
          color:
              cs.surfaceContainerHighest.withValues(alpha: ready ? 0.6 : 0.3),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            key: ValueKey('word-game-${game.name}'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(game.icon,
                      color: ready ? context.tokens.primary : foreground),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(game.title,
                            style: context.texts.titleMedium.copyWith(
                                fontWeight: FontWeight.w700,
                                color: foreground)),
                        const SizedBox(height: 2),
                        // 좁은 폰에서 글자를 키우면 '…골라/요.'로 줄이 바뀐다.
                        // 띄어쓰기에서만 바뀌게 한다.
                        WordGameText(game.description,
                            style: context.texts.bodySmall
                                .copyWith(color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  if (ready)
                    Icon(Icons.chevron_right_rounded,
                        color: cs.onSurfaceVariant)
                  else if (!game.isReady)
                    Text('준비 중',
                        key: ValueKey('word-game-soon-${game.name}'),
                        style: context.texts.labelMedium
                            .copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ));
  }
}
