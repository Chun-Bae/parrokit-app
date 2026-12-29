import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/content/spaced_review_book.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

/// 복습 창에서 한 답 하나. 잘못 눌렀을 때 되돌리는 데 쓴다(손님 눈 목록 46 '부3',
/// 12-27).
class ReviewStep<T> {
  ReviewStep(this.item, this.rating);

  final T item;

  /// 고른 답.
  final ReviewRating rating;

  /// 답하기 전의 기록. 처음 본 것이면 null.
  WordReview? before;

  /// 이 답을 적는 일. 끝난 뒤에 되돌린다.
  late final Future<void> written;
}

/// 마친 화면의 제목. [noun]은 '문장'이나 '단어'다.
///
/// '다시'를 고른 것은 오늘 복습에 그대로 남는다. 전에는 다섯 개 모두 '다시'여도
/// '오늘 복습을 마쳤어요'라고 했다(12-29).
String reviewDoneTitle(
  String noun, {
  required int round,
  required int total,
  required int again,
  required int left,
}) {
  if (again > 0) return '$total개를 다 봤어요';
  if (round > 0) return '다시 본 $noun까지 끝냈어요';
  return left > 0 ? '$total개를 마쳤어요' : '오늘 $noun 복습을 마쳤어요';
}

/// 마친 화면의 셈. 하나도 없는 것은 적지 않는다. '다시'의 수는 바로 아래 '한 번 더'
/// 단추에 있다. 적을 것이 없으면 빈 글이다.
String reviewTally({required int known, required int left}) => [
      if (known > 0) '알아요 $known개',
      if (left > 0) '남은 $left개',
    ].join(' · ');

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

/// 뜻을 펼치는 단추. 단어·문장 복습이 같이 쓴다.
///
/// 누르면 이 자리에 답 단추 셋과 그 아래 '3일 뒤' 글이 들어선다. 그 글의 자리를 미리
/// 비워 둔다. 안 비우면 누를 때마다 창이 한 줄만큼 위로 튀고 읽던 낱말이 움직인다.
class ReviewRevealButton extends StatelessWidget {
  const ReviewRevealButton({
    super.key,
    required this.buttonKey,
    required this.onPressed,
  });

  final Key buttonKey;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonal(
            key: buttonKey,
            onPressed: () {
              onPressed();
              // 같은 자리에 답 단추가 들어선다.
              SecondTapGuard.hold();
            },
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: const Text('뜻 보기'),
          ),
        ),
        // 눕힌 폰은 높이가 모자라 비워 두지 않는다([ReviewAnswerSlot]과 같다).
        if (!isShortScreen(context)) ...[
          const SizedBox(height: 4),
          ExcludeSemantics(child: Text('', style: context.texts.labelSmall)),
        ],
      ]);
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
