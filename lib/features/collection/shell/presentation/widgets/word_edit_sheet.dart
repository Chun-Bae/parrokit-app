// 낱말 고치기. 낱말·뜻·발음·유의어·예문을 한 화면에서 고친다(5차 469).
//
// 언어도 2026-11-29(6차 반복 71, 사용자 요청)에 더했다. 낱말은 보고 있던
// 언어 탭으로 저장되므로, 영어 탭에서 일본어 낱말을 넣으면 영어로 들어갔다.
//
// 낱말 자체는 2026-11-29(6차 반복 70, 사용자 요청)에 더했다. 그전에는 오타를
// 고치려면 지우고 다시 넣어야 했고, 그러면 새 id가 생겨 복습 기록이 날아갔다.
// 문장 쪽은 처음부터 글을 고칠 수 있었다(MySentenceStore.update) - 그쪽과
// 같은 결로 맞춘다: id는 그대로 두고, 같은 낱말이 이미 있으면 막는다.
//
// 전에는 항목마다 작은 창이 따로 떴다. 뜻 고치기, 발음 적기, 유의어 적기,
// 예문 하나씩 고치기가 각각 다른 시기에 붙은 탓이다. 한 낱말을 손보려면
// 창을 네 번 열었다 닫아야 했다.
//
// 저장은 한 번에 한다(MyWordStore.saveEdits).
//
// 자동 채우기도 여기 둔다(5차 470, 사용자 지적). 상세에만 있었더니, 예문을
// 손보러 이 창에 들어온 사람이 자동으로 받으려면 창을 닫고 나가야 했다.

import 'package:parrokit/features/settings/more/presentation/sections/more_assist_buttons.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/removed_example.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_example_fill.dart';
import 'package:parrokit/core/content/assist_error_note.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/core/shared/widgets/assist_fill_button.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/optional_field_label.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/core/shared/widgets/sentence_topic_chips.dart';
import 'package:parrokit/core/shared/widgets/switch_language_chips.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/widgets/sheet_form_layout.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/example_count_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_web_search_row.dart';

/// 고치기 시트를 연다. 저장했으면 바뀐 낱말을 돌려준다.
Future<MyWord?> showWordEditSheet(
  BuildContext context, {
  required MyWord word,
  required String accountId,
  SentenceAssist? assist,
}) =>
    showAppSheet<MyWord>(
      context: context,
      builder: (_) => WordEditSheet(
        word: word,
        accountId: accountId,
        assist: assist,
      ),
    );

class WordEditSheet extends StatefulWidget {
  const WordEditSheet({
    super.key,
    required this.word,
    required this.accountId,
    this.assist,
  });

  final MyWord word;
  final String accountId;

  /// 테스트에서 가짜를 넣는 자리. 비우면 서버를 부른다.
  final SentenceAssist? assist;

  @override
  State<WordEditSheet> createState() => _WordEditSheetState();
}

class _WordEditSheetState extends State<WordEditSheet> {
  /// 어느 언어에 둘지. 아는 언어가 아니면(백업에서 들어온 낱말 등) 그대로
  /// 들고 있다가 그대로 저장한다 - 고르지 않은 언어로 옮기지 않는다.
  late String _language = widget.word.language;
  late String _topic = widget.word.topic;
  late final _word = TextEditingController(text: widget.word.word);
  late final _meaning = TextEditingController(text: widget.word.meaning);
  late final _pronunciation =
      TextEditingController(text: widget.word.pronunciation);
  late final _synonymInput = TextEditingController();
  late List<String> _synonyms = [...widget.word.synonyms];

  /// 예문마다 원문·뜻 입력칸을 짝으로 둔다. 문장에서 저장한 예문은
  /// 그 문장과의 연결(sourceSentenceId)을 그대로 들고 간다.
  late final List<TextEditingController> _exampleTexts = [
    for (final e in widget.word.examples) TextEditingController(text: e.text),
  ];
  late final List<TextEditingController> _exampleMeanings = [
    for (final e in widget.word.examples)
      TextEditingController(text: e.translation),
  ];
  late final List<String> _exampleSources = [
    for (final e in widget.word.examples) e.sourceSentenceId,
  ];

  late final SentenceAssist _assist = widget.assist ??
      // 앱에 하나 있는 것을 받는다(5차 564). 없는 곳(테스트)에서는 새로 만든다.
      context.read<CloudSentenceAssist?>() ??
      CloudSentenceAssist();

  bool _saving = false;
  bool _filling = false;
  bool _fillingExamples = false;

  /// 오늘 남은 횟수. 이 창은 열릴 때 한 번 물어본다(5차 473).
  /// 전에는 아예 묻지 않아서, 다 쓴 뒤에도 단추가 눌렸다.
  /// 앱이 이미 받아 둔 숫자가 있으면 그것으로 먼저 보여 준다(5차 565).
  ///
  /// 한도 조회는 앱에 하나뿐이라 다른 화면이 받아 둔 값이 있다. 그걸
  /// 두고도 '횟수 확인 중…'에 묶어 두고 단추를 막았다. 서버가 쉬다
  /// 깨면 조회가 15초씩 두 번 걸려서, 아는 값을 들고 30초를 기다렸다.
  late bool _usageChecked = _assist.dailyLimit != null;

  /// 아직 횟수를 묻는 중인지. 묻는 동안에는 채우기 단추를 막는다(5차 515).
  /// 한도를 모르는 채로 누르면 다 쓴 사람도 눌러 본 뒤에야 막혔다는 걸
  /// 알게 된다. 성공이든 실패든 한 번 끝나면 다시 열어 준다.
  /// 이미 아는 값이 있으면 기다리지 않는다(5차 565).
  late bool _usageLoading = _assist.dailyLimit == null;

  /// 오늘 뜻·발음 채우기를 몇 번 썼나. **추가 시트의 _assistUsed와 같은
  /// 식이어야 한다**(6차 반복 72). 식이 갈라지면 두 창이 같은 수를 다르게
  /// 말한다 - 5차 546에서 겪은 것이고, 아직 한 번 남은 줄 알고 누르면 돈
  /// 주고 산 몫이 깎인다.
  int? get _assistUsed => assistUsedToday(
        limit: _assist.dailyLimit,
        remaining: _assist.remainingToday,
        credits: _assist.assistCredits ?? 0,
      );

  /// 오늘 예문을 몇 개 만들었나. 뜻·발음과 다른 한도다.
  int? get _examplesUsed => assistUsedToday(
        limit: _assist.exampleDailyLimit,
        remaining: _assist.examplesRemainingToday,
        credits: _assist.exampleCredits ?? 0,
      );

  bool get _exhausted =>
      _usageChecked &&
      assistExhausted(
        used: _assistUsed,
        limit: _assist.dailyLimit,
        credits: _assist.assistCredits ?? 0,
      );

  /// 오늘 예문을 다 만들었나. 뜻·발음 채우기 횟수와는 다른 한도다.
  bool get _examplesExhausted =>
      _usageChecked && _assist.examplesRemainingToday == 0;

  /// 뜻과 발음이 이미 다 차 있는지. 채우기가 할 일이 없다(5차 525).
  ///
  /// 한때 하나라도 적혀 있으면 막게 했다가 되돌렸다(5차 557, 사용자 결정).
  /// 문장 쪽은 재료 둘이 결과 하나를 두고 다투지만, 단어는 재료가 낱말
  /// 하나뿐이고 뜻과 발음은 둘 다 결과다. huge의 발음은 뜻을 뭐라 적었든
  /// 휴지다. 어긋날 자리가 없으니 막을 까닭도 없다.
  ///
  /// 사전에서 뜻을 보고 손으로 적은 뒤 발음만 받는 길이 흔하다.
  ///
  /// _fillBasics는 둘 다 찼을 때 서버를 부르지 않고 돌아선다(한도를
  /// 아끼려는 것이라 맞다). 그런데 단추는 켜진 채였고 까닭은 시트 맨
  /// 아래에만 적혀서, 눌러도 아무 일이 없는 것처럼 보였다.
  bool get _basicsFilled =>
      _meaning.text.trim().isNotEmpty && _pronunciation.text.trim().isNotEmpty;

  /// 뜻·발음 단추를 보일지. 문장 고치기 창과 같다(12-29) - 둘 다 차 있으면
  /// 누를 일이 없어 숨기고, 칸을 비우면 나타나 그 뒤로는 그대로 둔다.
  late bool _fillSeen = !_basicsFilled;
  bool get _fillShown => _fillSeen = _fillSeen || !_basicsFilled;

  /// 예문 단추가 막힌 까닭. 단추 바로 아래 줄에 적는다.
  ///
  /// 전에는 _notice에만 적었는데 그 줄은 예문 칸을 다 지나 시트 맨 아래에
  /// 있어서, 단추를 눌러도 아무 일도 안 일어난 것처럼 보였다(5차 506).
  String? get _examplesBlocked => examplesBlockedText(
        exhausted: _examplesExhausted,
        maxPerWord: _assist.maxExamplesPerWord,
        texts: _exampleTexts,
      );

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _exampleTexts.length; i++) {
      _watchExample(_exampleTexts[i], _exampleMeanings[i]);
    }
    // 손으로 적어 넣어도 단추가 제때 꺼지게 한다(5차 525).
    _word.addListener(_onBasicsChanged);
    _meaning.addListener(_onBasicsChanged);
    _pronunciation.addListener(_onBasicsChanged);
    _assist.refreshUsage().then((_) {
      if (mounted) {
        setState(() {
          _usageChecked = true;
          _usageLoading = false;
        });
      }
    }).catchError((_) {
      // 못 읽어도 단추는 쓸 수 있게 둔다. 서버가 막으면 그때 알린다.
      if (mounted) {
        setState(() {
          _usageChecked = false;
          _usageLoading = false;
        });
      }
    });
  }

  String? _notice;

  /// 지금 저장을 막는 까닭. 누르기 전에 보여 준다(5차 504).
  ///
  /// 빈 예문 칸은 그냥 버리지만, **뜻만 적어 둔 칸**은 버리면 적은 글이
  /// 말없이 사라진다.
  String? get _blocked {
    // 낱말을 비우면 무엇을 외우는지가 사라진다. 추가 시트도 같은 칸만 꼭
    // 받는다(별표가 붙은 칸).
    if (_word.text.trim().isEmpty) return '낱말을 적어 주세요.';
    final at = wordExampleMissingTextAt(
      [for (final c in _exampleTexts) c.text],
      [for (final c in _exampleMeanings) c.text],
    );
    return at == null ? null : wordExampleNeedsTextMessage(at);
  }

  /// 뜻·발음 단추 아래에 적을 말. 적을 것이 없으면 null.
  ///
  /// 막힌 까닭과 '횟수 확인 중'만 적는다(2026-12-09, 사용자 요청). 전에는
  /// '한 번만 채우면 돼요 · 오늘 1/3회'처럼 할 일과 쓴 횟수를 풀어 적었다.
  String? get _basicsHint => _usageLoading
      ? assistUsageLoadingLabel
      : _basicsFilled
          ? wordFillBasicsDoneHint
          : _exhausted
              ? assistQuotaExhaustedMessage
              : null;

  /// 패롯으로 더 받는 창을 닫은 뒤 새 횟수로 다시 그린다.
  Future<void> _refreshUsage() async {
    await _assist.refreshUsage();
    if (mounted) setState(() {});
  }

  /// 예문 단추 아래에 적을 말. 적을 것이 없으면 null(2026-12-09, 사용자
  /// 요청 - '겹치지 않는 예문을 받아요 · 오늘 N회'를 뺐다).
  String? get _examplesHint =>
      _usageLoading ? assistUsageLoadingLabel : _examplesBlocked;

  /// 적는 대로 단추와 안내가 따라 바뀐다.
  void _watchExample(
      TextEditingController text, TextEditingController meaning) {
    text.addListener(_onExampleChanged);
    meaning.addListener(_onExampleChanged);
  }

  void _onExampleChanged() {
    if (mounted) setState(() {});
  }

  void _onBasicsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _word.removeListener(_onBasicsChanged);
    _meaning.removeListener(_onBasicsChanged);
    _pronunciation.removeListener(_onBasicsChanged);
    _word.dispose();
    _meaning.dispose();
    _pronunciation.dispose();
    _synonymInput.dispose();
    for (final c in [..._exampleTexts, ..._exampleMeanings]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addSynonym() {
    final one = tidyTypedWord(_synonymInput.text);
    if (one.isEmpty) return;
    if (_synonyms.length >= synonymsMaxCount) {
      setState(() => _notice = '유의어는 $synonymsMaxCount개까지 넣을 수 있어요.');
      return;
    }
    if (_synonyms.any((s) => s.toLowerCase() == one.toLowerCase())) {
      setState(() => _notice = '이미 있는 유의어예요.');
      return;
    }
    setState(() {
      _synonyms = [..._synonyms, one];
      _synonymInput.clear();
      _notice = null;
    });
  }

  void _addExampleField() {
    if (_exampleTexts.length >= examplesMaxCount) {
      setState(() => _notice = examplesFullMessage);
      return;
    }
    setState(() {
      final text = TextEditingController();
      final meaning = TextEditingController();
      _watchExample(text, meaning);
      _exampleTexts.add(text);
      _exampleMeanings.add(meaning);
      _exampleSources.add('');
      _notice = null;
    });
  }

  void _removeExampleField(int index) {
    final gone = RemovedExample(
        index: index,
        text: _exampleTexts[index].text,
        meaning: _exampleMeanings[index].text,
        source: _exampleSources[index]);
    setState(() {
      _exampleTexts.removeAt(index).dispose();
      _exampleMeanings.removeAt(index).dispose();
      _exampleSources.removeAt(index);
      if (!gone.isBlank) _removedExample = gone;
      _notice = null;
    });
  }

  /// 방금 지운 예문. 그 자리에 되돌리는 줄을 둔다.
  RemovedExample? _removedExample;

  void _undoRemoveExample() {
    final gone = _removedExample;
    if (gone == null || _exampleTexts.length >= examplesMaxCount) return;
    setState(() {
      final at = gone.slotIn(_exampleTexts.length);
      final text = TextEditingController(text: gone.text);
      final meaning = TextEditingController(text: gone.meaning);
      _watchExample(text, meaning);
      _exampleTexts.insert(at, text);
      _exampleMeanings.insert(at, meaning);
      _exampleSources.insert(at, gone.source);
      _removedExample = null;
      _notice = null;
    });
  }

  /// 뜻과 발음만 받아 빈 칸을 채운다(5차 472, 사용자 요청).
  ///
  /// 예문은 아래 '예문 채우기'가 맡는다. 둘은 쓰임이 다르다 - 뜻·발음은
  /// 한 번 채우면 끝이고 예문은 여러 개를 더 받는다.
  Future<void> _fillBasics() async {
    if (_filling || _saving) return;
    if (_meaning.text.trim().isNotEmpty &&
        _pronunciation.text.trim().isNotEmpty) {
      setState(() => _notice = '뜻과 발음을 이미 적어 두었어요.');
      return;
    }
    setState(() {
      _filling = true;
      _notice = null;
    });
    String? note;
    try {
      // count 0이면 서버가 예문을 만들지 않는다.
      final suggestion = await _assist.suggestWord(
        // 고른 언어와 적는 중인 낱말로 받는다(6차 반복 70·71). 언어를
        // 바로잡고 채우기를 누르면 그 언어의 뜻이 와야 한다.
        language: _language,
        // 적는 중인 낱말로 받는다(6차 반복 70). 오타를 고친 뒤 채우기를
        // 누르면, 저장 전이어도 고친 낱말의 뜻이 와야 한다.
        word: _word.text.trim(),
        count: 0,
      );
      if (!mounted) return;
      final meaning = suggestion.translation?.trim() ?? '';
      final sound = suggestion.pronunciation?.trim() ?? '';
      if (_meaning.text.trim().isEmpty && meaning.isNotEmpty) {
        _meaning.text = meaning;
      }
      if (_pronunciation.text.trim().isEmpty && sound.isNotEmpty) {
        _pronunciation.text = sound;
      }
      if (meaning.isEmpty && sound.isEmpty) {
        note = '받지 못했어요. 잠시 뒤 다시 해 주세요.';
      }
    } catch (e) {
      note = assistErrorNote(e, fallback: '받지 못했어요. 잠시 뒤 다시 해 주세요.');
    } finally {
      if (mounted) {
        setState(() {
          _filling = false;
          // 다 썼다는 말은 단추 바로 아래에 이미 있다. 두 번 적지 않는다.
          _notice = note == _basicsHint ? null : note;
        });
      }
    }
  }

  /// 예문만 받는다(5차 472, 사용자 요청).
  ///
  /// 아직 저장하지 않은 입력칸을 그대로 쓰고, 지금 칸의 예문을 겹치지
  /// 않게 서버로 함께 보낸다.
  Future<void> _fillExamples() async {
    if (_fillingExamples || _saving) return;
    // 상한을 모르면 묻기 전에 서버에 물어 온다. 모르는 채로 물으면 시트가
    // 틀린 상한을 적고, 서버가 깎을 개수를 고르게 된다(5차 507).
    if (_assist.maxExamplesPerWord == null) {
      setState(() => _fillingExamples = true);
      await _assist.refreshUsage();
      if (!mounted) return;
      setState(() => _fillingExamples = false);
    }
    final askRoom = exampleAskRoom(
      remainingToday: _assist.examplesRemainingToday,
      maxPerWord: _assist.maxExamplesPerWord,
      texts: _exampleTexts,
    );
    if (askRoom == null) {
      // 까닭은 _examplesBlocked가 단추 바로 아래에 적는다. 누르기 전에는
      // 한도를 몰라 단추가 열려 있으므로, 눌러서 여기까지 오는 길이 실제로
      // 있다(5차 506·513).
      setState(() {});
      return;
    }
    final emptySlots = emptyExampleSlots(_exampleTexts);
    final count = await askExampleCount(
      context,
      room: askRoom,
      already: filledExampleTexts(_exampleTexts).length,
      maxPerWord: _assist.maxExamplesPerWord,
      remainingToday: _assist.examplesRemainingToday,
      exampleCredits: _assist.exampleCredits,
    );
    if (!mounted || count == null) return;

    setState(() {
      _fillingExamples = true;
      _notice = null;
    });
    String? note;
    try {
      final suggestion = await _assist.suggestWord(
        language: _language,
        word: _word.text.trim(),
        // 적어 둔 뜻으로 예문을 짓게 한다(2026-12-02).
        meaning: _meaning.text,
        existingExamples: filledExampleTexts(_exampleTexts),
        count: count,
      );
      if (!mounted) return;
      placeSuggestedExamples(
        examples: suggestion.examples,
        emptySlots: emptySlots,
        texts: _exampleTexts,
        meanings: _exampleMeanings,
        maxCount: examplesMaxCount,
        // 고치기 창은 예문마다 출처 칸을 함께 든다.
        onAppend: () => _exampleSources.add(''),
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
          _fillingExamples = false;
          _notice = note == _examplesHint ? null : note;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    // 비어 있는 예문 칸은 버린다. 칸만 열어 두고 저장해도 괜찮아야 한다.
    final examples = <WordExample>[
      for (final (index, c) in _exampleTexts.indexed)
        if (c.text.trim().isNotEmpty)
          WordExample(
            text: c.text.trim(),
            translation: _exampleMeanings[index].text.trim(),
            sourceSentenceId: _exampleSources[index],
          ),
    ];
    final result = await MyWordStore.saveEdits(
      widget.accountId,
      widget.word.id,
      from: widget.word,
      word: _word.text,
      language: _language,
      meaning: _meaning.text,
      pronunciation: _pronunciation.text,
      synonyms: _synonyms,
      examples: examples,
      topic: _topic,
    );
    if (!mounted) return;
    if (result != WordEditResult.saved) {
      setState(() {
        _saving = false;
        // 이미 있는 낱말은 다시 눌러도 안 된다. 저장 실패와 다른 말을 쓴다.
        _notice = wordEditFailedText(result);
      });
      return;
    }
    Navigator.of(context).pop(widget.word.copyWith(
      language: _language,
      word: _word.text.trim(),
      meaning: _meaning.text.trim(),
      pronunciation: _pronunciation.text.trim(),
      synonyms: _synonyms,
      examples: examples,
      topic: _topic,
    ));
  }

  /// 예문 한 짝(원문 + 뜻)을 한 장에 담는다(5차 565). 추가 시트와 같은 꼴.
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
              IconButton(
                key: ValueKey('edit-word-example-remove-$index'),
                tooltip: '이 예문 지우기',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => _removeExampleField(index),
                icon: Icon(Icons.close_rounded,
                    size: 18, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          EnterMovesOn(
              child: TextField(
            key: ValueKey('edit-word-example-$index'),
            controller: _exampleTexts[index],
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
                key: ValueKey('edit-word-example-meaning-$index'),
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

  /// 처음과 달라진 것이 있는지. 있으면 뒤로·밀어서 닫기에 버릴지 묻는다.
  /// 전에는 고친 뜻·예문(자동 채우기로 받은 것까지)이 뒤로 한 번에 묻지 않고
  /// 사라졌다(안드로이드 점검 153 — 단어 추가 창은 62번부터 묻는다). 저장하면
  /// Navigator.pop으로 바로 닫혀 묻지 않는다.
  bool get _changed {
    final before = widget.word;
    if (_language != before.language) return true;
    if (_topic != before.topic) return true;
    if (_word.text.trim() != before.word.trim()) return true;
    if (_meaning.text.trim() != before.meaning.trim()) return true;
    if (_pronunciation.text.trim() != before.pronunciation.trim()) return true;
    if (!listEquals(_synonyms, before.synonyms)) return true;
    if (_exampleTexts.length != before.examples.length) return true;
    for (final (i, c) in _exampleTexts.indexed) {
      if (c.text.trim() != before.examples[i].text.trim()) return true;
    }
    for (final (i, c) in _exampleMeanings.indexed) {
      if (c.text.trim() != before.examples[i].translation.trim()) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          _word,
          _meaning,
          _pronunciation,
          ..._exampleTexts,
          ..._exampleMeanings,
        ]),
        builder: (context, child) => DraftPopScope(
            hasDraft: _changed,
            filling: _filling || _fillingExamples,
            child: child!),
        child: _sheet(context),
      );

  Widget _sheet(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // 막힌 까닭이 있으면 그것부터 적는다. 꺼진 단추 바로 위다(5차 504).
    final blocked = _blocked;
    final notice = blocked ?? _notice;
    return SafeArea(
      top: false,
      // 가운데만 구르고 저장은 바닥에 붙어 있는다. 추가 시트와 같다(5차 565).
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SheetFormLayout(
          header: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text('단어 고치기', style: context.texts.titleLarge),
                  ),
                  // 어느 언어에 둘지. 보관함 필터 줄과 같은 고르개다
                  // (6차 반복 71). 언어를 바꾸면 낱말이 그 탭으로 옮겨
                  // 간다 - 복습 기록은 id에 묶여 있어 따라온다.
                  //
                  // 머리줄에 둔다. 본문에 한 줄을 더하면 시트가 길어져
                  // 작은 화면에서 아래 단추가 접히는 자리로 밀려난다.
                  LearningLanguagePicker(
                    key: const ValueKey('edit-word-language'),
                    value: _language,
                    compact: true,
                    onChanged: (next) => setState(() => _language = next),
                  ),
                ],
              ),
            ),
            // 오늘 쓴 횟수. 추가 시트 머리와 같은 배지다(2026-12-09).
            //
            // 전에는 두 단추 아래 꼬리말 끝에 '오늘 1/3회 사용'을 이었다
            // (6차 반복 72 - 이 창만 횟수를 안 보여 줬다). 사용자 요청으로
            // 꼬리말을 뺀 뒤로 여기 둔다. 꼬리말 두 줄이 빠져 시트는 짧아졌다.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, AppSpacing.xs, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: context.tokens.surfaceContainer,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_fillShown) ...[
                        AssistUsagePair(
                          kind: AssistKind.meaning,
                          used: _assistUsed,
                          limit: _assist.dailyLimit,
                          credits: _assist.assistCredits ?? 0,
                          key: const ValueKey('edit-word-assist-usage'),
                        ),
                        const SizedBox(width: 10),
                      ],
                      AssistUsagePair(
                        kind: AssistKind.example,
                        used: _examplesUsed,
                        limit: _assist.exampleDailyLimit,
                        credits: _assist.exampleCredits ?? 0,
                        key: const ValueKey('edit-word-examples-usage'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ]),
          body: Padding(
            padding:
                const EdgeInsets.fromLTRB(20, AppSpacing.lg, 20, AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 웹 사전으로 찾아보는 줄. 추가 시트와 같은 줄을 칸
                // 위에 둔다(2026-12-03, 사용자 요청). 언어는 지금 고른
                // 언어를 따른다.
                WordWebSearchRow(
                  key: const ValueKey('edit-word-web-search'),
                  language: _language,
                  word: () => _word.text,
                  onNeedsWord: () =>
                      setState(() => _notice = wordSearchNeedsWordHint),
                  onOpen: () {
                    if (_notice == wordSearchNeedsWordHint) {
                      setState(() => _notice = null);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                // 낱말 칸. 추가 시트와 같은 차례로 둔다 - 단어, 뜻,
                // 발음(6차 반복 70). 길이도 추가 시트와 같게 80자다.
                TextField(
                  key: const ValueKey('edit-word-word-input'),
                  controller: _word,
                  maxLength: wordMaxLength,
                  textInputAction: TextInputAction.next,
                  decoration:
                      filledInputDecoration(context, label: wordFieldLabel),
                ),
                SwitchLanguageChips(
                  text: _word,
                  language: _language,
                  onChanged: (next) => setState(() => _language = next),
                ),
                const SizedBox(height: AppSpacing.sm),
                // 테두리를 없애고 면으로 그린다(5차 565, 사용자 요청).
                // 안 적어도 되는 칸에는 꼬리말을 붙이지 않는다.
                EnterMovesOn(
                    child: TextField(
                  key: const ValueKey('edit-word-meaning-input'),
                  controller: _meaning,
                  maxLength: meaningMaxLength,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.next,
                  inputFormatters: const [
                    PastedLineJoiner(join: joinPastedMeanings)
                  ],
                  decoration:
                      filledInputDecoration(context, label: wordMeaningLabel),
                )),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const ValueKey('edit-word-pronunciation-input'),
                  controller: _pronunciation,
                  maxLength: meaningMaxLength,
                  decoration: filledInputDecoration(
                    context,
                    label: wordPronunciationLabel,
                    hint: pronunciationHint(_language),
                  ),
                ),
                // 문장 추가와 같은 차례로 둔다(5차 556, 사용자 요청).
                // 단어 - 뜻 - 발음 - 단추. 전에는 낱말 옆에 있었다(470).
                if (_fillShown) ...[
                  const SizedBox(height: AppSpacing.xl),
                  // 저장 단추와 헷갈리지 않게 가운데에 작게 둔다
                  // (2026-12-09, 사용자 요청). 추가 시트와 같은 단추다.
                  Center(
                    child: assistFillButton(
                      context,
                      key: const ValueKey('edit-word-fill'),
                      kind: AssistKind.meaning,
                      label: wordFillBasicsLabel,
                      busy: _filling,
                      onPressed: _filling ||
                              _saving ||
                              _usageLoading ||
                              _exhausted ||
                              _basicsFilled
                          ? null
                          : _fillBasics,
                    ),
                  ),
                  // 막힌 까닭만 적는다. 추가 시트와 같다(2026-12-09).
                  if (_basicsHint case final hint?) ...[
                    const SizedBox(height: AppSpacing.xs + 2),
                    Center(
                      child: Text(
                        hint,
                        key: const ValueKey('edit-word-autofill-hint'),
                        textAlign: TextAlign.center,
                        style: context.texts.bodySmall
                            .copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                    if (_exhausted && !_basicsFilled)
                      MoreAssistButtons(
                          assist: _assist, onClosed: _refreshUsage),
                  ],
                ],
                const SizedBox(height: AppSpacing.lg),
                SentenceTopicChips(
                  topic: _topic,
                  none: myOwnWordTopic,
                  onChanged: (next) => setState(() => _topic = next),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(wordSynonymLabel, style: context.texts.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('edit-word-synonym-input'),
                        controller: _synonymInput,
                        onSubmitted: (_) => _addSynonym(),
                        decoration:
                            filledInputDecoration(context, label: '하나씩 적고 추가'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      key: const ValueKey('edit-word-synonym-add'),
                      onPressed: _addSynonym,
                      child: const Text('추가'),
                    ),
                  ],
                ),
                if (_synonyms.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (index, one) in _synonyms.indexed)
                        InputChip(
                          key: ValueKey('edit-word-synonym-$index'),
                          label: Text(one),
                          deleteButtonTooltipMessage: '$one 빼기',
                          onDeleted: () => setState(() =>
                              _synonyms = [..._synonyms]..removeAt(index)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                Text(wordExampleLabel, style: context.texts.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                ...withRemovedExampleRow(
                  [
                    for (final (index, _) in _exampleTexts.indexed)
                      _exampleCard(index)
                  ],
                  _removedExample,
                  maxCount: examplesMaxCount,
                  onUndo: _undoRemoveExample,
                ),
                // 예문 단추는 예문 칸 아래에 둔다. 추가 시트와 같은
                // 자리다(5차 472·565).
                // 두 단추를 같은 모양·색·키로 가운데에 나란히 둔다
                // (2026-12-09, 사용자 요청). 추가 시트와 같다.
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (_exampleTexts.length < examplesMaxCount)
                        assistAddButton(
                          context,
                          key: const ValueKey('edit-word-example-add'),
                          kind: AssistKind.example,
                          label: '예문 더 넣기',
                          onPressed: _addExampleField,
                        ),
                      assistFillButton(
                        context,
                        key: const ValueKey('edit-word-fill-examples'),
                        kind: AssistKind.example,
                        label: wordFillExamplesLabel,
                        busy: _fillingExamples,
                        onPressed: _fillingExamples ||
                                _saving ||
                                _usageLoading ||
                                _examplesBlocked != null
                            ? null
                            : _fillExamples,
                      ),
                    ],
                  ),
                ),
                if (_examplesHint case final hint?) ...[
                  const SizedBox(height: AppSpacing.xs + 2),
                  Center(
                    child: Text(
                      hint,
                      key: const ValueKey('edit-word-examples-hint'),
                      textAlign: TextAlign.center,
                      style: context.texts.bodySmall
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                  if (_examplesExhausted)
                    MoreAssistButtons(assist: _assist, onClosed: _refreshUsage),
                ],
              ],
            ),
          ),
          footer: DecoratedBox(
            decoration: BoxDecoration(
              // 바탕은 창의 것을 그대로 쓴다. 칠하면 홈에서 연 창에서 이 띠만
              // 푸르게 뜬다.
              border:
                  Border(top: BorderSide(color: context.tokens.dividerSubtle)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('edit-word-save'),
                      onPressed: _saving || blocked != null ? null : _save,
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52)),
                      child: Text(_saving ? '저장 중…' : '저장'),
                    ),
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: AppSpacing.xs + 2),
                    Text(notice,
                        key: const ValueKey('edit-word-notice'),
                        textAlign: TextAlign.center,
                        style: context.texts.bodySmall
                            .copyWith(color: colors.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
