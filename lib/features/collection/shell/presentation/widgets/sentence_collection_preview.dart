import 'package:parrokit/data/models/user.dart' show guestAccountId;
import 'package:parrokit/features/settings/more/presentation/sections/more_assist_buttons.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';
import 'package:parrokit/core/shared/utils/server_clock.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/wait_once.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/starter_sentences_sheet.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/content/assist_error_note.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/notice_state.dart';
import 'package:parrokit/features/collection/shared/shared_sentence_stats.dart';
import 'package:parrokit/core/shared/utils/optional_field_label.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'package:parrokit/core/content/shared_sentence_match.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/copyable_area.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/core/shared/widgets/wrapping_header.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/review_split.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/core/shared/widgets/assist_fill_button.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:parrokit/core/shared/utils/audio_focus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:parrokit/core/content/sentence_import_plan.dart';
import 'package:parrokit/core/content/sentence_transfer.dart';
import 'package:parrokit/core/content/sentence_url_import.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
import 'package:parrokit/core/state/parrot_level_grant.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/state/practice_reward_grant.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/speech/presentation/speech_practice_view.dart';
import 'package:parrokit/core/speech/phrase_recognizer.dart';
import 'package:parrokit/core/speech/presentation/my_voice_row.dart';
import 'package:parrokit/core/shared/widgets/sentence_affinity_bar.dart';
import 'clip_sentence_matches_section.dart';
import 'package:parrokit/features/collection/library/presentation/widgets/swipe_action_tile.dart';
import '../open_shared_sentences.dart';
import 'sentence_ask_sheet.dart';
import 'sentence_import_method_dialog.dart';
import 'sentence_import_sheet.dart';
import 'word_pick_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/features/collection/shared/collection_tokens.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/app_empty_state.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/core/shared/widgets/sentence_topic_chips.dart';
import 'package:parrokit/core/shared/widgets/switch_language_chips.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/subtitle_file_reader.dart';
import 'package:parrokit/features/community/shared/presentation/community_write_gate.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/utils/study_share.dart';
import 'package:parrokit/core/content/remove_my_sentence.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_block_actions.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_report_actions.dart';
import 'share_my_sentence_sheet.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/widgets/author_avatar.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/utils/sentence_age_label.dart';
import 'package:parrokit/core/shared/widgets/tiered_header.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/pick_delete_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_filter_row.dart';
import 'collection_header_slot.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';

/// 둘러보기에 공유할 수 없는 문장이면 그 이유, 공유할 수 있으면 null.
///
/// 카드 메뉴(`_MySentenceTile._canPublish`)와 상세 시트(`publishBlockedReason`)가
/// 같은 기준을 저마다 손으로 적고 있었다(정리 잡 반복 822). 내가 등록한
/// 문장(`my-`)만, 글쓴이가 비었거나 나일 때만 공유한다. 로그인 여부는 부르는
/// 쪽이 따로 본다(카드는 숨기고, 시트는 공유를 누를 때 막는다).
String? sentencePublishBlockedReason({
  required String sentenceId,
  required String authorId,
  required String accountId,
  required bool hasRepository,
}) {
  if (!hasRepository) return '지금은 공유 기능을 쓸 수 없어요.';
  if (!sentenceId.startsWith('my-')) {
    return '기본 문장은 공유할 수 없어요. 내가 등록한 문장만 공유할 수 있어요.';
  }
  if (authorId.isNotEmpty && authorId != accountId) {
    return '다른 사람이 만든 문장은 공유할 수 없어요.';
  }
  return null;
}

class SentenceCollectionPreview extends StatefulWidget {
  const SentenceCollectionPreview({
    super.key,
    this.repository,
    this.urlFetcher,
    this.exploreOnly = false,
    this.headerSlot,
    this.topicChip,
    this.onAdded,
  });

  /// 언어·주제 줄과 둘러보기 줄을 보관함 머리줄로 올려 둘 자리(5차 336).
  /// 비우면 예전처럼 이 화면 목록 안에 둔다(둘러보기 전용 화면).
  final CollectionHeaderSlot? headerSlot;

  /// 고른 주제 칩을 바깥과 나눠 쓸 자리. 보관함의 추가 단추가 보던 주제로 창을
  /// 연다. 비우면 이 화면이 스스로 들고 있는다.
  final ValueNotifier<String>? topicChip;

  /// 새 문장이 내 문장 맨 위에 들었을 때. 보관함이 그 자리까지 올린다.
  final VoidCallback? onAdded;

  /// true면 둘러보기 목록으로 그린다(커뮤니티 문장 탭, 5차 340).
  /// false면 보관함 문장 탭: 위에 둘러보기 한 줄, 아래 내 문장 목록.
  /// 전에는 한 화면 안에서 "내 문장 / 둘러보기" 탭으로 바꿔 봤다.
  final bool exploreOnly;

  /// 주소에서 파일을 내려받는 함수. 비우면 실제로 내려받는다.
  final Future<Uint8List> Function(Uri uri)? urlFetcher;

  /// 둘러보기 공개 문장 저장소. 비우면 Firestore를 쓴다.
  final SharedSentenceRepository? repository;

  @override
  State<SentenceCollectionPreview> createState() =>
      _SentenceCollectionPreviewState();
}

class _SentenceCollectionPreviewState extends State<SentenceCollectionPreview>
    with NewDayOnResume, RefreshAfterAway {
  bool get explore => widget.exploreOnly;

  /// 지난번에 불러왔을 때 공유된 문장이 하나도 없던 언어들. 앱이 켜져 있는
  /// 동안만 기억한다. 그런 언어는 다시 불러오는 동안에도 둘러보기 줄의 자리를
  /// 잡지 않는다.
  static final Set<String> _languagesWithoutShared = {};

  final _swipeKeys = <String, GlobalKey<SwipeActionTileState>>{};

  /// 둘러보기 화면의 공유 문장 정렬. true면 좋아요 순, false면 최신 순.
  bool sortPopular = true;
  String language = AppConfig.homeLanguage;
  late final _topicChip =
      widget.topicChip ?? ValueNotifier<String>(allSentenceTopics);

  /// 고른 칩. 주제와 '좋아요'는 내 문장과 둘러보기를 함께, '메모'는 내 문장만
  /// 거른다.
  String get category => _topicChip.value;
  set category(String value) => _topicChip.value = value;

  bool _hasMemo(DefaultConversationSentence sentence) =>
      (activities[sentence.id]?.memo ?? '').isNotEmpty;

  /// 복습에서 뺀 문장인지.
  bool _isResting(DefaultConversationSentence sentence) =>
      sentenceReviews[sentence.id]?.resting ?? false;

  List<DefaultConversationSentence> _lowScored(
      List<DefaultConversationSentence> sentences) {
    final scored = [
      for (final (i, s) in sentences.indexed)
        if (lowScores[s.id] case final score?) (score, i, s)
    ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final (_, _, s) in scored) s];
  }

  bool _isLiked(DefaultConversationSentence sentence) =>
      activities[sentence.id]?.liked ?? false;
  String accountId = 'guest';

  /// 지금 둘러보기에 공개 중인 내 문장 id들('공유 중' 칩, 5차).
  Set<String> publishedIds = <String>{};
  bool loadedOnce = false;
  List<DefaultConversationSentence> mine = [];

  /// 이 계정의 문장을 다 읽었는지. 읽기 전에 '문장이 없어요'가 번쩍이지 않게 한다.
  bool mineLoaded = false;

  /// 처음 읽다가 실패했는지. 그때는 돌아가는 표시를 거둔다(끝없이 돌지 않게).
  bool mineLoadFailed = false;
  Map<String, SentenceActivity> activities = {};

  /// 마지막으로 따라 말한 점수가 80점 아래인 문장과 그 점수.
  Map<String, int> lowScores = {};

  /// 문장 복습 기록(2026-12-02, "문장도 단어처럼 복습"). 오늘 볼 문장을 센다.
  Map<String, WordReview> sentenceReviews = {};
  String authorName = '';

  /// 둘러보기에 공개된 문장.
  List<SharedSentence> shared = [];
  bool sharedLoading = true;
  bool sharedFailed = false;
  SharedSentenceRepository? _repository;

  SharedSentenceRepository? get repository =>
      // 만드는 일은 shared_sentence_repository.dart 한 곳에 있다(반복 112).
      // Firebase가 준비되지 않았으면 둘러보기는 비어 있는 채로 둔다.
      _repository ??= sharedSentenceRepositoryOrNull(widget.repository);

  @override
  void initState() {
    super.initState();
    SentenceActivityStore.revision.addListener(reload);
    // 좋아요·친밀도·메모처럼 목록 자체는 그대로인 변화. 전에는 듣지 않아서,
    // 상세에서 하트를 눌러도 목록은 앱을 다시 켤 때까지 그대로였다(5차).
    SentenceActivityStore.activityRevision.addListener(reloadActivities);
    SharedSentenceRepository.revision.addListener(reloadSharedQuietly);
    SentenceReviewStore.revision.addListener(reloadReviews);
    PracticeLogStore.revision.addListener(reloadLowScores);
    AppConfig.learningLanguage.addListener(followLanguage);
    _topicChip.addListener(_onTopicChip);
  }

  void _onTopicChip() => setState(() {});

  /// 고른 학습 언어로 바꾼다. 여기서 골라도, 옆 단어 탭에서 골라도 온다.
  void followLanguage() {
    if (language == AppConfig.homeLanguage) return;
    setState(() => language = AppConfig.homeLanguage);
    if (loadedOnce) loadShared();
  }

  /// 문장 복습 기록만 다시 읽는다(복습 창에서 답할 때마다 오른다).
  Future<void> reloadReviews() async {
    final requested = accountId;
    try {
      final loaded = await SentenceReviewStore.loadAll(requested);
      if (!mounted || requested != accountId) return;
      setState(() => sentenceReviews = loaded);
    } catch (_) {
      // 못 읽으면 지금 값을 그대로 둔다.
    }
  }

  Future<void> reloadLowScores() async {
    if (explore) return;
    final requested = accountId;
    try {
      final log = await PracticeLogStore.load(requested);
      if (!mounted || requested != accountId) return;
      setState(() => lowScores = PracticeLogSummary.build(log).lowScores);
    } catch (_) {
      // 못 읽으면 지금 값을 그대로 둔다.
    }
  }

  /// 오늘 다시 볼 문장으로 복습 창을 연다.
  Future<void> startSentenceReview(
      List<DefaultConversationSentence> due) async {
    await openSentenceReview(context,
        accountId: accountId, due: due, reviews: sentenceReviews);
  }

  /// 상세 창은 열 때의 문장을 들고 있다. 창에서 누른 하트까지 든 지금 값.
  SharedSentence _now(SharedSentence sentence) =>
      shared.where((item) => item.id == sentence.id).firstOrNull ?? sentence;

  /// 문장 목록은 그대로 두고 활동 기록만 다시 읽는다.
  Future<void> reloadActivities() async {
    final requested = accountId;
    try {
      final loaded = await SentenceActivityStore.loadAll(requested);
      if (!mounted || requested != accountId) return;
      setState(() => activities = loaded);
    } catch (_) {
      // 못 읽으면 지금 값을 그대로 둔다.
    }
  }

  /// 공개·공개 취소·공개한 문장 삭제가 있으면 둘러보기 목록을 조용히 다시 읽는다.
  void reloadSharedQuietly() {
    if (loadedOnce) loadShared(silent: true);
    unawaited(loadPublishedIds());
  }

  /// 내 문장 목록에 '공유 중' 칩을 붙이려고 읽는다(5차, 사용자 요청).
  Future<void> loadPublishedIds() async {
    final requested = accountId;
    try {
      final ids = await MySentenceStore.publishedIds(requested);
      if (!mounted || requested != accountId) return;
      setState(() => publishedIds = ids);
    } catch (_) {
      // 못 읽으면 칩만 안 보인다.
    }
  }

  @override
  void dispose() {
    SentenceActivityStore.revision.removeListener(reload);
    SentenceActivityStore.activityRevision.removeListener(reloadActivities);
    SharedSentenceRepository.revision.removeListener(reloadSharedQuietly);
    SentenceReviewStore.revision.removeListener(reloadReviews);
    PracticeLogStore.revision.removeListener(reloadLowScores);
    AppConfig.learningLanguage.removeListener(followLanguage);
    _topicChip.removeListener(_onTopicChip);
    if (widget.topicChip == null) _topicChip.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    final requested = accountId;
    try {
      // 목록과 같이 묻는다. 목록을 못 읽으면 기다리는 사람이 없다.
      Future<Set<String>>? asked = MySentenceStore.publishedIds(requested)
        ..ignore();
      await for (final list
          in MySentenceStore.loadInSteps(requested, empty: !mineLoaded)) {
        final results = await Future.wait([
          SentenceActivityStore.loadAll(requested),
          asked ?? MySentenceStore.publishedIds(requested),
          SentenceReviewStore.loadAll(requested),
        ]);
        asked = null;
        if (!mounted || requested != accountId) return;
        setState(() {
          mine = list;
          mineLoaded = true;
          mineLoadFailed = false;
          activities = results[0] as Map<String, SentenceActivity>;
          publishedIds = results[1] as Set<String>;
          sentenceReviews = results[2] as Map<String, WordReview>;
        });
      }
    } catch (_) {
      // 읽지 못하면 기본 문장만 보여준다.
      if (mounted && requested == accountId) {
        setState(() => mineLoadFailed = true);
      }
    }
  }

  /// 당겨서 새로고침하거나 새로고침 버튼을 눌렀을 때. 목록을 비우지 않고 내 문장 저장 상태도 다시 읽는다.
  Future<void> refreshExplore() async {
    await Future.wait([reload(), loadShared(silent: true)]);
  }

  @override
  void refreshAfterAway() {
    if (explore && loadedOnce) loadShared(silent: true, notifyFailure: false);
  }

  Future<void> loadShared({
    bool silent = false,
    bool notifyFailure = true,
  }) async {
    final repo = repository;
    final requestedLanguage = language;
    final requestedAccount = accountId;
    if (repo == null) {
      setState(() {
        sharedLoading = false;
        sharedFailed = true;
      });
      return;
    }
    if (!silent) {
      setState(() {
        sharedLoading = true;
        sharedFailed = false;
      });
    }
    try {
      final list = await repo.list(
        language: requestedLanguage,
        viewerId: requestedAccount == 'guest' ? '' : requestedAccount,
      );
      if (!mounted ||
          requestedLanguage != language ||
          requestedAccount != accountId) {
        return;
      }
      setState(() {
        shared = list;
        sharedLoading = false;
        sharedFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (silent && shared.isNotEmpty) {
        // 새로고침에 실패해도 보던 목록은 그대로 둔다.
        if (notifyFailure) toast('새로고침하지 못했어요. 다시 시도해 주세요.');
        return;
      }
      setState(() {
        sharedLoading = false;
        sharedFailed = true;
      });
    }
  }

  /// 둘러보기 문장의 좋아요를 바로 반영하고, 저장에 실패하면 되돌린 뒤 예외를 던진다.
  Future<void> setSharedLiked(SharedSentence sentence, bool liked) async {
    final repo = repository;
    if (repo == null || accountId == 'guest') {
      toast(likeNeedsLoginMessage);
      throw StateError('not signed in');
    }
    void apply(bool value) => setState(() {
          shared = [
            for (final item in shared)
              if (item.id == sentence.id)
                item.copyWith(
                  liked: value,
                  likeCount: item.likeCount +
                      (value == item.liked ? 0 : (value ? 1 : -1)),
                )
              else
                item,
          ];
        });
    apply(liked);
    try {
      await repo.setLiked(
          sharedId: sentence.id, viewerId: accountId, liked: liked);
    } catch (_) {
      if (mounted) {
        apply(!liked);
        toast(likeFailedMessage);
      }
      rethrow;
    }
  }

  void toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 이 공개 문장과 같은 내 문장. 내가 올린 문장(같은 문서)이거나, 저장한 사본이거나,
  /// 같은 언어에 같은 문장이면 저장한 것으로 본다. 없으면 null.
  DefaultConversationSentence? savedCopyOf(SharedSentence sentence) =>
      savedCopyOfShared(mine, sentence);

  /// 루틴·횟수 기록에 쓰는 문장 id. 저장했으면 내 문장의 id, 아니면 공개 문장의 id.
  String communityId(SharedSentence sentence) =>
      savedCopyOf(sentence)?.id ?? sentence.id;

  bool isSaved(SharedSentence sentence) => savedCopyOf(sentence) != null;

  /// 내가 올린 공개 문장. 공개 문장과 내 문장이 같은 문서라서 저장 해제로 지우지 않는다.
  bool isMine(SharedSentence sentence) =>
      accountId != 'guest' && sentence.authorId == accountId;

  bool isParrotActive(SharedSentence sentence) =>
      isSaved(sentence) &&
      (activities[communityId(sentence)]?.routineEnabled ?? true);

  /// 가져간 사람 수를 올린다. 세지 못해도 저장은 그대로 두고 조용히 넘어간다.
  Future<void> countImport(SharedSentence sentence) async {
    final repo = repository;
    if (repo == null || accountId == 'guest' || isMine(sentence)) return;
    try {
      final counted = await repo.recordImport(
        sharedId: sentence.id,
        viewerId: accountId,
      );
      if (!counted || !mounted) return;
      setState(() {
        shared = [
          for (final item in shared)
            if (item.id == sentence.id)
              item.copyWith(importCount: item.importCount + 1)
            else
              item,
        ];
      });
    } catch (_) {/* 가져온 수만 못 올리고 문장은 저장돼 있다. */}
  }

  Future<void> toggleSave(SharedSentence sentence) async {
    try {
      if (isSaved(sentence)) {
        if (isMine(sentence)) {
          toast(sentenceIsMineMessage);
          return;
        }
        await removeMySentence(
          ScaffoldMessenger.of(context),
          accountId: accountId,
          sentence: savedCopyOf(sentence)!,
          message: sentenceRemovedFromMineMessage,
          onRestored: reload,
        );
        await reload();
      } else {
        final added = await MySentenceStore.add(
          accountId,
          language: sentence.language,
          text: sentence.text,
          translation: sentence.translation,
          pronunciation: sentence.pronunciation,
          topic: sentence.topic,
          author: sentence.authorName,
          authorId: sentence.authorId,
          sourceSharedId: sentence.id,
        );
        // 가져간 수는 서버가 답해야 끝난다. 기다리면 인터넷이 없을 때 저장해 놓고도
        // 한참 아무 말이 없다.
        if (added) unawaited(countImport(sentence));
        await keepSharedLike(accountId, _now(sentence));
        if (mounted) toast(sentenceSavedToMineMessage);
        // 로그인하지 않은 기기 저장은 알림이 없어서 직접 다시 읽어 카드 표시를 바꾼다.
        await reload();
      }
    } catch (_) {
      if (mounted) toast(saveFailedMessage);
    }
  }

  /// 둘러보기 문장의 상세. 아직 저장하지 않았어도 열 수 있다.
  Future<void> openCommunityDetails(SharedSentence sentence) =>
      showSentenceDetails(
        context,
        accountId: accountId,
        saved: isSaved(sentence),
        repository: repository,
        authorName: authorName,
        shared: sentence,
        onSharedLike: (liked) => setSharedLiked(sentence, liked),
        onSaveShared: () => toggleSave(sentence),
        sentence: DefaultConversationSentence(
          id: communityId(sentence),
          language: sentence.language,
          text: sentence.text,
          translation: sentence.translation,
          pronunciation: sentence.pronunciation,
          topic: sentence.topic,
          author: sentence.authorName,
          authorId: sentence.authorId,
        ),
      );

  Future<void> toggleParrot(SharedSentence sentence) async {
    try {
      if (!isSaved(sentence)) {
        final added = await MySentenceStore.add(
          accountId,
          language: sentence.language,
          text: sentence.text,
          translation: sentence.translation,
          pronunciation: sentence.pronunciation,
          topic: sentence.topic,
          author: sentence.authorName,
          authorId: sentence.authorId,
          sourceSharedId: sentence.id,
        );
        if (added) unawaited(countImport(sentence));
        await keepSharedLike(accountId, _now(sentence));
        // 저장하면 내 문장에 새 id가 생기니, 그 id로 루틴을 켠다.
        final saved = await MySentenceStore.findByText(
            accountId, sentence.language, sentence.text);
        if (saved != null) {
          await SentenceActivityStore.setRoutineEnabled(
              accountId, saved.id, true);
        }
        if (mounted) toast('앵무새에게 보냈어요.');
        await reload();
        return;
      }
      final next = !isParrotActive(sentence);
      await SentenceActivityStore.setRoutineEnabled(
          accountId, communityId(sentence), next);
      if (mounted) toast(next ? '앵무새가 다시 말해줘요.' : '앵무새 루틴에서 뺐어요.');
    } catch (_) {
      if (mounted) toast(settingsSaveFailedMessage);
    }
  }

  Future<void> addMySentence() async {
    try {
      final result = await addSentenceFlow(
        context,
        accountId: accountId,
        language: language,
        initialTopic: topicForNewSentence(category),
      );
      if (!mounted || result == null) return;
      category = chipShowing(category, result.sentence.topic);
      // 목록 맨 위에 바로 보인다. 저장했다고 또 말하지 않는다.
      if (result.added && result.sentence.language == language) {
        widget.onAdded?.call();
        return;
      }
      toast(sentenceAddedMessage(
          added: result.added,
          updated: result.updated,
          language: result.sentence.language,
          current: language));
    } catch (_) {
      if (mounted) toast(sentenceSaveFailedMessage);
    }
  }

  /// 내 문장(가져온 문장 포함, 모든 언어)을 CSV나 엑셀(xlsx) 파일로 내보낸다.
  /// 내보낼 파일 모양을 먼저 고르게 한다(5차 344, 사용자 요청).
  Future<void> exportSentences() async {
    if (mine.isEmpty) {
      toast('내보낼 문장이 없어요.');
      return;
    }
    final xlsx = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('export-format-dialog'),
        title: const Text('어떤 파일로 내보낼까요?'),
        content: const Text('둘 다 같은 양식이에요. 엑셀에서 바로 열려면 엑셀(xlsx), '
            '다른 앱에서도 두루 쓰려면 CSV를 고르세요.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          TextButton(
              key: const ValueKey('export-csv'),
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CSV')),
          FilledButton(
              key: const ValueKey('export-xlsx'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('엑셀(xlsx)')),
        ],
      ),
    );
    if (xlsx == null || !mounted) return;
    await exportMySentences(xlsx: xlsx);
  }

  Future<void> exportMySentences({required bool xlsx}) async {
    if (mine.isEmpty) {
      toast('내보낼 문장이 없어요.');
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final file =
          File('${dir.path}/parrokit_sentences.${xlsx ? 'xlsx' : 'csv'}');
      if (xlsx) {
        await file.writeAsBytes(SentenceTransfer.exportXlsx(mine));
      } else {
        await file.writeAsString(SentenceTransfer.exportCsv(mine));
      }
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        title: 'Parrokit 내 문장',
      ));
    } catch (e) {
      if (mounted) {
        toast(userErrorMessage(e, fallback: '문장을 내보내지 못했어요. 다시 시도해 주세요.'));
      }
    }
  }

  /// CSV나 엑셀(xlsx) 파일에서 문장을 가져온다. 원문만 있으면 되고 뜻은 있으면 함께 넣는다.
  /// 언어 열이 없거나 비어 있으면 지금 고른 언어로 들어가고, 이미 있는 문장은 건너뛴다.
  Future<void> importMySentences() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'xlsx', 'tsv', 'txt'],
        withData: true,
      );
      final file = picked?.files.single;
      final bytes = file?.bytes;
      if (file == null || bytes == null) return;
      await saveImported(
          SentenceTransfer.parse(await _readable(bytes), file.name));
    } on FormatException {
      if (mounted) toast('파일을 읽지 못했어요. 문장, 뜻 열이 있는 CSV나 엑셀 파일인지 확인해 주세요.');
    } catch (_) {
      if (mounted) toast('문장을 가져오지 못했어요. 다시 시도해 주세요.');
    }
  }

  /// 옛 한국어 글자표나 유니코드 텍스트로 저장한 CSV를 읽을 수 있게 바꾼다.
  /// 엑셀에서 그냥 'CSV'로 저장하면 그렇게 나온다. xlsx(`PK`)는 그대로 둔다.
  Future<Uint8List> _readable(Uint8List bytes) async {
    if (bytes.length > 1 && bytes[0] == 0x50 && bytes[1] == 0x4B) return bytes;
    final text = await decodeSubtitle(bytes);
    if (text == null) throw const FormatException('unknown encoding');
    return utf8.encode(text);
  }

  /// 여러 문장을 골라 한 번에 지운다. [sentences]는 지금 보이는 목록이다.
  Future<void> pickAndDelete(List<DefaultConversationSentence> sentences) {
    final owner = accountId;
    return showPickDeleteSheet(
      context,
      noun: '문장',
      lost: '연습 기록과 메모',
      items: [
        for (final s in sentences)
          PickDeleteItem(
            id: s.id,
            title: s.text,
            detail: s.translation,
            addedAt: s.addedAt,
            shared: publishedIds.contains(s.id),
          ),
      ],
      remove: (ids) => MySentenceStore.removeMany(owner, ids),
      restore: (ids) => MySentenceStore.restoreMany(
          owner, sentences.where((s) => ids.contains(s.id)).toList()),
      sharedUndone: sharedSentenceRestoredMessage,
    );
  }

  /// 여러 문장을 골라 한 번에 주제를 붙인다. 파일로 한꺼번에 들여온 문장은 하나씩
  /// 고쳐서는 나눌 수 없다. [sentences]는 지금 보이는 목록이다.
  Future<void> pickTopics(List<DefaultConversationSentence> sentences) {
    final owner = accountId;
    return showPickTopicSheet(
      context,
      items: [
        for (final s in sentences)
          PickDeleteItem(
            id: s.id,
            title: s.text,
            detail: [
              if (s.topic != myOwnSentenceTopic) s.topic,
              if (s.translation.trim().isNotEmpty) s.translation,
            ].join(' · '),
            addedAt: s.addedAt,
          ),
      ],
      before: {for (final s in sentences) s.id: s.topic},
      apply: (topics) => MySentenceStore.setTopics(owner, topics),
    );
  }

  NavigatorState? _progressNavigator;

  /// 가져오는 동안 닫을 수 없는 진행 창을 띄운다. 끝나면 [hideImportProgress]로 닫는다.
  /// 창은 맨 위(루트) 내비게이터에 뜨므로, 닫을 때도 같은 내비게이터를 써야 화면이 같이 닫히지 않는다.
  void showImportProgress(ValueNotifier<_ImportProgress> progress) {
    if (!mounted || _progressNavigator != null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    _progressNavigator = navigator;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) => _ImportProgressDialog(progress: progress),
    );
  }

  void hideImportProgress() {
    final navigator = _progressNavigator;
    if (navigator == null) return;
    _progressNavigator = null;
    if (navigator.mounted) navigator.pop();
  }

  /// 가져오지 못한 주소. 창을 다시 열 때 주소 칸에 그대로 보여 준다 - 받다가
  /// 실패하면 창은 이미 닫혀 있어, 전에는 주소를 처음부터 다시 적어야 했다
  /// (손님 눈 목록 8 '누', 12-24 에뮬레이터).
  String _failedImportUrl = '';

  /// CSV·엑셀 가져오기 창을 열고, 고른 방법(파일 또는 주소)으로 가져온다.
  Future<void> importSentences() async {
    final source = await showDialog<SentenceImportSource>(
      context: context,
      builder: (context) =>
          SentenceImportMethodDialog(initialUrl: _failedImportUrl),
    );
    if (source == null || !mounted) return;
    final url = source.url;
    if (url == null) {
      await importMySentences();
    } else {
      await importFromUrl(url);
    }
  }

  /// 입력한 주소의 CSV·엑셀 파일을 내려받아 가져온다.
  Future<void> importFromUrl(String input) async {
    try {
      final uri = SentenceUrlImport.downloadUri(input);
      final progress = ValueNotifier<_ImportProgress>(
          const _ImportProgress('주소에서 파일을 받는 중이에요…'));
      Uint8List bytes;
      try {
        showImportProgress(progress);
        bytes = await (widget.urlFetcher ?? SentenceUrlImport.fetch)(uri);
      } finally {
        hideImportProgress();
        progress.dispose();
      }
      if (!mounted) return;
      final items = SentenceTransfer.parseDownloaded(await _readable(bytes));
      if (!mounted) return;
      _failedImportUrl = '';
      await saveImported(items);
    } on SentenceUrlException catch (e) {
      _failedImportUrl = input;
      if (mounted) toast(e.message);
    } on FormatException {
      _failedImportUrl = input;
      if (mounted) toast('파일을 읽지 못했어요. 누구나 볼 수 있는 CSV·엑셀 파일 주소인지 확인해 주세요.');
    } catch (_) {
      _failedImportUrl = input;
      if (mounted) toast('주소에서 파일을 내려받지 못했어요. 주소와 공개 설정을 확인해 주세요.');
    }
  }

  /// 가져올 문장을 바로 등록하지 않고 목록 시트로 먼저 보여준다.
  /// 고른 문장만 옮기고, 끝나면 완료하거나 취소(되돌리기)할 수 있다.
  Future<void> saveImported(List<ImportedSentence> items) async {
    if (items.isEmpty) {
      toast('가져올 문장이 없어요.');
      return;
    }
    items = tidyImported(items, saved: mine, language: language);
    // 겹치는지 볼 목록은 한 번만 읽는다. 되돌렸으면 다시 읽는다.
    Set<String>? seen;
    var edited = false;
    final owner = accountId;
    try {
      final result = await showSentenceImportSheet(
        context,
        items: items,
        defaultLanguage: language,
        existingKeys: {
          for (final item in mine) sentenceImportKey(item.language, item.text),
        },
        addSome: (part) async => MySentenceStore.addPart(
          owner,
          [
            for (final item in part)
              DefaultConversationSentence(
                id: '',
                language: item.language,
                text: item.text,
                translation: item.translation,
                pronunciation: item.pronunciation,
                topic: item.topic.isEmpty
                    ? topicForNewSentence(category)
                    : item.topic,
                author: authorName,
              ),
          ],
          seen ??= await MySentenceStore.keysNow(owner),
        ),
        removeSome: (ids) async {
          await MySentenceStore.removeMany(owner, ids);
          seen = null;
        },
        edits: planImportEdits(items, mine),
        editSome: (changes) {
          edited = true;
          return MySentenceStore.updateMany(owner, {
            for (final MapEntry(key: id, value: change) in changes.entries)
              // 공개한 문장은 둘러보기에도 바뀐다. 고치기 창과 같이 막는다.
              if (!publishedIds.contains(id) ||
                  !hasObjectionableText([change.text, change.translation]))
                id: change,
          });
        },
      );
      // 목록과 홈이 다시 읽는다. 나눠 넣는 동안에는 올리지 않는다.
      if (edited) {
        MySentenceStore.notifyUpdated();
      } else if (seen != null) {
        SentenceActivityStore.revision.value++;
      }
      if (!mounted || result == null) return;
      toast('문장 ${importedCountMessage(
        added: result.added,
        edited: result.edited,
      )}');
    } catch (_) {
      if (mounted) toast('문장을 가져오지 못했어요. 다시 시도해 주세요.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final currentAccountId =
        context.watch<UserProvider?>()?.currentUser?.id ?? 'guest';
    authorName = context.watch<UserProvider?>()?.currentUser?.displayName ?? '';
    if (!loadedOnce || currentAccountId != accountId) {
      loadedOnce = true;
      mineLoaded = false;
      mineLoadFailed = false;
      accountId = currentAccountId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        reload();
        reloadLowScores();
        loadShared();
      });
    }
    // 최근에 추가한 문장이 맨 위에 온다. 기본으로 주던 예시 문장은 없앴다(5차).
    final languageSentences = mine
        .where((item) => item.language == language)
        .toList()
        .reversed
        .toList();
    final mySentences = switch (category) {
      allSentenceTopics => languageSentences,
      memoSentenceChip => languageSentences.where(_hasMemo).toList(),
      likedSentenceChip => languageSentences.where(_isLiked).toList(),
      reviewRestingLabel => languageSentences.where(_isResting).toList(),
      // 낮은 점수가 위로. 같은 점수끼리는 최근에 추가한 순이다.
      lowScoreSentenceChip => _lowScored(languageSentences),
      _ => languageSentences.where((item) => item.topic == category).toList(),
    };
    // 고른 주제에만 없는 것이면 다른 말을 한다.
    final emptyTopic = mySentences.isEmpty && languageSentences.isNotEmpty;
    final emptyMark = emptyTopic && isMarkChip(category);
    // 메모와 복습, 점수는 내 문장에만 있다. 둘러보기는 그대로 둔다.
    final sharedTopic = isMarkChip(category) && category != likedSentenceChip
        ? allSentenceTopics
        : category;
    final visibleShared = switch (sharedTopic) {
      allSentenceTopics => [...shared],
      likedSentenceChip => shared.where((item) => item.liked).toList(),
      _ => shared.where((item) => item.topic == sharedTopic).toList(),
    };
    if (explore && sortPopular) {
      visibleShared.sort((a, b) => b.likeCount.compareTo(a.likeCount));
    }
    final routineCount = mySentences
        .where((item) => activities[item.id]?.routineEnabled ?? true)
        .length;
    // 오늘 다시 볼 문장(2026-12-02). 단어 탭과 같은 덱을 띄운다. 둘러보기에는 없다.
    // 주제를 골랐으면 그 주제만 복습한다(손님 눈 목록 44 '노3', 12-27).
    final dueSentences = explore
        ? const <DefaultConversationSentence>[]
        : SentenceReviewStore.dueSentences(
            mySentences, sentenceReviews, DateTime.now());
    // 언어·주제 줄과 둘러보기 줄. 보관함 안에서는 머리줄로 올라가고(5차 336),
    // 둘러보기 전용 화면에서는 예전처럼 목록 맨 위에 둔다.
    final filterRow = SentenceFilterRow(
      language: language,
      category: category,
      // 단어 탭의 '뜻 없음'처럼 있을 때만 둔다. 고른 채 메모를 다 지워도 남겨
      // 두어, 왜 비었는지 알고 '전체'로 돌아가게 한다.
      categories: [
        sentenceCategories.first,
        if (!explore &&
            (category == lowScoreSentenceChip ||
                languageSentences.any((s) => lowScores.containsKey(s.id))))
          lowScoreSentenceChip,
        if (category == likedSentenceChip ||
            shared.any((item) => item.liked) ||
            (!explore && languageSentences.any(_isLiked)))
          likedSentenceChip,
        if (!explore &&
            (category == memoSentenceChip || languageSentences.any(_hasMemo)))
          memoSentenceChip,
        if (!explore &&
            (category == reviewRestingLabel ||
                languageSentences.any(_isResting)))
          reviewRestingLabel,
        ...sentenceCategories.skip(1),
      ],
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      onLanguageChanged: (value) {
        AppConfig.homeLanguage = value;
        unawaited(AppConfig.saveToPrefs());
      },
      onCategoryChanged: (value) => category = value,
    );
    final exploreRow = Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: _ExploreStrip(
        accountId: accountId,
        sentences: ([...visibleShared]
              ..sort((a, b) => b.likeCount.compareTo(a.likeCount)))
            .take(8)
            .toList(),
        loading: sharedLoading,
        failed: sharedFailed,
        onOpen: openCommunityDetails,
        onViewAll: () => openSharedSentences(context),
        onRetry: loadShared,
        emptyMessage: sharedSentencesEmptyMessage(
            category: sharedTopic, anyShared: shared.isNotEmpty),
      ),
    );
    // 둘러보기는 제목 + 카드 세 줄이라 158이다. 공유 문장이 없거나 못 불러오면
    // 한 줄 안내뿐인데 자리를 그대로 두어, 일본어·중국어에서는 화면 가운데가
    // 휑하게 비었다(안드로이드 점검 12-23).
    final exploreNoticeOnly =
        !sharedLoading && (sharedFailed || visibleShared.isEmpty);
    // 이 언어로 공유된 문장이 하나도 없으면 둘러보기 줄을 통째로 두지 않는다.
    // 전에는 제목과 '아직 공유된 문장이 없어요. 내 문장을 공유해 보세요.' 한 줄이
    // 남아 있었다 - 일본어·중국어에서는 늘 그랬다(에뮬레이터에서 봄, 12-28).
    // 주제로 걸러서 빈 것은 까닭을 적어야 해서 둔다. 못 불러온 것도 다시 불러올
    // 길이 있어야 해서 둔다.
    final noneShared = !sharedFailed && shared.isEmpty;
    if (!sharedLoading && !sharedFailed) {
      // 다음에 불러오는 동안 빈 자리를 잡아 둘지 정하려고 적어 둔다. 없던
      // 언어는 자리를 잡지 않아야 줄이 생겼다 사라지지 않는다.
      noneShared
          ? _languagesWithoutShared.add(language)
          : _languagesWithoutShared.remove(language);
    }
    final hideExplore = noneShared &&
        (!sharedLoading || _languagesWithoutShared.contains(language));
    final double exploreHeight = !exploreNoticeOnly
        ? 158
        : sharedFailed
            ? 112 // '다시 불러오기' 단추가 있다
            : 96;
    // 머리줄에 올리는 건 그리는 중이 아니라 그린 뒤에 한다.
    final slot = widget.headerSlot;
    if (slot != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        slot.put(
          // 언어·주제 54(여백 14 + 줄 40), 둘러보기 158(제목 + 카드 92 + 여백).
          heights: [54, if (!explore && !hideExplore) exploreHeight],
          // 큰 글자에서 글줄 수만큼 높인다.
          textLines: [1, if (!explore && !hideExplore) 4],
          build: (index) => index == 0 ? filterRow : exploreRow,
        );
      });
    }

    final list = RefreshIndicator(
        onRefresh: refreshExplore,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          key: const PageStorageKey('sentence-collection-preview'),
          slivers: [
            if (slot == null) ...[
              SliverPersistentHeader(
                floating: true,
                delegate: TieredHeaderDelegate(tiers: [
                  HeaderTier(height: 54, child: filterRow),
                ]),
              ),
              if (!explore && !hideExplore)
                SliverPersistentHeader(
                  floating: true,
                  delegate: TieredHeaderDelegate(tiers: [
                    HeaderTier(
                        height: exploreHeight, textLines: 4, child: exploreRow),
                  ]),
                ),
            ],
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 140),
              sliver: SliverList(
                  delegate: SliverChildListDelegate([
                if (explore) ...[
                  // 'Parrokit 제공' 문장 묶음 카드 셋은 뺐다(5차). '8문장 · 입문'처럼
                  // 보였지만 내용이 없는 자리표시라 눌러도 아무 일이 없었다(원칙 5).
                  // 실제 묶음이 생기면 이 자리에 다시 붙인다.
                  // 커뮤니티 '문장' 탭 안이라 큰 제목('공유된 문장')은 탭 이름과
                  // 겹쳤다(5차 343). 그 뒤 남겨 둔 안내 한 줄('저장해서 내 문장으로
                  // 연습해요')도 뺐다 - 카드의 책갈피 단추가 하는 말이다(군더더기
                  // 덜기, 12-28). 고르는 칩만 오른쪽에 둔다.
                  WrappingHeader(
                      spacing: 4,
                      runSpacing: 0,
                      leading: const [],
                      trailing: [
                        for (final (popular, label) in [
                          (true, '인기'),
                          (false, '최신')
                        ])
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: sortPopular == popular,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) =>
                                  setState(() => sortPopular = popular),
                            ),
                          ),
                        IconButton(
                            key: const ValueKey('refresh-shared'),
                            tooltip: '새로고침',
                            onPressed: sharedLoading ? null : refreshExplore,
                            icon: const Icon(Icons.refresh_rounded)),
                      ]),
                  const SizedBox(height: 10),
                  if (sharedLoading)
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()))
                  else if (sharedFailed)
                    _SharedMessage(
                        key: const ValueKey('shared-message'),
                        text: '공유된 문장을 불러오지 못했어요.',
                        actionLabel: '다시 불러오기',
                        onAction: loadShared)
                  else if (visibleShared.isEmpty)
                    // 빈 화면에서 바로 공유할 수 있게 한다. 전에는 안내만 있고
                    // 어디서 공유하는지 말하지 않았다(5차 343). 주제로 걸러
                    // 비었으면 공유가 아니라 주제를 되돌리는 게 갈 길이다(500).
                    _SharedMessage(
                        key: const ValueKey('shared-message'),
                        text: sharedSentencesEmptyMessage(
                            category: category, anyShared: shared.isNotEmpty),
                        actionLabel: shared.isEmpty
                            ? shareMySentenceLabel
                            : showAllSentencesLabel(category),
                        onAction: shared.isEmpty
                            ? () => showShareMySentenceSheet(context)
                            : () => category = allSentenceTopics)
                  else
                    ...visibleShared.map((sentence) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _SentenceCard(
                            sentence: sentence,
                            mine: sentence.authorId == accountId,
                            saved: isSaved(sentence),
                            active: isParrotActive(sentence),
                            onLike: () => unawaited(
                                setSharedLiked(sentence, !sentence.liked)
                                    .catchError((Object _) {})),
                            onSave: () => toggleSave(sentence),
                            onParrot: () => toggleParrot(sentence),
                            onOpen: () => openCommunityDetails(sentence),
                          ),
                        )),
                ] else ...[
                  // 좁고 글씨가 크면 오른쪽 것들을 아랫줄로 내린다. 전에는 한
                  // 줄(Row)이라 '문장 관리' 단추가 화면 밖으로 밀려나
                  // 누를 수 없었다(손님 눈 목록 10 '푸', 12-24).
                  WrappingHeader(spacing: 0, runSpacing: 0, leading: [
                    Text('내 문장', style: context.texts.titleLarge),
                    const SizedBox(width: 6),
                    // 읽는 중에는 '0'이라고 적지 않는다(손님 눈 목록 4 '버').
                    Text(mineLoaded ? '${mySentences.length}' : '',
                        style: context.texts.titleMedium
                            .copyWith(color: colors.onSurfaceVariant)),
                  ], trailing: [
                    // 전에는 "앵무새가 말할 문장 n개" 큰 배너가 따로 있었다.
                    // '앵무새 62'만 적으니 옆의 '내 문장 63'과 무슨 관계인지
                    // 알 수 없었다(5차). 몇 개 중 몇 개인지 함께 적는다.
                    // 수가 네 자리면 좁은 폰에서 아랫줄에 내려가도 메뉴 단추를
                    // 화면 밖으로 밀었다(손님 눈 목록 26 고2, 12-25). 줄인다.
                    // 다 켜져 있으면 옆의 '내 문장 N'과 같은 수라 적지 않는다
                    // (군더더기 덜기, 12-28). 하나라도 끄면 몇 개가 켜져 있는지 보인다.
                    if (mySentences.isNotEmpty &&
                        routineCount != mySentences.length)
                      Flexible(
                        child: Tooltip(
                          message: '홈 앵무새가 순서대로 말해줘요',
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child:
                                Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.record_voice_over_rounded,
                                  size: 16, color: colors.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text('앵무새 $routineCount/${mySentences.length}',
                                  style: context.texts.labelMedium.copyWith(
                                      color: colors.onSurfaceVariant)),
                            ]),
                          ),
                        ),
                      ),
                    IconButton(
                        tooltip: '문장 추가',
                        onPressed: addMySentence,
                        icon: const Icon(Icons.add_rounded)),
                    PopupMenuButton<String>(
                      tooltip: '문장 관리',
                      icon: const Icon(Icons.more_horiz_rounded),
                      // 가져오기·내보내기는 하나씩만 두고, 어떤 파일로 할지는
                      // 그다음에 고른다(5차 344, 사용자 요청).
                      onSelected: (value) => switch (value) {
                        'import' => importSentences(),
                        'pick-topic' => pickTopics(mySentences),
                        'pick-delete' => pickAndDelete(mySentences),
                        _ => exportSentences(),
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                            value: 'import',
                            child: ListTile(
                                leading: Icon(Icons.file_download_outlined),
                                title: Text('문장 가져오기'))),
                        const PopupMenuItem(
                            value: 'export',
                            child: ListTile(
                                leading: Icon(Icons.file_upload_outlined),
                                title: Text('문장 내보내기'))),
                        if (mySentences.isNotEmpty)
                          const PopupMenuItem(
                              value: 'pick-topic',
                              child: ListTile(
                                  leading: Icon(Icons.sell_outlined),
                                  title: Text(pickTopicLabel))),
                        if (mySentences.isNotEmpty)
                          const PopupMenuItem(
                              value: 'pick-delete',
                              child: ListTile(
                                  leading: Icon(Icons.delete_outline_rounded),
                                  title: Text(pickDeleteLabel))),
                      ],
                    ),
                  ]),
                  const SizedBox(height: 4),
                  // 처음 온 사람에게는 '내 문장 0' 아래가 텅 비어 있었다. 단어
                  // 탭과 같은 모양으로 채운다(안드로이드 점검 12-23).
                  if (!mineLoaded && !mineLoadFailed)
                    const Padding(
                      key: ValueKey('my-sentences-loading'),
                      padding: EdgeInsets.only(top: 48),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (mineLoaded && mySentences.isEmpty)
                    AppEmptyState(
                      key: const ValueKey('my-sentences-empty'),
                      icon: Icons.format_quote_rounded,
                      title: emptyTopic
                          ? noSentenceInTopicMessage(category)
                          : '아직 모은 문장이 없어요',
                      // 메모와 하트는 있는 문장에 남기는 것이라 문장을 추가할
                      // 일이 아니다.
                      actionLabel:
                          emptyMark ? showAllSentencesLabel(category) : '문장 추가',
                      onAction: emptyMark
                          ? () => category = allSentenceTopics
                          : addMySentence,
                      compact: true,
                    ),
                  if (mineLoaded && emptyTopic && !emptyMark)
                    Center(
                      child: TextButton(
                        key: const ValueKey('my-sentences-all-topics'),
                        onPressed: () => category = allSentenceTopics,
                        child: const Text(showAllSentenceTopicsLabel),
                      ),
                    ),
                  // 처음에 '건너뛰기'를 누른 사람이 다시 고를 길.
                  if (mineLoaded && languageSentences.isEmpty)
                    Center(
                      child: TextButton(
                        key: const ValueKey('my-sentences-starter'),
                        onPressed: () async {
                          final picked = await openStarterSentences(context,
                              accountId: accountId, language: language);
                          // 창에서 다른 언어를 골라 담았으면 그 언어를 보인다.
                          if (picked == null) return;
                          AppConfig.homeLanguage = picked;
                          await AppConfig.saveToPrefs();
                        },
                        child: const Text(firstSentencesLabel),
                      ),
                    ),
                  ...List.generate(mySentences.length, (index) {
                    final sentence = mySentences[index];
                    return Padding(
                      padding: EdgeInsets.zero,
                      child: _MySentenceTile(
                        sentence: sentence,
                        accountId: accountId,
                        activity:
                            activities[sentence.id] ?? const SentenceActivity(),
                        repository: repository,
                        authorName: authorName,
                        published: publishedIds.contains(sentence.id),
                        score: category == lowScoreSentenceChip
                            ? lowScores[sentence.id]
                            : null,
                        swipeKey: _swipeKeys.putIfAbsent(
                            sentence.id, GlobalKey<SwipeActionTileState>.new),
                      ),
                    );
                  }),
                ],
              ])),
            ),
          ],
        ));
    if (dueSentences.isEmpty) return list;
    return Stack(children: [
      list,
      // 오늘 다시 볼 문장 덱. 단어 탭과 같은 자리·같은 모양이다.
      ReviewDeckSlot(
        child: WordReviewDeck(
          count: dueSentences.length,
          noun: '문장',
          deckKey: const ValueKey('sentence-review-deck'),
          onTap: () => startSentenceReview(dueSentences),
        ),
      ),
    ]);
  }
}

/// 주소에서 파일을 받는 동안 보여주는 진행 상황.
class _ImportProgress {
  const _ImportProgress(this.label);

  final String label;
}

class _ImportProgressDialog extends StatelessWidget {
  const _ImportProgressDialog({required this.progress});

  final ValueListenable<_ImportProgress> progress;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          key: const ValueKey('import-progress'),
          content: ValueListenableBuilder<_ImportProgress>(
            valueListenable: progress,
            builder: (context, value, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value.label,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      );
}

class _SentenceCard extends StatelessWidget {
  const _SentenceCard({
    required this.sentence,
    required this.mine,
    required this.saved,
    required this.active,
    required this.onLike,
    required this.onSave,
    required this.onParrot,
    required this.onOpen,
  });

  final SharedSentence sentence;

  /// 보는 사람이 이 문장을 올린 사람인지. 주제 이름을 고를 때 쓴다(5차 337).
  final bool mine;
  final bool saved;
  final bool active;
  final VoidCallback onLike;
  final VoidCallback onSave;
  final VoidCallback onParrot;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final topicLabel = sentenceTopicLabel(sentence.topic, mine: mine);
    final muted = context.texts.labelSmall
        .copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w600);
    final author = shownName(sentence.authorName, '익명');

    // 어둠에서는 그림자가 안 보여서 카드와 바탕이 붙어 버린다. 어둠에서는
    // 한 톤 밝은 바탕으로, 밝기에서는 흰 바탕에 옅은 그림자로 띄운다(5차 339).
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: ValueKey(saved ? 'sentence-card-saved' : 'sentence-card-unsaved'),
      decoration: BoxDecoration(
        color: dark ? colors.surfaceContainerHigh : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        // 저장한 문장만 테두리로 짚어 준다. 예전에는 배경까지 파랗게 칠해
        // 목록이 알록달록했다(5차 339, 사용자: 카드 모양이 마음에 안 든다).
        border: saved
            ? Border.all(color: colors.primary.withValues(alpha: 0.5))
            : null,
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.07),
                  blurRadius: 16,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
            button: true,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 10, 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 누가 언제 올렸는지 먼저. 문장은 그 아래에서 크게 읽힌다.
                      Row(children: [
                        AuthorAvatar(
                            authorId: sentence.authorId,
                            radius: 12,
                            iconSize: 14),
                        const SizedBox(width: 8),
                        // 닉네임 · 올린 때를 한 줄로 묶는다. 따로 두니 가운데가 벌어져
                        // 줄이 흐트러져 보였다(5차 339, 사용자).
                        Expanded(
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                text: author,
                                style: context.texts.bodyMedium.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: colors.onSurface),
                              ),
                              TextSpan(text: '  ·  ', style: muted),
                              TextSpan(
                                  text: sentenceAgeLabel(
                                      sentence.createdAt, serverNow()),
                                  style: muted),
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (saved) ...[
                          Row(
                              key: const ValueKey('saved-chip'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_rounded,
                                    size: 13, color: context.tokens.primary),
                                const SizedBox(width: 2),
                                Text('저장됨',
                                    style: context.texts.labelSmall.copyWith(
                                        color: context.tokens.primary,
                                        fontWeight: FontWeight.w700)),
                              ]),
                          const SizedBox(width: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest
                                .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(AppRadius.full),
                          ),
                          child: Text(topicLabel, style: muted),
                        ),
                      ]),
                      const SizedBox(height: 11),
                      // 문장이 카드의 주인공이다. 예전에는 칩과 아이콘에 눌려 작았다.
                      Text(sentence.text,
                          style: context.texts.titleLarge.copyWith(
                              fontWeight: FontWeight.w800, height: 1.28)),
                      if (sentence.translation.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(sentence.translation,
                            style: context.texts.bodyMedium
                                .copyWith(color: colors.onSurfaceVariant)),
                      ],
                      const SizedBox(height: 4),
                      Row(children: [
                        IconButton(
                            tooltip: '좋아요',
                            visualDensity: VisualDensity.compact,
                            iconSize: 19,
                            color: colors.onSurfaceVariant,
                            onPressed: onLike,
                            icon: Icon(
                                sentence.liked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border,
                                color: sentence.liked
                                    ? context.collectionTokens.liked
                                    : null)),
                        // 인기 문장은 두 수가 다 커진다. 좁은 폰에서 '앵무새에게 보내기'를
                        // 카드 밖으로 밀지 않게 수만 줄인다(손님 눈 목록 26 고2, 12-25).
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${sentence.likeCount}',
                                        semanticsLabel:
                                            likeCountLabel(sentence.likeCount),
                                        style: muted),
                                    const SizedBox(width: 12),
                                    Tooltip(
                                      message: importCountTooltip,
                                      // 이름은 숫자에 붙인다. 둘 다 두면 아이폰이 두 번 읽는다.
                                      excludeFromSemantics: true,
                                      child: Row(children: [
                                        Icon(Icons.download_rounded,
                                            size: 17,
                                            color: colors.onSurfaceVariant),
                                        const SizedBox(width: 4),
                                        Text('${sentence.importCount}',
                                            key: const ValueKey(
                                                'shared-import-count'),
                                            semanticsLabel: importCountLabel(
                                                sentence.importCount),
                                            style: muted),
                                      ]),
                                    ),
                                  ]),
                            ),
                          ),
                        ),
                        IconButton(
                            tooltip: saveToMineTooltip(saved: saved),
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            color: colors.onSurfaceVariant,
                            onPressed: onSave,
                            icon: Icon(
                                saved
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                color: saved ? colors.primary : null)),
                        IconButton(
                            tooltip: '앵무새에게 보내기',
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            color: colors.onSurfaceVariant,
                            onPressed: onParrot,
                            icon: Icon(Icons.record_voice_over_rounded,
                                color: active
                                    ? context.collectionTokens.voiceActive
                                    : null)),
                      ]),
                    ]),
              ),
            )),
      ),
    );
  }
}

/// 내 문장을 지우기 전에 묻는다. 목록과 상세가 같은 창을 쓴다(12-26).
///
/// 전에는 목록에서 밀어 지울 때 어느 문장인지 말하지 않아, 옆줄을 밀고도 모를 수
/// 있었다. 상세의 '지우기'는 다른 곳과 달리 파란 단추였다.
Future<bool> confirmDeleteSentence(
  BuildContext context,
  DefaultConversationSentence sentence, {
  required bool published,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('delete-dialog'),
      title: const Text('내 문장에서 지울까요?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sentence.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(published
                ? '지금 둘러보기에 공유 중인 문장이에요. 지우면 둘러보기에서도 사라지고 '
                    '좋아요 수와 가져간 수도 함께 사라져요.\n이미 가져간 사람의 문장은 그대로 남아요.'
                : '지우면 이 문장의 연습 기록과 메모도 더 이상 볼 수 없어요.'),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소')),
        FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('지우기')),
      ],
    ),
  );
  return ok == true;
}

/// 문장 상세 시트를 하단 네비바까지 덮도록 루트 네비게이터에 띄운다.
/// [saved]가 false면 아직 내 문장이 아니라서 루틴·삭제 항목을 숨긴다.
Future<void> showSentenceDetails(
  BuildContext context, {
  required DefaultConversationSentence sentence,
  required String accountId,
  bool saved = true,
  SharedSentenceRepository? repository,
  String authorName = '',
  SharedSentence? shared,
  Future<void> Function(bool liked)? onSharedLike,
  Future<void> Function()? onSaveShared,
  bool showClipMatches = false,
}) {
  // 홈 말풍선처럼 저장소를 안 넘기는 곳에서 열면 '지금은 공유 기능을 쓸 수
  // 없어요.'라며 공유도, 공유 취소도 막혀 있었다(손님 눈 목록 42 '저3', 12-27).
  final shareTo = sharedSentenceRepositoryOrNull(repository);
  final author = authorName.isNotEmpty
      ? authorName
      : context.read<UserProvider?>()?.currentUser?.displayName ?? '';
  return showAppSheet<void>(
    context: context,
    builder: (context) => _SentenceDetailSheet(
      sentence: sentence,
      accountId: accountId,
      saved: saved,
      repository: shareTo,
      authorName: author,
      shared: shared,
      onSharedLike: onSharedLike,
      onSaveShared: onSaveShared,
      showClipMatches: showClipMatches,
    ),
  );
}

class _MySentenceTile extends StatelessWidget {
  const _MySentenceTile({
    required this.sentence,
    required this.accountId,
    required this.activity,
    required this.repository,
    required this.authorName,
    this.published = false,
    this.score,
    required GlobalKey<SwipeActionTileState> swipeKey,
  }) : _swipeKey = swipeKey;

  final DefaultConversationSentence sentence;
  final String accountId;
  final SentenceActivity activity;
  final SharedSentenceRepository? repository;
  final String authorName;

  /// 지금 둘러보기에 공개 중인지. 목록에서 한눈에 보이게 칩을 붙인다(5차).
  final bool published;

  /// 점수로 거른 목록이면 마지막으로 따라 말한 점수. 친밀도 자리에 적는다.
  final int? score;

  /// 밀어서 연 동작 칸을 버튼을 누른 뒤 닫으려고 부모가 문장마다 하나씩 준다.
  final GlobalKey<SwipeActionTileState> _swipeKey;

  Future<void> openDetails(BuildContext context) => showSentenceDetails(
        context,
        sentence: sentence,
        accountId: accountId,
        repository: repository,
        authorName: authorName,
      );

  bool get _isMine => sentence.id.startsWith('my-');

  /// 둘러보기에 공유할 수 있는 문장. 상세 시트와 같은 기준
  /// ([sentencePublishBlockedReason])에 로그인한 사람만 더한다.
  bool get _canPublish =>
      accountId != 'guest' &&
      sentencePublishBlockedReason(
            sentenceId: sentence.id,
            authorId: sentence.authorId,
            accountId: accountId,
            hasRepository: repository != null,
          ) ==
          null;

  void _toast(BuildContext context, String message) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _toggleRoutine(BuildContext context) async {
    final next = !activity.routineEnabled;
    try {
      await SentenceActivityStore.setRoutineEnabled(
          accountId, sentence.id, next);
      if (context.mounted) {
        _toast(context, next ? '앵무새가 이 문장을 말해요.' : '앵무새 순서에서 뺐어요.');
      }
    } catch (_) {
      if (context.mounted) _toast(context, '루틴 설정을 저장하지 못했어요.');
    }
  }

  /// 공유 중이면 취소를, 아니면 공유를 묻고 처리한다. 문구는 상세 시트와 같다.
  Future<void> _togglePublish(BuildContext context) async {
    final repo = repository!;
    final bool published;
    try {
      final asked = await waitOnce(
          'toggle-publish', () => repo.isPublished(sentenceId: sentence.id));
      if (asked == null) return;
      published = asked;
    } catch (_) {
      if (context.mounted) _toast(context, actionFailedMessage);
      return;
    }
    if (!context.mounted) return;
    // 닉네임은 올릴 때만 있어야 한다. 전에는 내리는 것도 막았다.
    if (!published && authorName.trim().isEmpty) {
      _toast(context, sentenceShareNeedsNickname);
      return;
    }
    // 공개하기 전에 거를 말과 커뮤니티 약속 동의(애플 1.2). 내리기는 묻지 않는다.
    if (!published &&
        (!await passCommunityWriteGate(context,
                uid: accountId,
                texts: sharedSentenceTexts(sentence),
                onBlocked: (message) => _toast(context, message)) ||
            !context.mounted)) {
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(sentenceShareTitle(published: published)),
        content: Text(
            sentenceShareBody(published: published, authorName: authorName)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(sentenceShareCancelLabel(published: published))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(sentenceShareConfirmLabel(published: published))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      if (published) {
        await repo.unpublish(sentenceId: sentence.id);
      } else {
        await repo.publish(sentenceId: sentence.id, authorName: authorName);
      }
      if (context.mounted) {
        _toast(context,
            published ? sentenceShareCanceledMessage : sentenceSharedMessage);
      }
    } on ShareLimitReachedException {
      if (context.mounted) {
        _toast(
            context,
            sentenceShareLimitMessage(
                SharedSentenceRepository.dailyShareLimit));
      }
    } catch (e) {
      if (context.mounted) _toast(context, sentenceShareFailedMessage(e));
    }
  }

  Future<void> _remove(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDeleteSentence(context, sentence, published: published) ||
        !context.mounted) {
      return;
    }
    try {
      await removeMySentence(messenger,
          accountId: accountId, sentence: sentence, wasShared: published);
    } catch (_) {
      if (context.mounted) _toast(context, '지우지 못했어요. 다시 시도해 주세요.');
    }
  }

  Widget _swipeAction(
    BuildContext context, {
    required Color color,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) =>
      Expanded(
        child: Material(
          color: color,
          child: InkWell(
            onTap: () {
              _swipeKey.currentState?.close();
              onTap();
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(height: 2),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        context.texts.labelSmall.copyWith(color: Colors.white)),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final affinity = affinityOf(activity);
    // Lv.5(능숙한)부터 금빛을 깐다. 전에는 '최고 단계'였는데 위에 두
    // 단계를 얹으면서(5차 566) 이미 금빛이던 카드가 빛을 잃을 뻔했다.
    final maxed = affinity.level >= goldenAffinityLevel;
    final levelColor = affinityTextColor(context, affinity.level);
    // 카드 테두리 없이 줄로 붙인다. 친밀도는 해석 옆의 작은 점과 글자로.
    // 최고 단계만 연한 황금빛 배경을 깐다.
    final row = InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      // 밀어서 동작 칸이 열려 있으면 누를 때 닫기만 한다. 상세는 열지 않는다.
      onTap: () => (_swipeKey.currentState?.isOpen ?? false)
          ? _swipeKey.currentState!.close()
          : openDetails(context),
      child: Semantics(
          button: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        // 긴 문장 하나가 목록에서 대여섯 줄을 차지했다(12-28).
                        // 세 줄에서 줄인다. 다 보려면 눌러 상세를 연다.
                        child: Text(sentence.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodyLarge.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w700)),
                      ),
                      // 공개 중인 문장은 목록에서 바로 알아보게 한다(5차, 사용자 요청).
                      if (published) ...[
                        const SizedBox(width: 6),
                        const _SharedChip(),
                      ],
                    ]),
                    const SizedBox(height: 3),
                    Row(children: [
                      Flexible(
                        child: Text(sentence.translation,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ),
                      const SizedBox(width: 8),
                      if (score case final score?)
                        Text('$score점',
                            key: ValueKey('sentence-score-${sentence.id}'),
                            style: context.texts.labelSmall
                                .copyWith(color: colors.onSurfaceVariant))
                      else ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                              color: levelColor, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 4),
                        Text('Lv.${affinity.level} ${affinity.name}',
                            style: context.texts.labelSmall
                                .copyWith(color: levelColor)),
                      ],
                    ]),
                    if (activity.memoLine.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(children: [
                        Icon(Icons.sticky_note_2_outlined,
                            size: 13, color: colors.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(activity.memoLine,
                              key: const ValueKey('sentence-memo-line'),
                              semanticsLabel: '메모 ${activity.memoLine}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.texts.bodySmall
                                  .copyWith(color: colors.onSurfaceVariant)),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
              // 상세에서 누르는 하트가 저장만 되고 어디에도 안 보였다. 눌러도
              // 달라지는 게 없어서 아무 일도 안 하는 단추처럼 보였다(5차).
              if (activity.liked) ...[
                Tooltip(
                  message: '좋아요한 문장',
                  child: Icon(Icons.favorite_rounded,
                      key: const ValueKey('sentence-liked-mark'),
                      size: 16,
                      semanticLabel: '좋아요한 문장',
                      color: context.collectionTokens.liked),
                ),
                const SizedBox(width: 6),
              ],
              Icon(Icons.chevron_right_rounded,
                  color: colors.onSurface.withValues(alpha: 0.35)),
            ]),
          )),
    );
    final body = !maxed
        ? row
        : Container(
            key: const ValueKey('sentence-card-gold'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: context.collectionTokens.goldBackground,
              ),
            ),
            child: row,
          );
    final colors2 = Theme.of(context).colorScheme;
    // 밀면 앵무새 켜기/끄기 · 공유 · 삭제. 기본 문장은 앵무새만.
    final actions = <Widget>[
      _swipeAction(context,
          color: colors2.primary,
          icon: activity.routineEnabled
              ? Icons.voice_over_off_rounded
              : Icons.record_voice_over_rounded,
          label: activity.routineEnabled ? '앵무새 끄기' : '앵무새 켜기',
          onTap: () => _toggleRoutine(context)),
      if (_canPublish)
        _swipeAction(context,
            color: colors2.tertiary,
            icon: published ? Icons.public_off_rounded : Icons.public_rounded,
            // 공유 중인 문장도 '공유'라고 적혀 있어, 내리는 단추인 줄 몰랐다
            // (손님 눈 목록 42 '저3', 12-27).
            label: sentenceShareConfirmLabel(published: published),
            onTap: () => _togglePublish(context)),
      if (_isMine)
        _swipeAction(context,
            color: colors2.error,
            icon: Icons.delete_outline_rounded,
            label: '지우기',
            onTap: () => _remove(context)),
    ];
    return SwipeActionTile(
      key: _swipeKey,
      actionWidth: swipeActionSlotWidth * actions.length,
      actions: actions,
      child: body,
    );
  }
}

/// 문장 탭 맨 위의 둘러보기 한 줄. 좋아요가 많은 공유 문장 몇 개와 "전체".
class _ExploreStrip extends StatelessWidget {
  const _ExploreStrip({
    required this.sentences,
    required this.accountId,
    required this.loading,
    required this.failed,
    required this.onOpen,
    required this.onViewAll,
    required this.onRetry,
    required this.emptyMessage,
  });

  final List<SharedSentence> sentences;

  /// 보는 사람. 올린 사람과 같으면 '내 문장'이라 적는다(5차 337).
  final String accountId;
  final bool loading;
  final bool failed;
  final ValueChanged<SharedSentence> onOpen;
  final VoidCallback onViewAll;

  /// 못 불러왔을 때 다시 불러온다. 아래 목록에는 있던 길이 여기엔 없었다(5차 394).
  final VoidCallback onRetry;

  /// 보일 게 없을 때 할 말. 주제로 걸러 빈 것인지까지 가려서 받는다(5차 500).
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted =
        context.texts.bodySmall.copyWith(color: colors.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          // 홈에서는 같은 것을 '공유 문장'이라 부른다. 홈의 '전체 보기'로
          // 오면 제목이 달라 다른 곳처럼 보였다(5차).
          // 이 줄은 높이가 정해진 머리줄 안에 있어 아랫줄로 내릴 수 없다. 좁고
          // 글씨가 크면 제목을 줄여 '전체 보기'가 밀려나지 않게 한다(320dp,
          // 1.3배에서 13dp 남았다 - 손님 눈 목록 10 '푸', 12-24).
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('공유 문장 둘러보기', style: context.texts.titleLarge),
              ),
            ),
          ),
          // 볼 문장이 없는데도 '전체 보기'가 있어서 누르면 빈 화면만 열렸다(5차).
          if (loading || (!failed && sentences.isNotEmpty))
            TextButton(
              key: const ValueKey('open-explore'),
              onPressed: onViewAll,
              // 바로 위 카테고리 칩 '전체'와 같은 말이라 헷갈렸다. 홈과 같은 말로(5차).
              child: const Text('전체 보기'),
            ),
        ]),
        const SizedBox(height: 6),
        if (loading)
          const SizedBox(
              height: 92,
              child: Center(
                  child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4))))
        else if (failed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(child: Text('공유된 문장을 불러오지 못했어요.', style: muted)),
              TextButton(
                key: const ValueKey('explore-strip-retry'),
                onPressed: onRetry,
                child: const Text('다시 불러오기'),
              ),
            ]),
          )
        else if (sentences.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(emptyMessage,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
          )
        else
          SizedBox(
            // 카드 세 줄(문장·뜻·이름)이 큰 글자에서 잘리지 않게 높인다.
            height: 92 + textGrowth(MediaQuery.textScalerOf(context), lines: 3),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: sentences.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = sentences[index];
                final mine = item.authorId == accountId;
                // 아래 목록 카드와 같은 결로(5차 339). 이 작은 카드는 닉네임
                // 줄이 아래에 있고, 주제는 목록 카드에서 본다.
                final who = mine
                    ? myOwnSentenceTopic
                    : shownName(item.authorName, sharedSentenceTopic);
                return Material(
                  color: dark
                      ? colors.surfaceContainerHigh
                      : colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: Semantics(
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        onTap: () => onOpen(item),
                        child: Container(
                          width: 228,
                          padding: const EdgeInsets.fromLTRB(13, 11, 13, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.texts.bodyLarge.copyWith(
                                      color: colors.onSurface,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 2),
                              Text(item.translation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: muted),
                              const Spacer(),
                              Row(children: [
                                AuthorAvatar(
                                    authorId: item.authorId,
                                    radius: 10,
                                    iconSize: 12),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(who,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.texts.labelSmall.copyWith(
                                          color: colors.onSurfaceVariant,
                                          fontWeight: FontWeight.w700)),
                                ),
                                Icon(
                                    item.liked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    size: 14,
                                    color: item.liked
                                        ? context.collectionTokens.liked
                                        : colors.onSurfaceVariant),
                                const SizedBox(width: 3),
                                Text('${item.likeCount}',
                                    semanticsLabel:
                                        likeCountLabel(item.likeCount),
                                    style: context.texts.labelSmall.copyWith(
                                        color: colors.onSurfaceVariant)),
                              ]),
                            ],
                          ),
                        ),
                      )),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// 둘러보기에 공유 중인 문장에 붙는 표시.
class _SharedChip extends StatelessWidget {
  const _SharedChip();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('shared-chip'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Text('공유 중',
          style: context.texts.labelSmall
              .copyWith(color: colors.onPrimaryContainer)),
    );
  }
}

/// 저장한 문장을 고치는 창(5차, 사용자 요청).
///
/// 전에는 고치는 길이 아예 없어서, 오타 하나를 고치려면 지우고 다시 넣어야
/// 했다. 그러면 연습 기록과 친밀도가 함께 사라졌다.
class SentenceEditDialog extends StatefulWidget {
  const SentenceEditDialog({
    super.key,
    required this.sentence,
    this.assist,
    this.startAtPronunciation = false,
    this.shared = false,
  });

  final DefaultConversationSentence sentence;

  /// 문장 대신 발음 칸에서 시작한다('발음 추가'로 열었을 때).
  final bool startAtPronunciation;

  /// 둘러보기에 공유 중인 문장인지. 고치는 대로 남에게 보이므로, 올릴 때처럼
  /// 거를 말을 본다. 전에는 멀쩡한 문장을 올린 뒤 무엇으로든 바꿀 수 있었다
  /// (손님 눈 목록 42 '저3', 12-27).
  final bool shared;

  /// 빈 칸을 채워 줄 곳. 테스트에서 끼워 넣는다.
  final SentenceAssist? assist;

  @override
  State<SentenceEditDialog> createState() => _SentenceEditDialogState();
}

class _SentenceEditDialogState extends State<SentenceEditDialog> {
  late final _text = TextEditingController(text: widget.sentence.text);
  late final _pron = TextEditingController(text: widget.sentence.pronunciation);
  late final _meaning =
      TextEditingController(text: widget.sentence.translation);

  /// 어느 언어에 둘지(6차 반복 71). 단어 고치기 창과 같은 고르개를 쓴다.
  late String _language = widget.sentence.language;
  late String _topic = widget.sentence.topic;
  String? _hint;

  /// 처음과 달라진 칸이 있는지. 있으면 뒤로·바깥 누르기에 버릴지 묻는다.
  /// 전에는 고친 것이 묻지 않고 사라졌다(안드로이드 점검 137 — 문장 추가
  /// 시트·단어 추가 창은 묻는다).
  bool get _changed =>
      _text.text.trim() != widget.sentence.text.trim() ||
      _pron.text.trim() != widget.sentence.pronunciation.trim() ||
      _meaning.text.trim() != widget.sentence.translation.trim() ||
      _language != widget.sentence.language ||
      _topic != widget.sentence.topic;

  /// 한도 조회는 앱에 하나 있는 것을 받아 쓴다(5차 564).
  late final SentenceAssist _assist = widget.assist ??
      context.read<CloudSentenceAssist?>() ??
      const UnavailableSentenceAssist();

  bool _filling = false;

  /// 이미 받아 둔 숫자가 있으면 기다리지 않는다(5차 565).
  late bool _usageLoading = _assist.dailyLimit == null;
  late bool _usageChecked = _assist.dailyLimit != null;

  /// 서버가 채워 준 결과나 막힌 까닭.
  String? _fillNote;

  int? get _assistUsed => assistUsedToday(
        limit: _assist.dailyLimit,
        remaining: _assist.remainingToday,
        credits: _assist.assistCredits ?? 0,
      );

  bool get _exhausted =>
      _usageChecked &&
      assistExhausted(
        used: _assistUsed,
        limit: _assist.dailyLimit,
        credits: _assist.assistCredits ?? 0,
      );

  List<String> get _fields =>
      [_text.text.trim(), _pron.text.trim(), _meaning.text.trim()];

  /// 채울 빈 칸이 있고, 맞출 거리가 하나라도 있는지.
  ///
  /// 문장 추가 화면과 달리 여기 적힌 것은 이미 한 문장에서 온 값이라 서로
  /// 다툴 일이 없다. 그래서 두 칸이 차 있어도 남은 한 칸을 채워 준다 -
  /// 발음만 비어 있는 문장이 흔하다(5차 565, 사용자 요청).
  bool get _hasBlank => _fields.any((f) => f.isEmpty);
  bool get _hasSource => _fields.any((f) => f.isNotEmpty);

  /// 채우기 단추를 보일지. 칸이 다 차 있으면 오타를 고치러 온 것이라, 눌리지
  /// 않는 단추와 까닭 한 줄이 자리만 차지했다(12-29 아이폰). 칸을 비우면
  /// 나타나고, 그 뒤로는 그대로 둔다 - 다시 적을 때마다 창 높이가 바뀌면
  /// 적던 칸이 움직인다.
  late bool _fillSeen = _hasBlank;
  bool get _fillShown => _fillSeen = _fillSeen || _hasBlank;

  /// 단추 아래에 적을 말. 눌러도 되는 때는 적지 않는다.
  String? get _fillHint => _usageLoading
      ? assistUsageLoadingLabel
      : _exhausted
          ? assistQuotaExhaustedMessage
          : !_hasSource
              ? fillNeedsAnyFieldHint
              : !_hasBlank
                  ? sentenceEditFillDoneHint
                  : null;

  @override
  void initState() {
    super.initState();
    _assist.refreshUsage().whenComplete(() {
      if (mounted) {
        setState(() {
          _usageChecked = true;
          _usageLoading = false;
        });
      }
    });
  }

  /// 빈 칸을 서버에 물어 채운다. 문장 추가의 그 단추와 같은 일을 한다.
  Future<void> _fillBasics() async {
    if (_filling) return;
    setState(() {
      _filling = true;
      _fillNote = null;
      _hint = null;
    });
    try {
      final filled = await _assist.complete(
        // 창에서 언어를 바꿨으면 바꾼 언어로 묻는다. 전에는 옛 언어로 물어,
        // 일본어로 옮기면서 받은 발음이 영어로 읽은 것이었다.
        language: _language,
        text: _text.text.trim(),
        translation: _meaning.text.trim(),
        pronunciation: _pron.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        if (_text.text.trim().isEmpty && (filled.text ?? '').isNotEmpty) {
          _text.text = filled.text!;
        }
        if (_meaning.text.trim().isEmpty &&
            (filled.translation ?? '').isNotEmpty) {
          _meaning.text = filled.translation!;
        }
        if (_pron.text.trim().isEmpty &&
            (filled.pronunciation ?? '').isNotEmpty) {
          _pron.text = filled.pronunciation!;
        }
      });
    } catch (e) {
      // 갈래는 assist_error_note.dart 한 곳에 있다(반복 108).
      final note = assistErrorNote(e, fallback: actionFailedMessage);
      // 다 썼다는 말은 단추 바로 아래에 이미 있다. 두 번 적지 않는다.
      if (mounted) {
        setState(() => _fillNote =
            _exhausted && note == assistQuotaExhaustedMessage ? null : note);
      }
    } finally {
      if (mounted) setState(() => _filling = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _pron.dispose();
    _meaning.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = sentenceEditBlockedReason(
      text: _text.text,
      before: widget.sentence,
      pronunciation: _pron.text,
      translation: _meaning.text,
      language: _language,
      topic: _topic,
    );
    if (reason != null) {
      setState(() => _hint = reason);
      return;
    }
    if (widget.shared && hasObjectionableText(_fields)) {
      setState(() => _hint = objectionableTextMessage);
      return;
    }
    Navigator.pop(context, (
      text: _text.text.trim(),
      language: _language,
      pronunciation: _pron.text.trim(),
      translation: _meaning.text.trim(),
      topic: _topic,
    ));
  }

  @override
  Widget build(BuildContext context) => DraftPopScope(
        hasDraft: _changed,
        filling: _filling,
        // 자판 자리는 여기서 비운다. 대화상자에 맡기면 0.1초 뒤에야 줄어들어서,
        // 자판이 한 번에 올라오면 적는 칸이 그 사이에 가려진 채 남는다.
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: _dialog(context),
          ),
        ),
      );

  Widget _dialog(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      // 단어 시트와 같은 꼴로 둔다(5차 565, 사용자 요청). 테두리를 없애고
      // 면으로 칸을 그리고, 꼭 적어야 하는 칸만 별표를 단다.
      title: Row(
        children: [
          const Expanded(child: Text('문장 고치기')),
          // 채우기를 몇 번 썼는지. 단추가 없으면 무엇을 센 것인지 알 수 없다.
          if (_fillShown)
            AssistUsagePair(
              kind: AssistKind.meaning,
              used: _assistUsed,
              limit: _assist.dailyLimit,
              credits: _assist.assistCredits ?? 0,
              key: const ValueKey('edit-sentence-usage'),
            ),
        ],
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      // 제목도 칸과 함께 구른다. 가로로 눕힌 폰에서 자판을 올리면 남는 높이가
      // 200dp뿐이라, 붙박은 제목과 여백이 자리를 써 적는 칸이 안 보였다
      // (손님 눈 목록 20 '져', 12-25).
      scrollable: true,
      insetPadding: EdgeInsets.symmetric(
          horizontal: 40, vertical: isTightForTyping(context) ? 8 : 24),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 단어 고치기 창과 같은 자리·같은 고르개(6차 반복 71).
            Row(
              children: [
                Text('언어',
                    style: context.texts.bodyMedium
                        .copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(width: AppSpacing.sm),
                LearningLanguagePicker(
                  key: const ValueKey('edit-sentence-language'),
                  value: _language,
                  compact: true,
                  onChanged: (next) => setState(() {
                    _language = next;
                    _hint = null;
                  }),
                ),
                if (widget.shared) ...[const Spacer(), const _SharedChip()],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            EnterMovesOn(
                child: TextField(
              key: const ValueKey('edit-sentence-text'),
              controller: _text,
              autofocus: !widget.startAtPronunciation,
              maxLines: 4,
              minLines: 1,
              // 화면 자판도 '다음'을 보이게 한다. 줄바꿈 단추면 눌러도
              // 띄어쓰기 하나만 찍힌다(줄바꿈은 잇기 때문).
              textInputAction: TextInputAction.next,
              // 붙여 넣은 글이나 자판의 줄바꿈은 그 자리에서 잇는다(문장
              // 추가와 같다). 저장할 때도 한 줄로 다듬는다.
              inputFormatters: const [PastedLineJoiner()],
              onChanged: (_) => setState(() => _hint = null),
              // 칸 이름과 차례를 문장 추가 창과 맞춘다(12-28). 전에는 여기만
              // '문장 *' → 발음 → 뜻이었다. 추가 창과 단어 창은 모두 원문(단어) →
              // 뜻 → 발음이다.
              decoration: filledInputDecoration(context,
                  label: requiredFieldLabel('원문')),
            )),
            SwitchLanguageChips(
              text: _text,
              language: _language,
              onChanged: (next) => setState(() {
                _language = next;
                _hint = null;
              }),
            ),
            const SizedBox(height: AppSpacing.sm),
            EnterMovesOn(
                child: TextField(
              key: const ValueKey('edit-sentence-meaning'),
              controller: _meaning,
              maxLines: 3,
              minLines: 1,
              // 뜻 다음에 발음 칸이 있다.
              textInputAction: TextInputAction.next,
              inputFormatters: const [PastedLineJoiner()],
              onChanged: (_) => setState(() => _hint = null),
              decoration:
                  filledInputDecoration(context, label: wordMeaningLabel),
            )),
            const SizedBox(height: AppSpacing.sm),
            // 마지막 칸이다. Enter를 다음으로 넘기면 초점이 아래 '생성' 단추로
            // 가서, 한 번 더 누르면 생성이 돈다.
            EnterMovesOn(
                last: true,
                child: TextField(
                  key: const ValueKey('edit-sentence-pron'),
                  controller: _pron,
                  autofocus: widget.startAtPronunciation,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() => _hint = null),
                  decoration: filledInputDecoration(
                    context,
                    label: wordPronunciationLabel,
                    hint: pronunciationHint(_language),
                  ),
                )),
            const SizedBox(height: AppSpacing.sm),
            SentenceTopicChips(
              topic: _topic,
              onChanged: (next) => setState(() {
                _topic = next;
                _hint = null;
              }),
            ),
            // 빈 칸은 서버가 채워 줄 수 있다(5차 565, 사용자 요청).
            // 문장 추가의 그 단추와 같은 일을 한다.
            if (_fillShown) ...[
              const SizedBox(height: AppSpacing.md),
              // 저장 단추와 헷갈리지 않게 가운데에 작게 둔다(2026-12-09,
              // 사용자 요청). 문장 추가와 같은 단추다.
              Center(
                child: assistFillButton(
                  context,
                  key: const ValueKey('edit-sentence-fill'),
                  kind: AssistKind.meaning,
                  label: fillBasicsLabel,
                  busy: _filling,
                  onPressed: _filling ||
                          _usageLoading ||
                          _exhausted ||
                          !_hasBlank ||
                          !_hasSource
                      ? null
                      : _fillBasics,
                ),
              ),
              if (_fillHint case final hint?) ...[
                const SizedBox(height: AppSpacing.xs + 2),
                Center(
                  child: Text(
                    hint,
                    key: const ValueKey('edit-sentence-fill-hint'),
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ],
              if (_exhausted && !_usageLoading)
                MoreAssistButtons(
                    assist: _assist,
                    onClosed: () async {
                      await _assist.refreshUsage();
                      if (mounted) setState(() {});
                    }),
              if (_fillNote case final note?) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  note,
                  key: const ValueKey('edit-sentence-fill-note'),
                  style: context.texts.bodySmall.copyWith(color: cs.error),
                ),
              ],
            ],
            // 막힌 까닭은 띠로 적는다. 전에는 회색 한 줄이라 안 보였다.
            if (_hint case final hint?) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                        hint,
                        key: const ValueKey('edit-sentence-hint'),
                        style: context.texts.bodySmall
                            .copyWith(color: cs.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          key: const ValueKey('save-sentence-edit'),
          // 꺼진 채 두지 않고 까닭을 적는다(5차).
          onPressed: _submit,
          child: const Text('저장'),
        ),
      ],
    );
  }
}

/// 고칠 수 없는 까닭. 없으면 null.
String? sentenceEditBlockedReason({
  required String text,
  required DefaultConversationSentence before,
  String pronunciation = '',
  String translation = '',
  String? language,
  String? topic,
}) {
  if (text.trim().isEmpty) return sentenceNeededMessage;
  // 언어만 바꿨을 때도 저장해야 한다(6차 반복 71). 이걸 안 세면 '변한 게
  // 없어요'가 뜨고 옮길 수 없다.
  final same = text.trim() == before.text.trim() &&
      pronunciation.trim() == before.pronunciation.trim() &&
      translation.trim() == before.translation.trim() &&
      (language == null || language == before.language) &&
      (topic == null || topic == before.topic);
  if (same) return noChangesMessage;
  return null;
}

class _SentenceDetailSheet extends StatefulWidget {
  const _SentenceDetailSheet({
    required this.sentence,
    required this.accountId,
    this.saved = true,
    this.repository,
    this.authorName = '',
    this.shared,
    this.onSharedLike,
    this.onSaveShared,
    this.showClipMatches = false,
  });

  final DefaultConversationSentence sentence;
  final String accountId;
  final bool saved;

  /// 열자마자 '이 문장이 나오는 클립'을 찾아 보인다. 찾은 클립을 보고 돌아와
  /// 이 창을 다시 띄울 때 쓴다.
  final bool showClipMatches;

  /// 둘러보기 공유 저장소. 내 문장을 공개하거나 공개 취소할 때 쓴다.
  final SharedSentenceRepository? repository;

  /// 내 닉네임. 공유하면 작성자로 표시된다.
  final String authorName;

  /// 둘러보기에서 연 공개 문장이면 그 정보. 좋아요는 서버에 저장한다.
  final SharedSentence? shared;
  final Future<void> Function(bool liked)? onSharedLike;

  /// 둘러보기의 남의 문장을 내 문장으로 가져온다. 저장하지 않은 공개 문장일 때만 버튼이 보인다.
  final Future<void> Function()? onSaveShared;

  @override
  State<_SentenceDetailSheet> createState() => _SentenceDetailSheetState();
}

class _SentenceDetailSheetState extends State<_SentenceDetailSheet>
    with NoticeState<_SentenceDetailSheet> {
  SentenceActivity activity = const SentenceActivity();

  /// 찾은 클립을 보고 뒤로 누르면 이 창을 다시 띄우는 일.
  ///
  /// 클립은 이 창을 닫고 연다(플레이어가 창 밑에 깔린다). 전에는 뒤로 누르면
  /// 보관함이 나와, 찾은 클립이 여럿이면 문장을 다시 열고 내려서 다시 찾아야
  /// 했다(에뮬레이터, 12-28). 창이 닫힌 뒤에 불리므로 맨 위 내비게이터의
  /// 자리를 미리 잡아 둔다.
  VoidCallback _reopenAfterClip() {
    final host = Navigator.of(context, rootNavigator: true).overlay?.context;
    final sheet = widget;
    return () {
      if (host == null || !host.mounted) return;
      showSentenceDetails(
        host,
        sentence: sheet.sentence,
        accountId: sheet.accountId,
        saved: sheet.saved,
        repository: sheet.repository,
        authorName: sheet.authorName,
        shared: sheet.shared,
        onSharedLike: sheet.onSharedLike,
        onSaveShared: sheet.onSaveShared,
        showClipMatches: true,
      );
    };
  }

  bool loading = true;
  bool changingRoutine = false;

  final memoController = TextEditingController();
  final memoFocus = FocusNode();
  Timer? memoTimer;

  /// 마지막으로 저장한 메모. 바뀐 게 없으면 다시 저장하지 않는다.
  String savedMemo = '';

  /// 열 때 메모가 있었으면 메모 칸을 뜻 아래에 둔다. 늘 맨 아래에 있어서, 메모로
  /// 찾아온 사람도 한 번 더 밀어야 메모가 보였다(손님 눈 목록 44 '로3', 12-27).
  /// 적는 동안에는 자리를 옮기지 않는다.
  bool memoOnTop = false;

  /// 이 문장이 둘러보기에 공개돼 있는지. 모르면 null.
  bool? published;
  bool publishing = false;
  late bool sharedLiked = widget.shared?.liked ?? false;
  late int sharedLikes = widget.shared?.likeCount ?? 0;
  late final int sharedImports = widget.shared?.importCount ?? 0;

  static const _ttsLocales = {'영어': 'en-US', '일본어': 'ja-JP', '중국어': 'zh-CN'};

  /// 따라 말하기. 홈 무대와 같은 위젯·기록·XP를 쓴다(5차).
  final PhraseRecognizer recognizer = SpeechToTextRecognizer();

  /// 마지막 연습 점수(100점 만점). 아직 안 했으면 null.
  int? lastPracticeScore;

  /// 따라 말하기를 시작할 때 읽어 주던 소리를 멈추려고 들고 있는다.
  final speakControlsKey = GlobalKey<SpeakControlsState>();

  /// 내 목소리를 녹음하는 중. 그동안 따라 말하기는 마이크를 놓는다.
  bool recordingVoice = false;

  Future<void> holdPractice(bool on) async {
    setState(() => recordingVoice = on);
    if (!on) return;
    // 다음 그리기에서 듣던 것을 멈춘다. 마이크를 정말 놓을 때까지 기다린다.
    await WidgetsBinding.instance.endOfFrame;
    try {
      await recognizer.stop();
    } catch (_) {/* 켜져 있지 않으면 멈출 것도 없다. */}
  }

  @override
  void initState() {
    super.initState();
    memoFocus.addListener(saveMemo);
    loadActivity();
    unawaited(loadPublished());
    MyWordStore.revision.addListener(loadSavedWords);
    unawaited(loadSavedWords());
  }

  /// 이 언어의 내 단어들. 낱말 칩에 '담아 둔 것' 표시를 한다.
  ///
  /// 전에는 칩이 다 똑같아서, 문장에서 단어를 모으는 사람이 어느 낱말을 이미
  /// 담았는지 알 길이 없었다(손님 눈 목록 9 '우', 12-24 에뮬레이터). 눌러 봐야
  /// 추천에 떴다.
  List<String> savedWords = const [];

  Future<void> loadSavedWords() async {
    try {
      final words = await MyWordStore.loadForSoon(
          widget.accountId, widget.sentence.language);
      if (!mounted) return;
      setState(() => savedWords = [for (final word in words) word.word.trim()]);
    } catch (_) {/* 표시만 없고 저장은 그대로 된다. */}
  }

  /// 내가 등록한 문장만 공유할 수 있다. 기본 문장이나 남이 올린 문장은 해당이 없다.
  /// 둘러보기에서 연 내 문장(공유 중)도 여기서 공유를 취소할 수 있다.
  bool get canPublish => widget.saved && publishBlockedReason == null;

  /// 공유할 수 없는 문장이면 그 이유. 공유할 수 있으면 null.
  String? get publishBlockedReason => sentencePublishBlockedReason(
        sentenceId: widget.sentence.id,
        authorId: widget.sentence.authorId,
        accountId: widget.accountId,
        hasRepository: widget.repository != null,
      );

  /// 남이 올린 둘러보기 문장인지. 그러면 신고·차단할 수 있다(애플 1.2).
  bool get canReportShared {
    final authorId = widget.shared?.authorId.trim() ?? '';
    return authorId.isNotEmpty && authorId != widget.accountId;
  }

  /// 신고·차단 창. 글·댓글 옵션과 같은 창·같은 신고 저장소·같은 차단을 쓴다
  /// (2026-12-15). 전에는 둘러보기 문장에 신고도 차단도 없었다.
  Future<void> openSharedOptions() async {
    final shared = widget.shared;
    if (shared == null) return;
    await showCommunityOptionsSheet(
      context: context,
      title: '문장 옵션',
      actions: [
        buildCommunityBlockAction(
          context: context,
          targetUid: shared.authorId,
          targetDisplayName: shared.authorName,
          notify: showNotice,
          // 차단한 사람의 문장은 둘러보기에서 빠진다(BlockProvider가 목록에
          // 다시 읽으라고 알린다). 이 문장도 닫는다.
          onBlocked: () async {
            if (mounted) await Navigator.of(context).maybePop();
            showToast(blockedMessage);
          },
        ),
        buildSharedSentenceReportAction(
          context: context,
          sentenceId: shared.id,
          targetAuthorId: shared.authorId,
          notify: showNotice,
        ),
      ],
    );
  }

  Future<void> loadPublished() async {
    final repo = widget.repository;
    if (!canPublish || repo == null || widget.accountId == 'guest') return;
    try {
      final value = await repo.isPublished(sentenceId: widget.sentence.id);
      if (mounted) setState(() => published = value);
    } catch (_) {/* 공개 여부를 모르면 버튼은 공유하기로 둔다. */}
  }

  /// 둘러보기에 공유하거나 공유를 취소한다.
  Future<void> togglePublish() async {
    final repo = widget.repository;
    if (repo == null || publishing) return;
    if (widget.accountId == 'guest') {
      showNotice(sentenceShareNeedsLogin);
      return;
    }
    if (published == true) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const ValueKey('unpublish-dialog'),
          title: Text(sentenceShareTitle(published: true)),
          content: Text(sentenceShareBody(published: true, authorName: '')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(sentenceShareCancelLabel(published: true))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(sentenceShareConfirmLabel(published: true))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    if (published != true) {
      if (widget.authorName.trim().isEmpty) {
        showNotice(sentenceShareNeedsNickname);
        return;
      }
      // 거를 말과 커뮤니티 약속 동의(애플 1.2).
      if (!await passCommunityWriteGate(context,
              uid: widget.accountId,
              texts: sharedSentenceTexts(widget.sentence),
              onBlocked: showNotice) ||
          !mounted) {
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(sentenceShareTitle(published: false)),
          content: Text(sentenceShareBody(
              published: false, authorName: widget.authorName)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(sentenceShareCancelLabel(published: false))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(sentenceShareConfirmLabel(published: false))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => publishing = true);
    try {
      if (published == true) {
        await repo.unpublish(sentenceId: widget.sentence.id);
      } else {
        await repo.publish(
          sentenceId: widget.sentence.id,
          authorName: widget.authorName,
        );
      }
      final next = published != true;
      if (mounted) setState(() => published = next);
      showNotice(next ? sentenceSharedMessage : sentenceShareCanceledMessage);
    } on ShareLimitReachedException {
      showNotice(
          sentenceShareLimitMessage(SharedSentenceRepository.dailyShareLimit));
    } catch (e) {
      showNotice(sentenceShareFailedMessage(e));
    } finally {
      if (mounted) setState(() => publishing = false);
    }
  }

  /// 마이크 버튼: 이 문장을 TTS로 읽어준다. 읽는 중에 다시 누르면 멈춘다.
  /// 따라 말하기 시도 하나를 기록에 남긴다(홈 무대와 같은 저장소).
  void recordPracticeAttempt(PracticeAttemptResult result) {
    setState(() {
      lastPracticeScore =
          result.score == null ? null : (result.score! * 100).round();
    });
    unawaited(PracticeLogStore.add(
      widget.accountId,
      PracticeAttempt(
        at: DateTime.now(),
        sentenceId: widget.sentence.id,
        score: result.score,
        heard: result.heard,
        success: result.success,
        manual: result.manual,
        durationMs: result.duration.inMilliseconds,
      ),
    ).catchError((Object _) {/* 기록 실패가 연습을 막지는 않는다. */}));
  }

  /// 한 번 따라 말하기를 마쳤다. 연습 수를 올리고 XP를 더한다.
  Future<void> completePractice(double? score) async {
    // 따라 말하기 자리는 내 문장일 때만 보이지만, 기록을 쌓는 쪽에서도
    // 한 번 더 따진다. 듣기도 같은 자리를 빠뜨려 새어 나갔다(5차 410).
    if (!widget.saved) return;
    // 두 경로가 같은 규칙을 써야 한다. 홈 무대도 이 값으로 움직인다
    // (5차 566). 전에는 여기만 다른 XP를 줘서 캘린더가 어긋났다.
    final result = await SentenceActivityStore.incrementPractice(
      widget.accountId,
      widget.sentence.id,
      score: score,
    );
    var gain = result.xp;
    if (await markFirstPracticeToday(widget.accountId)) {
      gain += firstPracticeXp;
    }
    await grantParrotXp(widget.accountId, gain);
    // 홈 '학습 캘린더'에도 쌓는다. 전에는 홈 무대에서 한 것만 쌓여,
    // 바로 위 '내 문장 기록'과 어긋나 보였다(5차).
    final calendar = await PracticeCalendar.recordOne(widget.accountId);
    // 여기서 오늘 목표를 채운 사람에게도 홈과 같게 준다(12-26).
    final goalXp = await grantDailyGoalXp(widget.accountId, calendar);
    final level = levelReached(
        total: await loadParrotXp(widget.accountId), gain: gain + goalXp);
    if (!mounted) return;
    // 따라 말하기 한 번에 크래커를 뽑아 준다. 상한에 걸리면 0이고, 그러면
    // 알리지 않는다(연습 자체는 막지 않는다)(5차 505).
    //
    // 받기를 기다리지 않고 완료부터 알린다. 인터넷이 끊기면 10초 넘게 걸려서,
    // 체크를 눌러도 아무 일이 없는 것처럼 보였다(손님 눈 목록 22 '자2', 12-25).
    final granting = grantPracticeReward(context, widget.accountId);
    final scoreText = score == null ? '' : '${(score * 100).round()}점 · ';
    final xpTextPart = gain + goalXp > 0 ? '+${gain + goalXp} XP · ' : '';
    final levelPart = result.leveledTo != null ? '문장 단계가 올랐어요 · ' : '';
    final fullPart = result.dayFull ? '$sentenceDayFullMessage · ' : '';
    final goalPart = goalXp > 0 ? '$dailyGoalDoneText · ' : '';
    final parrotPart = level == null ? '' : '${parrotLevelUpText(level)} · ';
    final done = '따라 말하기 완료 · '
        '$scoreText$levelPart$fullPart$goalPart$xpTextPart$parrotPart기록했어요';
    showNotice(done);
    await loadActivity();
    final reward = await granting;
    if (!mounted) return;
    if (!reward.isEmpty) {
      rewardMissTold = false;
      final earned = practiceRewardEarned(reward.crackers);
      showNotice(notice == done ? '$done · $earned' : earned);
    } else if (reward.failed && !rewardMissTold) {
      rewardMissTold = true;
      showNotice(practiceRewardMissedMessage(some: false));
    }
    // 레벨 보따리도 홈에서만 받았다. 보관함에서만 연습하는 사람은 홈에서 한 번 더
    // 해야 들어왔다(12-26).
    if (level == null) return;
    final bundle = await grantLevelRewards(context, widget.accountId);
    if (!mounted || bundle == 0) return;
    showNotice([
      parrotLevelUpText(level),
      levelBundleEarned(bundle),
      if (!reward.isEmpty) practiceRewardEarned(reward.crackers),
    ].join(' · '));
  }

  /// 크래커를 못 받았다고 이미 말했는지. 인터넷이 끊긴 채 여러 번 따라 말하면 한 번만
  /// 말하고, 다시 받으면 푼다.
  bool rewardMissTold = false;

  @override
  void dispose() {
    memoTimer?.cancel();
    disposeNotice();
    MyWordStore.revision.removeListener(loadSavedWords);
    memoFocus.removeListener(saveMemo);
    // 시트를 바로 닫아도 쓰던 메모가 사라지지 않게 마지막으로 저장한다.
    saveMemo();
    memoController.dispose();
    memoFocus.dispose();
    super.dispose();
  }

  /// 내가 저장한 문장만 고칠 수 있다(5차, 사용자 요청).
  bool get canEdit => widget.saved && widget.shared == null;

  /// 문장을 고친다. 내 문장일 때만 보인다.
  Future<void> editSentence({bool startAtPronunciation = false}) async {
    // 시트를 닫고 알리므로 스낵바가 보인다
    final messenger = ScaffoldMessenger.of(context);
    // 아직 못 읽었으면 여기서 읽는다. 오래 걸리면 기기에 받아 둔 것으로 본다.
    final isShared = published ??
        await waitOnce(
            'edit-sentence',
            () => MySentenceStore.isPublished(
                widget.accountId, widget.sentence.id));
    if (!mounted || isShared == null) return;
    final next = await showDialog<
        ({
          String text,
          String language,
          String pronunciation,
          String translation,
          String topic
        })>(
      context: context,
      builder: (_) => SentenceEditDialog(
          sentence: widget.sentence,
          startAtPronunciation: startAtPronunciation,
          shared: isShared),
    );
    if (!mounted || next == null) return;

    final bool saved;
    var gone = false;
    try {
      saved = await MySentenceStore.update(
        widget.accountId,
        widget.sentence.id,
        from: widget.sentence,
        text: next.text,
        language: next.language,
        pronunciation: next.pronunciation,
        translation: next.translation,
        topic: next.topic,
      );
      if (!saved) {
        final left = await MySentenceStore.loadSoon(widget.accountId);
        gone = left.every((s) => s.id != widget.sentence.id);
      }
    } catch (_) {
      if (mounted) showNotice(saveFailedMessage);
      return;
    }
    if (!mounted) return;
    if (!saved) {
      showNotice(gone ? '이미 지운 문장이에요.' : '고치지 못했어요. 같은 문장이 이미 있는지 확인해 주세요.');
      return;
    }
    // 시트를 닫고 알리므로 스낵바가 보인다
    // 다른 언어로 옮긴 문장은 보고 있던 목록에서 사라진다. 고쳤다고만 하면
    // 지워진 줄 안다. 단어도 같은 말을 쓴다.
    final moved = next.language != widget.sentence.language;
    final newTopic =
        next.topic != widget.sentence.topic && next.topic != myOwnSentenceTopic;
    messenger.showSnackBar(SnackBar(
        content: Text([
      moved
          ? '${next.language}로 옮겼어요.'
          : newTopic
              ? "'${next.topic}' 주제로 옮겼어요."
              : '문장을 고쳤어요.',
      if (isShared) sharedSentenceEditedNote,
    ].join(' '))));
    // 고친 내용으로 목록과 앵무새가 다시 읽도록, 창을 닫는다.
    if (mounted) Navigator.pop(context);
  }

  /// 끝까지 들은 것을 기록한다. 실패해도 소리 흐름은 건드리지 않는다.
  ///
  /// **내 문장일 때만 센다**(5차 410, 사용자 신고). 둘러보기에서 남의 문장을
  /// 듣기만 해도 그 문장의 듣기 수가 쌓여 친밀도가 올라갔다. 아래 기록
  /// 칸과 따라 말하기는 이미 내 문장일 때만 보이는데 듣기만 새어 나갔다.
  void countListen() {
    if (!widget.saved) return;
    unawaited(SentenceActivityStore.incrementListen(
      widget.accountId,
      widget.sentence.id,
    ).then((_) {
      if (mounted) loadActivity();
    }).catchError((Object _) {}));
  }

  Future<void> loadActivity() async {
    final loaded = await SentenceActivityStore.load(
      widget.accountId,
      widget.sentence.id,
    );
    if (!mounted) return;
    setState(() {
      activity = loaded;
      savedMemo = loaded.memo;
      // 처음 한 번만 채운다. 다 듣거나 따라 말할 때마다 다시 읽어서, 막 지운
      // 메모가 저장되기 전이면 되살아났다.
      if (loading) {
        memoController.text = loaded.memo;
        memoOnTop = widget.saved && loaded.memo.isNotEmpty;
      }
      loading = false;
    });
  }

  Widget memoField() => TextField(
        key: const ValueKey('sentence-memo'),
        controller: memoController,
        focusNode: memoFocus,
        enabled: !loading,
        minLines: memoOnTop ? 1 : 2,
        maxLines: 5,
        maxLength: 500,
        textInputAction: TextInputAction.newline,
        onChanged: changeMemo,
        onTapOutside: (_) => memoFocus.unfocus(),
        // 테두리 없는 면으로(5차 565, 사용자 요청). 글자 수는
        // 한도에 가까워졌을 때만 적는다.
        buildCounter: nearLimitCounter,
        decoration: filledInputDecoration(
          context,
          label: '메모',
          hint: '이 문장에 대한 메모를 남겨 보세요',
          showCounter: true,
        ).copyWith(alignLabelWithHint: true),
      );

  void changeMemo(String _) {
    memoTimer?.cancel();
    memoTimer = Timer(const Duration(milliseconds: 800), saveMemo);
  }

  void saveMemo() {
    if (loading) return;
    final text = memoController.text.trim();
    if (text == savedMemo) return;
    savedMemo = text;
    unawaited(SentenceActivityStore.setMemo(
      widget.accountId,
      widget.sentence.id,
      text,
    ).catchError((Object _) {/* 저장 실패는 화면 흐름에 영향 주지 않는다. */}));
  }

  Future<void> changeRoutine(bool enabled) async {
    if (changingRoutine) return;
    final before = activity;
    setState(() {
      changingRoutine = true;
      activity = activity.copyWith(routineEnabled: enabled);
    });
    try {
      await SentenceActivityStore.setRoutineEnabled(
        widget.accountId,
        widget.sentence.id,
        enabled,
      );
    } catch (_) {
      if (mounted) {
        setState(() => activity = before);
        showNotice('루틴 설정을 저장하지 못했어요.');
      }
    } finally {
      if (mounted) setState(() => changingRoutine = false);
    }
  }

  Future<void> removeSentence() async {
    final navigator = Navigator.of(context);
    // 지우고 나면 바로 시트를 닫고 알리므로 화면 아래의 띠가 보인다.
    final messenger = ScaffoldMessenger.of(context);
    final wasShared = published == true;
    if (!await confirmDeleteSentence(context, widget.sentence,
            published: wasShared) ||
        !mounted) {
      return;
    }
    try {
      await removeMySentence(messenger,
          accountId: widget.accountId,
          sentence: widget.sentence,
          wasShared: wasShared);
      navigator.pop();
    } catch (_) {
      showNotice('지우지 못했어요. 다시 시도해 주세요.');
    }
  }

  /// 좋아요를 바로 반영하고, 저장에 실패하면 되돌린다.
  Future<void> toggleLike() async {
    final onShared = widget.onSharedLike;
    if (widget.shared != null && onShared != null) {
      final next = !sharedLiked;
      setState(() {
        sharedLiked = next;
        sharedLikes += next ? 1 : -1;
      });
      try {
        await onShared(next);
      } catch (_) {
        if (mounted) {
          setState(() {
            sharedLiked = !next;
            sharedLikes += next ? -1 : 1;
          });
          showNotice(likeFailedMessage);
        }
      }
      return;
    }
    final before = activity;
    final next = !activity.liked;
    setState(() => activity = activity.copyWith(liked: next));
    try {
      await SentenceActivityStore.setLiked(
        widget.accountId,
        widget.sentence.id,
        next,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => activity = before);
      showNotice(likeFailedMessage);
    }
  }

  /// 이 문장의 단어를 내 단어로 저장한다. 문장이 예문으로 붙는다(5차 6번).
  /// [word]가 비어 있으면 직접 입력.
  Future<void> saveWord(String word) async {
    final picked = await pickAndSaveWord(
      context,
      accountId: widget.accountId,
      language: widget.sentence.language,
      word: word,
      text: widget.sentence.text,
      translation: widget.sentence.translation,
      sourceSentenceId: widget.sentence.id,
      topic: widget.sentence.topic,
    );
    if (!mounted || picked == null) return;
    showNotice(
      picked.message,
      action: addMeaningAction(
        context,
        accountId: widget.accountId,
        word: picked.word,
        text: widget.sentence.text,
        translation: widget.sentence.translation,
        onDone: showNotice,
      ),
    );
  }

  Future<void> shareSentence() async {
    await shareStudyText(
      context,
      title: 'Parrokit 문장',
      subject: widget.sentence.text,
      text: sentenceShareText(
        text: widget.sentence.text,
        translation: widget.sentence.translation,
        pronunciation: widget.sentence.pronunciation,
        // 내 문장이면 빼고 보낸다. 친구에게 커뮤니티 닉네임이 함께 갔다
        // (손님 눈 목록 43 '퍼3', 12-27).
        author: (widget.shared?.authorId ?? widget.sentence.authorId) ==
                widget.accountId
            ? ''
            : widget.sentence.author,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final liked = widget.shared != null ? sharedLiked : activity.liked;
    // 주제를 고르지 않은 남의 문장에는 주제를 붙이지 않는다(5차 338).
    final headerTopic = sentenceTopicLabel(
      widget.sentence.topic,
      mine:
          widget.shared == null || widget.shared!.authorId == widget.accountId,
    );
    final sheetNotice = notice;
    // 자판 자리를 비운다. 안 비우면 메모가 자판 뒤에 깔리고, 창이 이미 끝까지
    // 밀려 있어 끌어 올릴 수도 없었다(손님 눈 목록 20 '쳐', 12-25). 구르는 칸의
    // 안쪽 여백으로 넣으면 칸이 자판 뒤에 있어도 보이는 줄 알아 소용없다.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // 작은 폰이나 큰 글씨에서는 단계 칩이 다음 줄로 내려간다.
                    // 전에는 한 줄에 다 세워, 단계 이름이 길어지면('Lv.7 내 말
                    // 같은') 공유 단추가 화면 밖으로 밀렸다(손님 눈 목록 25
                    // '퍼2', 12-25).
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(AppRadius.xl),
                            ),
                            child: Text(
                              '${widget.sentence.language} · $headerTopic',
                              style: context.texts.labelSmall
                                  .copyWith(color: colors.onPrimaryContainer),
                            ),
                          ),
                          // 친밀도는 내 문장에만 쌓인다. 저장하지 않은 남의
                          // 문장에 'Lv.1 낯선'이 뜨면 내 기록처럼 보인다(5차 410).
                          if (widget.saved)
                            _MasteryBadge(
                                mastery: masteryOf(activity),
                                affinity: affinityOf(activity)),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('like-sentence'),
                      tooltip: liked ? '좋아요 취소' : '좋아요',
                      onPressed:
                          loading && widget.shared == null ? null : toggleLike,
                      icon: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: liked ? context.collectionTokens.liked : null,
                      ),
                    ),
                    if (widget.shared != null) ...[
                      Text('$sharedLikes',
                          semanticsLabel: likeCountLabel(sharedLikes),
                          style: context.texts.bodySmall),
                      const SizedBox(width: 12),
                      // 숫자만 있으면 무슨 수인지 알 수 없다(5차 458).
                      Tooltip(
                        message: importCountTooltip,
                        excludeFromSemantics: true,
                        child: Row(children: [
                          Icon(Icons.download_rounded,
                              size: 18, color: colors.onSurfaceVariant),
                          const SizedBox(width: 3),
                          Text('$sharedImports',
                              key: const ValueKey('detail-import-count'),
                              semanticsLabel: importCountLabel(sharedImports),
                              style: context.texts.bodySmall),
                        ]),
                      ),
                    ],
                    if (canEdit)
                      IconButton(
                        key: const ValueKey('edit-sentence'),
                        tooltip: '문장 고치기',
                        onPressed: editSentence,
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    IconButton(
                      tooltip: '문장 공유',
                      onPressed: shareSentence,
                      icon: const Icon(Icons.ios_share_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SpeakableTitle(
                  title: CopyableArea(
                      child: Text(
                    widget.sentence.text,
                    style: context.texts.headlineMedium.copyWith(height: 1.25),
                  )),
                  // 듣기·반복 듣기는 단어 상세와 같은 위젯을 쓴다(5차 320).
                  controls: SpeakControls(
                    key: speakControlsKey,
                    text: widget.sentence.text,
                    language: widget.sentence.language,
                    speakKey: const ValueKey('speak-sentence'),
                    repeatKey: const ValueKey('repeat-sentence'),
                    // 끝까지 들으면 '듣기 N회'에 적는다. 홈 무대만 세고 있어서
                    // 여기서 들으면 0회 그대로였다(5차 338, 사용자 신고).
                    onListened: countListen,
                    // 소리를 못 낼 때 알림은 시트 안에 띄운다(토스트는 시트
                    // 뒤에 가린다, 2026-12-14).
                    onNotice: showNotice,
                  ),
                ),
                if (widget.sentence.pronunciation.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: CopyableArea(
                        child: Text(
                      widget.sentence.pronunciation,
                      style: context.texts.bodyMedium
                          .copyWith(color: context.tokens.primary),
                    )),
                  )
                else if (canEdit && widget.sentence.language != '영어')
                  // 못 읽는 글자인데 발음이 비어 있으면 채울 길을 그 자리에
                  // 둔다. 전에는 빈 줄만 남아, 연필을 눌러 봐야 알았다
                  // (손님 눈 목록 24 '서2', 12-25).
                  TextButton.icon(
                    key: const ValueKey('add-pronunciation'),
                    onPressed: () => editSentence(startAtPronunciation: true),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(right: 12)),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('발음 추가'),
                  ),
                const SizedBox(height: 5),
                CopyableArea(
                    child: Text(
                  widget.sentence.translation,
                  style: context.texts.bodyLarge
                      .copyWith(color: colors.onSurfaceVariant),
                )),
                // 도우미도 커뮤니티도 로그인해야 쓸 수 있다.
                if (widget.accountId != guestAccountId)
                  TextButton.icon(
                    key: const ValueKey('ask-sentence'),
                    onPressed: () => openSentenceAsk(context,
                        sentence: widget.sentence, accountId: widget.accountId),
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(right: 12)),
                    icon: const Icon(Icons.help_outline_rounded, size: 18),
                    label: const Text(sentenceAskLabel),
                  ),
                if (memoOnTop) ...[
                  // 칸 이름이 위로 반쯤 나온다. 12면 뜻에 붙어 보인다.
                  const SizedBox(height: 20),
                  memoField(),
                ],
                // 내 문장에는 내 이름을 다시 적지 않는다. 맨 위에 '내 문장'이라고
                // 적혀 있다(12-28).
                if (widget.sentence.author.isNotEmpty &&
                        (widget.shared?.authorId ?? widget.sentence.authorId) !=
                            widget.accountId ||
                    canReportShared) ...[
                  const SizedBox(height: 12),
                  Row(
                    key: const ValueKey('sentence-author'),
                    children: [
                      // 올린 사람 프로필 사진. 없으면 사람 아이콘(5차 338, 사용자 요청).
                      AuthorAvatar(
                          authorId: widget.shared?.authorId ??
                              widget.sentence.authorId,
                          radius: 11,
                          iconSize: 14),
                      const SizedBox(width: 6),
                      Text(
                        widget.sentence.author.isEmpty
                            ? '익명'
                            : widget.sentence.author,
                        style: context.texts.labelMedium
                            .copyWith(color: colors.onSurfaceVariant),
                      ),
                      // 남이 올린 문장은 신고·차단할 수 있다(애플 1.2,
                      // 2026-12-15). 올린 사람 줄 끝에 둔다 - 머리줄은 이미 꽉 찼다.
                      if (canReportShared) ...[
                        const Spacer(),
                        IconButton(
                          key: const ValueKey('shared-sentence-options'),
                          tooltip: '신고·차단',
                          visualDensity: VisualDensity.compact,
                          onPressed: openSharedOptions,
                          icon: Icon(Icons.more_horiz_rounded,
                              color: colors.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                TextWordPicks(
                  text: widget.sentence.text,
                  language: widget.sentence.language,
                  onPick: saveWord,
                  saved: savedWords,
                ),
                // 내 기록은 내 문장일 때만 보인다. 저장하지 않은 남의 문장에는 보이지 않는다.
                if (widget.saved) ...[
                  const SizedBox(height: 18),
                  // 위에도 문장이 있어서, 아래 줄이 '연습하는 자리'라는 것을
                  // 이름으로 알린다(5차).
                  // 마이크 그림은 바로 아래 단추에 있다(12-28).
                  Text('따라 말하기',
                      style: context.texts.labelLarge
                          .copyWith(color: colors.onSurface)),
                  const SizedBox(height: 8),
                  SpeechPracticeView(
                    key: const ValueKey('sentence-speech-practice'),
                    phrase: widget.sentence.text,
                    localeId: _ttsLocales[widget.sentence.language] ?? 'en-US',
                    recognizer: recognizer,
                    enabled: !recordingVoice,
                    // 위에 다른 창이 뜨면 마이크를 끈다.
                    here: (ModalRoute.of(context)?.isCurrent ?? true) &&
                        !recordingVoice,
                    hasNext: false,
                    reduceMotion: MediaQuery.disableAnimationsOf(context),
                    onBeforeStart: () => unawaited(AudioFocus.instance.claim()),
                    onAttempt: recordPracticeAttempt,
                    onComplete: (score) => unawaited(completePractice(score)),
                  ),
                  Center(
                    child: MyVoiceRow(
                      here: ModalRoute.of(context)?.isCurrent ?? true,
                      playOriginal: () async =>
                          await speakControlsKey.currentState?.playOnce() ??
                          false,
                      onRecording: holdPractice,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _PrivateSectionLabel(),
                  const SizedBox(height: 12),
                  SentenceAffinityBar(
                    key: const ValueKey('sentence-affinity'),
                    affinity: affinityOf(activity),
                    // 오늘 남은 몫까지 알려 준다(5차 566).
                    activity: activity,
                    loading: loading,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ActivityCountCard(
                          icon: Icons.headphones_rounded,
                          // 홈 '내 문장 기록'과 같은 말·단위로(5차). 예전 '0번 내가 들음'.
                          label: '듣기',
                          count: activity.listenCount,
                          loading: loading,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActivityCountCard(
                          icon: Icons.mic_rounded,
                          label: '따라 말하기',
                          count: activity.practiceCount,
                          loading: loading,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // 따라 말한 적이 없으면 이 줄을 두지 않는다. 전에는 '아직 따라 말해
                  // 보지 않았어요'라고 적었는데, 바로 위 칸의 '0회 따라 말하기'가 같은
                  // 말이다(12-28).
                  if (activity.lastPracticedAt != null)
                    _HistoryLine(
                      icon: Icons.history_rounded,
                      text:
                          '마지막 연습 ${relativeDayLabel(DateTime.now(), activity.lastPracticedAt!)}',
                    ),
                  if (widget.sentence.addedAt != null)
                    _HistoryLine(
                      icon: Icons.bookmark_added_outlined,
                      text:
                          '${relativeDayLabel(DateTime.now(), widget.sentence.addedAt!)} 추가',
                    ),
                ],
                if (widget.saved && !memoOnTop) ...[
                  const SizedBox(height: 14),
                  memoField(),
                ],
                const SizedBox(height: 14),
                ClipSentenceMatchesSection(
                  sentence: widget.sentence.text,
                  searchAtOnce: widget.showClipMatches,
                  onBackFromClip: _reopenAfterClip(),
                ),
                const SizedBox(height: 10),
                if (!widget.saved &&
                    widget.shared != null &&
                    widget.onSaveShared != null) ...[
                  // 위 숫자가 무엇을 센 것인지 여기서 말로 적는다(5차 458).
                  if (importedByLabel(sharedImports) != null) ...[
                    Text(
                      importedByLabel(sharedImports)!,
                      key: const ValueKey('detail-import-line'),
                      style: context.texts.bodySmall
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                  ],
                  FilledButton.icon(
                    key: const ValueKey('save-shared-sentence'),
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      await widget.onSaveShared!();
                      if (navigator.mounted) navigator.pop();
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('내 문장으로 가져오기'),
                  ),
                  const SizedBox(height: 6),
                ],
                if (widget.saved)
                  SwitchListTile(
                    value: activity.routineEnabled,
                    onChanged:
                        loading || changingRoutine ? null : changeRoutine,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    secondary: const Icon(Icons.repeat_rounded),
                    // 전에는 '홈 말하기 루틴'이라는 이름 아래에 '앵무새가 홈에서 이
                    // 문장을 말해요.'라고 풀이했다. 이름이 그 말을 하게 바꾼다. 문장
                    // 목록의 '앵무새 끄기'와 같은 스위치다(군더더기 덜기, 12-28).
                    title: const Text(
                      sentenceRoutineSwitchLabel,
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                if (widget.saved)
                  ReviewSwitch(
                    book: SentenceReviewStore.book,
                    accountId: widget.accountId,
                    itemId: widget.sentence.id,
                  ),
                if (widget.saved && widget.sentence.id.startsWith('my-')) ...[
                  TextButton.icon(
                    onPressed: removeSentence,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('내 문장에서 지우기'),
                  ),
                ],
                const SizedBox(height: 10),
                if (widget.saved && widget.shared == null && !canPublish) ...[
                  FilledButton.icon(
                    key: const ValueKey('publish-sentence-disabled'),
                    onPressed: null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.public_off_rounded),
                    label: const Text('둘러보기에 공유하기'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    publishBlockedReason ?? '',
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
                if (canPublish)
                  FilledButton.icon(
                    key: const ValueKey('publish-sentence'),
                    onPressed: publishing ? null : togglePublish,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: Icon(published == true
                        ? Icons.public_off_rounded
                        : Icons.public_rounded),
                    label:
                        Text(published == true ? '둘러보기 공유 취소' : '둘러보기에 공유하기'),
                  ),
              ],
            ),
          ),
          // 시트 안에 띄운다. 스낵바·토스트는 시트 뒤에 깔려 보이지 않는다(5차 390).
          if (sheetNotice != null)
            Positioned(
              left: 16,
              right: 16,
              // 아래가 아니라 위에 띄운다. 아래에 두면 '둘러보기에 공유하기'
              // 같은 시트 맨 밑 버튼을 가린다(5차 390).
              top: 4,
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
                          key: const ValueKey('sentence-detail-notice'),
                          style: context.texts.bodyMedium
                              .copyWith(color: colors.onInverseSurface),
                        ),
                      ),
                      NoticeActionButton(noticeAction, onTap: hideNotice),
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

class _ActivityCountCard extends StatelessWidget {
  const _ActivityCountCard({
    required this.icon,
    required this.label,
    required this.count,
    required this.loading,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            loading ? '—' : '$count번',
            style: context.texts.headlineSmall,
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: context.texts.labelSmall
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SharedMessage extends StatelessWidget {
  const _SharedMessage({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(children: [
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel ?? '')),
        ]),
      );
}

/// 친밀도·들은 횟수·연습 기록·메모는 이 기기와 내 계정에만 있고 공유해도 공개되지 않는다.
class _PrivateSectionLabel extends StatelessWidget {
  const _PrivateSectionLabel();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('private-section'),
      children: [
        Icon(Icons.lock_outline_rounded,
            size: 15, color: colors.onSurfaceVariant),
        const SizedBox(width: 6),
        // 옆에 '공유해도 공개되지 않아요'가 붙어 있었다. 제목이 이미 그 말이다
        // (군더더기 덜기, 12-28).
        Expanded(
          child: Text('나만 보는 기록',
              style: context.texts.labelMedium
                  .copyWith(color: colors.onSurfaceVariant)),
        ),
      ],
    );
  }
}

class _MasteryBadge extends StatelessWidget {
  const _MasteryBadge({required this.mastery, required this.affinity});

  final SentenceMastery mastery;
  final SentenceAffinity affinity;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = affinityChipColors(affinity.level);
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 2, 8, 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SvgPicture.asset(
            'assets/badges/affinity_${affinity.level.clamp(1, SentenceAffinity.maxLevel)}.svg',
            width: 18,
            height: 18),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            'Lv.${affinity.level} ${affinity.name}',
            style: context.texts.labelSmall.copyWith(color: foreground),
          ),
        ),
      ]),
    );
  }
}

class _HistoryLine extends StatelessWidget {
  const _HistoryLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 7),
        Flexible(
          child:
              Text(text, style: context.texts.bodySmall.copyWith(color: color)),
        ),
      ]),
    );
  }
}

/// 문장 상세의 스위치 이름. 켜 두면 홈 앵무새가 이 문장을 말한다.
const String sentenceRoutineSwitchLabel = '앵무새가 말하기';
