import 'package:parrokit/features/settings/more/presentation/sections/more_assist_buttons.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';
import 'package:parrokit/core/shared/widgets/copyable_area.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart'
    show ClipSegmentRef;
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/review_split.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_example_fill.dart';
import 'package:parrokit/core/content/assist_error_note.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/core/content/filtered_count_label.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/shared/utils/optional_field_label.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/example_count_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_play_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_test_maker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/core/shared/widgets/assist_fill_button.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_web_search_row.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/state/parrot_level_grant.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/review_batch.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_grade.dart';
import 'package:parrokit/core/shared/widgets/word_grade_bar.dart';
import 'package:parrokit/core/state/practice_reward_grant.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/core/shared/widgets/switch_language_chips.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_example_actions.dart';
import 'package:parrokit/core/shared/widgets/reward_celebration.dart';
import 'package:parrokit/core/shared/widgets/sentence_topic_chips.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/widgets/sheet_form_layout.dart';
import 'package:parrokit/core/shared/widgets/tiered_header.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/pick_delete_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/removed_example.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';
import 'collection_header_slot.dart';
import 'sentence_ask_sheet.dart';
import 'word_places_section.dart';

/// 머리줄에 적는 개수. 거르는 중이면 '보이는 수 / 전체 수'로 적는다(5차 452).
/// 셈은 클립 탭과 함께 쓴다(5차 483).
String wordCountLabel({
  required int shown,
  required int all,
  required bool filtered,
}) =>
    filteredCountLabel(shown: shown, all: all, filtered: filtered);

/// 거른 결과가 비었을 때.
const String wordFilterEmptyText = '이 조건에 맞는 단어가 없어요.';
const String wordFilterClearLabel = '전체 보기';

/// 뜻을 비운 채 담은 단어. 목록의 줄과 거르는 칩이 같은 말을 쓴다.
///
/// 이런 단어는 뜻을 쓰는 게임과 시험지에 안 나온다. 전에는 목록에 아무 표시가
/// 없고 모아 볼 길도 없어, 단어가 많으면 어느 것인지 찾을 수 없었다(손님 눈
/// 목록 36 '게2', 12-26).
const String wordNoMeaningLabel = '뜻 없음';

/// 단어 상세의 게임별 푼 횟수 칸의 가로세로 비. 글자를 키운 만큼([textScale])
/// 칸을 높인다 - 높이를 폭에만 맞추면 좁은 폰에서 숫자와 게임 이름이 칸 아래로
/// 넘친다. 작게 볼 때는 줄이지 않는다.
double wordDetailGameCountAspect(double textScale) =>
    1.9 / (textScale > 1 ? textScale : 1);

/// 보관함 > 단어 탭. 문장 탭과 같은 구조로 "내 단어"를 보여준다(5차 6번).
///
/// 예전에는 예시 데이터로 그린 미리보기였다. 이제 [MyWordStore]에 저장한 단어를
/// 언어·칩으로 거르고, "오늘 다시 볼 단어"를 [WordReviewStore]로 계산한다.
/// 둘러보기(다른 사람 단어)는 만들지 않는다(사용자 결정).
class WordCollectionPreview extends StatefulWidget {
  const WordCollectionPreview(
      {super.key, this.headerSlot, this.chip, this.onAdded});

  /// 언어·필터 줄을 보관함 머리줄로 올려 둘 자리(5차 336). 비우면 목록 안에 둔다.
  final CollectionHeaderSlot? headerSlot;

  /// 고른 칩. 보관함의 '무엇을 추가할까요?' 창도 보던 주제를 알게 밖에서 준다.
  final ValueNotifier<String>? chip;

  /// 새 단어가 목록 맨 위에 들었을 때. 보관함이 그 자리까지 올린다.
  final VoidCallback? onAdded;

  @override
  State<WordCollectionPreview> createState() => _WordCollectionPreviewState();
}

class _WordCollectionPreviewState extends State<WordCollectionPreview>
    with NewDayOnResume {
  static const categories = [allSentenceTopics, '문장에서', wordAddedByHandChip];

  /// 고를 수 있는 칩. 뜻을 비운 단어가 있을 때만 [wordNoMeaningLabel]을, 주제를
  /// 붙인 단어가 있을 때만 그 주제를 '전체' 옆에 둔다. 뒤에 두면 화면 밖이라 안
  /// 보인다. 고른 채 다 채우거나 옮겨도 남겨 두어, 왜 비었는지 알고 '전체'로
  /// 돌아가게 한다.
  List<String> get _shownCategories {
    final usedTopics = wordTopicsIn(languageWords);
    // '문장에서'와 '직접 추가'는 두 가지가 다 있을 때만 둔다. 한 가지뿐이면
    // 골라도 '전체'와 같은 목록이고, 단어가 없으면 거를 것도 없다(군더더기
    // 덜기, 12-28). 다른 칩과 같이, 고른 채로 그 단어들이 없어져도 남겨 둔다.
    final fromSentence =
        languageWords.any((w) => w.sourceSentenceId.isNotEmpty);
    final byHand = languageWords.any((w) => w.sourceSentenceId.isEmpty);
    final bySource = [
      for (final item in categories.skip(1))
        if (category == item || (fromSentence && byHand)) item,
    ];
    return [
      categories.first,
      if (category == wordMissedLabel || languageWords.any(_isMissed))
        wordMissedLabel,
      if (category == wordNoMeaningLabel || _hasNoMeaning) wordNoMeaningLabel,
      if (category == reviewRestingLabel || languageWords.any(_isResting))
        reviewRestingLabel,
      for (final topic in pickableSentenceTopics)
        if (category == topic || usedTopics.contains(topic)) topic,
      ...bySource,
    ];
  }

  /// 틀렸고 아직 다시 익히지 못한 단어인지(손님 눈 목록 46 '수3', 12-27).
  bool _isMissed(MyWord word) => reviews[word.id]?.isMissed ?? false;

  /// 복습에서 뺀 단어인지.
  bool _isResting(MyWord word) => reviews[word.id]?.resting ?? false;

  bool get _hasNoMeaning => languageWords.any((w) => w.meaning.trim().isEmpty);

  /// 고른 칩이 주제면 그 주제, 아니면 빈 글.
  String get _topic =>
      pickableSentenceTopics.contains(category) ? category : '';

  /// 고른 주제의 단어. 주제를 안 골랐으면 이 언어의 모든 단어다. 오늘 복습도 이
  /// 가운데서 센다(문장 탭과 같다). 틀린 단어를 보는 중이면 그것만이다.
  List<MyWord> get _topicWords {
    if (category == wordMissedLabel) {
      return languageWords.where(_isMissed).toList();
    }
    final topic = _topic;
    return topic.isEmpty
        ? languageWords
        : languageWords.where((w) => w.topic == topic).toList();
  }

  String language = AppConfig.homeLanguage;
  late final _chip = widget.chip ?? ValueNotifier<String>(allSentenceTopics);
  String get category => _chip.value;
  set category(String value) => _chip.value = value;
  String accountId = 'guest';
  bool loadedOnce = false;

  /// 단어를 한 번이라도 읽어 왔는지. 읽기 전에는 '아직 모은 단어가 없어요'라고
  /// 하지 않는다. 인터넷이 느리면 단어가 500개인 사람도 그 말과 '단어 추가'를
  /// 먼저 봤다(손님 눈 목록 4 '버', 12-24 에뮬레이터 3G).
  bool wordsLoaded = false;
  List<MyWord> words = [];
  Map<String, WordReview> reviews = {};
  final _swipeKeys = <String, GlobalKey<SwipeActionTileState>>{};

  @override
  void initState() {
    super.initState();
    MyWordStore.revision.addListener(reload);
    AppConfig.learningLanguage.addListener(followLanguage);
    _chip.addListener(_onChip);
  }

  void _onChip() => setState(() {});

  @override
  void dispose() {
    MyWordStore.revision.removeListener(reload);
    AppConfig.learningLanguage.removeListener(followLanguage);
    _chip.removeListener(_onChip);
    if (widget.chip == null) _chip.dispose();
    super.dispose();
  }

  /// 고른 학습 언어로 바꾼다. 여기서 골라도, 옆 문장 탭에서 골라도 온다.
  void followLanguage() {
    if (language == AppConfig.homeLanguage) return;
    setState(() => language = AppConfig.homeLanguage);
    // 새 언어에 뜻 없는 단어나 그 주제의 단어가 없으면 빈 목록부터 보이지 않게 푼다.
    if (!categories.contains(category) && visibleWords.isEmpty) {
      category = categories.first;
    }
  }

  Future<void> reload() async {
    final requested = accountId;
    try {
      await for (final list
          in MyWordStore.loadInSteps(requested, empty: !wordsLoaded)) {
        final loaded = await WordReviewStore.loadAll(requested);
        if (!mounted || requested != accountId) return;
        setState(() {
          words = list;
          reviews = loaded;
          wordsLoaded = true;
        });
      }
    } catch (_) {
      // 읽지 못하면 빈 목록으로 둔다.
      if (mounted && requested == accountId) {
        setState(() => wordsLoaded = true);
      }
    }
  }

  List<MyWord> get languageWords =>
      words.where((w) => w.language == language).toList();

  List<MyWord> get visibleWords {
    final list = switch (category) {
      '문장에서' => languageWords.where((w) => w.sourceSentenceId.isNotEmpty),
      wordAddedByHandChip =>
        languageWords.where((w) => w.sourceSentenceId.isEmpty),
      wordNoMeaningLabel =>
        languageWords.where((w) => w.meaning.trim().isEmpty),
      reviewRestingLabel => languageWords.where(_isResting),
      _ => _topicWords,
    };
    // 최근에 넣은 단어가 위로.
    final newest = list.toList().reversed.toList();
    if (category != wordMissedLabel) return newest;
    // 많이 틀린 단어가 위로. 같은 횟수끼리는 최근에 넣은 순을 지킨다.
    final order = {for (final (i, w) in newest.indexed) w.id: i};
    return newest
      ..sort((a, b) {
        final byMissed =
            reviews[b.id]!.missCount.compareTo(reviews[a.id]!.missCount);
        return byMissed != 0 ? byMissed : order[a.id]!.compareTo(order[b.id]!);
      });
  }

  Future<void> addWord() => addWordFlow(context,
      accountId: accountId,
      language: language,
      chip: _chip,
      onListed: widget.onAdded);

  Future<void> startReview(List<MyWord> due) async {
    // 홈의 덱과 같은 자리에서 연다(word_review_entry.dart).
    await openWordReview(context,
        accountId: accountId, due: DueWords(words: due, reviews: reviews));
  }

  Future<void> openDetails(MyWord word) async {
    await showAppSheet<void>(
      context: context,
      builder: (_) => _WordDetailSheet(
        word: word,
        review: reviews[word.id],
        accountId: accountId,
        onDelete: remove,
      ),
    );
  }

  Future<void> remove(MyWord word) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDeleteWord(context, word.word) || !mounted) return;
    await removeWordWithUndo(messenger, accountId, word);
  }

  /// 여러 단어를 골라 한 번에 지운다. 거르는 중이면 거른 것만 보인다.
  Future<void> pickAndDelete(List<MyWord> shown) {
    final owner = accountId;
    return showPickDeleteSheet(
      context,
      noun: '단어',
      lost: '뜻과 유의어, 예문과 복습 기록',
      items: [
        for (final w in shown)
          PickDeleteItem(
              id: w.id, title: w.word, detail: w.meaning, addedAt: w.addedAt),
      ],
      remove: (ids) => MyWordStore.removeMany(owner, ids),
      restore: (ids) => MyWordStore.restoreMany(
          owner, shown.where((w) => ids.contains(w.id)).toList()),
    );
  }

  /// 여러 단어의 주제를 한 번에 바꾼다. 거르는 중이면 거른 것만 보인다.
  Future<void> pickTopics(List<MyWord> shown) {
    final owner = accountId;
    return showPickTopicSheet(
      context,
      noun: '단어',
      none: myOwnWordTopic,
      items: [
        for (final w in shown)
          PickDeleteItem(
            id: w.id,
            title: w.word,
            detail: [
              if (pickableSentenceTopics.contains(w.topic)) w.topic,
              if (w.meaning.trim().isNotEmpty) w.meaning,
            ].join(' · '),
            addedAt: w.addedAt,
          ),
      ],
      before: {for (final w in shown) w.id: w.topic},
      apply: (topics) => MyWordStore.setTopics(owner, topics),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final currentAccountId =
        context.watch<UserProvider?>()?.currentUser?.id ?? 'guest';
    if (!loadedOnce || currentAccountId != accountId) {
      loadedOnce = true;
      accountId = currentAccountId;
      wordsLoaded = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) reload();
      });
    }
    // 기한 판단은 홈의 덱과 같은 한 곳이다(word_review_entry.dart).
    final due = dueFrom(words: _topicWords, reviews: reviews).words;
    final visible = visibleWords;

    // 언어·필터 줄. 보관함 안에서는 머리줄로 올라간다(5차 336).
    final filterRow = SentenceFilterRow(
      language: language,
      category: category,
      categories: _shownCategories,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      onLanguageChanged: (value) {
        AppConfig.homeLanguage = value;
        unawaited(AppConfig.saveToPrefs());
      },
      onCategoryChanged: (value) => category = value,
    );
    final slot = widget.headerSlot;
    if (slot != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        slot.put(heights: const [54], build: (_) => filterRow);
      });
    }

    return Stack(children: [
      RefreshIndicator(
        onRefresh: reload,
        child: CustomScrollView(
          key: const PageStorageKey('word-collection'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (slot == null)
              SliverPersistentHeader(
                floating: true,
                delegate: TieredHeaderDelegate(tiers: [
                  HeaderTier(height: 54, child: filterRow),
                ]),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 140),
              sliver: SliverList(
                  delegate: SliverChildListDelegate([
                // 좁은 폰은 단추 여럿이 제목을 눌러 글씨가 읽기 어려워진다.
                IconButtonTheme(
                    data: IconButtonThemeData(
                        style: MediaQuery.sizeOf(context).width < 400
                            ? IconButton.styleFrom(
                                visualDensity: VisualDensity.compact)
                            : null),
                    child: Row(children: [
                      // 수가 커지면 '단어 추가' 단추를 화면 밖으로 밀었다(손님 눈
                      // 목록 26 고2, 12-25). 제목과 수를 한 덩이로 줄인다.
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Text('내 단어', style: context.texts.titleLarge),
                              const SizedBox(width: 6),
                              // 갈래를 거르면 목록은 줄어드는데 숫자는 전체를 세고
                              // 있었다(5차 452). '직접 추가'로 걸러 두 개만 보이는데
                              // 머리줄은 '내 단어 6'이라 어느 쪽이 맞는지 알 수 없었다.
                              Text(
                                // 읽는 중에는 '0'이라고 적지 않는다.
                                wordsLoaded
                                    ? wordCountLabel(
                                        shown: visible.length,
                                        all: languageWords.length,
                                        filtered: category != categories.first,
                                      )
                                    : '',
                                key: const ValueKey('word-count'),
                                style: context.texts.titleMedium
                                    .copyWith(color: colors.onSurfaceVariant),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      // 모은 단어로 하는 게임을 골라 시작한다(2026-12-10, 사용자 요청).
                      // 읽는 동안에도 자리는 잡아 둔다. 다 읽고 나서 나타나면 '+'가
                      // 왼쪽으로 밀려, 그 자리를 누르던 사람이 메뉴 대신 단어 추가
                      // 창을 열었다(12-29 아이폰).
                      if (!wordsLoaded || languageWords.isNotEmpty)
                        IconButton(
                          key: const ValueKey('word-game-picker'),
                          tooltip: '단어 게임',
                          onPressed: languageWords.isEmpty
                              ? null
                              : () => openWordGames(context,
                                  accountId: accountId,
                                  words: languageWords,
                                  reviews: reviews,
                                  language: language,
                                  topic: _topic,
                                  missedOnly: category == wordMissedLabel,
                                  onAddWord: addWord),
                          icon: const Icon(Icons.sports_esports_outlined),
                        ),
                      IconButton(
                        key: const ValueKey('add-word'),
                        tooltip: '단어 추가',
                        onPressed: addWord,
                        icon: const Icon(Icons.add_rounded),
                      ),
                      // 문장 탭의 '문장 관리'와 같은 자리, 같은 모양.
                      if (!wordsLoaded || languageWords.isNotEmpty)
                        PopupMenuButton<VoidCallback>(
                          key: const ValueKey('word-manage'),
                          enabled: languageWords.isNotEmpty,
                          tooltip: '단어 관리',
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: (open) => open(),
                          itemBuilder: (_) => [
                            // 모은 단어로 A4 시험지를 만든다(2026-12-09, 사용자
                            // 요청). 머리줄에 받침판 그림만 있어 무엇인지 알 수
                            // 없었다. 여기서는 이름이 보인다(12-29).
                            PopupMenuItem(
                                key: const ValueKey('word-test-maker'),
                                value: () => openWordTestMaker(context,
                                    words: words,
                                    reviews: reviews,
                                    language: language,
                                    topic: _topic,
                                    missedOnly: category == wordMissedLabel),
                                child: const ListTile(
                                    leading: Icon(Icons.assignment_outlined),
                                    title: Text('시험지 만들기'))),
                            // 거른 것에 단어가 하나뿐이면 '여러 개'를 고를 일이
                            // 없다. 하나는 밀거나 열어서 고친다.
                            if (visible.length > 1) ...[
                              PopupMenuItem(
                                  key: const ValueKey('word-pick-topic'),
                                  value: () => pickTopics(visible),
                                  child: const ListTile(
                                      leading: Icon(Icons.sell_outlined),
                                      title: Text(pickTopicLabel))),
                              PopupMenuItem(
                                  key: const ValueKey('word-pick-delete'),
                                  value: () => pickAndDelete(visible),
                                  child: const ListTile(
                                      leading:
                                          Icon(Icons.delete_outline_rounded),
                                      title: Text(pickDeleteLabel))),
                            ],
                          ],
                        ),
                    ])),
                const SizedBox(height: 4),
                if (!wordsLoaded)
                  const Padding(
                    key: ValueKey('words-loading'),
                    padding: EdgeInsets.only(top: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (languageWords.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: AppEmptyState(
                      icon: Icons.spellcheck_rounded,
                      title: '아직 모은 단어가 없어요',
                      description: '문장 상세에서 단어를 골라 저장하거나 직접 추가해요',
                      actionLabel: '단어 추가',
                      onAction: addWord,
                      compact: true,
                    ),
                  )
                else if (visible.isEmpty)
                  // 거르다 비면 거르기를 풀 길을 같이 준다(5차 452).
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Text(wordFilterEmptyText,
                            textAlign: TextAlign.center,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        TextButton(
                          key: const ValueKey('word-filter-clear'),
                          onPressed: () => category = categories.first,
                          child: const Text(wordFilterClearLabel),
                        ),
                      ],
                    ),
                  )
                else
                  for (final word in visible)
                    _WordTile(
                      key: ValueKey('word-${word.id}'),
                      word: word,
                      review: reviews[word.id],
                      showMissed: category == wordMissedLabel,
                      swipeKey: _swipeKeys.putIfAbsent(
                          word.id, GlobalKey<SwipeActionTileState>.new),
                      onOpen: () => openDetails(word),
                      onDelete: () => remove(word),
                    ),
              ])),
            ),
          ],
        ),
      ),
      // 오늘 다시 볼 단어 덱(사용자 요청). **단어 창에만** 뜬다 - 홈에서는
      // 문장 기록 숫자를 덮었다. 위의 줄은 목록 맨 위라 내려가면 사라지는데,
      // 덱은 따라다녀서 아래까지 본 뒤에도 바로 시작할 수 있다.
      //
      // 0개면 아무것도 그리지 않는다(위의 줄도 그때는 없다).
      ReviewDeckSlot(
        child: WordReviewDeck(
          count: due.length,
          onTap: () => startReview(due),
        ),
      ),
    ]);
  }
}

/// 단어 추가 창에서 담은 단어만 보는 칩.
const String wordAddedByHandChip = '직접 추가';

/// 단어 추가 창을 열고, 닫히면 어떻게 됐는지 알린다. 보고 있는 언어는
/// [language]다. 창에서 다른 언어를 골라 담았으면 어느 언어인지 말한다.
///
/// [chip]은 단어 탭에서 보던 칩이다. 주제면 새 단어에 미리 골라 두고, 다른 주제로
/// 담았으면 전체로 돌린다. 그대로 두면 방금 담은 단어가 목록에 없다.
///
/// 보고 있는 언어에 새로 담았으면 말없이 [onListed]를 부른다. 목록 맨 위에 바로
/// 보이는 것을 '단어를 저장했어요'라고 또 말하지 않는다(군더더기 덜기, 12-29).
///
/// 저장했으면 어떻게 됐는지를, 그냥 닫았으면 null을 돌려준다.
Future<WordAddResult?> addWordFlow(BuildContext context,
    {required String accountId,
    required String language,
    ValueNotifier<String>? chip,
    VoidCallback? onListed}) async {
  var saved = language;
  var topic = topicForNewWord(chip?.value ?? '');
  final result = await showAppSheet<WordAddResult>(
    context: context,
    builder: (_) => AddWordSheet(
      accountId: accountId,
      language: language,
      topic: topic,
      onLanguageChanged: (picked) => saved = picked,
      onTopicChanged: (picked) => topic = picked,
    ),
  );
  if (!context.mounted || result == null) return result;
  final isNew =
      result == WordAddResult.added || result == WordAddResult.savedOnDevice;
  // 새 단어는 '문장에서'나 '틀린 단어' 같은 칩에도 안 보인다. '직접 추가'에는 보인다.
  if (chip != null &&
      saved == language &&
      chip.value != wordAddedByHandChip &&
      (isNew || pickableSentenceTopics.contains(chip.value))) {
    chip.value = chipShowing(chip.value, topic);
  }
  if (isNew && saved == language) onListed?.call();
  if (result == WordAddResult.added) {
    if (saved == language) return result;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$saved 단어에 저장했어요.')));
    return result;
  }
  showWordAddResult(context, result);
  return result;
}

/// 저장 결과를 알릴 한 줄. 시트 안에 적을 때도 같은 말을 쓴다(5차 390).
String wordAddResultText(WordAddResult result) => switch (result) {
      WordAddResult.added => '단어를 저장했어요.',
      WordAddResult.duplicate => '이미 저장한 단어예요.',
      WordAddResult.updated => '저장해 둔 단어를 고쳤어요.',
      WordAddResult.savedOnDevice => '서버에 저장하지 못해 이 기기에 저장했어요.',
    };

/// 저장 결과를 한 줄로 알린다. 시트가 떠 있지 않을 때만 쓴다.
void showWordAddResult(BuildContext context, WordAddResult result) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(wordAddResultText(result))));
}

/// 내 단어 한 줄. 테두리 없는 줄 + 밀어서 삭제(문장 탭과 같은 모양).
class _WordTile extends StatelessWidget {
  const _WordTile({
    super.key,
    required this.word,
    required this.review,
    this.showMissed = false,
    required this.swipeKey,
    required this.onOpen,
    required this.onDelete,
  });

  final MyWord word;
  final WordReview? review;

  /// 다시 볼 날 대신 몇 번 틀렸는지 적을지. 틀린 단어를 모아 볼 때다.
  final bool showMissed;
  final GlobalKey<SwipeActionTileState> swipeKey;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final body = Material(
      color: colors.surface,
      child: InkWell(
        onTap: () {
          if (swipeKey.currentState?.isOpen ?? false) {
            swipeKey.currentState?.close();
            return;
          }
          onOpen();
        },
        child: Semantics(
            button: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 단어 칸에 긴 구를 넣으면 줄이 끝없이 늘었다(12-28).
                        Text(word.word,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.titleMedium
                                .copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(
                            word.meaning.trim().isEmpty
                                ? wordNoMeaningLabel
                                : word.meaning,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ]),
                ),
                // 등급(사용자 요청 2026-12-03: "단어도 문장처럼 등급"). 문장 목록의
                // 'Lv.2 익숙한'과 같은 모양이다. 전에는 '복습 N단계' 글과 점 다섯
                // 개였다 - 같은 것(연달아 맞힌 횟수)을 이제 등급으로 적는다.
                // 언제 다시 나오는지 함께 적는다(5차, 사용자 요청).
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    WordGradeLabel(
                        key: ValueKey('word-grade-${word.id}'),
                        grade: wordGradeOf(review)),
                    Text(
                      // 짧게 D-N으로 적는다(2026-12-09, 사용자 요청).
                      showMissed
                          ? '${review?.missCount ?? 0}번 틀림'
                          : WordReviewStore.dDayLabel(
                              review?.dueAt, DateTime.now(),
                              resting: review?.resting ?? false),
                      key: ValueKey('word-due-${word.id}'),
                      style: context.texts.labelSmall.copyWith(
                          color:
                              colors.onSurfaceVariant.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded,
                    color: colors.onSurfaceVariant),
              ]),
            )),
      ),
    );
    return SwipeActionTile(
      key: swipeKey,
      actionWidth: swipeActionSlotWidth,
      actions: [
        Expanded(
          child: Material(
            color: colors.error,
            child: InkWell(
              onTap: () {
                swipeKey.currentState?.close();
                onDelete();
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delete_outline_rounded,
                      color: colors.onError, size: 20),
                  const SizedBox(height: 2),
                  Text('지우기',
                      style: context.texts.labelSmall
                          .copyWith(color: colors.onError)),
                ],
              ),
            ),
          ),
        ),
      ],
      child: body,
    );
  }
}

/// 단어를 지우기 전에 한 번 묻는다(5차 401).
///
/// 문장은 두 곳에서 모두 물으면서 단어는 밀어서 지우기도, 상세의 '단어
/// 지우기'도 누르는 순간 사라졌다. 뜻·유의어·예문과 복습 진도까지 함께
/// 없어진다. 지운 직후에는 [removeWordWithUndo]의 '되돌리기'로 돌아온다.
Future<bool> confirmDeleteWord(BuildContext context, String word) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('delete-word-confirm'),
      title: Text("'$word' 단어를 지울까요?"),
      content: const Text('뜻과 유의어, 예문과 복습 기록도 함께 사라져요.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소')),
        FilledButton(
          key: const ValueKey('delete-word-ok'),
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('지우기'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// 단어를 지우고, 지웠다는 말에 '되돌리기'를 붙인다(12-26). 복습하던 단계까지
/// 그대로 돌아온다. 서버가 거절하면 지웠다고 하지 않는다 - 전에는 못 지우고도
/// '지웠어요'라고 했다.
Future<void> removeWordWithUndo(
  ScaffoldMessengerState messenger,
  String accountId,
  MyWord word,
) async {
  if (!await MyWordStore.remove(accountId, word.id)) {
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('지우지 못했어요. 다시 시도해 주세요.')));
    return;
  }
  showUndoToast(
    messenger,
    "'${word.word}' 단어를 지웠어요.",
    onUndo: () => MyWordStore.restore(accountId, word),
  );
}

/// 단어 상세 창을 띄운다. 보관함 검색처럼 단어 탭 밖에서 열 때 쓴다(5차).
/// 지우면 [MyWordStore.revision]이 올라가 단어 탭도 다시 읽는다.
Future<void> showWordDetails(
  BuildContext context, {
  required MyWord word,
  required String accountId,
  SentenceAssist? assist,
  int? placesShown,
  ClipSegmentRef? placesLine,
}) async {
  final reviews = await WordReviewStore.loadAll(accountId);
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  await showAppSheet<void>(
    context: context,
    builder: (_) => _WordDetailSheet(
      word: word,
      review: reviews[word.id],
      accountId: accountId,
      assist: assist,
      placesShown: placesShown,
      placesLine: placesLine,
      onDelete: (word) async {
        if (!context.mounted) return;
        if (!await confirmDeleteWord(context, word.word)) return;
        await removeWordWithUndo(messenger, accountId, word);
      },
    ),
  );
}

/// 복습을 끝내지 않고 창을 닫았을 때 알려 줄 말(5차 515, 사용자 요청).
///
/// 고른 답은 그때그때 저장되는데 창을 내리면 아무 말이 없어서, 한 것이
/// 날아간 줄 알기 쉬웠다. 한 문제도 안 풀었으면 알릴 것이 없으니 비운다.
String? wordReviewPartialMessage(int solved) =>
    solved <= 0 ? null : '$solved문제 풀었어요';

/// 복습 단계를 적는 말. 목록 줄과 상세가 같이 쓴다(5차 482).
@visibleForTesting
String wordReviewStepLabel(int step) => step == 0 ? '복습 전' : '복습 $step단계';

/// 단어 상세의 다음 복습 안내. 기한은 그날 0시로 저장되므로(dueDayAfter) 달력
/// 날짜로 센다(5차). 예전엔 지금 시각과의 차이(inDays)로 세어 밤 11시에 '내일 0시'
/// 기한이 '오늘 복습할 단어'로, 이틀 뒤가 '1일 뒤'로 나왔다.
///
/// 기한만 말한다(5차 482). 전에는 기한이 없으면 '아직 복습 전'이라 단계
/// 이야기를 했고, 그래서 상세는 단계를 따로 적지 않았다. 그 바람에 한 번도
/// 복습 안 한 단어인데 기한만 있으면('오늘 복습할 단어') 목록이 말하는
/// '복습 전'이 상세에서 사라졌다. 기한이 없는 것도 목록처럼 오늘로 본다.
@visibleForTesting
String wordDueLabel(DateTime? due, DateTime now) {
  if (due == null) return '오늘 복습할 단어';
  final days = DateTime(due.year, due.month, due.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
  if (days <= 0) return '오늘 복습할 단어';
  if (days == 1) return '내일 복습';
  return '$days일 뒤 복습';
}

/// 뜻을 적는 작은 창. 입력칸 컨트롤러를 이 창이 가지고 있다가 닫힐 때
/// 버린다. 부르는 쪽에서 showDialog가 끝나자마자 버렸더니, 닫히는 동안
/// 그려지는 중에 "used after being disposed"가 났다(5차).
/// 한 줄짜리 값을 고치는 창. 뜻과 발음이 함께 쓴다(5차 468).

/// 유의어를 하나씩 넣는 칸(5차, 사용자 요청).
///
/// 전에는 한 줄에 쉼표로 적게 했는데, 쉼표를 찍어야 하는 줄 모르면 한 덩어리로
/// 저장됐다. '추가'를 누르면 칩으로 쌓이고, 칩의 ×로 하나씩 뺀다.
class SynonymEditor extends StatefulWidget {
  const SynonymEditor({
    super.key,
    required this.synonyms,
    required this.onChanged,
  });

  final List<String> synonyms;
  final ValueChanged<List<String>> onChanged;

  @override
  State<SynonymEditor> createState() => _SynonymEditorState();
}

class _SynonymEditorState extends State<SynonymEditor> {
  final _input = TextEditingController();
  String? _hint;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _add() {
    // 붙여넣기로 'big, large'가 들어올 수 있어 쉼표도 그대로 받아 준다.
    final typed = parseSynonymInput(_input.text);
    if (typed.isEmpty) {
      setState(() => _hint = '넣을 유의어를 적어 주세요.');
      return;
    }
    final next = [...widget.synonyms];
    var skippedSame = false;
    for (final one in typed) {
      if (next.length >= synonymsMaxCount) {
        setState(() => _hint = '유의어는 $synonymsMaxCount개까지 넣을 수 있어요.');
        break;
      }
      if (next.contains(one)) {
        skippedSame = true;
        continue;
      }
      next.add(one);
    }
    if (next.length == widget.synonyms.length) {
      setState(() => _hint = skippedSame ? '이미 넣은 유의어예요.' : _hint);
      return;
    }
    _input.clear();
    setState(() => _hint = skippedSame ? '이미 넣은 것은 빼고 넣었어요.' : null);
    widget.onChanged(next);
  }

  void _remove(String one) {
    widget.onChanged([...widget.synonyms]..remove(one));
    setState(() => _hint = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final full = widget.synonyms.length >= synonymsMaxCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('word-synonyms'),
                controller: _input,
                maxLength: synonymMaxLength,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: filledInputDecoration(
                  context,
                  label: '하나씩 적고 추가',
                  hint: 'big',
                  showCounter: true,
                ).copyWith(
                  // 글자 수가 아니라 넣은 개수라 뜻이 있다. 그대로 둔다.
                  counterText: '${widget.synonyms.length}/$synonymsMaxCount',
                ),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FilledButton.tonal(
                key: const ValueKey('add-synonym'),
                // 꽉 찼어도 눌리게 두고 까닭을 적는다(5차).
                onPressed: _add,
                child: Text(full ? '추가' : '추가'),
              ),
            ),
          ],
        ),
        if (widget.synonyms.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: -4,
            children: [
              for (final one in widget.synonyms)
                InputChip(
                  key: ValueKey('synonym-chip-$one'),
                  label: Text(one),
                  onDeleted: () => _remove(one),
                  deleteButtonTooltipMessage: '$one 빼기',
                ),
            ],
          ),
        if (_hint case final hint?)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              hint,
              key: const ValueKey('synonym-hint'),
              style: context.texts.bodySmall
                  .copyWith(color: colors.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// 유의어를 적는 창. 뜻 고치기 창과 같은 모양으로 둔다(5차).

class _WordDetailSheet extends StatefulWidget {
  const _WordDetailSheet({
    required this.word,
    required this.review,
    required this.accountId,
    required this.onDelete,
    this.assist,
    this.placesShown,
    this.placesLine,
  });

  final MyWord word;
  final WordReview? review;
  final String accountId;

  /// 클립을 보고 돌아와 다시 띄울 때, '나온 문장·클립'에 펴 둔 줄 수. 있으면
  /// 그 구역이 보이게 내려서 연다.
  final int? placesShown;

  /// 방금 보고 온 클립의 줄. 다시 띄울 때 그 줄이 보이게 내린다.
  final ClipSegmentRef? placesLine;

  /// 이 창에서 고친 것까지 담은 단어를 넘긴다. 열 때의 것을 쓰면 되돌렸을 때
  /// 고친 뜻이 사라진다.
  final ValueChanged<MyWord> onDelete;

  /// 테스트에서 가짜를 넣는 자리. 비우면 서버를 부른다.
  final SentenceAssist? assist;

  @override
  State<_WordDetailSheet> createState() => _WordDetailSheetState();
}

class _WordDetailSheetState extends State<_WordDetailSheet>
    with NoticeState<_WordDetailSheet> {
  /// '나온 문장·클립'의 클립을 보고 뒤로 누르면 이 창을 다시 띄우는 일.
  ///
  /// 클립은 이 창을 닫고 연다(플레이어가 창 밑에 깔린다). 전에는 뒤로 누르면
  /// 보관함이 나와, 다음 줄을 보려면 단어를 다시 열고 줄을 다시 찾아야
  /// 했다(12-28). 창이 닫힌 뒤에 불리므로 맨 위 내비게이터의 자리를 미리
  /// 잡아 둔다.
  void Function(int shown, ClipSegmentRef line) _reopenAfterClip() {
    final host = Navigator.of(context, rootNavigator: true).overlay?.context;
    final sheet = widget;
    final word = _current;
    return (shown, line) {
      if (host == null || !host.mounted) return;
      showWordDetails(
        host,
        word: word,
        accountId: sheet.accountId,
        assist: sheet.assist,
        placesShown: shown,
        placesLine: line,
      );
    };
  }

  /// 고친 낱말을 바로 보여 주려고 여기에 둔다(6차 반복 70). 목록은
  /// MyWordStore.revision을 듣고 다시 읽지만, 열려 있는 이 창은 아니다.
  late String wordText = widget.word.word;

  /// 읽어 주기가 쓰는 언어(6차 반복 71). 언어를 고치면 목소리도 따라
  /// 바뀌어야 한다 - 영어 목소리로 일본어를 읽으면 엉뚱하게 들린다.
  late String languageOf = widget.word.language;
  late String meaning = widget.word.meaning;
  late String pronunciation = widget.word.pronunciation;
  late String topic = widget.word.topic;

  /// 복습에서 뺐는지. 이 창에서 바꾸면 바로 따라간다.
  late bool resting = widget.review?.resting ?? false;

  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  late List<String> synonyms = widget.word.synonyms;
  late List<WordExample> examples = widget.word.examples;

  /// 유의어를 적거나 고친다. 추가할 때만 적을 수 있으면 나중에 알게 된
  /// 유의어를 넣을 길이 없다(5차).

  /// 예문을 새로 적는다(5차 338, 사용자 요청).

  /// 뜻과 예문을 한 번에 받아 넣는다(5차 467, 사용자 요청).
  ///
  /// 직접 더한 낱말에는 예문이 없어서 쓰임을 볼 길이 없었다. 서버에
  /// 지금 들고 있는 예문을 함께 보내, 그것과 겹치지 않는 것만 받는다.

  /// 몇 개를 받을지 고른다. 남은 자리보다 많이 고를 수 없다.
  ///
  /// 전에는 AlertDialog에 단추를 세로로 쌓았는데, 여섯 개가 한 줄씩
  /// 서서 창이 길쭉하고 어디를 눌러야 할지 잘 안 보였다(5차 468).
  /// 아래에서 올라오는 고르기 시트로 둔다.

  /// 예문 하나를 고친다(5차 338, 사용자 요청).

  /// 예문 하나를 뺀다. 되돌릴 수 없으니 한 번 묻는다(5차 328).

  /// 뜻을 적거나 고친다. 전에는 뜻이 비어 있으면 지우고 다시 넣는 수밖에
  /// 없었다(문장에서 단어만 고르면 뜻이 비어 있다, 5차).

  /// 이 창에서 고친 것까지 담은 단어.
  MyWord get _current => widget.word.copyWith(
        language: languageOf,
        word: wordText,
        meaning: meaning,
        pronunciation: pronunciation,
        synonyms: synonyms,
        examples: examples,
        topic: topic,
      );

  /// 뜻·발음·유의어·예문을 한 창에서 고친다(5차 469, 사용자 요청).
  ///
  /// 전에는 항목마다 작은 창이 따로 떴다. 한 낱말을 손보려면 창을 네 번
  /// 열었다 닫아야 했다.
  Future<void> _editWord() async {
    final next = await showWordEditSheet(
      context,
      word: _current,
      accountId: widget.accountId,
      assist: widget.assist,
    );
    if (!mounted || next == null) return;
    final moved = next.language != languageOf;
    final newTopic =
        next.topic != topic && pickableSentenceTopics.contains(next.topic);
    setState(() {
      wordText = next.word;
      languageOf = next.language;
      meaning = next.meaning;
      pronunciation = next.pronunciation;
      synonyms = next.synonyms;
      examples = next.examples;
      topic = next.topic;
    });
    // 옮긴 낱말은 보고 있던 탭에서 사라진다. 아무 말이 없으면 지워진 줄
    // 안다(6차 반복 71).
    if (moved) {
      showNotice('$languageOf로 옮겼어요.');
    } else if (newTopic) {
      showNotice("'$topic' 주제로 옮겼어요.");
    }
  }

  /// 발음을 적거나 고친다(5차 468, 사용자 요청).

  @override
  Widget build(BuildContext context) {
    final word = widget.word;
    final review = widget.review;
    final colors = Theme.of(context).colorScheme;
    final muted =
        context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant);
    final sheetNotice = notice;
    return SafeArea(
      child: Stack(
        children: [
          // 발음 줄이 늘고 예문도 10개까지 들어가면서 시트가 넘쳤다.
          // 길어지면 안에서 밀어 볼 수 있게 한다(5차 468).
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SpeakableTitle(
                  title: CopyableArea(
                      child:
                          Text(wordText, style: context.texts.headlineSmall)),
                  // 단어에는 소리가 아예 없었다. 문장 상세와 같은 단추를 둔다
                  // (5차 320).
                  controls: SpeakControls(
                    text: wordText,
                    language: languageOf,
                    speakKey: const ValueKey('speak-word'),
                    repeatKey: const ValueKey('repeat-word'),
                    // 소리를 못 낼 때 알림은 시트 안에 띄운다(2026-12-14).
                    onNotice: showNotice,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: CopyableArea(
                          child: Text(
                              meaning.isEmpty ? '뜻을 아직 적지 않았어요' : meaning,
                              key: const ValueKey('word-detail-meaning'),
                              style: context.texts.bodyLarge.copyWith(
                                  color: meaning.isEmpty
                                      ? colors.onSurfaceVariant
                                      : null))),
                    ),
                    // 뜻·발음·유의어·예문을 한 창에서 고친다(5차 469).
                    TextButton(
                      key: const ValueKey('edit-word'),
                      onPressed: _editWord,
                      child: const Text('고치기'),
                    ),
                    // 문장에만 있고 단어에는 없었다(손님 눈 목록 43 '퍼3', 12-27).
                    IconButton(
                      key: const ValueKey('share-word'),
                      tooltip: '단어 공유',
                      onPressed: () => shareStudyText(
                        context,
                        title: 'Parrokit 단어',
                        subject: wordText,
                        text: wordShareText(_current),
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                    ),
                  ],
                ),
                // 발음 줄. 뜻과 같은 꼴로 둔다(5차 468, 사용자 요청). 적은 것이
                // 없으면 그리지 않는다 - 전에는 뜻·발음·유의어가 다 비면 '아직
                // 적지 않았어요'가 세 줄 겹쳤다(12-28). 뜻 줄 하나가 '고치기'
                // 옆에서 그 말을 한다.
                if (pronunciation.isNotEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: CopyableArea(
                            child: Text(pronunciation,
                                key:
                                    const ValueKey('word-detail-pronunciation'),
                                style: context.texts.bodyMedium
                                    .copyWith(color: colors.onSurfaceVariant))),
                      ),
                    ],
                  ),
                // 도우미도 커뮤니티도 로그인해야 쓸 수 있다.
                if (widget.accountId != guestAccountId)
                  TextButton.icon(
                    key: const ValueKey('ask-word'),
                    onPressed: () => openWordAsk(context,
                        word: _current, accountId: widget.accountId),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(right: 12)),
                    icon: const Icon(Icons.help_outline_rounded, size: 18),
                    label: const Text(sentenceAskLabel),
                  ),
                // 유의어는 칩으로 한 줄에 모아 보여 준다(5차, 사용자 요청).
                // 없으면 머리째 그리지 않는다. 전에는 여기서 바로 적을 수 있어
                // 줄을 늘 뒀는데, 이 화면은 보기만 하게 됐다(5차 472). 적는
                // 것은 '고치기' 창에서 한다.
                if (synonyms.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: Text('유의어', style: muted)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    key: const ValueKey('word-detail-synonyms'),
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final one in synonyms)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                          // bodySmall 기본색은 onSurface 56%라 칩 바탕 위에서
                          // 읽기 어려웠다(기기에서 확인, 5차 566). 유의어는
                          // 설명이 아니라 내용이므로 본문색으로 적는다.
                          child: Text(one,
                              style: context.texts.bodySmall
                                  .copyWith(color: colors.onSurface)),
                        ),
                    ],
                  ),
                ],
                // 예문은 여러 개일 수 있다(5차).
                for (final (index, example) in examples.indexed) ...[
                  SizedBox(height: index == 0 ? 16 : 8),
                  Container(
                    key: ValueKey('word-detail-example-$index'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color:
                          colors.surfaceContainerHighest.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 예문을 누르면 고치기 창이 열린다. 거기서 뜻·발음·
                        // 유의어까지 한 번에 손본다(5차 469).
                        // 길게 누르면 내 문장에 담거나 복사한다(사용자 요청
                        // 12-28). 전에는 길게 누르면 글자를 골라 복사했다.
                        Expanded(
                          child: Semantics(
                              button: true,
                              onLongPressHint: wordExampleAddLabel,
                              child: InkWell(
                                key: ValueKey('edit-word-example-$index'),
                                onTap: _editWord,
                                onLongPress: () => showWordExampleActions(
                                    context,
                                    accountId: widget.accountId,
                                    language: _current.language,
                                    text: example.text,
                                    translation: example.translation,
                                    topic: _current.topic,
                                    author: context
                                            .read<UserProvider?>()
                                            ?.currentUser
                                            ?.displayName ??
                                        ''),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(example.text,
                                          style: context.texts.bodyMedium
                                              .copyWith(
                                                  fontWeight: FontWeight.w700)),
                                      if (example.translation.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(example.translation, style: muted),
                                      ],
                                    ]),
                              )),
                        ),
                        // 더할 수는 있는데 뺄 길이 없었다(5차 328).
                      ],
                    ),
                  ),
                ],
                // 이 단어가 나온 내 문장과 클립. 누르면 그리로 간다(12-27).
                WordPlacesSection(
                  word: _current,
                  accountId: widget.accountId,
                  initialShown: widget.placesShown,
                  revealLine: widget.placesLine,
                  onBackFromClip: _reopenAfterClip(),
                ),
                // 이 화면은 보기만 한다(5차 472, 사용자 결정). 고치거나
                // 자동으로 채우는 것은 '고치기' 창에서 한다.
                const SizedBox(height: 12),
                // 등급(사용자 요청 2026-12-03). 목록 줄과 같은 단계를 뱃지와
                // 막대로 적는다. 전에는 아래 한 줄에 '복습 N단계'라고 적었다.
                WordGradeBar(
                    key: const ValueKey('word-detail-grade'),
                    grade: wordGradeOf(review)),
                const SizedBox(height: 10),
                Text(
                    [
                      if (pickableSentenceTopics.contains(topic)) topic,
                      if (word.sourceSentenceId.isNotEmpty) '문장에서 저장',
                      if (resting)
                        reviewRestingLabel
                      else
                        wordDueLabel(review?.dueAt, DateTime.now()),
                    ].join(' · '),
                    key: const ValueKey('word-detail-meta'),
                    style: muted),
                // 복습에서 고른 답을 센다(2026-12-09, 사용자 요청). 이 칸이
                // 생기기 전에 고른 것은 남아 있지 않아 0부터 센다.
                const SizedBox(height: 12),
                Row(
                  key: const ValueKey('word-detail-rating-counts'),
                  children: [
                    for (final (index, (rating, count)) in [
                      (ReviewRating.again, review?.againCount ?? 0),
                      (ReviewRating.known, review?.knownCount ?? 0),
                      (ReviewRating.easy, review?.easyCount ?? 0),
                    ].indexed) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          key: ValueKey('word-detail-count-${rating.name}'),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: context.tokens.surfaceContainer,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Column(
                            children: [
                              Text('$count',
                                  style: context.texts.titleMedium
                                      .copyWith(fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(reviewRatingLabel(rating), style: muted),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                // 단어 게임에서 이 단어를 푼 횟수, 게임별로(2026-12-10, 사용자
                // 요청). 이 칸이 생기기 전에 푼 것은 남아 있지 않아 0부터 센다.
                const SizedBox(height: 14),
                Text(
                    [
                      '게임에서 푼 횟수',
                      if (review case final played?
                          when played.gameMissCount > 0)
                        '틀린 횟수 ${played.gameMissCount}',
                    ].join(' · '),
                    style: muted),
                const SizedBox(height: 6),
                GridView.count(
                  key: const ValueKey('word-detail-game-counts'),
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  // 글자를 키우면 칸도 그만큼 높인다. 높이를 폭에만 맞추면 좁은
                  // 폰에서 숫자와 게임 이름이 칸 아래로 넘친다(2026-12-11).
                  childAspectRatio: wordDetailGameCountAspect(
                      MediaQuery.textScalerOf(context).scale(1)),
                  children: [
                    for (final game in WordGame.values)
                      Container(
                        key: ValueKey('word-detail-game-${game.name}'),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: context.tokens.surfaceContainer,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('${review?.gamePlayCount(game.name) ?? 0}',
                                style: context.texts.titleMedium
                                    .copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(game.title, style: muted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ReviewSwitch(
                  book: WordReviewStore.book,
                  accountId: widget.accountId,
                  itemId: widget.word.id,
                  onChanged: (out) {
                    if (mounted) setState(() => resting = out);
                  },
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const ValueKey('delete-word'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onDelete(_current);
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('단어 지우기'),
                  ),
                ),
              ],
            ),
          ),
          // 시트 안에 띄운다. 아래가 아니라 위에 둬야 '단어 지우기' 같은
          // 맨 밑 단추를 가리지 않는다(5차 392).
          if (sheetNotice != null)
            Positioned(
              left: 16,
              right: 16,
              top: 8,
              child: GestureDetector(
                onTap: () {
                  hideNotice();
                },
                child: Material(
                  color: colors.inverseSurface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          sheetNotice,
                          key: const ValueKey('word-detail-notice'),
                          style: context.texts.bodyMedium
                              .copyWith(color: colors.onInverseSurface),
                        ),
                      ),
                      VoiceDownloadButton(
                          notice: sheetNotice, color: colors.inversePrimary),
                    ]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 단어 직접 추가. 단어만 넣어도 저장된다(뜻·예문은 선택).
/// '웹에서 찾기'를 단어 없이 눌렀을 때.
const String wordSearchNeedsWordHint = '먼저 찾을 단어를 적어 주세요.';

/// 뜻을 이미 적어 둔 채로 '뜻 채우기'를 눌렀을 때(5차 368).
///
/// 전에는 서버에 묻고(하루 횟수를 써 놓고) 이미 적은 뜻은 덮지 않아서
/// 아무 일도 일어나지 않은 것처럼 보였다.
const String wordMeaningAlreadyHint = '이미 뜻과 발음을 적어 두셨어요. 지우고 누르면 채워 드려요.';

/// '단어 추가' 시트의 저장 버튼이 꺼져 있는 까닭.
const String addWordNeedsWordHint = '단어를 적어야 저장할 수 있어요.';

/// 이미 있는 단어를 불러온 뒤 단어 칸 아래에 적는 말(2026-12-08).
const String wordLoadedNote = '저장해 둔 단어를 불러왔어요. 저장하면 이 단어가 바뀌어요.';

/// 단어 칸을 떠날 때 같은 단어가 이미 있으면 불러올지 묻는다(2026-12-08,
/// 사용자 요청). 불러오면 true.
///
/// 전에는 다 적고 저장을 눌러야 '이미 저장한 단어예요'가 떴다. 뜻·예문을
/// 공들여 적은 뒤에야 알게 됐다.
Future<bool> askLoadExistingWord(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('load-existing-word'),
      title: const Text('이미 있는 단어예요'),
      content: const Text('불러오시겠어요?\n저장해 둔 뜻·발음·예문을 여기에 채워요.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('아니요')),
        FilledButton(
          key: const ValueKey('load-existing-word-ok'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('불러오기'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// 불러오지 않고 저장을 누르면 정말 새로 저장할지 묻는다(2026-12-08, 사용자
/// 요청). 새로 저장하면 true - 같은 단어가 하나 더 생긴다.
Future<bool> confirmSaveDuplicateWord(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('save-duplicate-word'),
      title: const Text('이미 있는 단어예요'),
      content: const Text('정말 새로 저장하겠어요?\n같은 단어가 하나 더 생겨요.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소')),
        FilledButton(
          key: const ValueKey('save-duplicate-word-ok'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('새로 저장'),
        ),
      ],
    ),
  );
  return ok == true;
}

class AddWordSheet extends StatefulWidget {
  const AddWordSheet({
    super.key,
    required this.accountId,
    required this.language,
    this.initialWord = '',
    this.example = '',
    this.exampleTranslation = '',
    this.sourceSentenceId = '',
    this.topic = myOwnWordTopic,
    this.assist,
    this.onLanguageChanged,
    this.onTopicChanged,
  });

  final String accountId;

  /// 처음에 골라 둘 언어. 문장에서 연 창이 아니면 창 안에서 바꿀 수 있다.
  final String language;
  final ValueChanged<String>? onLanguageChanged;

  /// 미리 골라 둘 주제.
  final String topic;
  final ValueChanged<String>? onTopicChanged;
  final String initialWord;

  /// 뜻 채우기. 문장 추가의 '뜻·발음 채우기'와 같은 서버 호출(suggestSentenceInfo)을
  /// 쓰고 하루 횟수도 함께 쓴다. 안 주면 서버를 부르는 기본값.
  final SentenceAssist? assist;

  /// 문장 상세에서 열면 그 문장이 예문으로 미리 들어간다.
  final String example;
  final String exampleTranslation;
  final String sourceSentenceId;

  @override
  State<AddWordSheet> createState() => _AddWordSheetState();
}

class _AddWordSheetState extends State<AddWordSheet> {
  /// 어느 언어에 담을지. 영어와 일본어를 번갈아 모으는 사람이 지금 언어를 안 바꾸고
  /// 단어를 추가하면, 어디에 담기는지 모른 채 다른 언어에 들어갔다(손님 눈 목록 25
  /// '커2', 12-25).
  late String _language = widget.language;

  void _setLanguage(String next) {
    setState(() {
      _language = next;
      // 그 언어에도 같은 단어가 있는지 다시 본다.
      if (_loaded == null) _askedFor = null;
    });
    widget.onLanguageChanged?.call(next);
  }

  late String _topic = widget.topic;

  void _setTopic(String next) {
    setState(() => _topic = next);
    widget.onTopicChanged?.call(next);
  }

  late final _word = TextEditingController(text: widget.initialWord);
  final _meaning = TextEditingController();

  /// 단어 칸을 떠나는 순간을 듣는다. 같은 단어가 있으면 불러올지 묻는다
  /// (2026-12-08, 사용자 요청).
  final _wordFocus = FocusNode();

  /// 불러온 저장된 단어. 있으면 저장이 새로 넣지 않고 이 단어를 고친다.
  MyWord? _loaded;

  /// 불러온 예문의 문장 연결. 고쳐 저장할 때 그대로 들고 간다.
  final Map<String, String> _loadedExampleSources = {};

  /// 이미 물어본 낱말(소문자). 같은 낱말로 칸을 들락거릴 때 또 묻지 않는다.
  String? _askedFor;

  /// 불러올지 묻는 창이 떠 있는 동안. 창이 포커스를 가져가도 또 묻지 않는다.
  bool _askingLoad = false;

  /// 한글 발음. 자동 채우기가 함께 채운다(5차 468, 사용자 요청).
  final _pronunciation = TextEditingController();

  /// 유의어·동의어. '추가'를 눌러 하나씩 넣는다(5차, 사용자 요청).
  List<String> _synonymList = const [];

  /// 예문 입력칸. 같은 단어를 여러 문장에서 만나므로 여러 개를 적을 수 있다(5차).
  late final List<TextEditingController> _examples = [
    TextEditingController(text: widget.example)
  ];

  /// 예문마다 뜻 입력칸. 나중에 고칠 때는 뜻을 적을 수 있는데 처음 만들 때는
  /// 없어서 짝이 맞지 않았다(5차 344, 사용자 지적).
  late final List<TextEditingController> _exampleMeanings = [
    TextEditingController(text: widget.exampleTranslation)
  ];
  late final SentenceAssist _assist = widget.assist ??
      // 앱에 하나 있는 것을 받는다(5차 564). 없는 곳(테스트)에서는 새로 만든다.
      context.read<CloudSentenceAssist?>() ??
      CloudSentenceAssist();
  bool saving = false;
  bool filling = false;
  bool fillingExamples = false;

  /// 뜻 채우기 결과를 칸 아래에 적는다(5차 368).
  ///
  /// 전에는 SnackBar로 알렸는데, 이 화면은 바텀시트라 시트가 아래를 덮어
  /// 사용자에게 보이지 않았다. 시트 안에 적어야 보인다.
  String? fillNote;

  /// 빈 칸을 서버에 물어 채운다(5차 558, 사용자 결정).
  ///
  /// 문장 추가와 같은 길을 쓴다(mode "complete"). 칸 셋이 같은 꼴이라
  /// 낱말이 원문 자리다 - 뜻만 적고 낱말을 받을 수도 있다.
  ///
  /// 예문은 따로 받는다. 뜻·발음은 한 번 채우면 끝이고 예문은 여러 개를
  /// 더 받는 것이라, 한 단추로 묶으면 무엇에 횟수를 쓰는지 흐려진다.
  /// 이미 적어 둔 칸은 덮지 않는다.
  Future<void> fillMeaning() async {
    if (filling || !_hasFillSource) return;
    // 셋 다 차 있으면 채울 자리가 없다.
    if (_basicsTyped) {
      setState(() => fillNote = wordMeaningAlreadyHint);
      return;
    }
    setState(() {
      filling = true;
      fillNote = null;
    });
    String? note;
    try {
      final now = [for (final field in _basics) field.text.trim()];
      var given = [
        for (final (i, value) in now.indexed) _isOpen(i) ? '' : value,
      ];
      if (given.every((value) => value.isEmpty)) given = now;
      final language = _language;
      final filled = await _assist.complete(
        language: language,
        text: given[0],
        translation: given[1],
        pronunciation: given[2],
        word: true,
      );
      if (!mounted) return;
      final answers = [
        filled.text?.trim() ?? '',
        filled.translation?.trim() ?? '',
        filled.pronunciation?.trim() ?? '',
      ];
      final auto = [
        for (final (i, answer) in answers.indexed) _isOpen(i) ? answer : '',
      ];
      for (final (i, value) in auto.indexed) {
        if (value.isNotEmpty) _basics[i].text = value;
      }
      _auto = auto;
      _autoFrom = given;
      _autoLanguage = language;
      if (answers.every((answer) => answer.isEmpty)) {
        note = '뜻을 찾지 못했어요. 직접 적어 주세요.';
      }
    } catch (e) {
      note = assistErrorNote(e, fallback: '뜻을 채우지 못했어요. 직접 적어 주세요.');
    } finally {
      if (mounted) {
        setState(() {
          filling = false;
          // 다 썼다는 말은 단추 바로 아래에 이미 있다. 두 번 적지 않는다.
          fillNote = note == _fillHint() ? null : note;
        });
      }
    }
  }

  /// 예문만 서버에 물어 받는다(5차 472, 사용자 요청).
  ///
  /// 지금 칸에 적힌 예문을 겹치지 않게 함께 보낸다.
  Future<void> fillExamples() async {
    final word = _word.text.trim();
    if (word.isEmpty || fillingExamples) return;
    // 상한을 모르면 묻기 전에 서버에 물어 온다(5차 507).
    if (_assist.maxExamplesPerWord == null) {
      setState(() => fillingExamples = true);
      await _assist.refreshUsage();
      if (!mounted) return;
      setState(() => fillingExamples = false);
    }
    final askRoom = exampleAskRoom(
      remainingToday: _assist.examplesRemainingToday,
      maxPerWord: _assist.maxExamplesPerWord,
      texts: _examples,
    );
    if (askRoom == null) {
      // 까닭은 _examplesBlocked가 단추 바로 아래에 적는다(5차 513).
      setState(() {});
      return;
    }
    final emptySlots = emptyExampleSlots(_examples);
    // 몇 개를 받을지 고르게 한다. 상한도 여기서 보여 준다(5차 474).
    final already = filledExampleTexts(_examples).length;
    final count = await askExampleCount(
      context,
      room: askRoom,
      already: already,
      maxPerWord: _assist.maxExamplesPerWord,
      remainingToday: _assist.examplesRemainingToday,
      exampleCredits: _assist.exampleCredits,
    );
    if (!mounted || count == null) return;

    setState(() {
      fillingExamples = true;
      fillNote = null;
    });
    String? note;
    try {
      final suggestion = await _assist.suggestWord(
        language: _language,
        word: word,
        // 적어 둔 뜻으로 예문을 짓게 한다(2026-12-02).
        meaning: _meaning.text,
        existingExamples: filledExampleTexts(_examples),
        count: count,
      );
      if (!mounted) return;
      placeSuggestedExamples(
        examples: suggestion.examples,
        emptySlots: emptySlots,
        texts: _examples,
        meanings: _exampleMeanings,
        maxCount: examplesMaxCount,
      );
      if (suggestion.examples.isEmpty) {
        note = exampleFillFailedNote;
      } else {
        // 예문을 채우면 경험치를 준다(12-28). 받았으면 단추 아래에 적는다.
        final got =
            await grantWordActivityXp(widget.accountId, wordExampleFillXp);
        if (got.gain > 0) note = xpEarnedText(got.gain);
      }
    } catch (e) {
      note = assistErrorNote(e, fallback: exampleFillFailedNote);
    } finally {
      if (mounted) {
        setState(() {
          fillingExamples = false;
          fillNote = note == _fillExamplesHint() ? null : note;
        });
      }
    }
  }

  /// 서버에서 횟수를 받아왔는지. 못 받아오면 안내를 지운다.

  /// 아직 횟수를 묻는 중인지. 묻는 동안에는 채우기 단추를 막는다(5차 515).
  ///
  /// 전에는 '횟수 확인 중…'이 떠 있는데도 단추가 눌렸다. 그때는 한도를
  /// 모르니 다 쓴 사람도 누를 수 있었고, 눌러서야 막혔다는 걸 알았다.
  /// 성공이든 실패든 한 번 끝나면 다시 열어 준다.
  /// 앱이 이미 받아 둔 숫자가 있으면 그것으로 먼저 보여 준다(5차 565).
  ///
  /// 한도 조회는 앱에 하나뿐이라 다른 화면이 받아 둔 값이 있다. 그걸
  /// 두고도 '횟수 확인 중…'에 묶어 두고 단추를 막았다. 서버가 쉬다
  /// 깨면 조회가 15초씩 두 번 걸려서, 아는 값을 들고 30초를 기다렸다.
  late bool _usageLoading = _assist.dailyLimit == null;

  /// 오늘 횟수를 다 썼나. 다 썼으면 단추를 막는다(5차 473).
  bool get _exhausted => assistExhausted(
        used: _assistUsed,
        limit: _assist.dailyLimit,
        credits: _assist.assistCredits ?? 0,
      );

  /// 오늘 예문을 다 만들었나. 뜻·발음 채우기 횟수와는 다른 한도다.
  bool get _examplesExhausted => _assist.examplesRemainingToday == 0;

  /// 예문 단추가 막힌 까닭. 없으면 null.
  String? get _examplesBlocked => examplesBlockedText(
        exhausted: _examplesExhausted,
        maxPerWord: _assist.maxExamplesPerWord,
        texts: _examples,
      );

  /// 단추 아래에 적을 말. 막혀 있으면 까닭부터 말한다(5차 474).
  /// 채울 자리가 하나도 없는지(5차 558).
  ///
  /// 칸 셋이 문장 추가와 같은 꼴이 되면서 낱말도 결과가 될 수 있다.
  /// 셋이 다 차 있을 때만 막는다.
  ///
  /// fillMeaning은 이때 서버를 부르지 않고 돌아선다. 그런데 단추는 파랗게
  /// 켜진 채였고 안내도 '한 번만 채우면 돼요'여서, 눌러도 아무 일이 없는
  /// 것처럼 보였다. 고치기 시트에서 이미 고친 결함이 이쪽에 남아 있었다
  /// (5차 506·515·519·526과 같은 결).
  bool get _basicsTyped => !_basics.indexed.any((field) => _isOpen(field.$1));

  List<TextEditingController> get _basics => [_word, _meaning, _pronunciation];

  /// 자동으로 채운 낱말·뜻·발음과, 그때 보낸 재료·언어.
  List<String> _auto = const ['', '', ''];
  List<String> _autoFrom = const ['', '', ''];
  String _autoLanguage = '';

  /// 채워도 되는 칸인지. 비었거나, 자동으로 채운 뒤 재료가 바뀌어 맞지 않게
  /// 된 값이다(손님 눈 목록 35 '이2', 12-26).
  ///
  /// 전에는 낱말을 잘못 적고 채운 뒤 낱말을 고치면, 옛 낱말의 뜻과 발음이 남은
  /// 채 단추가 꺼져 두 칸을 손으로 지워야 했다. 발음만 남기면 옛 발음이
  /// 재료로 함께 갔다. 손으로 고친 값은 그대로 둔다.
  bool _isOpen(int index) {
    final now = _basics[index].text.trim();
    if (now.isEmpty) return true;
    if (now != _auto[index]) return false;
    return _language != _autoLanguage ||
        _autoFrom.indexed.any((from) =>
            from.$2.isNotEmpty && _basics[from.$1].text.trim() != from.$2);
  }

  /// 오늘 만든 예문 수. 사 둔 몫은 빼고 센다(5차 546과 같은 셈).
  int? get _examplesUsed => assistUsedToday(
        limit: _assist.exampleDailyLimit,
        remaining: _assist.examplesRemainingToday,
        credits: _assist.exampleCredits ?? 0,
      );

  /// 셋 가운데 하나라도 적혀 있어야 채울 재료가 된다(5차 558).
  bool get _hasFillSource =>
      _word.text.trim().isNotEmpty ||
      _meaning.text.trim().isNotEmpty ||
      _pronunciation.text.trim().isNotEmpty;

  /// 패롯으로 더 받는 창을 닫은 뒤 새 횟수로 다시 그린다.
  Future<void> _refreshUsage() async {
    await _assist.refreshUsage();
    if (mounted) setState(() {});
  }

  /// 뜻·발음 단추 아래에 적을 말. 적을 것이 없으면 null.
  ///
  /// 막힌 까닭만 적는다(2026-12-09, 사용자 요청). '단어를 적으면 채울 수
  /// 있어요'·'한 번만 채우면 돼요'는 써 보면 아는 것이라 뺐다.
  String? _fillHint() {
    if (!_hasFillSource) return null;
    if (_exhausted) return assistQuotaExhaustedMessage;
    if (_basicsTyped) return wordFillBasicsDoneHint;
    return null;
  }

  /// 예문 단추 아래에 적을 말. 예문 한도로 판단한다.
  ///
  /// 막힌 까닭과 '횟수 확인 중'만 적는다(2026-12-09, 사용자 요청).
  /// '단어를 적으면 채울 수 있어요'·'겹치지 않는 예문을 받아요'는 뺐다.
  String? _fillExamplesHint() {
    if (_word.text.trim().isEmpty) return null;
    // 뜻·발음 쪽은 단추 옆 '오늘 N/M회 사용' 자리가 '횟수 확인 중…'을
    // 대신 적어 준다. 예문 쪽에는 그 자리가 없어 여기서 적는다(5차 519).
    if (_usageLoading) return assistUsageLoadingLabel;
    return _examplesBlocked;
  }

  /// 오늘 쓴 횟수. 서버에서 못 받아오면 null.
  int? get _assistUsed => assistUsedToday(
        limit: _assist.dailyLimit,
        remaining: _assist.remainingToday,
        credits: _assist.assistCredits ?? 0,
      );

  @override
  void initState() {
    super.initState();
    _word.addListener(() => setState(() {}));
    _wordFocus.addListener(_onWordFocusChange);
    // 뜻·발음도 들어야 한다(5차 554). 하나라도 적히면 채우기 단추를 끄는데,
    // 듣지 않으면 다른 일로 다시 그려질 때까지 켜진 채로 남는다.
    _meaning.addListener(() => setState(() {}));
    _pronunciation.addListener(() => setState(() {}));
    // 횟수만 가져온다(모델을 부르지 않으므로 한 번도 쓰지 않는다).
    // 못 가져오면 '확인 중'에 갇히지 않게 안내를 지운다.
    // 성공이든 실패든 '확인 중'에서 빠져나온다. 못 가져왔으면 머리의
    // 횟수가 '—'로 남는다(5차 558).
    _assist.refreshUsage().whenComplete(() {
      if (mounted) setState(() => _usageLoading = false);
    });
    // 언어마다 따로 남긴다. 한 자리에 두면 영어 단어 창에 일본어 단어가 채워진다.
    final fromSentence = widget.initialWord.isNotEmpty;
    final fromSentenceKind = 'word_sentence.${widget.language}';
    _keeper = WriteDraftKeeper(
      kind: fromSentence ? fromSentenceKind : 'word.${widget.language}',
      otherKind: fromSentence ? null : fromSentenceKind,
      accountId: widget.accountId,
      read: _readDraft,
      restore: _restoreDraft,
      canRestore: (draft) =>
          !_hasDraft && (!fromSentence || draft['opened'] == _opened),
    );
  }

  /// 적던 것을 남긴다. 뜻을 찾으러 사전 앱에 간 사이 앱이 꺼지면 적던 단어가 통째로
  /// 사라졌다(문장 추가는 남기고 있었다. 손님 눈 목록 22 '사2', 12-25).
  late final WriteDraftKeeper _keeper;

  /// 어느 문장의 어느 단어로 연 창인지. 다른 단어로 연 창에는 채우지 않는다.
  String get _opened => '${widget.sourceSentenceId}/${widget.initialWord}';

  Map<String, Object?>? _readDraft() => _hasDraft
      ? {
          'opened': _opened,
          'language': _language,
          'loadedId': _loaded?.id,
          'word': _word.text,
          'meaning': _meaning.text,
          'pronunciation': _pronunciation.text,
          'topic': _topic,
          'synonyms': _synonymList,
          'examples': [
            for (final (i, c) in _examples.indexed)
              {
                'text': c.text,
                'translation': _exampleMeanings[i].text,
                'source': _exampleSource(c.text),
              },
          ],
        }
      : null;

  Future<void> _restoreDraft(Map<String, dynamic> draft) async {
    if (!mounted) return;
    final examples = (draft['examples'] as List).cast<Map<String, dynamic>>();
    final loadedId = draft['loadedId'] as String?;
    // 언어를 고르기 전의 앱이 남긴 글에는 언어가 없다.
    final language = draft['language'] as String?;
    if (language != null && language != _language) _setLanguage(language);
    if (draft['topic'] case final String topic) _setTopic(topic);
    setState(() {
      _word.text = draft['word'] as String;
      _meaning.text = draft['meaning'] as String;
      _pronunciation.text = draft['pronunciation'] as String;
      _synonymList = (draft['synonyms'] as List).cast<String>();
      for (final c in [..._examples, ..._exampleMeanings]) {
        c.dispose();
      }
      _examples
        ..clear()
        ..addAll([
          for (final e in examples)
            TextEditingController(text: e['text'] as String)
        ]);
      _exampleMeanings
        ..clear()
        ..addAll([
          for (final e in examples)
            TextEditingController(text: e['translation'] as String)
        ]);
      _removedExample = null;
      _loadedExampleSources.addAll({
        for (final e in examples)
          if ((e['source'] as String).isNotEmpty)
            (e['text'] as String).trim(): e['source'] as String,
      });
      // 불러와 고치던 단어다. 찾는 동안 불러올지 또 묻지 않는다.
      if (loadedId != null) _askedFor = _word.text.trim().toLowerCase();
    });
    if (loadedId == null) return;
    // 이어 놓지 않으면 저장할 때 같은 단어가 하나 더 생긴다.
    final words = await MyWordStore.loadForSoon(widget.accountId, _language);
    if (!mounted || saving || _loaded != null) return;
    final found = words.where((w) => w.id == loadedId).firstOrNull;
    setState(() {
      _loaded = found;
      if (found == null) _askedFor = null;
    });
  }

  @override
  void dispose() {
    _keeper.dispose();
    _wordFocus.dispose();
    _word.dispose();
    _meaning.dispose();
    _pronunciation.dispose();
    for (final c in [..._examples, ..._exampleMeanings]) {
      c.dispose();
    }
    super.dispose();
  }

  void addExampleField() {
    if (_examples.length >= examplesMaxCount) return;
    setState(() {
      _examples.add(TextEditingController());
      _exampleMeanings.add(TextEditingController());
    });
  }

  void removeExampleField(int index) {
    if (_examples.length <= 1) return;
    final gone = RemovedExample(
        index: index,
        text: _examples[index].text,
        meaning: _exampleMeanings[index].text);
    setState(() {
      _examples.removeAt(index).dispose();
      _exampleMeanings.removeAt(index).dispose();
      if (!gone.isBlank) _removedExample = gone;
    });
  }

  /// 방금 지운 예문. 그 자리에 되돌리는 줄을 둔다.
  RemovedExample? _removedExample;

  void undoRemoveExample() {
    final gone = _removedExample;
    if (gone == null || _examples.length >= examplesMaxCount) return;
    setState(() {
      final at = gone.slotIn(_examples.length);
      _examples.insert(at, TextEditingController(text: gone.text));
      _exampleMeanings.insert(at, TextEditingController(text: gone.meaning));
      _removedExample = null;
    });
  }

  /// 단어 칸을 떠났을 때. 같은 단어가 이미 있으면 불러올지 묻는다.
  Future<void> _onWordFocusChange() async {
    if (_wordFocus.hasFocus || saving || _askingLoad || _loaded != null) {
      return;
    }
    final typed = _word.text.trim().toLowerCase();
    if (typed.isEmpty || typed == _askedFor) return;
    _askedFor = typed;
    final same = await MyWordStore.findSame(widget.accountId,
        language: _language, word: typed);
    // 찾는 동안 낱말을 바꿨거나 저장을 눌렀으면 묻지 않는다.
    if (!mounted ||
        same == null ||
        saving ||
        _loaded != null ||
        _word.text.trim().toLowerCase() != typed) {
      return;
    }
    // '웹에서 찾기'를 누르면 단어 칸을 떠나며 여기가 돌고, 답이 오기 전에 웹
    // 화면이 올라간다. 그 위로 이 창이 떴다(안드로이드 점검 113번, 12-21).
    // 이 창이 맨 위가 아니면 묻지 않고, 돌아와 칸을 떠날 때 다시 묻는다.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      _askedFor = null;
      return;
    }
    _askingLoad = true;
    final load = await askLoadExistingWord(context);
    _askingLoad = false;
    if (!mounted || !load) return;
    _loadExisting(same);
  }

  /// 저장된 단어를 칸에 채운다. 적어 둔 것은 버리지 않는다 - 저장된 칸이
  /// 비어 있으면 적은 것을 두고, 예문·유의어는 저장된 것 뒤에 더한다.
  void _loadExisting(MyWord word) {
    final typedExamples = <(String, String)>[
      for (final (index, c) in _examples.indexed)
        if (c.text.trim().isNotEmpty) (c.text, _exampleMeanings[index].text),
    ];
    final savedTexts = {for (final e in word.examples) e.text.trim()};
    final pairs = <(String, String)>[
      for (final e in word.examples)
        if (e.text.trim().isNotEmpty) (e.text, e.translation),
      for (final pair in typedExamples)
        if (!savedTexts.contains(pair.$1.trim())) pair,
    ].take(examplesMaxCount).toList();
    if (pairs.isEmpty) pairs.add(('', ''));
    if (pickableSentenceTopics.contains(word.topic)) _setTopic(word.topic);
    setState(() {
      _loaded = word;
      _removedExample = null;
      _loadedExampleSources.addAll({
        for (final e in word.examples)
          if (e.sourceSentenceId.isNotEmpty) e.text.trim(): e.sourceSentenceId,
      });
      _word.text = word.word;
      if (word.meaning.trim().isNotEmpty) _meaning.text = word.meaning;
      if (word.pronunciation.trim().isNotEmpty) {
        _pronunciation.text = word.pronunciation;
      }
      _synonymList = clipWordSynonyms([...word.synonyms, ..._synonymList]);
      for (final c in [..._examples, ..._exampleMeanings]) {
        c.dispose();
      }
      _examples
        ..clear()
        ..addAll([for (final p in pairs) TextEditingController(text: p.$1)]);
      _exampleMeanings
        ..clear()
        ..addAll([for (final p in pairs) TextEditingController(text: p.$2)]);
    });
  }

  /// 예문 칸의 문장 연결. 불러온 예문은 원래 연결을, 미리 채워 준 문장은
  /// 그 문장을 붙인다.
  String _exampleSource(String text) =>
      _loadedExampleSources[text.trim()] ??
      (text.trim() == widget.example.trim() ? widget.sourceSentenceId : '');

  /// 칸에 적힌 예문들. 뜻이 비어 있으면 미리 채워 준 문장의 뜻을 쓴다.
  List<WordExample> _typedExamples() => [
        for (final (index, c) in _examples.indexed)
          WordExample(
            text: c.text,
            translation: _exampleMeanings[index].text.trim().isNotEmpty
                ? _exampleMeanings[index].text
                : (c.text.trim() == widget.example.trim()
                    ? widget.exampleTranslation
                    : ''),
            sourceSentenceId: _exampleSource(c.text),
          ),
      ];

  Future<void> save() async {
    if (saving || _word.text.trim().isEmpty) return;
    setState(() => saving = true);
    final loaded = _loaded;
    if (loaded != null) {
      // 불러온 단어는 새로 넣지 않고 고친다. 복습 기록이 그 id에 붙어 있다.
      final edited = await MyWordStore.saveEdits(
        widget.accountId,
        loaded.id,
        from: loaded,
        word: _word.text,
        language: _language,
        meaning: _meaning.text,
        pronunciation: _pronunciation.text,
        topic: _topic,
        synonyms: clipWordSynonyms(_synonymList),
        examples: [
          for (final e in _typedExamples())
            if (e.text.trim().isNotEmpty)
              WordExample(
                text: e.text.trim(),
                translation: e.translation.trim(),
                sourceSentenceId: e.sourceSentenceId,
              ),
        ],
      );
      if (!mounted) return;
      if (edited == WordEditResult.saved) {
        _keeper.finish();
        Navigator.pop(context, WordAddResult.updated);
        return;
      }
      setState(() {
        saving = false;
        fillNote = wordEditFailedText(edited);
      });
      return;
    }
    // 불러오지 않고 저장하면, 같은 단어가 있을 때 정말 새로 저장할지 묻는다.
    final same = await MyWordStore.findSame(widget.accountId,
        language: _language, word: _word.text);
    if (!mounted) return;
    var allowDuplicate = false;
    if (same != null) {
      allowDuplicate = await confirmSaveDuplicateWord(context);
      if (!mounted) return;
      if (!allowDuplicate) {
        setState(() => saving = false);
        return;
      }
    }
    final result = await MyWordStore.add(
      widget.accountId,
      language: _language,
      allowDuplicate: allowDuplicate,
      word: _word.text,
      meaning: _meaning.text,
      pronunciation: _pronunciation.text,
      topic: _topic,
      synonyms: clipWordSynonyms(_synonymList),
      // 적은 뜻을 쓰고, 비어 있으면 미리 채워 준 문장의 뜻을 쓴다.
      // 미리 채워 준 문장은 그 문장과의 연결을 그대로 붙인다.
      examples: _typedExamples(),
    );
    _keeper.finish();
    if (!mounted) return;
    Navigator.pop(context, result);
  }

  /// 예문 한 짝(원문 + 뜻)을 한 장에 담는다(5차 565, 사용자 요청).
  ///
  /// 전에는 두 칸이 6px로, 다음 예문과는 8px로 떨어져 있어 어디까지가 한
  /// 짝인지 보이지 않았다. 지우기 단추도 칸 안(suffixIcon)에 있어 적을
  /// 자리를 깎았다.
  ///
  /// 이 메서드는 build보다 위에 있어야 한다. word_example_fill_test가
  /// 소스에서 'word-example-$index'가 'fill-word-examples'보다 먼저
  /// 나오는지 본다.
  Widget _exampleCard(int index) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
      decoration: BoxDecoration(
        color: context.tokens.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text('${index + 1}',
                    style: context.texts.labelSmall
                        .copyWith(color: context.tokens.primary)),
              ),
              const Spacer(),
              if (_examples.length > 1)
                IconButton(
                  key: ValueKey('remove-word-example-$index'),
                  tooltip: '이 예문 지우기',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => removeExampleField(index),
                  icon: Icon(Icons.close_rounded,
                      size: 18, color: cs.onSurfaceVariant),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          EnterMovesOn(
              child: TextField(
            key: ValueKey('word-example-$index'),
            controller: _examples[index],
            maxLength: exampleMaxLength,
            minLines: 1,
            maxLines: 3,
            buildCounter: nearLimitCounter,
            textInputAction: TextInputAction.next,
            inputFormatters: const [PastedLineJoiner()],
            decoration: filledInputDecoration(context,
                label: wordExampleLabel, showCounter: true),
          )),
          const SizedBox(height: AppSpacing.sm),
          EnterMovesOn(
              last: true,
              child: TextField(
                key: ValueKey('word-example-meaning-$index'),
                controller: _exampleMeanings[index],
                maxLength: exampleMaxLength,
                minLines: 1,
                maxLines: 3,
                buildCounter: nearLimitCounter,
                textInputAction: TextInputAction.done,
                inputFormatters: const [PastedLineJoiner()],
                decoration: filledInputDecoration(context,
                    label: wordExampleMeaningLabel, showCounter: true),
              )),
        ],
      ),
    );
  }

  /// 머리. 제목과 두 한도를 한 줄에 둔다(5차 558). 언어를 고를 수 있으면 단어
  /// 고치기처럼 언어를 제목 옆에, 한도를 그 아래에 둔다.
  Widget _header() {
    final usage = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.tokens.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AssistUsagePair(
            kind: AssistKind.meaning,
            used: _assistUsed,
            limit: _assist.dailyLimit,
            credits: _assist.assistCredits ?? 0,
            key: const ValueKey('word-assist-usage'),
          ),
          const SizedBox(width: 10),
          AssistUsagePair(
            kind: AssistKind.example,
            used: _examplesUsed,
            limit: _assist.exampleDailyLimit,
            credits: _assist.exampleCredits ?? 0,
            key: const ValueKey('word-examples-usage'),
          ),
        ],
      ),
    );
    // 문장에서 연 단어는 그 문장의 언어다.
    final fixed = widget.sourceSentenceId.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('단어 추가', style: context.texts.titleLarge),
              ),
              if (fixed)
                usage
              else
                LearningLanguagePicker(
                  key: const ValueKey('add-word-language'),
                  value: _language,
                  compact: true,
                  onChanged: _setLanguage,
                ),
            ],
          ),
          if (!fixed) ...[const SizedBox(height: AppSpacing.xs), usage],
        ],
      ),
    );
  }

  /// 가운데. 네 덩이로 끊는다 - 낱말, 받아 오기, 유의어, 예문.
  Widget _body() {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.lg, 20, AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 뜻을 서버에 물어보기 전에 웹 사전을 먼저 열어 보는 길(5차,
          // 사용자 요청). 패롯이 들지 않는다. 적기 전에 찾아보는 것이라
          // 칸보다 위에 둔다(5차 565, 사용자 요청).
          // 단어 고치기 시트와 같은 줄을 쓴다(2026-12-03).
          WordWebSearchRow(
            language: _language,
            word: () => _word.text,
            // 토스트는 시트 뒤에 깔려 보이지 않았다. 시트 안에 적는다(5차 391).
            onNeedsWord: () =>
                setState(() => fillNote = wordSearchNeedsWordHint),
            onOpen: () {
              if (fillNote == wordSearchNeedsWordHint) {
                setState(() => fillNote = null);
              }
            },
          ),
          const SizedBox(height: AppSpacing.md),
          // 꼭 적어야 하는 칸만 별표를 단다(5차 565, 사용자 요청).
          // 나머지는 꼬리말 없이 둔다 - 별표가 없으면 안 적어도 된다.
          TextField(
            key: const ValueKey('word-input'),
            controller: _word,
            focusNode: _wordFocus,
            autofocus: widget.initialWord.isEmpty,
            // 입력칸 한도도 규칙과 같은 상수에서 꺼낸다(6차 반복 84).
            // 손으로 적어 두면 상수를 좁힐 때 칸은 그대로여서, 사용자가
            // 적은 글이 clipToLength에 **말없이 잘린다.**
            maxLength: wordMaxLength,
            textInputAction: TextInputAction.next,
            decoration: filledInputDecoration(context, label: wordFieldLabel),
          ),
          // 문장에서 연 단어는 그 문장의 언어라 바꾸지 않는다.
          if (widget.sourceSentenceId.isEmpty)
            SwitchLanguageChips(
              text: _word,
              language: _language,
              onChanged: _setLanguage,
            ),
          if (_loaded != null) ...[
            Text(
              wordLoadedNote,
              key: const ValueKey('word-loaded-note'),
              style: context.texts.bodySmall
                  .copyWith(color: context.tokens.primary),
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const SizedBox(height: AppSpacing.sm),
          EnterMovesOn(
              child: TextField(
            key: const ValueKey('word-meaning'),
            controller: _meaning,
            maxLength: meaningMaxLength,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.next,
            inputFormatters: const [PastedLineJoiner(join: joinPastedMeanings)],
            decoration: filledInputDecoration(context, label: wordMeaningLabel),
          )),
          // 발음 칸(5차 468, 사용자 요청). 뜻과 함께 자동으로 찬다.
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const ValueKey('word-pronunciation'),
            controller: _pronunciation,
            maxLength: meaningMaxLength,
            decoration: filledInputDecoration(
              context,
              label: wordPronunciationLabel,
              hint: pronunciationHint(_language),
            ),
          ),
          // 문장 추가와 같은 차례로 둔다(5차 556, 사용자 요청).
          // 단어 - 뜻 - 발음 - 단추.
          const SizedBox(height: AppSpacing.xl),
          // 저장 단추와 헷갈리지 않게 가운데에 작게 둔다(2026-12-09, 사용자 요청).
          Center(
            child: assistFillButton(
              context,
              key: const ValueKey('fill-word-meaning'),
              kind: AssistKind.meaning,
              label: fillBasicsLabel,
              busy: filling,
              onPressed: !_hasFillSource ||
                      filling ||
                      _usageLoading ||
                      _exhausted ||
                      _basicsTyped
                  ? null
                  : fillMeaning,
            ),
          ),
          if (_fillHint() case final hint?) ...[
            const SizedBox(height: AppSpacing.xs + 2),
            Center(
              child: Text(
                hint,
                key: const ValueKey('word-autofill-hint'),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            if (_exhausted)
              MoreAssistButtons(assist: _assist, onClosed: _refreshUsage),
          ],
          if (fillNote != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16, color: cs.onErrorContainer),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      fillNote!,
                      key: const ValueKey('word-fill-note'),
                      style: context.texts.bodySmall
                          .copyWith(color: cs.onErrorContainer),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // 단추 아래에 둔다. 위에 두면 자판이 뜬 동안 단추가 반쯤 가려진다.
          const SizedBox(height: AppSpacing.lg),
          SentenceTopicChips(
            topic: _topic,
            none: myOwnWordTopic,
            onChanged: _setTopic,
          ),
          const SizedBox(height: AppSpacing.lg),
          _SheetSectionTitle(wordSynonymLabel),
          const SizedBox(height: AppSpacing.sm),
          SynonymEditor(
            synonyms: _synonymList,
            onChanged: (next) => setState(() => _synonymList = next),
          ),
          const SizedBox(height: AppSpacing.xl),
          _SheetSectionTitle(wordExampleLabel),
          const SizedBox(height: AppSpacing.sm),
          ...withRemovedExampleRow(
            [for (final (index, _) in _examples.indexed) _exampleCard(index)],
            _removedExample,
            maxCount: examplesMaxCount,
            onUndo: undoRemoveExample,
          ),
          // 예문 단추는 예문 칸 아래에 둔다(5차 472·565). 뜻·발음 단추는
          // 위에 있다. 쓰임이 다르니 자리도 나눈다.
          // 두 단추를 같은 모양·색·키로 가운데에 나란히 둔다(2026-12-09,
          // 사용자 요청).
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (_examples.length < examplesMaxCount)
                  assistAddButton(
                    context,
                    key: const ValueKey('add-word-example'),
                    kind: AssistKind.example,
                    label: '예문 더 넣기',
                    onPressed: addExampleField,
                  ),
                assistFillButton(
                  context,
                  key: const ValueKey('fill-word-examples'),
                  kind: AssistKind.example,
                  label: wordFillExamplesLabel,
                  busy: fillingExamples,
                  onPressed: _word.text.trim().isEmpty ||
                          fillingExamples ||
                          _usageLoading ||
                          _examplesBlocked != null
                      ? null
                      : fillExamples,
                ),
              ],
            ),
          ),
          if (_fillExamplesHint() case final hint?) ...[
            const SizedBox(height: AppSpacing.xs + 2),
            Center(
              child: Text(
                hint,
                key: const ValueKey('word-examples-hint'),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            if (_examplesExhausted && !_usageLoading)
              MoreAssistButtons(assist: _assist, onClosed: _refreshUsage),
          ],
        ],
      ),
    );
  }

  /// 바닥. 저장을 늘 보이게 둔다(5차 565).
  ///
  /// 전에는 통째로 한 스크롤이라, 예문을 몇 개 넣으면 저장이 화면 밖으로
  /// 밀렸다.
  Widget _footer() {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        // 바탕은 창의 것을 그대로 쓴다. 칠하면 홈에서 연 창에서 이 띠만 푸르게 뜬다.
        border: Border(top: BorderSide(color: context.tokens.dividerSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('save-word'),
                onPressed: _word.text.trim().isEmpty || saving ? null : save,
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52)),
                child: const Text('저장'),
              ),
            ),
            // 버튼이 왜 꺼져 있는지 적는다(5차, 새 클립 화면과 같게). 아직 아무것도
            // 안 적었으면 두지 않는다 - 자판이 열린 칸 이름이 '단어 *'다(12-28).
            if (_word.text.trim().isEmpty &&
                [..._basics, ..._examples, ..._exampleMeanings]
                    .any((field) => field.text.trim().isNotEmpty)) ...[
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                addWordNeedsWordHint,
                key: const ValueKey('save-word-hint'),
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 연 뒤로 적은 것이 있는지. 문장 상세에서 열어 미리 들어간 단어·예문은
  /// 적은 것으로 치지 않는다.
  bool get _hasDraft {
    if (_word.text.trim() != widget.initialWord.trim()) return true;
    if (_meaning.text.trim().isNotEmpty) return true;
    if (_pronunciation.text.trim().isNotEmpty) return true;
    if (_synonymList.isNotEmpty) return true;
    for (final (i, c) in _examples.indexed) {
      if (c.text.trim() != (i == 0 ? widget.example.trim() : '')) return true;
    }
    for (final (i, c) in _exampleMeanings.indexed) {
      final initial = i == 0 ? widget.exampleTranslation.trim() : '';
      if (c.text.trim() != initial) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // 적은 것이 있으면 닫을 때 묻는다. 문장 추가 창은 묻는데 이 창은 뒤로
    // 한 번에 적은 단어·뜻(자동 채우기 한 번 쓴 것까지)이 사라졌다(안드로이드
    // 점검 62번, 12-21). 저장하면 Navigator.pop으로 바로 닫혀 묻지 않는다.
    return ListenableBuilder(
      listenable: Listenable.merge([
        _word,
        _meaning,
        _pronunciation,
        ..._examples,
        ..._exampleMeanings,
      ]),
      builder: (context, child) => DraftPopScope(
          hasDraft: _hasDraft,
          filling: filling || fillingExamples,
          onDiscard: _keeper.finish,
          child: child!),
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          // 칸이 늘어 화면이 작으면 넘쳤다(유의어 칩·찾을 곳 고르기, 5차).
          // 가운데만 구르고 머리와 저장은 제자리에 있는다(5차 565).
          child: SheetFormLayout(
              header: _header(), body: _body(), footer: _footer()),
        ),
      ),
    );
  }
}

/// 시트 안 섹션 제목(5차 565).
class _SheetSectionTitle extends StatelessWidget {
  const _SheetSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) =>
      Text(title, style: context.texts.titleMedium);
}

/// 오늘 복습. 단어를 보고 뜻을 떠올린 뒤 "뜻 보기", 그다음 "다시"/"알아요".
/// 마친 화면에 적는 결과 한 줄. 단어와 고른 답을 나란히 둔다(5차 509).
class _ReviewResultRow extends StatelessWidget {
  const _ReviewResultRow({required this.word, required this.rating});

  final MyWord word;

  final ReviewRating rating;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final known = rating != ReviewRating.again;
    return Row(
      children: [
        Icon(
          known ? Icons.check_rounded : Icons.refresh_rounded,
          size: 18,
          color: known ? context.tokens.primary : colors.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            word.word,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.bodyMedium,
          ),
        ),
        if (word.meaning.trim().isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              word.meaning.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: context.texts.bodySmall
                  .copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
        const SizedBox(width: 8),
        Text(
          reviewRatingLabel(rating),
          style: context.texts.labelSmall.copyWith(
              color: known ? context.tokens.primary : colors.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// 고른 답을 적는 말. 버튼에 쓰는 말과 같게 둔다.
String reviewRatingLabel(ReviewRating rating) => switch (rating) {
      ReviewRating.again => '다시',
      ReviewRating.known => '알아요',
      ReviewRating.easy => '쉬워요',
    };

/// 복습 창이 닫힌 뒤 연 쪽이 읽는 셈(사용자 요청 2026-12-08).
///
/// 끝내지 않고 닫았을 때 'N문제 풀었어요'를 덮개로 띄운다. 덮개는 창이
/// 사라진 뒤 연 쪽 화면에 띄워야 해서, 창이 답할 때마다 여기에 적어 둔다
/// (창의 dispose는 닫히는 움직임이 끝난 뒤라 연 쪽이 먼저 깨어난다).
class WordReviewProgress {
  /// 이 창에서 푼 문제 수.
  int solved = 0;

  /// 지금 바퀴를 다 돌았는지. 다 돌았으면 마친 화면이 셈을 이미 보여 준다.
  bool roundDone = false;

  /// 끝내지 않고 닫았을 때 알릴 말. 알릴 것이 없으면 null.
  String? get unfinishedMessage =>
      roundDone ? null : wordReviewPartialMessage(solved);

  /// 이 창에서 알림 없이 쓴 복습 기록(2026-12-14). 창을 닫은 쪽이 다 쓰이기를
  /// 기다렸다가 한 번 알린다([WordReviewStore.notifyChanged]). 전에는 답
  /// 하나마다 알려, 단어 탭과 홈이 단어 전체를 다시 읽고 로그인 계정은 서버에서
  /// 다시 받았다 - 스무 개를 복습하면 스무 번.
  final List<Future<void>> writes = [];
}

class WordReviewSheet extends StatefulWidget {
  const WordReviewSheet({
    super.key,
    required this.accountId,
    required this.words,
    this.reviews = const {},
    this.progress,
    @visibleForTesting this.grantReward,
  });

  final String accountId;
  final List<MyWord> words;

  /// 지금까지의 복습 상태. 버튼에 '며칠 뒤에 다시 나오는지'를 적는 데 쓴다(5차).
  final Map<String, WordReview> reviews;

  /// 연 쪽이 닫힌 뒤 읽을 셈. 없으면 적지 않는다.
  final WordReviewProgress? progress;

  /// 답 하나마다 크래커를 받아 오는 길. 테스트가 서버 대신 끼운다.
  /// 없으면 [grantPracticeReward]로 서버에서 받는다.
  final Future<RewardGrant> Function(BuildContext context, String accountId)?
      grantReward;

  @override
  State<WordReviewSheet> createState() => _WordReviewSheetState();
}

class _WordReviewSheetState extends State<WordReviewSheet>
    with NoticeState<WordReviewSheet> {
  @override
  void dispose() {
    disposeNotice();
    super.dispose();
  }

  /// 이번 바퀴에서 볼 단어. '다시'를 고른 단어만 모아 한 바퀴 더 돌 수 있다.
  /// 오늘 볼 단어가 많으면 한 판씩 끊는다(`review_batch.dart`).
  late List<MyWord> queue;

  /// 이번 판에 들지 못한 단어. '더 하기'를 누르면 여기서 다음 판을 뗀다.
  late List<MyWord> rest;

  @override
  void initState() {
    super.initState();
    final first = splitReviewBatch(widget.words);
    queue = first.batch;
    rest = first.rest;
  }

  /// 이번 창에서 쌓인 복습 상태. 답할 때마다 갱신해 버튼의 날짜가 맞게 한다.
  late final Map<String, WordReview> reviews = {...widget.reviews};
  int index = 0;
  bool revealed = false;
  int knownCount = 0;

  /// 이번 바퀴에서 '다시'를 고른 단어.
  final List<MyWord> again = [];

  /// 이번 바퀴에 본 단어와 고른 답. 마친 화면에 하나씩 적어 준다(5차 509).
  /// 전에는 '알아요 N개 · 다시 M개'만 적어서, 어떤 단어를 틀렸는지 보려면
  /// 목록으로 돌아가 하나씩 열어 봐야 했다.
  /// 뒤에서부터 되돌리는 데도 쓴다([undo]).
  final List<ReviewStep<MyWord>> answered = [];

  /// 몇 바퀴째인지(0이면 오늘 처음 도는 중). '다시' 고른 것만 다시 돌 때
  /// 화면이 그대로여서 처음부터 다시 하는 것처럼 보였다(5차).
  int round = 0;

  /// 이 창에서 푼 문제 수. '다시' 바퀴를 돌아도 더해진다. 끝내지 않고
  /// 닫을 때 몇 개를 풀었는지 알리는 데 쓴다(5차 515).
  int solvedCount = 0;

  /// 이 창에서 받은 크래커. 다 마친 화면에 적는다(5차 505).
  int earnedCrackers = 0;

  /// 서버에 닿지 못해 못 받은 답이 있는지(12-25).
  bool rewardMissed = false;

  /// 상한에 걸려 깎였으면 어느 상한인지. 없으면 null.
  RewardCap? rewardCap;

  /// 서버가 이번에 쓴 하루 상한. 레벨에 따라 300~600이다(6차 반복 69).
  /// null이면 글귀가 기본값으로 적는다.
  int? rewardDailyCap;

  Future<void> answer(ReviewRating rating) async {
    final word = queue[index];
    final known = rating != ReviewRating.again;
    // 되돌린 답을 다시 고르는 것이면 크래커·학습 기록은 이미 받았다.
    final redo = redoCount > 0;
    if (redo) redoCount--;
    // 단어마다 고른 답을 남긴다(사용자 요청 2026-12-08). 크래커 덮개가 왜
    // 안 떴는지 기기 로그로 가릴 수 있게, 몇 번째 바퀴의 몇 번째인지 함께 적는다.
    // 단어 글자는 적지 않는다 - id면 충분하다.
    AppLogger.i('[WordReview][Answer] wordId=${word.id} rating=${rating.name} '
        'round=$round position=${index + 1}/${queue.length}');
    // 셈을 받는 쪽(창을 연 쪽)이 있으면 알림 없이 쓰고, 닫을 때 한 번 알린다.
    final progress = widget.progress;
    final step = ReviewStep(word, rating);
    step.written = WordReviewStore.record(widget.accountId, word.id,
        rating: rating,
        notify: progress == null,
        onBefore: (before) => step.before = before).then((next) {
      if (mounted) setState(() => reviews[word.id] = next);
    });
    progress?.writes.add(step.written);
    if (!redo) _countReview();
    setState(() {
      answered.add(step);
      solvedCount++;
      if (known) {
        knownCount++;
      } else {
        again.add(word);
      }
      index++;
      revealed = false;
    });
    SecondTapGuard.hold();
    _syncProgress();
    // 맞힌 답에는 경험치도 준다(12-28). 되돌렸다가 다시 고른 답에는 또 주지 않는다.
    if (!redo && known) _earnXp();
    if (!redo) await _takeReward(word);
    await _celebrate();
  }

  /// 이 창에서 받은 경험치. 크래커 아래에 적는다.
  int earnedXp = 0;

  void _earnXp() {
    unawaited(grantWordActivityXp(widget.accountId, wordReviewAnswerXp)
        .then((got) async {
      if (!mounted || got.gain <= 0) return;
      setState(() => earnedXp += got.gain);
      final level = got.level;
      if (level == null) return;
      showNotice(parrotLevelUpText(level));
      final bundle = await grantLevelRewards(context, widget.accountId);
      if (bundle > 0) {
        showNotice(
            '${parrotLevelUpText(level)} · ${levelBundleEarned(bundle)}');
      }
    }));
  }

  Future<void> _celebrate() async {
    if (!mounted) return;
    // 한 판을 다 마쳤을 때만 받은 크래커를 크게 보여 준다
    // (사용자 요청 2026-12-08, 판으로 끊은 것은 2026-12-25). 전에는 바퀴가 끝날 때마다 띄워서, '다시'를
    // 남긴 채 끝난 바퀴에도 뜨고, 앞 답의 크래커가 아직 안 들어왔으면 그만큼
    // 빠진 수가 뜨거나 0이라 안 떴다. 이제 '다시' 고른 단어가 남지 않은 바퀴가
    // 끝날 때, 이 창의 모든 답이 받아 온 뒤에 한 번만 띄운다.
    if (index < queue.length || celebrated) return;
    if (again.isNotEmpty) {
      AppLogger.i('[WordReview][Overlay] skip: 다시 고른 단어 ${again.length}개 남음 '
          'round=$round');
      return;
    }
    celebrated = true;
    await Future.wait(pendingGrants);
    // 크래커를 기다리는 사이 다음 판으로 넘어갔으면 복습을 가리지 않는다. 그 몫은
    // 다음 판의 덮개에 합쳐진다.
    if (!mounted || index < queue.length) return;
    final amount = earnedCrackers - celebratedCrackers;
    if (amount <= 0) {
      AppLogger.i('[WordReview][Overlay] skip: 받은 크래커 0 '
          'cap=${rewardCap?.name ?? '-'} round=$round');
      return;
    }
    AppLogger.i('[WordReview][Overlay] show crackers=$amount round=$round');
    celebratedCrackers = earnedCrackers;
    await showRewardCelebration(context, amount: amount);
  }

  /// 학습 캘린더에도 쌓는다(사용자 요청). 따라 말하기와 다른 자리에 세므로
  /// 하루 목표와 칸 색은 그대로다. '다시'도 복습이라 센다(크래커와 같은 셈).
  ///
  /// 오늘 한 묶음을 처음 끝내면 성취 XP를 한 번 준다(5차 566). 오늘 답한 수는
  /// 캘린더가 세어 둔 것을 쓴다 - 창을 닫았다 다시 열어도 이어진다(12-26).
  void _countReview() {
    final answeredInWindow = solvedCount + 1;
    unawaited(PracticeCalendar.recordWordReview(widget.accountId)
        .then((calendar) async {
      final today = PracticeCalendar.dateKey(DateTime.now());
      if (!finishesWordBatch(
        answeredToday: calendar.wordCounts[today] ?? 0,
        answeredInWindow: answeredInWindow,
        dueInWindow: widget.words.length,
      )) {
        return;
      }
      if (!await markFirstWordsToday(widget.accountId)) return;
      final total = await grantParrotXp(widget.accountId, firstWordsXp);
      final level =
          total == null ? null : levelReached(total: total, gain: firstWordsXp);
      if (level == null || !mounted) return;
      showNotice(parrotLevelUpText(level));
      final bundle = await grantLevelRewards(context, widget.accountId);
      if (bundle > 0) {
        showNotice(
            '${parrotLevelUpText(level)} · ${levelBundleEarned(bundle)}');
      }
    }));
  }

  Future<void> _takeReward(MyWord word) {
    // 한 번 답할 때마다 크래커를 뽑아 준다. '다시'도 복습이라 센다.
    // 상한은 서버가 지킨다(5차 568).
    final fake = widget.grantReward;
    final grant = (fake != null
            ? fake(context, widget.accountId)
            : grantPracticeReward(context, widget.accountId))
        .then((grant) {
      AppLogger.i('[WordReview][Reward] wordId=${word.id} '
          'crackers=${grant.crackers} rolled=${grant.rolled} '
          'cap=${grant.cap?.name ?? '-'}');
      if (!mounted) return;
      setState(() {
        earnedCrackers += grant.crackers;
        if (grant.failed) rewardMissed = true;
        if (grant.capped) {
          rewardCap = grant.cap;
          // 글귀가 쓸 하루 상한. 레벨에 따라 300~600이다(6차 반복 69).
          rewardDailyCap = grant.dailyCap;
        }
      });
    });
    pendingGrants.add(grant);
    return grant;
  }

  /// 방금 한 답을 없던 일로 하고 그 단어의 답을 다시 고르게 한다. 받은 크래커는
  /// 그대로 두고, 다시 고를 때 또 주지 않는다.
  Future<void> undo() async {
    final step = answered.removeLast();
    setState(() {
      if (step.rating == ReviewRating.again) {
        again.removeLast();
      } else {
        knownCount--;
      }
      index--;
      solvedCount--;
      redoCount++;
      revealed = true;
      celebrated = false;
    });
    SecondTapGuard.hold();
    _syncProgress();
    final id = step.item.id;
    final progress = widget.progress;
    final restored = step.written.then((_) => WordReviewStore.book
        .restore(widget.accountId, id, step.before, notify: progress == null));
    progress?.writes.add(restored);
    await restored;
    if (!mounted) return;
    setState(() =>
        step.before == null ? reviews.remove(id) : reviews[id] = step.before!);
  }

  /// 되돌려서 다시 답해야 하는 수.
  int redoCount = 0;

  /// 이번 판을 마친 덮개를 이미 띄웠는지. 한 판에 한 번만 띄운다.
  bool celebrated = false;

  /// 덮개로 이미 보여 준 크래커. 다음 판의 덮개는 그 뒤에 받은 것만 적는다.
  int celebratedCrackers = 0;

  /// 아직 받아 오는 중일 수 있는 크래커. 덮개는 이것이 다 끝난 뒤에 띄운다.
  final List<Future<void>> pendingGrants = [];

  void _syncProgress() {
    final progress = widget.progress;
    if (progress == null) return;
    progress
      ..solved = solvedCount
      ..roundDone = index >= queue.length;
  }

  /// 뜻이 빈 단어를 여기서 고친다. 이번 판에 든 같은 단어도 바꾼다.
  Future<void> writeMeaning() async {
    final next = await showWordEditSheet(context,
        word: queue[index], accountId: widget.accountId);
    if (next == null || !mounted) return;
    setState(() {
      queue = [for (final w in queue) w.id == next.id ? next : w];
    });
  }

  /// 이 답을 고르면 며칠 뒤에 다시 나오는지.
  String nextLabelFor(ReviewRating rating) {
    if (index >= queue.length) return '';
    final review = reviews[queue[index].id];
    return WordReviewStore.intervalLabel(
        WordReviewStore.previewInterval(review, rating));
  }

  /// '다시'로 고른 단어만 다시 돈다. '다시'는 기한을 오늘로 두므로(record)
  /// 전에는 창을 닫고 '시작'을 다시 눌러야 그 단어를 또 볼 수 있었다(5차).
  void reviewAgain() {
    setState(() {
      queue = List.of(again);
      again.clear();
      answered.clear();
      index = 0;
      knownCount = 0;
      revealed = false;
      round++;
    });
    _syncProgress();
  }

  /// 다음 판으로 간다. '다시' 고른 채 넘어가면 그 단어는 맨 뒤로 보낸다 - 기한이
  /// 오늘 그대로라 빠뜨리면 안 된다.
  void nextBatch() {
    setState(() {
      final next = splitReviewBatch([...rest, ...again]);
      queue = next.batch;
      rest = next.rest;
      again.clear();
      answered.clear();
      index = 0;
      knownCount = 0;
      revealed = false;
      round = 0;
      celebrated = false;
    });
    _syncProgress();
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
            // 고른 답은 그때그때 저장되니 닫아도 지금까지 한 복습은 남는다.
            ReviewHeader(
              // 들어오는 줄이 '단어 복습'이고 문장 쪽 창은 '오늘 문장 복습'인데
              // 여기만 '오늘 복습'이었다(12-28). 알림 제목도 '오늘 단어 복습'이다.
              title: round == 0 ? '오늘 단어 복습' : "'다시' 고른 단어",
              titleKey: const ValueKey('review-title'),
              count: '${done ? queue.length : index + 1} / ${queue.length}',
              closeKey: const ValueKey('close-word-review'),
              onUndo: answered.isEmpty ? null : undo,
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
                              ? '다시 본 단어까지 끝냈어요'
                              : rest.isEmpty
                                  ? '오늘 복습을 마쳤어요'
                                  : '${queue.length}개를 마쳤어요',
                          key: const ValueKey('review-done-title'),
                          style: context.texts.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                          reviewTally(
                              known: knownCount,
                              again: again.length,
                              left: rest.length),
                          key: const ValueKey('word-review-tally'),
                          style: context.texts.bodySmall
                              .copyWith(color: colors.onSurfaceVariant)),
                      if (earnedCrackers > 0) ...[
                        const SizedBox(height: 6),
                        Text(practiceRewardEarned(earnedCrackers),
                            key: const ValueKey('review-earned-crackers'),
                            style: context.texts.labelLarge
                                .copyWith(color: context.tokens.primary)),
                      ],
                      if (earnedXp > 0) ...[
                        const SizedBox(height: 4),
                        Text(xpEarnedText(earnedXp),
                            key: const ValueKey('review-earned-xp'),
                            style: context.texts.labelLarge
                                .copyWith(color: context.tokens.primary)),
                      ],
                      if (rewardCap != null) ...[
                        const SizedBox(height: 6),
                        Text(
                            practiceRewardCappedMessage(rewardCap!,
                                dailyCap: rewardDailyCap),
                            key: const ValueKey('review-reward-capped'),
                            textAlign: TextAlign.center,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ] else if (rewardMissed) ...[
                        const SizedBox(height: 6),
                        Text(
                            practiceRewardMissedMessage(
                                some: earnedCrackers > 0),
                            key: const ValueKey('review-reward-missed'),
                            textAlign: TextAlign.center,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ],
                      if (answered.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        // 본 단어를 하나씩 되짚어 준다. 많으면 이 자리만 넘긴다.
                        Flexible(
                          child: ListView.separated(
                            key: const ValueKey('review-result-list'),
                            shrinkWrap: true,
                            itemCount: answered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, i) {
                              final item = answered[i];
                              return _ReviewResultRow(
                                word: item.item,
                                rating: item.rating,
                              );
                            },
                          ),
                        ),
                      ],
                    ], actions: [
                      if (again.isNotEmpty) ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            key: const ValueKey('review-again-round'),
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
                          key: const ValueKey('word-review-next-batch'),
                          count: nextReviewBatch(rest.length + again.length),
                          primary: again.isEmpty,
                          onPressed: nextBatch,
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: again.isEmpty && rest.isEmpty
                            ? FilledButton(
                                key: const ValueKey('finish-word-review'),
                                onPressed: () => Navigator.pop(context),
                                style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48)),
                                child: const Text('닫기'),
                              )
                            : OutlinedButton(
                                key: const ValueKey('finish-word-review'),
                                onPressed: () => Navigator.pop(context),
                                style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(48)),
                                child: const Text('닫기'),
                              ),
                      ),
                    ])
                  : ReviewSplit(gap: 8, content: [
                      // 단어는 80자까지다(숙어를 넣는 사람). 작은 폰에 글씨를 키우면 여덟
                      // 줄이 넘어 답 단추가 화면 밖으로 밀린다. 문장 복습과 같게, 단어
                      // 자리만 줄어들며 내려가게 한다(손님 눈 목록 8 '구', 12-24).
                      Flexible(
                        child: SingleChildScrollView(
                          child: Text(queue[index].word,
                              key: const ValueKey('review-word'),
                              textAlign: TextAlign.center,
                              style: context.texts.headlineMedium),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // 외우면서 발음도 듣는다. 복습은 한 번만 들으면 되니 반복은 뺀다
                      // (5차 329).
                      SpeakControls(
                        key: ValueKey('review-speak-${queue[index].id}'),
                        text: queue[index].word,
                        language: queue[index].language,
                        speakKey: const ValueKey('speak-review-word'),
                        showRepeat: false,
                        // 소리를 못 낼 때 알림은 시트 안에 띄운다(토스트는 시트 뒤에
                        // 가린다, 2026-12-14).
                        onNotice: showNotice,
                      ),
                      if (notice case final shown?)
                        ReviewSheetNotice(
                            text: shown,
                            onTap: hideNotice,
                            noticeKey: const ValueKey('word-review-notice')),
                    ], actions: [
                      ReviewAnswerSlot(
                        child: revealed
                            ? ReviewAnswer(children: [
                                if (queue[index].meaning.trim().isEmpty)
                                  // 만난 자리에서 바로 채운다. 전에는 이 말뿐이라
                                  // 창을 닫고 목록에서 그 단어를 찾아야 했다.
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text('뜻을 아직 적지 않았어요',
                                          style: context.texts.bodyLarge
                                              .copyWith(
                                                  color:
                                                      colors.onSurfaceVariant)),
                                      TextButton(
                                        key: const ValueKey(
                                            'review-write-meaning'),
                                        onPressed: writeMeaning,
                                        child: const Text('뜻 적기'),
                                      ),
                                    ],
                                  )
                                else
                                  Text(queue[index].meaning,
                                      textAlign: TextAlign.center,
                                      style: context.texts.bodyLarge),
                                if (queue[index].example.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(queue[index].example,
                                      textAlign: TextAlign.center,
                                      style: context.texts.bodySmall.copyWith(
                                          color: colors.onSurfaceVariant)),
                                  // 예문만 있으면 모르는 문장일 때 창을 닫고 단어를
                                  // 찾아 열어야 뜻을 알 수 있었다(12-29).
                                  if (queue[index]
                                      .exampleTranslation
                                      .trim()
                                      .isNotEmpty)
                                    Text(queue[index].exampleTranslation,
                                        key: const ValueKey(
                                            'review-example-meaning'),
                                        textAlign: TextAlign.center,
                                        style: context.texts.bodySmall.copyWith(
                                            color: colors.onSurfaceVariant)),
                                ],
                              ])
                            // 뜻을 보기 전의 '뜻을 떠올려 보세요'는 뺐다. 아래 '뜻 보기'
                            // 단추가 이미 그 말이다(군더더기 덜기, 12-28).
                            : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 16),
                      // 뜻을 본 뒤에만 '다시/알아요'를 고른다(5차). 예전엔 처음부터 두 버튼이
                      // 있어 뜻을 안 보고도, 또는 잘못 연달아 눌러 기록이 남았다.
                      if (!revealed)
                        ReviewRevealButton(
                            buttonKey: const ValueKey('reveal-word'),
                            onPressed: () => setState(() => revealed = true))
                      else
                        // 얼마나 쉬웠는지에 따라 다음에 나오는 날이 달라진다(5차, SM-2).
                        // '쉬워요'는 바로 떠오른 단어라 더 멀리 민다.
                        // 고르기 전에 며칠 뒤에 다시 나오는지 적어 둔다(5차, 사용자 요청).
                        Row(children: [
                          Expanded(
                            child: _RatingChoice(
                              label: '다시',
                              nextLabel: nextLabelFor(ReviewRating.again),
                              onPressed: () => answer(ReviewRating.again),
                              child: OutlinedButton(
                                key: const ValueKey('review-again'),
                                onPressed: () => answer(ReviewRating.again),
                                style: OutlinedButton.styleFrom(
                                    padding: reviewButtonPadding,
                                    minimumSize: const Size.fromHeight(48)),
                                child: const ReviewButtonLabel('다시'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _RatingChoice(
                              label: '알아요',
                              nextLabel: nextLabelFor(ReviewRating.known),
                              onPressed: () => answer(ReviewRating.known),
                              child: FilledButton(
                                key: const ValueKey('review-known'),
                                onPressed: () => answer(ReviewRating.known),
                                style: FilledButton.styleFrom(
                                    padding: reviewButtonPadding,
                                    minimumSize: const Size.fromHeight(48)),
                                child: const ReviewButtonLabel('알아요'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _RatingChoice(
                              label: '쉬워요',
                              nextLabel: nextLabelFor(ReviewRating.easy),
                              onPressed: () => answer(ReviewRating.easy),
                              // 앱 테마가 tonal도 꽉 찬 파랑으로 칠해 '알아요'와 똑같아
                              // 보였다. 문장 복습처럼 '알아요'만 채운다.
                              child: OutlinedButton(
                                key: const ValueKey('review-easy'),
                                onPressed: () => answer(ReviewRating.easy),
                                style: OutlinedButton.styleFrom(
                                    padding: reviewButtonPadding,
                                    minimumSize: const Size.fromHeight(48)),
                                child: const ReviewButtonLabel('쉬워요'),
                              ),
                            ),
                          ),
                        ]),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// 복습 시트 진행 막대가 채울 몫.
///
/// 머리말이 '1 / 3'이라고 적는 것과 같은 몫을 채운다. 전에는 끝낸 개수
/// (index)를 썼다. 그래서 첫 단어에서 머리말은 '1 / 3'인데 막대는 하나도
/// 차지 않았고, 마지막 단어에서도 2/3만 찼다(5차).
double wordReviewProgress({required int index, required int total}) {
  if (total <= 0) return 1;
  final shown = (index + 1).clamp(1, total);
  return shown / total;
}

/// 단어 뜻 채우기의 남은 횟수 안내. 숫자만 있으면 쓴 횟수인지 남은
/// 횟수인지 알 수 없어서 문장 추가 화면과 같은 말로 적는다(5차).
/// 단어를 아직 안 적어서 채울 수 없을 때(5차 474, 사용자가 헷갈렸다).
///
/// 단추가 흐린데 까닭이 없어서, 쓸 수 없는 기능인 줄 알았다. 문장 화면과
/// 같은 꼴로 말한다(5차 475).
final String wordFillNeedsWordHint = assistNeedsTextHint('단어');

/// 오늘 횟수를 다 썼는지(5차 473).
///
/// 다 썼으면 단추를 눌리지 않게 두고 까닭을 미리 보여 준다. 전에는 눌러
/// 보고서야 "다 썼어요"를 알았다.
/// 뜻·발음 채우기 단추 아래 설명(5차 472).
///
/// 뜻·발음과 예문은 쓰임이 다르다. 뜻·발음은 한 번 채우면 끝이고, 예문은
/// 여러 개를 더 받는다. 그래서 단추를 나누고 각자 제 자리에 둔다.
const String wordFillBasicsHint = '한 번만 채우면 돼요';

/// 예문 채우기 단추 아래 설명(5차 472).
const String wordFillExamplesHint = '겹치지 않는 예문을 받아요';

/// 뜻과 발음이 이미 다 차 있을 때(5차 525).
///
/// 고치기 시트는 이때 서버를 부르지 않고 돌아서는데, 까닭은 시트 맨 아래
/// _notice에만 적었다. 단추는 파랗게 켜진 채라, 눌러도 아무 일이 없는
/// 것처럼 보였다(506·515·519에서 고친 것과 같은 결함).
/// 문장 추가 화면도 같은 말을 쓴다(526).
const String wordFillBasicsDoneHint = assistBasicsDoneMessage;

String wordAssistUsageLabel({
  required int? used,
  required int? limit,
  bool failed = false,
}) {
  final label = assistUsageLabel(used: used, limit: limit);
  if (label != null) return label;
  // 서버가 횟수를 알려 주지 않으면 아무 말도 하지 않는다. 전에는 '확인
  // 중…'이 그대로 남아 고장난 것처럼 보였다.
  return failed ? '' : assistUsageLoadingLabel;
}

/// 복습 답 버튼 하나와 그 아래 '며칠 뒤에 다시 나오는지'.
class _RatingChoice extends StatelessWidget {
  const _RatingChoice({
    required this.label,
    required this.nextLabel,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final String nextLabel;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 단추와 아래 글을 한 마디로 읽힌다('알아요, 내일'). 따로 두면 화면 읽기가
    // 단추 셋을 다 읽은 뒤에야 '오늘, 내일, 4일 뒤'를 읽어 어느 단추의 날인지
    // 알 수 없었다(손님 눈 목록 3 '머'). 그냥 합치면 '내일, 알아요'로 거꾸로
    // 읽혀서 이름을 직접 준다.
    return Semantics(
      container: true,
      button: true,
      label: '$label, $nextLabel',
      onTap: onPressed,
      excludeSemantics: true,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        child,
        const SizedBox(height: 4),
        Text(
          nextLabel,
          key: ValueKey('review-next-$label'),
          style:
              context.texts.labelSmall.copyWith(color: colors.onSurfaceVariant),
        ),
      ]),
    );
  }
}

/// 복습 창 안에 잠시 띄우는 알림 한 줄(2026-12-14). 누르면 지운다.
/// 단어 복습과 문장 복습이 같이 쓴다.
class ReviewSheetNotice extends StatelessWidget {
  const ReviewSheetNotice({
    super.key,
    required this.text,
    required this.onTap,
    this.noticeKey,
  });

  final String text;
  final VoidCallback onTap;
  final Key? noticeKey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(text,
                  key: noticeKey,
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall
                      .copyWith(color: colors.onSurfaceVariant)),
            ),
            VoiceDownloadButton(notice: text),
          ],
        ),
      ),
    );
  }
}

/// 한 판을 마친 화면의 '20개 더 하기'. 문장 복습과 단어 복습이 같이 쓴다.
class ReviewNextBatchButton extends StatelessWidget {
  const ReviewNextBatchButton({
    super.key,
    required this.count,
    required this.primary,
    required this.onPressed,
  });

  /// 다음 판의 장 수.
  final int count;

  /// 채운 단추로 그릴지. '다시' 고른 것이 남았으면 그쪽이 먼저라 테두리로 둔다.
  final bool primary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(48);
    final label = Text('$count개 더 하기');
    return SizedBox(
      width: double.infinity,
      child: primary
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(minimumSize: size),
              child: label)
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(minimumSize: size),
              child: label),
    );
  }
}

/// 복습 등급 단추 글자. 큰 글꼴 + 디스플레이 가장 크게(약 316dp)에서 '알아/요',
/// '쉬워/요'로 글자 가운데서 줄이 갈렸다(안드로이드 점검 69번, 12-21). 한 줄로
/// 두고 넘칠 때만 줄인다. 문장 복습 창도 같은 것을 쓴다.
class ReviewButtonLabel extends StatelessWidget {
  const ReviewButtonLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1),
      );
}
