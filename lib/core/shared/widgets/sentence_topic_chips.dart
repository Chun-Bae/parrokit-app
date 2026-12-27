import 'package:flutter/material.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';

/// 문장이나 단어에 붙일 주제를 고르는 칩 줄. 고른 것을 다시 누르면 주제를 뗀다.
///
/// 전에는 문장에 주제를 붙이는 길이 없어서, 목록 위의 주제 칩이 내 문장에는
/// 아무 일도 하지 않았다(손님 눈 목록 43 '허3', 12-27).
class SentenceTopicChips extends StatelessWidget {
  const SentenceTopicChips({
    super.key,
    required this.topic,
    required this.onChanged,
    this.canClear = false,
    this.none = myOwnSentenceTopic,
  });

  final String topic;
  final ValueChanged<String>? onChanged;

  /// 주제를 떼는 '없음' 칩도 둔다. 여러 문장을 한꺼번에 바꿀 때 쓴다.
  final bool canClear;

  /// 주제가 없을 때의 값. 단어는 [myOwnWordTopic]이다.
  final String none;

  Widget _chip(String value, String label) => ChoiceChip(
        key: ValueKey('topic-$label'),
        label: Text(label),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        selected: topic == value,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: onChanged == null
            ? null
            : (on) => onChanged!(on || canClear ? value : none),
      );

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: '주제',
        child: Wrap(
          spacing: 6,
          children: [
            for (final name in pickableSentenceTopics) _chip(name, name),
            if (canClear) _chip(none, '없음'),
          ],
        ),
      );
}
