import 'package:parrokit/features/settings/more/presentation/sections/more_assist_buttons.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/core/shared/utils/optional_field_label.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/enter_moves_on.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/theme/components/inputs/app_input_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/widgets/assist_icon.dart';
import 'package:parrokit/core/shared/widgets/assist_fill_button.dart';

import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/cloud_sentence_assist.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/features/community/shared/domain/objectionable_text.dart';
import 'package:parrokit/core/shared/utils/pasted_line_joiner.dart';
import 'package:parrokit/core/shared/utils/write_draft_keeper.dart';
import 'package:parrokit/core/shared/widgets/draft_pop_scope.dart';
import 'package:parrokit/core/shared/widgets/sheet_form_layout.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';
import 'package:parrokit/core/shared/widgets/sentence_topic_chips.dart';
import 'package:parrokit/core/shared/widgets/switch_language_chips.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';

/// 문장 추가 화면을 하단 네비바 위로 열어 저장까지 한다. 취소하면 null.
/// 저장에 실패하면 예외를 그대로 던지니 부른 쪽에서 안내한다.
Future<({AddedSentence sentence, bool added, bool updated})?> addSentenceFlow(
  BuildContext context, {
  required String accountId,
  required String language,
  String initialTopic = myOwnSentenceTopic,
  String initialText = '',
  String initialTranslation = '',
  bool initialCut = false,
}) async {
  // 내가 추가한 문장에는 내 닉네임을 남긴다.
  final author = context.read<UserProvider?>()?.currentUser?.displayName ?? '';
  // 한도 조회는 앱에 하나 있는 것을 쓴다(5차 564).
  final assist = context.read<CloudSentenceAssist?>() ?? CloudSentenceAssist();
  // 단어 추가와 같은 꼴로 바텀시트에 띄운다(5차 565, 사용자 요청).
  final sentence = await showAppSheet<AddedSentence>(
    context: context,
    builder: (_) => AddSentenceScreen(
      accountId: accountId,
      language: language,
      assist: assist,
      initialTopic: initialTopic,
      initialText: initialText,
      initialTranslation: initialTranslation,
      initialCut: initialCut,
    ),
  );
  if (sentence == null) return null;
  return saveAddedSentence(accountId, sentence, author: author);
}

/// 문장 추가 창이 돌려준 것을 담는다. 저장해 둔 문장을 불러왔으면 그 문장을 고친다.
Future<({AddedSentence sentence, bool added, bool updated})> saveAddedSentence(
  String accountId,
  AddedSentence sentence, {
  String author = '',
}) async {
  final savedId = sentence.savedId;
  if (savedId != null) {
    final updated = await MySentenceStore.update(
      accountId,
      savedId,
      language: sentence.language,
      text: sentence.text,
      translation: sentence.translation,
      pronunciation: sentence.pronunciation,
      topic: sentence.topic,
    );
    if (!updated) throw StateError('saved sentence not updated');
    return (sentence: sentence, added: false, updated: true);
  }
  final added = await MySentenceStore.add(
    accountId,
    language: sentence.language,
    text: sentence.text,
    translation: sentence.translation,
    pronunciation: sentence.pronunciation,
    topic: sentence.topic,
    author: author,
  );
  return (sentence: sentence, added: added, updated: false);
}

/// 저장해 둔 문장을 불러온 뒤 원문 칸 아래에 두는 말. 단어 추가와 같은 말이다.
const String sentenceLoadedNote = '저장해 둔 문장을 불러왔어요. 저장하면 이 문장이 바뀌어요.';

/// '이미 있는 문장이에요' 창. 저장해 둔 문장을 보여 주고 [question]을 묻는다.
Future<bool> _askAboutSaved(
  BuildContext context, {
  required DefaultConversationSentence saved,
  required String question,
  required String no,
  required String yes,
  required Key key,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: key,
      scrollable: true,
      title: const Text('이미 있는 문장이에요'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(saved.text, style: ctx.texts.titleMedium),
          if (saved.translation.trim().isNotEmpty)
            Text(saved.translation, style: ctx.texts.bodyMedium),
          const SizedBox(height: AppSpacing.md),
          Text(question),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
        FilledButton(
          key: const ValueKey('saved-sentence-ok'),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok == true;
}

/// 공유로 받은 글이 길어 앞부분만 채웠을 때. 전에는 말없이 잘려, 뒷문장을 담으려던
/// 사람은 왜 안 보이는지 몰랐다(손님 눈 목록 21 '다2', 12-25).
const String sharedTextCutMessage = '글이 길어 앞부분만 가져왔어요.';

/// 연습할 문장을 원문, 뜻, 발음(선택)으로 추가하는 화면.
/// 언어는 화면에서 고른다. 저장하면 입력값을 [AddedSentence]로 돌려준다.
class AddSentenceScreen extends StatefulWidget {
  const AddSentenceScreen({
    super.key,
    required this.language,
    this.accountId = '',
    this.assist = const UnavailableSentenceAssist(),
    this.initialTopic = myOwnSentenceTopic,
    this.initialText = '',
    this.initialTranslation = '',
    this.initialCut = false,
  });

  final String language;
  final SentenceAssist assist;

  /// 이미 있는 문장인지 찾아볼 계정. 비어 있으면 찾지 않는다.
  final String accountId;

  /// 열 때 골라 둘 주제. 목록에서 '여행'을 보다가 열면 '여행'이다.
  final String initialTopic;

  /// 열 때 원문·뜻 칸에 채워 둘 글. 다른 앱에서 공유로 받은 글이 여기로 온다.
  final String initialText;
  final String initialTranslation;

  /// 공유로 받은 글이 길어 앞부분만 채웠는지.
  final bool initialCut;

  @override
  State<AddSentenceScreen> createState() => _AddSentenceScreenState();
}

class _AddSentenceScreenState extends State<AddSentenceScreen> {
  late final controller = AddSentenceController(
    language: widget.language,
    assist: widget.assist,
    topic: widget.initialTopic,
  );

  @override
  void initState() {
    super.initState();
    // 오늘 쓴 횟수를 미리 보여 준다. 모델을 부르지 않아 횟수를 쓰지 않는다.
    unawaited(controller.loadUsage());
    controller.text.text = widget.initialText;
    controller.translation.text = widget.initialTranslation;
    final received =
        widget.initialText.isNotEmpty || widget.initialTranslation.isNotEmpty;
    keeper = WriteDraftKeeper(
      // 공유로 받아 연 창은 따로 남긴다. 같은 자리를 쓰면, 문장 추가에서 쓰다 만
      // 글이 공유로 연 창을 닫을 때 지워진다.
      kind: received ? 'sentence_shared' : 'sentence',
      otherKind: received ? null : 'sentence_shared',
      // 앱이 꺼진 뒤 같은 글을 다시 공유했으면 그때 적던 뜻을 이어 준다.
      canRestore: (draft) =>
          !_hasDraft ||
          (received &&
              draft['text'] == widget.initialText &&
              controller.text.text == widget.initialText &&
              controller.translation.text == widget.initialTranslation &&
              controller.pronunciation.text.isEmpty),
      accountId: context.read<UserProvider?>()?.currentUser?.id ?? '',
      read: _readDraft,
      restore: _restoreDraft,
    );
    _textFocus.addListener(() {
      if (!_textFocus.hasFocus) unawaited(_askIfSaved());
    });
    // 공유로 받은 글은 이미 다 적힌 것이다. 뜻을 적기 전에 묻는다.
    if (widget.initialText.isNotEmpty) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => unawaited(_askIfSaved()));
    }
  }

  late final WriteDraftKeeper keeper;

  final _textFocus = FocusNode();

  /// 불러온 저장된 문장. 있으면 새로 담지 않고 이 문장을 고친다. 연습 기록과
  /// 메모가 그 id에 붙어 있다.
  DefaultConversationSentence? _loaded;

  /// 이미 물어본 글. 같은 글로 칸을 들락거릴 때 또 묻지 않는다.
  String? _askedFor;
  bool _asking = false;
  bool _saving = false;

  /// 채우기를 누른 뒤 이미 있는 문장인지 찾는 중.
  bool _checking = false;

  Future<DefaultConversationSentence?> _findSame() async {
    if (widget.accountId.isEmpty) return null;
    try {
      return await MySentenceStore.findSame(
        widget.accountId,
        language: controller.language,
        text: controller.text.text,
        exceptId: _loaded?.id,
      );
    } catch (_) {
      return null; // 못 찾아봐도 담는 것은 막지 않는다.
    }
  }

  /// 이미 있는 문장이면 불러올지 묻는다. 단어 추가와 같다(12-26).
  ///
  /// 전에는 뜻까지 적고 '추가'를 눌러야 알 수 있었고, 적은 뜻은 버려졌다.
  Future<void> _askIfSaved() async {
    if (_asking || _saving || _loaded != null) return;
    final typed = controller.text.text.trim();
    final asking = '${controller.language}|$typed';
    if (typed.isEmpty || asking == _askedFor) return;
    _askedFor = asking;
    final same = await _findSame();
    // 찾는 동안 글을 바꿨거나 추가를 눌렀으면 묻지 않는다.
    if (!mounted ||
        same == null ||
        _saving ||
        _loaded != null ||
        '${controller.language}|${controller.text.text.trim()}' != asking) {
      return;
    }
    // 언어 고르기처럼 이 창 위에 다른 창이 떠 있으면 나중에 다시 묻는다.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      _askedFor = null;
      return;
    }
    // 답을 기다리는 동안 채우기 단추가 뒤에서 돌지 않게 한다.
    setState(() {
      _asking = true;
      _checking = false;
    });
    final load = await _askAboutSaved(
      context,
      key: const ValueKey('load-existing-sentence'),
      saved: same,
      question: '불러오시겠어요?\n저장해 둔 뜻·발음을 여기에 채워요.',
      no: '아니요',
      yes: '불러오기',
    );
    _asking = false;
    if (!mounted || !load) return;
    setState(() {
      _loaded = same;
      controller.fromSaved = true;
      controller.text.text = same.text;
      // 저장된 칸이 비어 있으면 적은 것을 둔다.
      if (same.translation.trim().isNotEmpty) {
        controller.translation.text = same.translation;
      }
      if (same.pronunciation.trim().isNotEmpty) {
        controller.pronunciation.text = same.pronunciation;
      }
      if (same.topic != myOwnSentenceTopic) controller.setTopic(same.topic);
    });
  }

  void _setLanguage(String next) {
    controller.setLanguage(next);
    // 그 언어에도 같은 문장이 있는지 본다.
    unawaited(_askIfSaved());
  }

  /// 채우기는 하루 횟수를 쓴다. 이미 있는 문장이면 쓰기 전에 묻는다.
  Future<void> _fill() async {
    if (_checking || _saving) return;
    final before = _loaded;
    setState(() => _checking = true);
    await _askIfSaved();
    if (!mounted) return;
    setState(() => _checking = false);
    // 방금 불러왔으면 채워진 것부터 보게 한다.
    if (_loaded == before) await controller.fill();
  }

  bool get _hasDraft => [
        controller.text,
        controller.translation,
        controller.pronunciation,
      ].any((c) => c.text.trim().isNotEmpty);

  Map<String, Object?>? _readDraft() => _hasDraft
      ? {
          'language': controller.language,
          'text': controller.text.text,
          'translation': controller.translation.text,
          'pronunciation': controller.pronunciation.text,
          'topic': controller.topic,
        }
      : null;

  void _restoreDraft(Map<String, dynamic> draft) {
    if (!mounted) return;
    controller.setLanguage(draft['language'] as String);
    controller.text.text = draft['text'] as String;
    controller.translation.text = draft['translation'] as String;
    controller.pronunciation.text = draft['pronunciation'] as String;
    if (draft['topic'] case final String topic) controller.setTopic(topic);
  }

  @override
  void dispose() {
    keeper.dispose();
    _textFocus.dispose();
    controller.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (_saving || !controller.canSave) return;
    setState(() => _saving = true);
    var savedId = _loaded?.id;
    var same = await _findSame();
    if (!mounted) return;
    // 불러온 문장을 고치는 중이면 글자까지 같은 다른 문장만 막는다.
    if (same != null && _loaded != null && !_isExact(same)) same = null;
    if (same != null && _isNothingNew(same)) {
      // 주제만 새로 골랐으면 물을 것 없이 그 문장에 붙인다.
      if (_picksTopicFor(same)) savedId = same.id;
    } else if (same != null) {
      final ok = await _confirmSame(same);
      if (!mounted) return;
      if (!ok) {
        setState(() => _saving = false);
        return;
      }
      // 글자까지 같은 문장은 둘이 될 수 없다. 저장해 둔 것을 고친다.
      if (_isExact(same)) savedId = same.id;
    }
    var sentence = controller.build(savedId: savedId);
    if (sentence == null) {
      setState(() => _saving = false);
      return;
    }
    if (same != null && savedId == same.id) {
      // 발음이나 주제를 비워 두었다고 저장해 둔 것을 지우지 않는다.
      sentence = AddedSentence(
        savedId: savedId,
        language: sentence.language,
        text: sentence.text,
        translation: sentence.translation,
        pronunciation: sentence.pronunciation.isEmpty
            ? same.pronunciation
            : sentence.pronunciation,
        topic: _picksTopicFor(same) ? sentence.topic : same.topic,
      );
    }
    // 저장해 둔 문장이 둘러보기에 공유 중이면 고치는 대로 공개된다. 올릴 때처럼
    // 거를 말을 본다(손님 눈 목록 42 '저3', 12-27).
    if (savedId != null &&
        hasObjectionableText(
            [sentence.text, sentence.translation, sentence.pronunciation]) &&
        await MySentenceStore.isPublished(widget.accountId, savedId)) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: const Text(objectionableTextMessage),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('확인')),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    keeper.finish();
    Navigator.pop(context, sentence);
  }

  /// 저장해 둔 것과 똑같이 적었는지. 물을 것도 고칠 것도 없다.
  bool _isNothingNew(DefaultConversationSentence same) {
    final pronunciation = controller.pronunciation.text.trim();
    return _isExact(same) &&
        controller.translation.text.trim() == same.translation.trim() &&
        (pronunciation.isEmpty || pronunciation == same.pronunciation.trim());
  }

  /// 고른 주제가 있고, 저장해 둔 문장의 주제와 다른지.
  bool _picksTopicFor(DefaultConversationSentence same) =>
      controller.topic != myOwnSentenceTopic && controller.topic != same.topic;

  bool _isExact(DefaultConversationSentence same) =>
      same.text.trim() == controller.text.text.trim();

  /// 불러오지 않고 추가를 눌렀는데 같은 문장이 있을 때.
  Future<bool> _confirmSame(DefaultConversationSentence same) => _isExact(same)
      ? _askAboutSaved(
          context,
          key: const ValueKey('replace-saved-sentence'),
          saved: same,
          question: '저장해 둔 뜻을 지금 적은 것으로 바꿀까요?',
          no: '취소',
          yes: '바꾸기',
        )
      : _askAboutSaved(
          context,
          key: const ValueKey('save-duplicate-sentence'),
          saved: same,
          question: '정말 새로 저장하겠어요?\n같은 문장이 하나 더 생겨요.',
          no: '취소',
          yes: '새로 저장',
        );

  @override
  Widget build(BuildContext context) {
    // 원문·뜻·발음 중 하나라도 적었으면 나갈 때 묻는다(5차). 예전엔 뒤로 한 번에
    // 사라졌다. 추가에 성공하면 Navigator.pop으로 바로 닫혀 묻지 않는다.
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller.text,
        controller.translation,
        controller.pronunciation,
      ]),
      builder: (context, child) => DraftPopScope(
        hasDraft: _hasDraft,
        onDiscard: keeper.finish,
        child: child!,
      ),
      // 바텀시트로 띄운다(5차 565, 사용자 요청). 단어 추가와 같은 꼴이다.
      // 시트 밖(테스트)에서도 칸이 그려지게 Material을 하나 둔다. 색은
      // 시트가 칠하므로 여기서는 비워 둔다.
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SafeArea(
            top: false,
            child: SheetFormLayout(
              header: _header(),
              body: Padding(
                padding: const EdgeInsets.fromLTRB(
                    20, AppSpacing.lg, 20, AppSpacing.sm),
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => _body(),
                ),
              ),
              footer: _footer(),
            ),
          ),
        ),
      ),
    );
  }

  /// 머리. 제목과 오늘 쓴 횟수를 한 줄에 둔다(5차 542·565).
  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        child: Row(
          children: [
            Expanded(
              child: Text('문장 추가', style: context.texts.titleLarge),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: context.tokens.surfaceContainer,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => _UsageAction(controller: controller),
              ),
            ),
          ],
        ),
      );

  Widget _body() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LearningLanguagePicker(
            key: const ValueKey('sentence-language'),
            value: controller.language,
            onChanged: _setLanguage,
          ),
          const SizedBox(height: AppSpacing.lg),
          // 꼭 적어야 하는 칸만 별표를 단다(5차 565, 사용자 요청).
          // 테두리는 없애고 면으로 그린다. 단어 추가와 같은 꼴이다.
          EnterMovesOn(
              child: TextField(
            key: const ValueKey('sentence-text'),
            controller: controller.text,
            focusNode: _textFocus,
            // 창이 뜨면 바로 적을 수 있게 자판을 올린다. 전에는 이 칸을 한 번 더
            // 눌러야 했다 - 단어 추가 창은 처음부터 그랬다(군더더기 덜기, 12-28).
            // 공유로 받은 글은 이미 적혀 있으니 자판으로 가리지 않는다.
            autofocus: widget.initialText.isEmpty,
            style: context.texts.titleMedium,
            maxLength: sentenceMaxLength,
            maxLines: null,
            textInputAction: TextInputAction.next,
            // 붙여 넣은 글의 줄바꿈은 그 자리에서 잇는다. 그대로 두면 문장이
            // 두 줄로 끊겨 저장됐다(손님 눈 목록 3 '러', 12-24).
            inputFormatters: const [PastedLineJoiner()],
            // 긴 글을 붙여 넣으면 200자에서 말없이 잘렸다. 다 찼을 때는 수를
            // 보여 준다.
            buildCounter: nearLimitCounter,
            decoration: filledInputDecoration(
              context,
              label: requiredFieldLabel('원문'),
              hint: '연습할 문장을 적어 주세요',
              showCounter: true,
            ),
          )),
          SwitchLanguageChips(
            text: controller.text,
            language: controller.language,
            onChanged: _setLanguage,
          ),
          if (_loaded != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                sentenceLoadedNote,
                key: const ValueKey('sentence-loaded-note'),
                style: context.texts.bodySmall
                    .copyWith(color: context.tokens.primary),
              ),
            ),
          if (widget.initialText.isNotEmpty)
            _cutNote(controller.text, widget.initialText),
          const SizedBox(height: AppSpacing.sm),
          EnterMovesOn(
              child: TextField(
            key: const ValueKey('sentence-translation'),
            controller: controller.translation,
            style: context.texts.bodyLarge,
            maxLines: null,
            textInputAction: TextInputAction.next,
            inputFormatters: const [PastedLineJoiner()],
            decoration: filledInputDecoration(
              context,
              label: requiredFieldLabel('뜻'),
              suffixIcon: controller.fillStatus == AssistStatus.loading
                  ? const _LoadingDot()
                  : null,
            ),
          )),
          if (widget.initialTranslation.isNotEmpty)
            _cutNote(controller.translation, widget.initialTranslation),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const ValueKey('sentence-pronunciation'),
            controller: controller.pronunciation,
            style: context.texts.bodyMedium,
            textInputAction: TextInputAction.done,
            decoration: filledInputDecoration(
              context,
              label: wordPronunciationLabel,
              hint: pronunciationHint(controller.language),
              suffixIcon: controller.fillStatus == AssistStatus.loading
                  ? const _LoadingDot()
                  : null,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SentenceTopicChips(
            topic: controller.topic,
            onChanged: controller.setTopic,
          ),
          const SizedBox(height: AppSpacing.lg),
          // 단추 하나가 셋을 다 한다(5차 545, 사용자 요청). 어느 한
          // 칸에 매이지 않으므로 세 칸 아래에 가로로 길게 둔다.
          ListenableBuilder(
            listenable: Listenable.merge([
              controller.text,
              controller.translation,
              controller.pronunciation,
            ]),
            builder: (context, _) => _AutoFillCard(
                controller: controller, checking: _checking, onFill: _fill),
          ),
        ],
      );

  /// 받은 글이 잘렸다는 말. 그 글을 고치기 시작하면 사라진다.
  Widget _cutNote(TextEditingController field, String received) =>
      ListenableBuilder(
        listenable: field,
        builder: (context, _) => widget.initialCut && field.text == received
            ? Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  sharedTextCutMessage,
                  key: const ValueKey('shared-text-cut'),
                  style: context.texts.bodySmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              )
            : const SizedBox.shrink(),
      );

  /// 바닥. 키보드가 올라와도 추가 단추는 제자리에 있는다(가로로 눕힌 폰은 빼고,
  /// [SheetFormLayout]).
  Widget _footer() {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        // 바탕은 창의 것을 그대로 쓴다. 칠하면 홈에서 연 창에서 이 띠만 푸르게 뜬다.
        border: Border(top: BorderSide(color: context.tokens.dividerSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: ListenableBuilder(
          listenable: Listenable.merge([
            controller.text,
            controller.translation,
            controller.pronunciation,
          ]),
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('save-sentence'),
                  onPressed: controller.canSave && !_saving ? save : null,
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                  child: Text(_loaded == null ? '추가' : '저장'),
                ),
              ),
              // 꺼진 버튼만 보고는 무엇이 빠졌는지 알 수 없었다(5차,
              // 커뮤니티 글쓰기와 같게). 아직 아무것도 안 적었으면 두지 않는다 -
              // 바로 위 칸에 '연습할 문장을 적어 주세요'가 있다(12-28).
              if (controller.blockedReason case final reason?
                  when controller.hasAnyText) ...[
                const SizedBox(height: AppSpacing.xs + 2),
                Text(
                  reason,
                  key: const ValueKey('add-sentence-blocked-reason'),
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingDot extends StatelessWidget {
  const _LoadingDot();

  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.all(14),
      child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2)));
}

/// 빈 칸을 채우는 단추 하나(5차 545, 사용자 요청).
class _FillButton extends StatelessWidget {
  const _FillButton({
    required this.controller,
    required this.checking,
    required this.onFill,
  });
  final AddSentenceController controller;
  final bool checking;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) {
    final status = controller.fillStatus;
    final exhausted =
        status == AssistStatus.quotaExceeded || controller.exhausted;
    // 채우는 중이거나 횟수를 읽는 중. 둘 다 기다리는 것이라 같이 다룬다
    // (5차 539). 쉬다 깨는 첫 조회는 15초를 넘기는데 그동안 단추가 회색으로
    // 죽어만 있으면 고장으로 보인다.
    final busy = checking ||
        status == AssistStatus.loading ||
        controller.usageStatus == UsageStatus.loading;
    // 저장 단추와 헷갈리지 않게 가운데에 작게 둔다(2026-12-09, 사용자 요청).
    // 단어 추가·고치기와 같은 단추다.
    return Center(
      child: assistFillButton(
        context,
        key: const ValueKey('auto-fill-now'),
        kind: AssistKind.meaning,
        label: status == AssistStatus.failed ? '다시 생성' : fillBasicsLabel,
        busy: busy,
        // 횟수를 읽는 동안에는 누르지 못하게 한다(5차 516). 다 썼는지
        // 모르는 채로 눌리면, 이미 바닥난 사람이 서버에 한 번 더
        // 부딪히고 나서야 '다 썼어요'를 본다.
        onPressed: !controller.hasFillSource ||
                controller.hasRivalSources ||
                busy ||
                exhausted ||
                !controller.hasFillRoom
            ? null
            : onFill,
      ),
    );
  }
}

/// 앱바 오른쪽에 오늘 쓴 횟수를 보여 준다(5차 542, 사용자 요청).
///
/// 전에는 '뜻발음 생성' 단추 옆에 있었다. 그런데 '원문 생성' 둘까지 같은
/// 주머니를 쓰게 되면서, 한 단추 옆에 붙여 두면 그 단추만의 횟수로
/// 읽혔다. 셋 위에 한 번만 적는다.
class _UsageAction extends StatelessWidget {
  const _UsageAction({required this.controller});
  final AddSentenceController controller;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final used = controller.usedToday;
    final limit = controller.dailyLimit;
    return Center(
      widthFactor: 1,
      child: Builder(
        builder: (context) => used != null && limit != null
            // 숫자만 있으면("0 / 3") 쓴 횟수인지 남은 횟수인지 알 수 없었다.
            // 단어 추가 시트와 같은 꼴로 적는다(5차 560, 사용자 요청).
            // 전에는 여기만 '오늘 2/3회 +1'이라고 말이 길었다.
            ? AssistUsagePair(
                key: const ValueKey('usage-count'),
                kind: AssistKind.meaning,
                used: used,
                limit: limit,
                credits: controller.assistCredits ?? 0,
              )
            : controller.usageStatus == UsageStatus.loading
                ? Text(assistUsageLoadingLabel,
                    key: const ValueKey('usage-loading'),
                    style: context.texts.bodySmall
                        .copyWith(color: colors.onSurfaceVariant))
                // 못 읽었을 때도 아무것도 안 보이지 않게, 다시 확인할 수
                // 있게 안내한다. 앱바는 좁아서 짧게 적는다.
                : Semantics(
                    button: true,
                    child: InkWell(
                      key: const ValueKey('usage-unknown'),
                      onTap: controller.loadUsage,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 6, horizontal: 4),
                        child: Text(assistUsageUnknownShortLabel,
                            style: context.texts.bodySmall
                                .copyWith(color: colors.onSurfaceVariant)),
                      ),
                    )),
      ),
    );
  }
}

/// 뜻·발음 채우기 버튼과 그 옆에 오늘 쓴 횟수("1 / 3")를 보여준다.
class _AutoFillCard extends StatelessWidget {
  const _AutoFillCard({
    required this.controller,
    required this.checking,
    required this.onFill,
  });
  final AddSentenceController controller;
  final bool checking;
  final VoidCallback onFill;

  /// 단추 아래에 적을 말. 막혀 있으면 까닭부터 말한다(5차 475).
  ///
  /// 전에는 문장을 아직 안 적어 단추가 흐릴 때 아무 말도 없었다. 단어
  /// 화면에서 같은 결함을 고쳤는데(474) 이쪽에 그대로 남아 있었다.
  String? get message => switch (controller.fillStatus) {
        AssistStatus.unavailable => '지금은 채우기를 쓸 수 없어요. 로그인했는지 확인하거나 직접 적어 주세요.',
        // 소진 안내는 단어 쪽과 같은 말을 쓴다(5차 475).
        AssistStatus.quotaExceeded => assistQuotaExhaustedMessage,
        AssistStatus.failed => '자동으로 채우지 못했어요. 횟수는 줄지 않았어요.',
        AssistStatus.loading => '채우는 중이에요…',
        AssistStatus.tooLong when controller.tooLongMessage != null =>
          controller.tooLongMessage,
        // 다 쓴 줄은 눌러 보기 전에도 안다. 횟수부터 보고 말한다(5차 478).
        AssistStatus.idle || AssistStatus.tooLong => controller.exhausted
            ? assistQuotaExhaustedMessage
            // 셋 가운데 하나만 적어도 나머지를 채운다(5차 545).
            : !controller.hasFillSource
                ? fillNeedsAnyFieldHint
                // 원문을 뜻과 발음 둘에서 만들면 어긋날 수 있다(5차 553).
                // 셋이 다 찼으면 만들 것이 없다. 전에는 그때도 '한 칸만 적어
                // 주세요'라고 해서, 자동으로 채운 뜻을 바로잡은 사람에게 잘못
                // 적었다고 하는 것처럼 보였다(손님 눈 목록 35 '이2').
                : controller.hasRivalSources && controller.hasBlank
                    ? fillRivalSourcesMessage
                    // 손으로 다 적어 두면 채우기가 덮어쓸 자리가 없다.
                    // 눌러도 아무 일이 없으니 까닭을 적는다(5차 526).
                    : controller.hasRivalSources || !controller.hasFillRoom
                        ? fillNothingLeftMessage
                        : null,
      };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = controller.fillStatus;
    final exhausted =
        status == AssistStatus.quotaExceeded || controller.exhausted;
    final note = message;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _FillButton(controller: controller, checking: checking, onFill: onFill),
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(note,
              key: const ValueKey('auto-fill-message'),
              textAlign: TextAlign.center,
              style: context.texts.bodySmall.copyWith(
                  // 빨강은 '다 썼다'에만 쓴다. 아직 안 적어서 막힌 것은
                  // 그냥 안내다(5차 475).
                  color: note == assistQuotaExhaustedMessage
                      ? colors.error
                      : colors.onSurfaceVariant)),
        ),
      // 다 쓴 자리에서 바로 더 쓸 수 있는 길. 무료면 구독도 함께(5차 구독 3단계).
      if (exhausted)
        MoreAssistButtons(
            assist: controller.assist, onClosed: controller.loadUsage),
    ]);
  }
}
