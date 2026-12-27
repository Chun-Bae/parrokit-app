import 'package:flutter/material.dart';
import 'package:parrokit/core/content/spaced_review_book.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

/// 복습 창에서 한 답 하나. 잘못 눌렀을 때 되돌리는 데 쓴다(손님 눈 목록 46 '부3',
/// 12-27).
class ReviewStep<T> {
  ReviewStep(this.item, this.rating);

  final T item;

  /// 고른 답. 답하지 않고 복습에서 뺐으면 null.
  final ReviewRating? rating;

  /// 답하기 전의 기록. 처음 본 것이면 null.
  WordReview? before;

  /// 이 문제의 크래커와 학습 기록을 받았는지. 되돌려 다시 답할 때 또 주지 않는다.
  bool rewarded = false;

  /// 이 답을 적는 일. 끝난 뒤에 되돌린다.
  late final Future<void> written;
}

/// 마친 화면의 셈. 뺀 것과 남은 것은 있을 때만 적는다.
String reviewTally({
  required int known,
  required int again,
  required int total,
  required int left,
}) {
  final rested = total - known - again;
  return [
    '알아요 $known개',
    '다시 $again개',
    if (rested > 0) '뺀 것 $rested개',
    if (left > 0) '남은 $left개',
  ].join(' · ');
}

/// 복습 창의 머리: 이름, 몇 번째인지, 되돌리기, 닫기. 단어·문장이 같이 쓴다.
class ReviewHeader extends StatelessWidget {
  const ReviewHeader({
    super.key,
    required this.title,
    required this.titleKey,
    required this.count,
    required this.closeKey,
    required this.onUndo,
  });

  final String title;
  final Key titleKey;
  final String count;
  final Key closeKey;

  /// 방금 한 답을 되돌린다. 되돌릴 것이 없으면 null이고 단추도 없다.
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) => Row(children: [
        // 좁은 폰에 큰 글씨면 이름만 줄인다.
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(title, key: titleKey, style: context.texts.titleLarge),
          ),
        ),
        if (onUndo != null)
          IconButton(
            key: const ValueKey('review-undo'),
            tooltip: '방금 답 되돌리기',
            onPressed: onUndo,
            icon: const Icon(Icons.undo_rounded),
          )
        else
          const SizedBox(width: 8),
        Text(count,
            style: context.texts.bodySmall.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        IconButton(
          key: closeKey,
          tooltip: '닫기',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ]);
}

/// 복습 창의 내용([content])과 단추([actions])를 놓는다. 문장·단어 복습과 단어
/// 게임의 결과가 같이 쓴다.
///
/// 보통은 위아래로 쌓는다. 가로로 눕힌 폰은 높이가 400dp쯤이라 그대로 쌓으면
/// 외울 낱말이 0으로 줄어 안 보이고, 답 단추와 끝 화면의 단추가 화면 밖으로
/// 밀렸다(손님 눈 목록 19 '먀', 12-25). 그때는 왼쪽에 내용, 오른쪽에 단추를 둔다.
///
/// 부모 `Column` 안에 `Flexible`로 넣는다. `Flexible`은 [content]에만 쓸 수 있다.
class ReviewSplit extends StatelessWidget {
  const ReviewSplit({
    super.key,
    required this.content,
    required this.actions,
    required this.gap,
  });

  final List<Widget> content;
  final List<Widget> actions;

  /// 위아래로 쌓을 때 둘 사이의 틈.
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!isShortScreen(context)) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        ...content,
        SizedBox(height: gap),
        ...actions,
      ]);
    }
    // 화면을 나눠 두 앱을 쓰는 폰은 낮은데 좁기까지 하다. 쌓으면 외울 문장이 한 줄로
    // 줄어 그때도 나란히 두고, 사이만 좁힌다(손님 눈 목록 22 '바2', 12-25).
    return Row(children: [
      Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: content)),
      SizedBox(width: isSideBySide(context, scrolls: true) ? 24 : 12),
      // 쓰기 게임은 자판이 내려가기 전에 결과가 뜬다. 그 사이 자리가 모자라면
      // 넘치지 않고 구른다.
      Expanded(
          child: SingleChildScrollView(
              child:
                  Column(mainAxisSize: MainAxisSize.min, children: actions))),
    ]);
  }
}

/// 답 단추의 안쪽 여백. 기본값(양옆 24)이면 반쪽 화면의 50dp짜리 단추에는 글자
/// 자리가 없어, 글자가 점처럼 줄어 안 보였다(손님 눈 목록 22 '바2', 12-25).
const EdgeInsets reviewButtonPadding = EdgeInsets.symmetric(horizontal: 4);

/// 뜻이 뜨는 자리. 뜻을 펼쳐도 아래 단추가 움직이지 않게 높이가 늘 같다.
///
/// 눕힌 폰은 그만한 높이가 없어 뜻이 쓰는 만큼만 준다. 한 줄짜리 뜻에도 자리를 다
/// 비워 두면 맨 아래 단추가 반쯤 잘렸다(손님 눈 목록 46 '주3', 12-27).
class ReviewAnswerSlot extends StatelessWidget {
  const ReviewAnswerSlot({super.key, required this.child});

  final Widget child;

  static const double height = 96;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(
            minHeight: isShortScreen(context) ? 0 : height, maxHeight: height),
        child: child,
      );
}

/// 복습 창에서 펼친 뜻과 예문. 자리는 늘 같고, 길면 밀어서 끝까지 본다. 전에는 두
/// 줄에서 잘려 긴 뜻의 뒤를 볼 길이 없었다(12-25).
class ReviewAnswer extends StatelessWidget {
  const ReviewAnswer({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}

/// 복습 창에서 이 항목을 그만 나오게 하는 단추. 맨 아래에 **늘** 둔다. 뜻을 본 뒤에만
/// 두면 '뜻 보기'가 있던 자리에 들어서서, 같은 자리를 이어 누르는 사람이 '알아요'
/// 대신 이것을 누른다.
class ReviewRestButton extends StatelessWidget {
  const ReviewRestButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        key: const ValueKey('review-rest'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant),
        child: const Text('복습에서 빼기'),
      );
}

/// 단어·문장 상세에서 오늘 복습에 나오게 할지 고르는 줄.
class ReviewSwitch extends StatefulWidget {
  const ReviewSwitch({
    super.key,
    required this.book,
    required this.accountId,
    required this.itemId,
    this.onChanged,
  });

  final SpacedReviewBook book;
  final String accountId;
  final String itemId;

  /// 바꾼 뒤 알린다. 뺐으면 true.
  final ValueChanged<bool>? onChanged;

  @override
  State<ReviewSwitch> createState() => _ReviewSwitchState();
}

class _ReviewSwitchState extends State<ReviewSwitch> {
  /// 읽기 전에는 null이고 누를 수 없다.
  bool? _resting;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await widget.book.loadAll(widget.accountId);
    if (!mounted) return;
    setState(() => _resting = all[widget.itemId]?.resting ?? false);
  }

  Future<void> _change(bool on) async {
    setState(() => _resting = !on);
    await widget.book.setResting(widget.accountId, widget.itemId, !on);
    widget.onChanged?.call(!on);
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        key: const ValueKey('review-switch'),
        value: !(_resting ?? false),
        onChanged: _resting == null ? null : _change,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        secondary: const Icon(Icons.style_outlined),
        title: const Text('오늘 복습에 나오기',
            style: TextStyle(fontWeight: FontWeight.w800)),
      );
}
