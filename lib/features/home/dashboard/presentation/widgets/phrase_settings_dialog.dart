import 'dart:async';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/loose_match.dart';
import 'package:parrokit/core/content/practice_log.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/sheet_search_layout.dart';

/// 홈 '문장 목록' 창. 앵무새가 말할 문장을 고르고, 줄 끝의 ▶로 그 문장으로 간다.
/// ▶를 누르면 그 문장의 id를 돌려주며 닫힌다. 전에는 켜고 끄는 '문장 설정'과
/// 건너뛰는 '목록'이 따로였다(군더더기 덜기, 12-28).
///
/// 문장이 많으면 찾기, '켠 문장' 칩, 한꺼번에 켜고 끄기가 붙는다. 전에는 체크뿐이라
/// 358개 가운데 셋만 말하게 하려면 355번 눌러야 했다(손님 눈 목록 42 '어3', 12-27).
/// 주제를 붙인 문장이 있으면 '여행만 켜기'로 그 주제만 말하게 한다(44 '노3').
class PhraseSettingsDialog extends StatefulWidget {
  const PhraseSettingsDialog({
    super.key,
    required this.accountId,
    required this.initialLanguage,
    required this.mySentences,
    required this.initialEnabled,
    this.liked = const {},
    this.currentId,
  });

  final String accountId;
  final String initialLanguage;
  final List<DefaultConversationSentence> mySentences;

  /// 문장 id → 앵무새가 말하는지. 문장 탭의 '앵무새 끄기'와 같은 값이다.
  final Map<String, bool> initialEnabled;

  /// 하트를 누른 문장의 id. 있으면 '좋아요만 켜기'로 그 문장만 말하게 한다.
  final Set<String> liked;

  /// 앵무새가 지금 말하는 문장. 그 줄에는 ▶ 대신 소리 그림이 붙는다.
  final String? currentId;

  /// 문장이 이만큼은 있어야 찾기와 한꺼번에 켜고 끄기를 보인다. 그 밑으로는 거의
  /// 한눈에 들어온다.
  static const manySentences = 8;

  @override
  State<PhraseSettingsDialog> createState() => _PhraseSettingsDialogState();
}

class _PhraseSettingsDialogState extends State<PhraseSettingsDialog> {
  /// 홈에서 배우는 언어. 앵무새는 이 언어의 문장만 말한다. 창 안에 언어를 바꾸는
  /// 고르개가 따로 있었는데 홈의 언어 줄과 겹쳐 뺐다(군더더기 덜기, 12-27).
  String get language => widget.initialLanguage;
  late final Map<String, bool> enabled = {...widget.initialEnabled};
  final query = TextEditingController();
  final scroll = ScrollController();

  /// '켠 문장' 칩을 눌렀을 때 켜져 있던 것. 여기서 끈 문장도 목록에 남아 있어야
  /// 잘못 끈 것을 바로 되켤 수 있다.
  Set<String>? onlyOn;

  /// 고른 주제 칩('좋아요' 포함). 고르지 않았으면 null이다.
  String? topic;

  /// 마지막으로 따라 말한 점수가 80점 아래인 문장. 있으면 '80점 아래만 켜기'로
  /// 그것만 이어서 말해 본다.
  Set<String> lowScored = const {};

  /// 방금 한꺼번에 켜거나 끈 문장의 그 전 값.
  Map<String, bool>? lastBulk;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLowScored());
  }

  Future<void> _loadLowScored() async {
    try {
      final log = await PracticeLogStore.load(widget.accountId);
      if (!mounted) return;
      setState(() =>
          lowScored = PracticeLogSummary.build(log).lowScores.keys.toSet());
    } catch (_) {
      // 못 읽으면 칩만 안 보인다.
    }
  }

  @override
  void dispose() {
    query.dispose();
    scroll.dispose();
    super.dispose();
  }

  bool isOn(DefaultConversationSentence sentence) =>
      enabled[sentence.id] ?? true;

  /// 체크를 바꾸면 바로 저장한다. 예전에는 '적용'을 눌러도 저장되지 않고
  /// 창을 닫으면 사라졌다. 저장 이벤트(SentenceActivityStore.revision)로 무대와
  /// 문장 탭이 곧바로 다시 읽는다.
  ///
  /// 마지막 하나도 끌 수 있다. 전에는 눌러도 아무 일이 없었는데, 문장 탭에서는
  /// 다 끌 수 있었다. 다 끄면 무대가 문장을 켜 보라고 한다.
  void toggle(DefaultConversationSentence sentence, bool value) {
    setState(() {
      enabled[sentence.id] = value;
      lastBulk = null;
    });
    unawaited(SentenceActivityStore.setRoutineEnabled(
        widget.accountId, sentence.id, value));
  }

  /// [next]는 바뀌는 문장만 담는다.
  void setMany(Map<String, bool> next, {bool undoable = true}) {
    setState(() {
      enabled.addAll(next);
      lastBulk =
          undoable ? next.map((id, value) => MapEntry(id, !value)) : null;
    });
    unawaited(SentenceActivityStore.setRoutinesEnabled(widget.accountId, next));
  }

  /// 목록에 나오는 것이 바뀌면 맨 위부터 보인다.
  void changeList(VoidCallback change) {
    setState(change);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final muted = context.texts.bodySmall.copyWith(color: palette.muted);
    final all = [
      for (final s in widget.mySentences)
        if (s.language == language) s
    ];
    final onCount = all.where(isOn).length;
    final many = all.length > PhraseSettingsDialog.manySentences;
    final used = {for (final s in all) s.topic};
    bool isLiked(DefaultConversationSentence s) => widget.liked.contains(s.id);
    bool isLow(DefaultConversationSentence s) => lowScored.contains(s.id);
    final topics = [
      if (many && all.any(isLow)) lowScoreSentenceChip,
      if (many && all.any(isLiked)) likedSentenceChip,
      if (many && used.length > 1)
        ...pickableSentenceTopics.where(used.contains),
    ];
    final pool = [
      for (final s in all)
        if ((onlyOn?.contains(s.id) ?? true) &&
            switch (topic) {
              null => true,
              lowScoreSentenceChip => isLow(s),
              likedSentenceChip => isLiked(s),
              final topic => s.topic == topic,
            })
          s
    ];
    final found = searchTyping(
        query.text,
        (has) => [
              for (final s in pool)
                if (has(s.text) || has(s.translation)) s
            ],
        isEmpty: (found) => found.isEmpty);
    final shown = found ?? pool;
    final sideBySide = isSideBySide(context);
    // 자판이 뜨면 남는 자리를 찾은 문장에 준다.
    final typing = !sideBySide && MediaQuery.viewInsetsOf(context).bottom > 0;

    // 찾거나 주제를 골라 일부만 보이는지. 단추 셋이 좁은 폰에서도 한 줄에 들게
    // 이름을 짧게 둔다.
    final narrowed = found != null || topic != null;

    Widget bulkButton(bool value) {
      final next = {
        for (final s in narrowed ? shown : all)
          if (isOn(s) != value) s.id: value
      };
      return TextButton(
        key: ValueKey('routine-all-${value ? 'on' : 'off'}'),
        style: _toolStyle,
        onPressed: next.isEmpty ? null : () => setMany(next),
        child: Text(
            '${narrowed ? '${shown.length}개' : '모두'} ${value ? '켜기' : '끄기'}'),
      );
    }

    Widget undoButton(Map<String, bool> last) => TextButton.icon(
          key: const ValueKey('routine-undo'),
          style: _toolStyle,
          onPressed: () => setMany(last, undoable: false),
          icon: const Icon(Icons.undo_rounded, size: 18),
          label: const Text('되돌리기'),
        );

    /// 보이는 문장만 켜고 나머지는 끈다. '모두 끄기'를 먼저 누르지 않아도 된다.
    Widget onlyButton() {
      final keep = {for (final s in shown) s.id};
      final next = {
        for (final s in all)
          if (isOn(s) != keep.contains(s.id)) s.id: keep.contains(s.id)
      };
      return TextButton(
        key: const ValueKey('routine-just-these'),
        style: _toolStyle,
        onPressed: next.isEmpty ? null : () => setMany(next),
        child: Text('${found == null ? topic : '${shown.length}개'}만 켜기'),
      );
    }

    // 몇 개를 말하는지와 모두 켜고 끄기. 전에는 '앵무새가 말할 문장'과 '50개 모두
    // 켜짐'이 한 줄, 흐려진 단추까지 셋이 또 한 줄이라 문장이 창 가운데쯤에서
    // 시작했다. 지금 할 수 있는 것만 둔다(12-29).
    // 칩을 누르면 단추가 없어지는데, 줄이 낮아지면 칩이 손 밑에서 위로 튄다.
    final summary = ConstrainedBox(
      constraints: BoxConstraints(
          minWidth: double.infinity,
          minHeight: many ? kMinInteractiveDimension : 0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(routineCountLabel(on: onCount, total: all.length),
              key: const ValueKey('routine-count'),
              style: context.texts.bodyMedium.copyWith(color: palette.muted)),
          if (many && !narrowed)
            Wrap(children: [
              // 다 켜져 있던 것을 다 껐으면 '모두 켜기'가 곧 되돌리기다.
              if (lastBulk case final last? when last.length < all.length)
                undoButton(last),
              if (onCount < all.length) bulkButton(true),
              if (onCount > 0) bulkButton(false),
            ]),
        ],
      ),
    );
    // 좁으면 옆으로 민다. 두세 줄로 쌓으면 작은 폰에서 문장이 안 보인다.
    final tools = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        if (lastBulk case final last?) undoButton(last),
        onlyButton(),
        bulkButton(true),
        bulkButton(false),
      ]),
    );
    // 다 켜졌거나 다 꺼졌으면 '켠 문장'으로 거를 것이 없다.
    final canPickOn =
        many && (onlyOn != null || (onCount > 0 && onCount < all.length));
    Widget chip(String name, Key key,
            {required bool selected, required VoidCallback pick}) =>
        ChoiceChip(
          key: key,
          label: Text(name),
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          selected: selected,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => changeList(pick),
        );
    final chips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 6, children: [
        chip(allSentenceTopics,
            const ValueKey('routine-topic-$allSentenceTopics'),
            selected: topic == null && onlyOn == null,
            pick: () => topic = onlyOn = null),
        if (canPickOn)
          chip('켠 문장', const ValueKey('routine-only-on'),
              selected: onlyOn != null, pick: () {
            topic = null;
            onlyOn = {
              for (final s in all)
                if (isOn(s)) s.id
            };
          }),
        for (final name in topics)
          chip(name, ValueKey('routine-topic-$name'), selected: topic == name,
              pick: () {
            topic = name;
            onlyOn = null;
          }),
      ]),
    );
    final showChips = canPickOn || topics.isNotEmpty;
    final showTools = many && narrowed && shown.isNotEmpty;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xxl)),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: sideBySide ? 720 : 420, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: SheetSearchLayout(
            headGap: 8,
            head: Row(children: [
              Expanded(
                  // 여는 버튼('목록')의 풀이 이름과 맞춘다.
                  child: Text('문장 목록',
                      style: context.texts.headlineSmall
                          .copyWith(color: palette.ink))),
              IconButton(
                  tooltip: '닫기',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: palette.muted)),
            ]),
            field: Column(mainAxisSize: MainAxisSize.min, children: [
              if (many)
                TextField(
                  key: const ValueKey('routine-search'),
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => changeList(() {}),
                  decoration: InputDecoration(
                    hintText: '문장 검색',
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '지우기',
                            onPressed: () => changeList(query.clear),
                            icon: const Icon(Icons.close_rounded),
                          ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              // 눕힌 폰은 오른쪽이 낮다. 문장만 보인다.
              if (sideBySide) summary,
              if (sideBySide && showChips) chips,
              if (sideBySide && showTools) tools,
            ]),
            results: Column(children: [
              if (!typing && !sideBySide) ...[
                summary,
                const SizedBox(height: 4),
              ],
              Expanded(
                child: ListView.separated(
                  controller: scroll,
                  padding: EdgeInsets.zero,
                  itemCount: shown.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!sideBySide && showChips) chips,
                          if (!sideBySide && showTools) tools,
                          if (shown.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: Text(
                                    all.isEmpty
                                        ? '아직 모은 문장이 없어요.'
                                        : '검색 결과가 없어요.',
                                    textAlign: TextAlign.center,
                                    style: muted),
                              ),
                            ),
                        ],
                      );
                    }
                    final sentence = shown[index - 1];
                    final selected = isOn(sentence);
                    // ▶는 체크 줄 밖에 둔다. 줄 안(secondary)에 넣으면 화면 읽기가
                    // 체크와 한 덩이로 읽어 ▶를 따로 누를 수 없다.
                    return Material(
                        color: selected
                            ? palette.primary.withValues(alpha: 0.12)
                            : palette.surfaceSoft,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        clipBehavior: Clip.antiAlias,
                        child: Row(children: [
                          Expanded(
                              child: CheckboxListTile(
                                  dense: true,
                                  value: selected,
                                  activeColor: palette.primary,
                                  checkColor: Colors.white,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  contentPadding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  title: Text(sentence.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.texts.bodyMedium
                                          .copyWith(color: palette.ink)),
                                  onChanged: (value) =>
                                      toggle(sentence, value ?? false))),
                          // 켠 문장만 갈 수 있다. 끈 문장은 앵무새가 말하지 않는다.
                          if (sentence.id == widget.currentId)
                            Padding(
                                padding: const EdgeInsets.all(12),
                                child: Icon(Icons.volume_up_rounded,
                                    key: const ValueKey('routine-current'),
                                    color: palette.primary,
                                    semanticLabel: '지금 말하는 문장'))
                          else if (selected)
                            IconButton(
                                key: ValueKey('routine-go-${sentence.id}'),
                                tooltip: '이 문장으로 가기',
                                onPressed: () =>
                                    Navigator.pop(context, sentence.id),
                                icon: Icon(Icons.play_arrow_rounded,
                                    color: palette.muted)),
                        ]));
                  },
                ),
              ),
            ]),
            // '적용' 버튼은 없앴다. 체크가 바로 저장되고 닫기는 위 X로 한다.
            // 아래에 '문장 추가' 단추가 있었다. 이 창을 여는 단추 바로 위에 같은
            // 단추가 있어 뺐다(군더더기 덜기, 12-27).
          ),
        ),
      ),
    );
  }
}

/// 창 위 단추 줄의 모양. 수와 한 줄에 들게 옆 여백을 줄인다.
final ButtonStyle _toolStyle = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    minimumSize: const Size(0, 40));

/// 앵무새가 몇 개를 말하는지. 숫자만 두면 무엇의 수인지 알 수 없다(5차).
String routineCountLabel({required int on, required int total}) =>
    on == total ? '앵무새가 말할 문장 $total개' : '앵무새가 말할 문장 $on / $total';
