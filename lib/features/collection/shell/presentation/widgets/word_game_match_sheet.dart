import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_frame.dart';

/// 틀린 짝을 빨갛게 보여 주는 시간.
const Duration wordMatchWrongFlash = Duration(milliseconds: 700);

/// 카드 짝 맞추기 한 판(2026-12-10, 사용자 요청). 카드는 만들어서 넘겨받는다.
///
/// 카드는 모두 앞면이다. 단어 카드와 그 뜻 카드를 차례로 누르면 짝이 된다.
/// 짝이 아니면 잠깐 빨갛게 보이고 실수로 센다. 같은 쪽(단어끼리, 뜻끼리)을
/// 이어 누르면 고른 카드만 바뀐다 — 실수가 아니다.
class WordMatchSheet extends StatefulWidget {
  const WordMatchSheet({
    super.key,
    required this.title,
    required this.cards,
    this.onPlayed,
    this.onWrongAnswer,
    this.onFinished,
    this.bestSeconds,
    this.onBest,
    this.now = DateTime.now,
    this.random,
  });

  final String title;
  final List<WordMatchCard> cards;

  /// 이 판을 열 때까지의 가장 빠른 기록(초). 없으면 null. 끝났을 때 이번 기록과
  /// 견준다.
  final int? bestSeconds;

  /// 가장 빠른 기록을 새로 세웠을 때 그 초로 부른다(처음 판도 부른다). 여는
  /// 쪽이 적어 둔다.
  final void Function(int seconds)? onBest;

  /// 지금 시각. 걸린 시간을 재는 데 쓴다. 테스트가 시계를 쥐려고 받는다.
  final DateTime Function() now;

  /// '다시 하기'에서 카드를 섞는 데 쓴다. 테스트가 차례를 정하려고 받는다.
  final Random? random;

  /// 짝을 지을 때마다 그 단어의 id로 부른다. 여는 쪽이 게임별 푼 횟수를
  /// 센다. 잘못 지은 것은 세지 않는다 — 한 판에 단어마다 한 번이다.
  final void Function(String wordId)? onPlayed;

  /// 짝을 잘못 지었을 때 두 카드의 단어 id로 한 번씩 부른다. 여는 쪽이 오늘
  /// 복습에 올린다.
  final void Function(String wordId)? onWrongAnswer;

  /// 한 판을 끝까지 했을 때 한 번 부른다. 틀린 문제를 다시 풀어 또 끝나도 다시
  /// 부르지 않는다. 여는 쪽이 경험치를 준다(12-28).
  final VoidCallback? onFinished;

  @override
  State<WordMatchSheet> createState() => _WordMatchSheetState();
}

class _WordMatchSheetState extends State<WordMatchSheet> {
  late List<WordMatchCard> cards = List.of(widget.cards);

  /// 지금 골라 둔 카드의 자리. 없으면 null.
  int? selected;

  /// 짝을 지은 카드의 자리.
  final Set<int> matched = {};

  /// 방금 잘못 지은 두 카드의 자리. 잠깐 빨갛게 보인다.
  Set<int> wrongPair = const {};
  Timer? _wrongTimer;

  int mistakes = 0;

  /// 이 판을 시작한 시각. 화면이 뜰 때 잡는다 - 처음 쓸 때 잡으면 마지막 짝을
  /// 지을 때가 되어 걸린 시간이 늘 0초가 된다.
  late DateTime startedAt;
  Duration? elapsed;

  /// 앱을 나가 있던 동안은 걸린 시간에 넣지 않는다. 전화를 받고 오면 그 시간까지
  /// 기록에 들어갔다(12-25 에뮬레이터: 40초 나갔다 오니 129초).
  late final AppLifecycleListener _lifecycle;
  DateTime? _leftAt;

  /// 지금까지의 가장 빠른 기록(초). '다시 하기'로 세운 것도 든다.
  late int? best = widget.bestSeconds;

  /// 방금 끝난 판을 하기 전의 가장 빠른 기록. 결과 화면이 이번 기록과 견준다.
  int? bestBefore;

  int get pairCount => cards.length ~/ 2;
  bool get done => cards.isNotEmpty && matched.length == cards.length;

  /// 한 번이라도 짝을 지었거나 틀렸고 아직 끝나지 않았다. 이때 닫으면 한 번 묻는다.
  bool get inProgress => !done && (matched.isNotEmpty || mistakes > 0);

  @override
  void initState() {
    super.initState();
    startedAt = widget.now();
    _lifecycle = AppLifecycleListener(
      onHide: () => _leftAt = widget.now(),
      onShow: () {
        final left = _leftAt;
        if (left == null) return;
        startedAt = startedAt.add(widget.now().difference(left));
        _leftAt = null;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _wrongTimer?.cancel();
    super.dispose();
  }

  // 짝을 지은 카드는 칸이 꺼지지만, 꺼지는 것은 화면이 다시 그려진 뒤다. 그
  // 사이에 또 눌리면 이미 짝지은 카드가 골라져, 다음에 누른 카드와 틀린 짝이 된다.
  void _tap(int i) {
    if (matched.contains(i)) return;
    final first = selected;
    if (first == null) {
      setState(() {
        selected = i;
        wrongPair = const {};
      });
      return;
    }
    if (first == i) {
      setState(() => selected = null);
      return;
    }
    final a = cards[first], b = cards[i];
    // 같은 쪽을 이어 누르면 고른 카드만 바꾼다.
    if (a.isWord == b.isWord) {
      setState(() => selected = i);
      return;
    }
    if (wordMatchCardsPair(a, b)) {
      int? record;
      setState(() {
        matched.addAll([first, i]);
        selected = null;
        if (done) {
          final took = widget.now().difference(startedAt);
          elapsed = took;
          bestBefore = best;
          // 기록은 걸린 시간에 실수마다 몇 초를 더한 것이다(2026-12-14).
          final score = wordMatchScore(took.inSeconds, mistakes: mistakes);
          if (wordMatchIsRecord(score, best: best)) {
            best = record = score;
          }
        }
      });
      // 마지막 카드 자리에 결과의 단추가 들어선다.
      if (done) {
        SecondTapGuard.hold();
        widget.onFinished?.call();
      }
      wordGameHaptic(correct: true);
      // 마지막 짝이면 짝을 지었다는 말 대신 결과를 읽어 준다.
      announceWordGame(
          context,
          done
              ? '$_resultTitle. ${_resultNote.replaceAll('\n', ' ')}'
              : wordMatchPairedSpoken);
      widget.onPlayed?.call(a.wordId);
      if (record != null) widget.onBest?.call(record!);
      return;
    }
    setState(() {
      mistakes++;
      selected = null;
      wrongPair = {first, i};
    });
    _wrongTimer?.cancel();
    _wrongTimer = Timer(wordMatchWrongFlash, () {
      if (mounted) setState(() => wrongPair = const {});
    });
    wordGameHaptic(correct: false);
    announceWordGame(context, wordMatchWrongSpoken);
    widget.onWrongAnswer?.call(a.wordId);
    widget.onWrongAnswer?.call(b.wordId);
  }

  String get _resultTitle => '$pairCount쌍을 모두 맞췄어요';

  String get _resultNote => wordMatchResultNote(
        mistakes: mistakes,
        seconds: (elapsed ?? Duration.zero).inSeconds,
        wrongGoesToReview: widget.onWrongAnswer != null,
        best: bestBefore,
      );

  /// 같은 카드를 다시 섞어 한 판 더 한다.
  void _restart() {
    _wrongTimer?.cancel();
    setState(() {
      cards = List.of(cards)..shuffle(widget.random);
      matched.clear();
      selected = null;
      wrongPair = const {};
      mistakes = 0;
      startedAt = widget.now();
    });
  }

  @override
  Widget build(BuildContext context) =>
      WordGameLeaveScope(inProgress: inProgress, child: _sheet(context));

  Widget _sheet(BuildContext context) {
    final matchedPairs = matched.length ~/ 2;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WordGameHeader(
              title: widget.title,
              progressText: '$matchedPairs / $pairCount',
              progress: pairCount == 0 ? 0 : matchedPairs / pairCount,
            ),
            SizedBox(height: wordGameHeaderGap(context)),
            if (done)
              Flexible(
                child: WordGameResultView(
                  title: _resultTitle,
                  note: _resultNote,
                  perfect: mistakes == 0,
                  retryLabel: '다시 하기',
                  onRetry: _restart,
                ),
              )
            else
              Flexible(child: _board(context)),
          ],
        ),
      ),
    );
  }

  Widget _board(BuildContext context) {
    // 글자를 키우면 칸도 그만큼 높인다. 칸 높이를 그대로 두면 긴 뜻의 아래가
    // 잘린다 - 글자 크기 '크게'(1.15배)에서 벌써 네 줄째가 잘렸다(2026-12-11).
    // 작게 볼 때는 칸을 줄이지 않는다.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final cardAspectRatio =
        wordMatchCardAspectRatio / (textScale > 1 ? textScale : 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 판 위의 안내 줄('단어 카드와 뜻 카드를 차례로 눌러 짝지어요.')은 뺐다
        // (사용자 결정 2026-12-14 - 설명 글을 늘리지 않는다).
        Flexible(
          child: LayoutBuilder(builder: (context, constraints) {
            // 가로로 눕힌 폰은 한 줄에 넉 장씩, 판이 한 화면에 들어오게 높이를
            // 맞춘다. 석 장씩 두면 첫 줄 반만 보여, 짝을 찾느라 위아래로 밀어야
            // 했다(손님 눈 목록 20 '겨', 12-25).
            final short = isShortScreen(context);
            final columns = short ? _shortColumns : _columns;
            final rows = (cards.length / columns).ceil();
            return GridView.builder(
              key: const ValueKey('word-match-grid'),
              shrinkWrap: true,
              itemCount: cards.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: AppSpacing.sm,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisExtent: _cardHeight(
                  context,
                  constraints.maxWidth,
                  cardAspectRatio,
                  columns: columns,
                  fitHeight: short && rows > 0 && constraints.hasBoundedHeight
                      ? (constraints.maxHeight - AppSpacing.sm * (rows - 1)) /
                          rows
                      : double.infinity,
                ),
              ),
              itemBuilder: (context, i) => _MatchCardTile(
                key: ValueKey('word-match-card-$i'),
                card: cards[i],
                state: matched.contains(i)
                    ? _CardState.matched
                    : wrongPair.contains(i)
                        ? _CardState.wrong
                        : selected == i
                            ? _CardState.selected
                            : _CardState.idle,
                onTap: () => _tap(i),
              ),
            );
          }),
        ),
      ],
    );
  }

  /// 카드 한 장의 높이. 보통은 폭을 [aspectRatio]로 나눈 것이다. 글이 그 높이에
  /// 다 안 들어가는 카드가 있으면 **그 글이 들어갈 만큼 모든 카드를 높인다**
  /// (2026-12-12, 많아도 [wordMatchCardMaxLines] 줄까지). 높이를 그대로 두면
  /// 마지막 줄이 카드 아래로 반쯤 잘린다 - 카드에 들어가는 줄 수가 폭 320에서
  /// 뜻 세 줄·단어 두 줄, 360에서 세 줄씩, 393에서 뜻 네 줄·단어 세 줄이었다.
  ///
  /// [fitHeight]는 판이 한 화면에 들어오는 카드 높이다. 보통 높이가 그보다 크면
  /// 거기에 맞춘다(글이 더 들면 그래도 높인다).
  double _cardHeight(
      BuildContext context, double boardWidth, double aspectRatio,
      {required int columns, required double fitHeight}) {
    final cardWidth = (boardWidth - AppSpacing.sm * (columns - 1)) / columns;
    final usual = max(_minCardHeight, min(cardWidth / aspectRatio, fitHeight));
    final textWidth = cardWidth - _cardInset * 2;
    if (!boardWidth.isFinite || textWidth <= 0) return usual;
    final textScaler = MediaQuery.textScalerOf(context);
    var tallest = 0.0;
    for (final card in cards) {
      tallest = max(
        tallest,
        wordMatchCardTextHeight(
          card.text,
          _cardTextStyle(context, card),
          textWidth,
          usualHeight: usual - _cardInset * 2,
          textScaler: textScaler,
        ),
      );
    }
    return max(usual, tallest + _cardInset * 2 + _heightSlack);
  }
}

/// 판의 한 줄에 놓는 카드 수. 가로로 눕힌 폰은 [_shortColumns].
const int _columns = 3;
const int _shortColumns = 4;

/// 카드는 누르는 단추라 이보다 낮게는 줄이지 않는다.
const double _minCardHeight = 48;

/// 카드 테두리에서 글까지(안쪽 여백 + 테두리 굵기).
const double _cardBorder = 1.5;
const double _cardInset = AppSpacing.sm + _cardBorder;

/// 잰 높이에 조금 더한다. 딱 맞추면 나눗셈의 작은 차이로 한 줄이 덜 들어간다.
const double _heightSlack = 0.5;

/// 카드 글의 글꼴: 단어는 굵게, 뜻은 보통 굵기로 적어 어느 쪽 카드인지 보이게
/// 한다.
TextStyle _cardTextStyle(BuildContext context, WordMatchCard card) =>
    (card.isWord
            ? context.texts.titleMedium.copyWith(fontWeight: FontWeight.w800)
            : context.texts.bodyMedium)
        .copyWith(color: Theme.of(context).colorScheme.onSurface, height: 1.25);

/// 카드 글에 쓸 글꼴: 긴 알파벳 낱말은 한 줄에 들어가게 글자를 줄인다
/// ([wordMatchCardFontScale]). 그대로 두면 작은 폰에서 낱말 가운데서 줄이
/// 바뀐다(suggestio/n).
TextStyle _fittedCardStyle(
    String text, TextStyle style, double maxWidth, TextScaler textScaler) {
  final scale =
      wordMatchCardFontScale(text, style, maxWidth, textScaler: textScaler);
  final size = style.fontSize;
  return scale == 1 || size == null
      ? style
      : style.copyWith(fontSize: size * scale);
}

/// 폭 [maxWidth]인 카드에 글 [text]를 다 적는 데 드는 높이(2026-12-12). 줄은
/// 많아도 [wordMatchCardMaxLines]까지 센다 - 그보다 긴 글은 끝이 줄임표다.
///
/// 글자를 줄이고([wordMatchCardFontScale]) 줄을 나누는([wordMatchCardWrapped])
/// 것은 카드가 그리는 방식 그대로다. [usualHeight]는 카드의 보통 높이다: 그
/// 안에 들어가게 그릴 수 있는 글(띄어쓰기를 지키면 넘치지만 글자 사이에서
/// 나누면 들어가는 글)은 그렇게 그린 높이를 돌려준다 - 낱말을 덜 가르자고
/// 카드를 높이지는 않는다.
double wordMatchCardTextHeight(
  String text,
  TextStyle style,
  double maxWidth, {
  double usualHeight = double.infinity,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final fitted = _fittedCardStyle(text, style, maxWidth, textScaler);
  final shown = wordMatchCardWrapped(text, fitted, maxWidth,
      maxHeight: usualHeight, textScaler: textScaler);
  final painter = TextPainter(
    text: TextSpan(text: shown, style: fitted),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: wordMatchCardMaxLines,
  )..layout(maxWidth: maxWidth);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// 폭 [maxWidth]·높이 [maxHeight]인 카드에 글 [shown]의 줄이 **온전히** 몇 줄
/// 들어가는지(2026-12-12). 적어도 1, 많아도 [wordMatchCardMaxLines]다. 카드는
/// 이 줄 수까지만 적는다 - 넘는 글은 반쯤 잘린 줄 대신 줄임표로 끝난다.
int wordMatchCardLinesThatFit(
  String shown,
  TextStyle style,
  double maxWidth,
  double maxHeight, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  if (!maxHeight.isFinite) return wordMatchCardMaxLines;
  final painter = TextPainter(
    text: TextSpan(text: shown, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: wordMatchCardMaxLines,
  )..layout(maxWidth: maxWidth);
  var fit = 0;
  var bottom = 0.0;
  for (final line in painter.computeLineMetrics()) {
    bottom += line.height;
    if (bottom > maxHeight + _heightSlack) break;
    fit++;
  }
  painter.dispose();
  return fit.clamp(1, wordMatchCardMaxLines);
}

/// 짝 맞추기 카드 한 장의 가로÷세로(글자 크기가 보통일 때).
const double wordMatchCardAspectRatio = 1.15;

/// 카드 글을 이보다 작게는 줄이지 않는다. 더 줄여야 들어가는 낱말은 전처럼
/// 가운데서 줄이 바뀐다 - 못 읽게 작은 것보다 낫다.
const double wordMatchCardMinFontScale = 0.65;

/// 딱 맞게 줄이면 글꼴이 그리는 폭의 작은 차이로 다시 넘칠 수 있어 조금 더
/// 줄인다.
const double _fitSlack = 0.97;

final RegExp _spaces = RegExp(r'\s+');

/// 알파벳(악센트 붙은 것 포함)이 든 낱말인지.
final RegExp _latinLetter = RegExp(r'[A-Za-z\u00C0-\u024F]');

/// 카드 글은 이 줄 수까지 적는다.
const int wordMatchCardMaxLines = 4;

double _widthOf(String text, TextStyle style, TextScaler textScaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// 카드 글 [text]를 **띄어쓰기에서만** 줄을 바꾸도록 나눈 글(줄바꿈 문자를 넣은
/// 것, 2026-12-11). 나눌 것이 없거나 나눌 수 없으면 [text] 그대로다.
///
/// 한글은 그대로 두면 글자 사이 어디서나 줄이 바뀌어 낱말이 갈라진다
/// ('잘 부러지/는, 깨지기/쉬운'). 줄은 다른 게임 글과 같은 방식으로 나눈다
/// ([wordGameWrappedAtSpaces] - 줄 수는 가장 적게, 줄 길이는 고르게).
///
/// 카드는 자리가 정해져 있어, 나누면 줄이 [wordMatchCardMaxLines]를 넘거나
/// [maxHeight]보다 높아질 때, 그리고 카드보다 넓은 낱말이 있을 때는 그대로
/// 둔다(글자 사이에서 나누는 쪽이 줄을 덜 쓴다).
///
/// 띄어쓰기가 없는 긴 낱말 하나(`お願いします`)는 글자 사이에서 나뉘니 줄
/// 길이를 고르게 한다([wordMatchCardEvenLines], 2026-12-12). 띄어쓰기가 있는
/// 글에는 쓰지 않는다 - 줄을 고르게 하려다 갈라지는 낱말이 는다(폭 320에서
/// `잘 부러지/는, 깨지기/쉬운`이 `잘 부러지/는, 깨지/기 쉬운`이 됐다).
String wordMatchCardWrapped(
  String text,
  TextStyle style,
  double maxWidth, {
  double maxHeight = double.infinity,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final wrapped =
      wordGameWrappedAtSpaces(text, style, maxWidth, textScaler: textScaler);
  // 띄어쓰기로 나눌 것이 없다: 한 줄에 들어가거나, 카드보다 넓은 낱말 하나다.
  // 낱말 하나는 글자 사이에서 나뉘니 그 줄 길이를 고르게 한다.
  if (wrapped == text) {
    return wordMatchCardEvenLines(text, style, maxWidth,
        textScaler: textScaler);
  }
  if ('\n'.allMatches(wrapped).length >= wordMatchCardMaxLines) return text;

  final painter = TextPainter(
    text: TextSpan(text: wrapped, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout(maxWidth: maxWidth);
  final height = painter.height;
  final drawnLines = painter.computeLineMetrics().length;
  painter.dispose();
  // 카드보다 넓은 낱말이 있으면 그 줄이 그리다 다시 나뉘어 줄이 더 는다. 좁은
  // 카드에서는 글자 사이에서 나누는 쪽이 줄을 덜 쓰니 그대로 둔다.
  if (drawnLines > '\n'.allMatches(wrapped).length + 1) return text;
  return height > maxHeight ? text : wrapped;
}

/// 줄을 열지 않게 할 글자: 작은 가나, 긴소리표, 되풀이표. 글을 그리는 쪽은 이
/// 앞에서도 줄을 바꾼다(2026-12-12에 쟀다: `コーヒ/ー`, `いっし/ょに`).
const String _noLineStart = 'ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶー々ゝゞヽヾ';

/// 글자 사이에서 줄이 바뀌는 카드 글 [text]의 **줄 길이를 고르게** 한 글
/// (줄바꿈 문자를 넣은 것, 2026-12-12). 줄 수는 그대로다.
///
/// 띄어쓰기가 없는 글(일본어·중국어 낱말, 띄어 쓰지 않은 한글)은 앞줄을 가득
/// 채우고 줄이 바뀌어, 끝 줄에 글자 하나만 남기 쉽다(폭 360에서 `お願いしま/す`,
/// `我们一起去/图书馆学习/吧`). 줄 수가 늘지 않는 가장 좁은 폭을 찾아 그 폭에서
/// 줄이 바뀌는 자리에 줄바꿈을 넣는다(`お願い/します`, `我们一起/去图书馆/学习吧`).
/// 줄이 바뀌는 자리는 글을 그리는 쪽이 정한다 - 닫는 괄호와 마침표는 줄을 열지
/// 않는다. 작은 가나와 긴소리표([_noLineStart])는 그리는 쪽이 막지 않아
/// (`チョコレ/ート`), 그것이 줄을 열지 않는 폭을 따로 찾는다.
///
/// 한 줄에 들어가는 글, 이미 줄바꿈이 든 글, [wordMatchCardMaxLines]보다 줄이
/// 많은 글(끝이 줄임표로 잘린다)은 받은 그대로다.
String wordMatchCardEvenLines(
  String text,
  TextStyle style,
  double maxWidth, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  if (text.contains('\n') || !maxWidth.isFinite || maxWidth <= 0) return text;
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  );
  try {
    int linesAt(double width) {
      painter.layout(maxWidth: width);
      return painter.computeLineMetrics().length;
    }

    final lines = linesAt(maxWidth);
    if (lines < 2 || lines > wordMatchCardMaxLines) return text;
    // 줄 수가 늘지 않는 가장 좁은 폭을 반씩 좁혀 가며 찾는다.
    var tooNarrow = 0.0;
    var wideEnough = maxWidth;
    while (wideEnough - tooNarrow > 1) {
      final middle = (tooNarrow + wideEnough) / 2;
      if (linesAt(middle) <= lines) {
        wideEnough = middle;
      } else {
        tooNarrow = middle;
      }
    }
    // 줄마다 첫 글자의 자리: 그 줄 왼쪽 끝에 놓인 글자.
    List<int> startsAt(double width) {
      painter.layout(maxWidth: width);
      return [
        for (final line in painter.computeLineMetrics().skip(1))
          painter
              .getPositionForOffset(
                  Offset(0, line.baseline - line.ascent + line.height / 2))
              .offset,
      ];
    }

    bool opensBadly(List<int> starts) =>
        starts.any((at) => at < text.length && _noLineStart.contains(text[at]));

    final natural = startsAt(maxWidth);
    var starts = startsAt(wideEnough);
    if (opensBadly(starts)) {
      // 작은 가나·긴소리표가 줄을 열면, 그러지 않는 폭을 조금씩 넓혀 가며 찾는다
      // (반 글자씩). 없으면 가장 좁은 폭 그대로다 - 그대로 그려도 그렇게 나뉜다.
      final step = max(1.0, textScaler.scale(style.fontSize ?? 14) / 2);
      for (var width = wideEnough + step; width < maxWidth; width += step) {
        final tried = startsAt(width);
        if (!opensBadly(tried)) {
          starts = tried;
          break;
        }
      }
      if (opensBadly(starts) && !opensBadly(natural)) return text;
    }
    // 이미 고르면(그대로 그려도 같은 자리에서 나뉘면) 손대지 않는다.
    if (listEquals(starts, natural)) return text;
    final out = StringBuffer();
    var from = 0;
    for (final start in starts) {
      // 자리가 뒤로 가지 않으면(잴 수 없는 글) 손대지 않는다.
      if (start <= from || start >= text.length) return text;
      out
        ..write(text.substring(from, start).trimRight())
        ..write('\n');
      from = start;
    }
    out.write(text.substring(from));
    final even = out.toString();
    // 나눈 글이 카드 폭에서 줄이 더 늘면(잰 것과 그리는 것이 어긋나면) 그대로 둔다.
    painter
      ..text = TextSpan(text: even, style: style)
      ..layout(maxWidth: maxWidth);
    return painter.computeLineMetrics().length == lines ? even : text;
  } finally {
    painter.dispose();
  }
}

/// 카드 글 [text]의 글자 크기에 곱할 배율(2026-12-11). 줄일 것이 없으면 1.
///
/// 알파벳 낱말이 카드 폭보다 길면 낱말 가운데서 줄이 바뀐다(폭 360에서
/// `suggestio/n`, 320에서 `schedul/e`). 띄어쓰기로 나눈 낱말 가운데 알파벳이
/// 든 가장 긴 것이 [maxWidth] 한 줄에 들어가도록 줄인다.
/// [wordMatchCardMinFontScale]보다 작게는 줄이지 않는다.
///
/// 한글·한자·가나만으로 된 낱말은 보지 않는다 - 글자 사이에서 줄이 바뀌는
/// 것이 보통이고, 줄이면 긴 뜻이 깨알처럼 된다.
double wordMatchCardFontScale(
  String text,
  TextStyle style,
  double maxWidth, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  var widest = 0.0;
  for (final word in text.split(_spaces)) {
    if (!_latinLetter.hasMatch(word)) continue;
    widest = max(widest, _widthOf(word, style, textScaler));
  }
  if (widest <= maxWidth) return 1;
  return max(wordMatchCardMinFontScale, maxWidth / widest * _fitSlack);
}

/// 실수 한 번에 기록에 더하는 초(사용자 결정 2026-12-14 - 실수가 있어도 빠르면
/// 최고 기록이던 것을, 이미 있는 단어 게임의 짝 맞추기처럼 실수마다 더한다).
const int wordMatchMistakeSeconds = 1;

/// 기록으로 견줄 초: 걸린 [seconds]에 실수마다 [wordMatchMistakeSeconds]를 더한다.
int wordMatchScore(int seconds, {required int mistakes}) =>
    seconds + mistakes * wordMatchMistakeSeconds;

/// [seconds]가 적어 둘 새 기록인지: 지난 기록 [best]가 없거나 그보다 빠르다.
bool wordMatchIsRecord(int seconds, {required int? best}) =>
    best == null || seconds < best;

/// 끝난 뒤에 적는 말: 실수한 횟수와 기록(걸린 시간에 실수마다 더한 초), 지난
/// 최고 기록 [best]와 견준 것.
///
/// 지난 기록이 없으면(처음 판) 견주는 말을 붙이지 않는다. 지난 기록보다
/// 빠르면 '최고 기록', 아니면 지난 기록을 적는다.
String wordMatchResultNote({
  required int mistakes,
  required int seconds,
  required bool wrongGoesToReview,
  int? best,
}) {
  // 시간은 실수마다 더한 초까지 넣은 기록이다([wordMatchScore]).
  final score = wordMatchScore(seconds, mistakes: mistakes);
  final time = best == null
      ? '$score초'
      : score < best
          ? '$score초 · 최고 기록'
          : '$score초 · 최고 $best초';
  final summary = mistakes == 0
      ? '실수 없이 $time'
      : '실수 $mistakes번(+${mistakes * wordMatchMistakeSeconds}초) · $time';
  if (mistakes > 0 && wrongGoesToReview) {
    return '$summary\n헷갈린 단어는 오늘 복습에 올려 두었어요.';
  }
  return summary;
}

enum _CardState { idle, selected, matched, wrong }

/// 짝을 지었는지는 색으로만 보인다. 화면 읽기에는 이 말로 알린다.
const String wordMatchPairedSpoken = '짝을 지었어요';
const String wordMatchWrongSpoken = '짝이 아니에요';

/// 이미 짝지은 카드에 화면 읽기가 덧붙여 읽는 말.
const String wordMatchDoneSpoken = '짝지음';

class _MatchCardTile extends StatelessWidget {
  const _MatchCardTile({
    super.key,
    required this.card,
    required this.state,
    required this.onTap,
  });

  final WordMatchCard card;
  final _CardState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tokens = context.tokens;
    final (background, border) = switch (state) {
      _CardState.idle => (cs.surface, tokens.divider),
      _CardState.selected => (tokens.primarySoft, tokens.primary),
      _CardState.matched => (tokens.successSoft, tokens.success),
      _CardState.wrong => (tokens.dangerSoft, tokens.danger),
    };
    final isMatched = state == _CardState.matched;

    // 고른 카드와 짝지은 카드는 색으로만 보인다. 화면 읽기에는 말로 알린다.
    return Semantics(
      button: true,
      enabled: !isMatched,
      selected: state == _CardState.selected,
      value: isMatched ? wordMatchDoneSpoken : null,
      child: Opacity(
        opacity: isMatched ? 0.45 : 1,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: isMatched ? null : onTap,
            // 틀린 짝은 고른 카드와 테두리 색으로만 갈렸다(파랑 대 빨강). 폰을
            // 흑백으로 쓰면 둘이 같아 보여서, 고르기 게임들처럼 X 그림을 함께
            // 둔다(손님 눈 목록 10 '후', 12-24).
            child: Stack(fit: StackFit.expand, children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  border: Border.all(color: border, width: _cardBorder),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: LayoutBuilder(builder: (context, constraints) {
                  final textScaler = MediaQuery.textScalerOf(context);
                  final fitted = _fittedCardStyle(
                    card.text,
                    _cardTextStyle(context, card),
                    constraints.maxWidth,
                    textScaler,
                  );
                  // 여러 낱말이면 띄어쓰기에서만 줄을 바꾼다. 그대로 두면 한글은
                  // 낱말 가운데서 줄이 바뀐다('잘 부러지/는, 깨지기/쉬운').
                  final shown = wordMatchCardWrapped(
                    card.text,
                    fitted,
                    constraints.maxWidth,
                    maxHeight: constraints.maxHeight,
                    textScaler: textScaler,
                  );
                  return Text(
                    shown,
                    textAlign: TextAlign.center,
                    // 카드에 온전히 들어가는 줄까지만 적는다(반쯤 잘린 줄이 없게).
                    maxLines: wordMatchCardLinesThatFit(
                      shown,
                      fitted,
                      constraints.maxWidth,
                      constraints.maxHeight,
                      textScaler: textScaler,
                    ),
                    overflow: TextOverflow.ellipsis,
                    // 줄을 나눈 글은 화면 읽기에 원래 글로 읽힌다.
                    semanticsLabel: shown == card.text ? null : card.text,
                    style: fitted,
                  );
                }),
              ),
              if (state == _CardState.wrong)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Icon(Icons.cancel_rounded,
                      key: const ValueKey('word-match-wrong-mark'),
                      size: 18,
                      color: tokens.danger),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
