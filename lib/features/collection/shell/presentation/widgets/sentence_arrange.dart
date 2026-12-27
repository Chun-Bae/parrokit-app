import 'dart:math';

import 'package:flutter/material.dart';
import 'package:parrokit/core/content/sentence_pieces.dart';
import 'package:parrokit/core/content/word_split.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart'
    show announceWordGame;

/// 다 맞혔을 때 화면에 뜨는 표시의 이름이자 화면 읽기에 알리는 말.
const String arrangeSolvedSpoken = '맞았어요';

/// 흩어진 조각을 눌러 문장을 만든다. 말할 수 없는 곳에서도 문장을 스스로 떠올려
/// 보는 길이다(손님 눈 목록 45 '호3', 12-27).
///
/// 다 놓았는데 틀리면 자리가 다른 조각에 표시한다. 놓은 조각은 누르면 돌아가고,
/// 다음 조각은 그 빈자리부터 채운다.
/// 나눌 것이 없는 문장(한 낱말)은 [whole]을 보인다.
class SentenceArrange extends StatefulWidget {
  const SentenceArrange({
    super.key,
    required this.text,
    required this.language,
    required this.meaning,
    required this.whole,
    required this.onSolved,
  });

  final String text;
  final String language;

  /// 만들 문장의 뜻. 조각 위에 적는다.
  final String meaning;
  final Widget whole;
  final VoidCallback onSolved;

  @override
  State<SentenceArrange> createState() => _SentenceArrangeState();
}

class _SentenceArrangeState extends State<SentenceArrange> {
  List<String>? pieces;

  /// 아래에 흩어 놓은 차례와, 위에 놓은 차례. 둘 다 [pieces]의 자리다.
  List<int> pool = const [];

  /// 가운데에서 뺀 자리는 null이다.
  final List<int?> placed = [];

  /// 다 놓고 견준 뒤인지. 새 조각을 놓으면 표시를 지운다.
  bool checked = false;

  @override
  void initState() {
    super.initState();
    needsWordSplit(widget.text) ? _load() : _take(spacedPieces(widget.text));
  }

  Future<void> _load() async {
    final got = await sentencePieces(widget.text, language: widget.language);
    if (mounted) setState(() => _take(got));
  }

  void _take(List<String> got) {
    pieces = got;
    pool = _scatter(got);
  }

  /// 처음부터 맞는 차례로 놓이지 않게 섞는다.
  static List<int> _scatter(List<String> pieces) {
    final order = [for (var i = 0; i < pieces.length; i++) i];
    if (pieces.toSet().length < 2) return order;
    do {
      order.shuffle(Random());
    } while (
        [for (final i in order) pieces[i]].join('\n') == pieces.join('\n'));
    return order;
  }

  /// 누른 조각은 그 자리에서 사라진다. 화면 읽기에는 어디로 갔는지와, 다 놓았으면
  /// 맞았는지를 말로 알린다(손님 눈 목록 46 '주3', 12-27).
  void _place(int piece) {
    final all = pieces!;
    final gap = placed.indexOf(null);
    final spot = gap < 0 ? placed.length : gap;
    setState(() {
      gap < 0 ? placed.add(piece) : placed[gap] = piece;
      checked = placed.length == all.length && !placed.contains(null);
    });
    if (!checked) {
      announceWordGame(context, '${spot + 1}번째 ${all[piece]}');
      return;
    }
    final wrong = [
      for (var i = 0; i < all.length; i++)
        if (!_right(i)) i
    ].length;
    announceWordGame(
        context, wrong == 0 ? arrangeSolvedSpoken : '$wrong개는 자리가 틀렸어요');
    if (wrong == 0) widget.onSolved();
  }

  void _takeBack(int spot) {
    announceWordGame(context, '${pieces![placed[spot]!]} 뺐어요');
    setState(() {
      placed[spot] = null;
      while (placed.isNotEmpty && placed.last == null) {
        placed.removeLast();
      }
    });
  }

  /// 놓은 [spot]번째 조각이 맞는지. 같은 낱말이 둘이면 어느 것이든 맞다.
  bool _right(int spot) => pieces![placed[spot]!] == pieces![spot];

  @override
  Widget build(BuildContext context) {
    final all = pieces;
    if (all == null) return const SizedBox(height: 96);
    if (all.length < 2) return widget.whole;
    final colors = Theme.of(context).colorScheme;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.meaning,
          key: const ValueKey('arrange-meaning'),
          textAlign: TextAlign.center,
          style: context.texts.titleMedium),
      const SizedBox(height: 12),
      Container(
        key: const ValueKey('arrange-answer'),
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        alignment: Alignment.center,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          children: [
            for (var i = 0; i < placed.length; i++)
              if (placed[i] case final piece?)
                _Piece(
                  key: ValueKey('arrange-placed-$i'),
                  text: all[piece],
                  // 아직 안 놓은 조각과 똑같이 읽히면 어느 쪽인지 알 수 없다.
                  spoken: '${i + 1}번째 ${all[piece]}, 빼기',
                  wrong: checked && !_right(i),
                  onTap: () => _takeBack(i),
                )
              else
                Semantics(
                  label: '${i + 1}번째 빈자리',
                  child: Container(
                    key: ValueKey('arrange-gap-$i'),
                    width: 56,
                    height: 36,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.outline),
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                  ),
                ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        children: [
          // 놓은 조각은 뺀다. 자리를 비워 두면 긴 문장에서 두 배로 길어진다.
          for (final piece in pool)
            if (!placed.contains(piece))
              _Piece(
                key: ValueKey('arrange-piece-$piece'),
                text: all[piece],
                onTap: () => _place(piece),
              ),
        ],
      ),
    ]);
  }
}

class _Piece extends StatelessWidget {
  const _Piece(
      {super.key,
      required this.text,
      required this.onTap,
      this.spoken,
      this.wrong = false});

  final String text;

  /// 화면 읽기가 읽을 말. 없으면 [text] 그대로다.
  final String? spoken;
  final VoidCallback onTap;
  final bool wrong;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ActionChip(
      onPressed: onTap,
      backgroundColor: wrong ? colors.errorContainer : colors.surface,
      side: wrong ? BorderSide(color: colors.error) : null,
      avatar: wrong
          ? Icon(Icons.close_rounded,
              size: 18, color: colors.onErrorContainer, semanticLabel: '자리 틀림')
          : null,
      label: Text(text,
          semanticsLabel: spoken,
          maxLines: 3,
          style: context.texts.bodyLarge.copyWith(
              color: wrong ? colors.onErrorContainer : colors.onSurface)),
    );
  }
}
