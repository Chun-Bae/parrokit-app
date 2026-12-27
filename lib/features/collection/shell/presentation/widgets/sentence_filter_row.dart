// 문장 탭의 언어·주제 고르는 줄(5차 333, 사용자 요청).
//
// 전에는 문장 목록 맨 위 항목이라 스크롤하면 함께 사라졌다. 보관함 머리줄의
// 한 단으로 올리려고 따로 뺐다. 혼자 쓰는 화면(둘러보기)에서는 예전처럼
// 목록 안에 둔다.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/shared/widgets/learning_language_picker.dart';

/// 문장 주제 칩. 목록과 머리줄이 같은 값을 쓴다.
const List<String> sentenceCategories = [
  allSentenceTopics,
  ...pickableSentenceTopics,
];

class SentenceFilterRow extends StatefulWidget {
  const SentenceFilterRow({
    super.key,
    required this.language,
    required this.category,
    required this.onLanguageChanged,
    required this.onCategoryChanged,
    this.padding = EdgeInsets.zero,
    this.categories = sentenceCategories,
  });

  final String language;
  final String category;
  final ValueChanged<String> onLanguageChanged;
  final ValueChanged<String> onCategoryChanged;
  final EdgeInsets padding;

  /// 보여 줄 칩 목록. 문장 탭은 주제, 단어 탭은 '전체·문장에서·직접 추가'.
  final List<String> categories;

  @override
  State<SentenceFilterRow> createState() => _SentenceFilterRowState();
}

class _SentenceFilterRowState extends State<SentenceFilterRow> {
  final _scroll = ScrollController();
  final _chips = <String, GlobalKey>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 화면 폭이나 글씨 크기가 바뀌면 칩이 밀려난다.
    MediaQuery.sizeOf(context);
    MediaQuery.textScalerOf(context);
    _showChosen();
  }

  @override
  void didUpdateWidget(SentenceFilterRow old) {
    super.didUpdateWidget(old);
    if (old.category != widget.category || old.language != widget.language) {
      _showChosen();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 고른 칩이 줄 밖에 있으면 가운데로 민다. 큰 글씨에서는 '카페'를 골라 두어도
  /// 칩이 안 보여, 목록이 왜 짧은지 알 수 없었다(손님 눈 목록 44 '보3', 12-27).
  void _showChosen() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final chip =
            _chips[widget.category]?.currentContext?.findRenderObject();
        if (!mounted || chip == null || !_scroll.hasClients) return;
        final viewport = RenderAbstractViewport.of(chip);
        double at(double alignment) =>
            viewport.getOffsetToReveal(chip, alignment).offset;
        final position = _scroll.position;
        if (position.pixels >= at(1) && position.pixels <= at(0)) return;
        final target =
            at(0.5).clamp(position.minScrollExtent, position.maxScrollExtent);
        if (MediaQuery.disableAnimationsOf(context)) {
          _scroll.jumpTo(target);
        } else {
          _scroll.animateTo(target,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) => Padding(
        padding: widget.padding,
        child: SizedBox(
          height: 40,
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 7, children: [
              // 학습 언어는 따로 한 줄을 쓰지 않고 주제 칩 맨 앞에 둔다.
              LearningLanguagePicker(
                compact: true,
                value: widget.language,
                onChanged: widget.onLanguageChanged,
              ),
              // 고를 것이 '전체' 하나뿐이면 칩을 두지 않는다. 눌러도 달라지는
              // 것이 없는 칩이다(군더더기 덜기, 12-28).
              for (final item in widget.categories.length > 1
                  ? widget.categories
                  : const <String>[])
                ChoiceChip(
                  key: _chips.putIfAbsent(item, GlobalKey.new),
                  label: Text(item),
                  selected: widget.category == item,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => widget.onCategoryChanged(item),
                ),
            ]),
          ),
        ),
      );
}
