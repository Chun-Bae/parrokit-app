import 'package:flutter/material.dart';

import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 연습 알림에 쓸 문장을 고르는 창. 아무것도 안 고르면 내 문장 전부를 쓴다.
///
/// 고른 결과(문장 id)를 돌려준다. 전부 골랐으면 빈 묶음이다 - 하나하나 적어 두면
/// 나중에 담은 문장이 알림에서 빠진다. 닫기만 하면 null.
Future<Set<String>?> showReminderSentencePicker({
  required BuildContext context,
  required List<DefaultConversationSentence> sentences,
  required Set<String> chosen,
}) {
  return showAppSheet<Set<String>>(
    context: context,
    builder: (context) => _ReminderSentencePicker(
      sentences: sentences,
      chosen: chosen,
    ),
  );
}

class _ReminderSentencePicker extends StatefulWidget {
  const _ReminderSentencePicker({
    required this.sentences,
    required this.chosen,
  });

  final List<DefaultConversationSentence> sentences;
  final Set<String> chosen;

  @override
  State<_ReminderSentencePicker> createState() =>
      _ReminderSentencePickerState();
}

class _ReminderSentencePickerState extends State<_ReminderSentencePicker> {
  /// 이 계정에 있는 문장만 고른 것으로 친다. 고른 것은 폰에 적어 두므로, 앞에 쓰던
  /// 계정의 것이나 지운 문장까지 '3개를 골랐어요'로 셌다.
  late final Set<String> _chosen = {
    for (final sentence in widget.sentences)
      if (widget.chosen.contains(sentence.id)) sentence.id,
  };

  /// 이미 고른 문장을 위에 모은다. 문장이 많으면 무엇을 골랐는지 찾아 내려가야
  /// 했다. 창을 연 때의 차례를 지켜, 누를 때마다 줄이 움직이지는 않는다.
  late final List<DefaultConversationSentence> _sentences = [
    for (final sentence in widget.sentences)
      if (_chosen.contains(sentence.id)) sentence,
    for (final sentence in widget.sentences)
      if (!_chosen.contains(sentence.id)) sentence,
  ];

  /// 지금 모두 골라 둔 상태인지. 하나도 안 골랐으면 false라서 '전체'를 누르면
  /// 모두 골라진다(비었을 때 눌러도 아무 일이 없으면 안 된다).
  bool get _all =>
      widget.sentences.isNotEmpty && _chosen.length == widget.sentences.length;

  void _toggleAll() {
    setState(() {
      if (_all) {
        _chosen.clear();
      } else {
        _chosen
          ..clear()
          ..addAll(widget.sentences.map((s) => s.id));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sentences = _sentences;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text('알림에 쓸 문장',
                      style: context.texts.titleLarge
                          .copyWith(fontWeight: FontWeight.w800)),
                ),
                TextButton(
                  key: const ValueKey('reminder-pick-all'),
                  onPressed: sentences.isEmpty ? null : _toggleAll,
                  child: Text(_all ? '전체 해제' : '전체 선택'),
                ),
              ],
            ),
          ),
          Flexible(
            child: sentences.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 32),
                    child: Text('저장한 문장이 없어요. 문장을 먼저 저장해 주세요.',
                        style: context.texts.bodyMedium
                            .copyWith(color: cs.onSurfaceVariant)),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: sentences.length,
                    itemBuilder: (context, index) {
                      final sentence = sentences[index];
                      final on = _chosen.contains(sentence.id);
                      return CheckboxListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 20),
                        value: on,
                        onChanged: (next) => setState(() {
                          if (next == true) {
                            _chosen.add(sentence.id);
                          } else {
                            _chosen.remove(sentence.id);
                          }
                        }),
                        title: Text(sentence.text,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: sentence.translation.trim().isEmpty
                            ? null
                            : Text(sentence.translation,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('reminder-pick-done'),
                // 고른 수와 '안 고르면 모두 써요'는 단추가 말한다. 문장이 없으면
                // (못 읽은 때도 그렇다) 전에 고른 것을 비우지 않고 닫기만 한다.
                onPressed: () => Navigator.of(context).pop(sentences.isEmpty
                    ? null
                    : _all
                        ? <String>{}
                        : _chosen),
                child: Text(sentences.isEmpty
                    ? '닫기'
                    : _chosen.isEmpty || _all
                        ? '내 문장 전부 쓰기'
                        : '${_chosen.length}개만 쓰기'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
