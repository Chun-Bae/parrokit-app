import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import 'package:parrokit/core/content/word_game.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/review_split.dart';

// 단어 게임 화면들이 같이 쓰는 머리줄과 결과 화면(2026-12-10).
//
// 고르기·쓰기·짝 맞추기가 저마다 머리줄(이름·진행·닫기)과 결과(맞힌 수·틀린
// 것·다시 하기)를 그리면 한 곳만 고쳐진다.

/// 답을 매긴 순간 손에 알린다(2026-12-11): 맞으면 가볍게, 틀리면 조금 세게.
/// 화면을 보지 않아도 맞았는지 알 수 있다. 진동이 없는 기기에서는 아무 일도
/// 없다.
void wordGameHaptic({required bool correct}) {
  if (correct) {
    HapticFeedback.lightImpact();
  } else {
    HapticFeedback.mediumImpact();
  }
}

/// 화면 읽기(VoiceOver·TalkBack)를 켠 사람에게 [message]를 바로 읽어 준다.
///
/// 답의 결과는 화면에 글로 뜨지만 찾아가야 들리고, 짝 맞추기는 색으로만 알린다.
/// 그래서 답을 매긴 순간에 말로도 알린다. 화면 읽기를 끈 기기에서는 아무 일도
/// 없다.
///
/// 화면에서 말을 가르는 가운뎃점(' · ')은 쉼표로 바꿔 읽는다 - 그대로 두면
/// '가운뎃점'이라고 읽힌다.
void announceWordGame(BuildContext context, String message) {
  SemanticsService.sendAnnouncement(View.of(context),
      message.replaceAll(' · ', ', '), Directionality.of(context));
}

/// 진행 글('3 / 10')을 화면 읽기가 읽을 말로('10 중 3'). 그 꼴이 아니면 null -
/// 적힌 그대로 읽는다.
String? wordGameProgressSpoken(String progressText) {
  final parts = progressText.split(' / ');
  return parts.length == 2 ? '${parts[1]} 중 ${parts[0]}' : null;
}

/// 답을 매긴 뒤 결과 글이 보이게 문제 화면을 끝까지 민다(2026-12-11).
///
/// 결과 글과 듣기 단추는 문제 화면의 맨 아래에 있다. 작은 폰에서 자판이 올라와
/// 있거나 글자를 키웠으면 그 줄이 단추 뒤로 잘려, 답하고도 정답을 볼 수 없었다.
/// 화면이 다시 그려진 뒤에 밀어야 새 길이를 안다.
void revealWordGameFeedback(State state, ScrollController controller) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted || !controller.hasClients) return;
    controller.jumpTo(controller.position.maxScrollExtent);
  });
}

/// 다음 문제는 맨 위(문제 글)부터 보이게 한다.
void rewindWordGameScroll(State state, ScrollController controller) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted || !controller.hasClients) return;
    controller.jumpTo(0);
  });
}

/// 답한 뒤 그 단어(빈칸 문제는 예문)를 들려주는 단추(2026-12-11).
///
/// 읽는 기능은 **처음 누를 때** 만든다. 문제마다 미리 만들어 두면 안 듣는
/// 사람에게도 문제 수만큼 준비가 든다. 누르면 [SpeakControls]로 바뀌며 바로
/// 읽고, 그 뒤로는 그 단추가 다시 듣기·멈추기를 맡는다. 두 단추는 생김새가 같다.
class WordGameSayButton extends StatefulWidget {
  const WordGameSayButton({
    super.key,
    required this.text,
    required this.language,
    this.onNotice,
  });

  /// 읽어 줄 글.
  final String text;

  /// 앱에서 쓰는 언어 이름('영어', '일본어'…).
  final String language;

  /// 소리를 낼 수 없을 때 알릴 말을 받는다([SpeakControls.onNotice]).
  final ValueChanged<String>? onNotice;

  @override
  State<WordGameSayButton> createState() => _WordGameSayButtonState();
}

class _WordGameSayButtonState extends State<WordGameSayButton> {
  static const _key = ValueKey('word-game-say');
  bool _started = false;

  @override
  Widget build(BuildContext context) {
    if (_started) {
      return SpeakControls(
        text: widget.text,
        language: widget.language,
        speakKey: _key,
        showSlow: false,
        showRepeat: false,
        autoPlay: true,
        onNotice: widget.onNotice,
      );
    }
    return IconButton.filledTonal(
      key: _key,
      tooltip: '듣기',
      onPressed: () => setState(() => _started = true),
      icon: const Icon(Icons.volume_up_rounded),
    );
  }
}

/// 답한 뒤에 뜨는 한 줄: 맞았는지 알리는 글과, 들려줄 글이 있으면 듣기 단추.
///
/// 답하기 전에도 자리를 차지해 답한 뒤에 화면이 밀리지 않는다. 그동안에는
/// 보이지도 눌리지도 않는다. 문제가 바뀌면 key를 바꿔 듣기 단추가 새로 서게 한다.
/// 맞힌 뒤 저절로 다음 문제로 넘어갈 때까지의 틈.
///
/// 전에는 맞혀도 '다음'을 눌러야 해서 10문제에 스무 번 눌렀다(군더더기 덜기,
/// 12-28). 초록 표시와 '맞았어요!'를 볼 만큼만 둔다. 틀렸을 때, 더 읽을 것이
/// 있을 때(덧붙인 말·채워진 해석), 화면 읽기를 쓸 때, '듣기'를 눌렀을 때는
/// 넘기지 않고 '다음'을 기다린다.
const Duration wordGameAutoNextDelay = Duration(milliseconds: 900);

class WordGameFeedback extends StatelessWidget {
  const WordGameFeedback({
    super.key,
    required this.shown,
    required this.correct,
    required this.text,
    this.say = '',
    this.language = '',
    this.onNotice,
    this.onSay,
    this.answer = '',
    this.missed = const {},
    this.neutral = false,
  });

  /// 답을 매겼는지.
  final bool shown;
  final bool correct;

  /// 맞고 틀림이 아닌 알림인지(뜻이 비슷한 다른 단어를 적었을 때). 빨강·초록을
  /// 쓰지 않는다.
  final bool neutral;

  /// '맞았어요!', '정답은 …' 같은 글.
  final String text;

  /// [text]의 끝에 적힌 정답. [missed]가 있을 때만 본다.
  final String answer;

  /// [answer]에서 짚을 글자의 자리들(rune 차례). 적은 답에서 빠졌거나 다르게
  /// 적힌 글자다. 비면 짚지 않는다.
  final Set<int> missed;

  /// 듣기 단추로 들려줄 글. 비면 단추를 두지 않는다.
  final String say;
  final String language;

  /// 소리를 낼 수 없을 때 알릴 말을 받는다.
  final ValueChanged<String>? onNotice;

  /// 듣기 단추에 손이 닿았을 때. 게임이 저절로 넘어가려던 것을 멈춘다.
  final VoidCallback? onSay;

  @override
  Widget build(BuildContext context) {
    final style = context.texts.labelLarge.copyWith(
        color: neutral
            ? Theme.of(context).colorScheme.onSurface
            : correct
                ? context.tokens.success
                : context.tokens.danger);
    return Opacity(
      opacity: shown ? 1 : 0,
      child: IgnorePointer(
        ignoring: !shown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: LayoutBuilder(builder: (context, constraints) {
                // 긴 글은 띄어쓰기에서만 줄을 바꾼다. 그대로 두면 한글은 낱말
                // 가운데서 줄이 바뀐다('…깨지기 쉬/운'). 글의 길이는 그대로라
                // 정답과 짚을 자리가 어긋나지 않는다.
                final wrapped = wordGameWrappedAtSpaces(
                  text,
                  style,
                  constraints.maxWidth,
                  textScaler: MediaQuery.textScalerOf(context),
                );
                final marked = wordGameMarkedAnswerSpans(
                  wrapped,
                  text.endsWith(answer)
                      ? wrapped.substring(wrapped.length - answer.length)
                      : answer,
                  missed,
                  color: style.color,
                  // 옅은 빨강 위의 빨간 글자는 흐리다(대비 3.5). 짚은 글자는
                  // 본문 색으로 쓴다.
                  letterColor: Theme.of(context).colorScheme.onSurface,
                );
                // 줄을 나눴거나 조각냈으면 화면 읽기에는 원래 글 한 줄을 준다.
                // 짚은 글자는 굵기와 바탕으로만 보여, 화면 읽기에는 말로
                // 덧붙인다(2026-12-13).
                final missedSpoken = wordGameMissedSpoken(answer, missed);
                final label = missedSpoken.isNotEmpty
                    ? '$text · $missedSpoken'
                    : wrapped == text && marked.length == 1
                        ? null
                        : text;
                return marked.length == 1
                    ? Text(
                        wrapped,
                        key: const ValueKey('word-game-feedback'),
                        textAlign: TextAlign.center,
                        semanticsLabel: label,
                        style: style,
                      )
                    : Text.rich(
                        TextSpan(children: marked),
                        key: const ValueKey('word-game-feedback'),
                        textAlign: TextAlign.center,
                        semanticsLabel: label,
                        style: style,
                      );
              }),
            ),
            if (say.trim().isNotEmpty) ...[
              const SizedBox(width: AppSpacing.sm),
              Listener(
                onPointerDown: (_) => onSay?.call(),
                child: WordGameSayButton(
                    text: say.trim(), language: language, onNotice: onNotice),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 줄을 나눌 때 한 줄에 담는 폭의 한도(폭의 몇 배). 딱 맞게 담으면 그리다 다시
/// 줄이 바뀔 수 있어 조금 남긴다.
const double _wrapSlack = 0.98;

final RegExp _notSpaces = RegExp('[^ ]+');

/// [text]의 빈칸 몇을 줄바꿈으로 바꿔, 줄이 **띄어쓰기에서만** 바뀌게 한 글
/// (2026-12-11). 글의 길이와 글자 자리는 그대로다.
///
/// 한글은 그대로 두면 글자 사이 어디서나 줄이 바뀌어 낱말이 갈라진다
/// ('거의 맞았어요 · 정답은 잘 부러지는, 깨지기 쉬/운'). 낱말을 [maxWidth]에
/// 들어가는 만큼씩 한 줄에 담는다.
///
/// 줄 수는 가장 적게 쓰되, **줄 길이를 고르게** 한다: 앞줄을 가득 채우면 끝
/// 줄에 낱말 하나만 남기 쉽다('…긴장해서 잠을 / 설쳤다.'). 같은 줄 수가 되는
/// 가장 좁은 폭을 찾아 그 폭으로 나눈다('…큰 면접을 / 앞두고 … 설쳤다.').
///
/// 한 줄에 다 들어가면(폭이 정해지지 않았을 때도) 받은 글 그대로다. [maxWidth]보다
/// 넓은 낱말은 제 줄에 따로 둔다 - 그 줄만 그릴 때 가운데서 나뉘고, 나머지는
/// 띄어쓰기에서 나뉜다. 줄바꿈이 이미 든 글은 줄마다 따로 나눈다.
String wordGameWrappedAtSpaces(
  String text,
  TextStyle style,
  double maxWidth, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  // 줄바꿈이 이미 든 글(OX 퀴즈의 '단어\n뜻')은 줄마다 따로 나눈다. 통째로 재면
  // 첫 줄의 폭만 재진다.
  if (text.contains('\n')) {
    return [
      for (final line in text.split('\n'))
        wordGameWrappedAtSpaces(line, style, maxWidth, textScaler: textScaler),
    ].join('\n');
  }
  final limit = maxWidth * _wrapSlack;
  // 같은 줄을 여러 번 재므로 잰 폭을 적어 둔다.
  final measured = <String, double>{};
  double widthOf(String line) => measured.putIfAbsent(line, () {
        final painter = TextPainter(
          text: TextSpan(text: line, style: style),
          textDirection: TextDirection.ltr,
          textScaler: textScaler,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      });

  // 낱말(빈칸이 아닌 글자의 이어짐)마다 시작과 끝 자리.
  final words = [
    for (final match in _notSpaces.allMatches(text)) (match.start, match.end),
  ];

  /// 폭 [width] 안에 낱말을 들어가는 만큼씩 담을 때, 줄이 바뀌는 자리들: 새
  /// 줄을 여는 낱말 바로 앞의 빈칸. 빈칸이 이어져 있으면 그 끝의 것이라, 빈
  /// 줄이 생기지 않는다.
  List<int> breaksWithin(double width) {
    final breaks = <int>[];
    var lineStart = words.isEmpty ? 0 : words.first.$1;
    for (final (start, end) in words.skip(1)) {
      if (widthOf(text.substring(lineStart, end)) > width) {
        breaks.add(start - 1);
        lineStart = start;
      }
    }
    return breaks;
  }

  var best = breaksWithin(limit);
  if (best.isEmpty) return text;
  // 줄 수가 늘지 않는 가장 좁은 폭을 반씩 좁혀 가며 찾는다.
  final breakCount = best.length;
  var tooNarrow = 0.0;
  var wideEnough = limit;
  while (wideEnough - tooNarrow > 1) {
    final middle = (tooNarrow + wideEnough) / 2;
    final tried = breaksWithin(middle);
    if (tried.length <= breakCount) {
      best = tried;
      wideEnough = middle;
    } else {
      tooNarrow = middle;
    }
  }
  final out = text.split('');
  for (final at in best) {
    out[at] = '\n';
  }
  return out.join();
}

/// 결과 화면의 틀린 줄에서 정답 칸이 쓸 수 있는 폭(줄 폭의 몇 배까지).
const double wordGameResultAnswerShare = 0.5;

/// 줄이 띄어쓰기에서만 바뀌는 글(2026-12-11). [Text]처럼 쓴다.
///
/// 한글은 그대로 두면 글자 사이 어디서나 줄이 바뀌어 낱말이 갈라진다(문제의
/// 해석이 '…잠을 설쳤/다.'로, 뜻이 '…모자/라다'로). 놓인 폭에 맞춰
/// [wordGameWrappedAtSpaces]로 줄을 나눠 그린다. 화면 읽기에는 원래 글을 준다.
class WordGameText extends StatelessWidget {
  const WordGameText(
    this.text, {
    super.key,
    this.textKey,
    this.style,
    this.textAlign,
  });

  final String text;

  /// 안의 [Text]에 붙일 키. 테스트가 그 글을 찾을 때 쓴다.
  final Key? textKey;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wrapped = wordGameWrappedAtSpaces(
        text,
        DefaultTextStyle.of(context).style.merge(style),
        constraints.maxWidth,
        textScaler: MediaQuery.textScalerOf(context),
      );
      final spoken = wordGameBlankSpoken(text);
      return Text(
        wrapped,
        key: textKey,
        textAlign: textAlign,
        semanticsLabel: wrapped == text && spoken == text ? null : spoken,
        style: style,
      );
    });
  }
}

/// 화면 읽기가 읽을 글: 빈칸 표([wordGameBlank])를 '빈칸'으로 바꾼 것
/// (2026-12-13). 밑줄 다섯을 그대로 넘기면 화면 읽기가 '밑줄'을 다섯 번 읽거나
/// 아예 건너뛰어, 빈칸 문제에서 어디가 비었는지 들리지 않는다.
String wordGameBlankSpoken(String text) {
  if (!text.contains(wordGameBlank)) return text;
  return text
      .replaceAll(wordGameBlank, ' 빈칸 ')
      .replaceAll(_spacesInSpoken, ' ')
      .trim();
}

final RegExp _spacesInSpoken = RegExp(r' {2,}');

/// 정답 [answer]에서 짚은 글자([missed], rune 차례)를 화면 읽기가 읽을 말
/// ('틀린 글자 e', '틀린 글자 t, l'). 짚은 것이 없으면 빈 글(2026-12-13).
///
/// 틀린 글자는 화면에서 굵기와 옅은 바탕으로만 보인다 - 화면 읽기를 쓰는
/// 사람은 정답만 듣고 어디서 틀렸는지 몰랐다.
String wordGameMissedSpoken(String answer, Set<int> missed) {
  if (missed.isEmpty) return '';
  final runes = answer.runes.toList();
  final letters = [
    for (final at in missed.toList()..sort())
      if (at < runes.length) String.fromCharCode(runes[at]),
  ];
  return letters.isEmpty ? '' : '틀린 글자 ${letters.join(', ')}';
}

/// 정답에서 틀린 글자 뒤에 까는 바탕의 짙기: 글 색을 이만큼만 비치게 한다.
const double wordGameMissedLetterTint = 0.2;

/// 정답에서 틀린 글자의 글꼴. 바탕 색은 그릴 때 글 색에서 만든다.
///
/// 밑줄은 긋지 않는다. 처음에는 밑줄이었는데 한글 받침(정의 ㅇ)과 g·y의
/// 꼬리에 붙어 글자가 뭉개져 보였다(2026-12-11, 시뮬레이터에서 봤다).
const TextStyle wordGameMissedLetterStyle = TextStyle(
  fontWeight: FontWeight.w900,
);

/// [text]를 조각으로 나눈다. [text]가 [answer]로 끝나고 [missed]가 있으면
/// 정답의 그 자리 글자들([missed], rune 차례)을 굵게 하고 뒤에 [color]를 옅게
/// ([wordGameMissedLetterTint]) 깐다. 아니면 [text] 한 조각이다.
///
/// 짚은 글자는 [letterColor]로 쓴다. 바탕과 같은 색 계열로 두면 흐려진다
/// (밝은 화면에서 빨강 위의 빨강은 대비가 3.5다 - 2026-12-11에 잼).
List<TextSpan> wordGameMarkedAnswerSpans(
  String text,
  String answer,
  Set<int> missed, {
  Color? color,
  Color? letterColor,
}) {
  if (missed.isEmpty || !text.endsWith(answer)) {
    return [TextSpan(text: text)];
  }
  final spans = [
    TextSpan(text: text.substring(0, text.length - answer.length)),
  ];
  final run = StringBuffer();
  var runMarked = false;
  void flush() {
    if (run.isEmpty) return;
    spans.add(TextSpan(
      text: run.toString(),
      style: runMarked
          ? wordGameMissedLetterStyle.copyWith(
              color: letterColor,
              backgroundColor:
                  color?.withValues(alpha: wordGameMissedLetterTint))
          : null,
    ));
    run.clear();
  }

  var at = 0;
  for (final rune in answer.runes) {
    final marked = missed.contains(at++);
    if (marked != runMarked) {
      flush();
      runMarked = marked;
    }
    run.writeCharCode(rune);
  }
  flush();
  return spans;
}

/// 하던 판을 그만둘지 묻는다. 그만두면 true.
Future<bool> confirmLeaveWordGame(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('게임을 그만할까요?'),
      actions: [
        TextButton(
          key: const ValueKey('word-game-leave-stay'),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('계속하기'),
        ),
        TextButton(
          key: const ValueKey('word-game-leave-confirm'),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text('그만하기',
              style: TextStyle(color: dialogContext.tokens.danger)),
        ),
      ],
    ),
  );
  return leave ?? false;
}

/// 게임 화면을 감싼다. 판이 한창일 때([inProgress]) 닫기(X)·뒤로를 누르면
/// 한 번 묻는다(2026-12-11). 전에는 X 한 번에 하던 판이 말없이 사라졌다.
///
/// 아래로 끌어 닫는 것은 여기서 못 막는다 - 바닥 시트는 끌어 닫을 때
/// `Navigator.pop`을 바로 불러 [PopScope]를 거치지 않는다. 그래서 게임 시트는
/// 끌어 닫기를 끄고 띄운다(`openWordGames`의 `dismissible: false`).
class WordGameLeaveScope extends StatelessWidget {
  const WordGameLeaveScope({
    super.key,
    required this.inProgress,
    required this.child,
  });

  /// 한 문제라도 풀었고 아직 결과 화면이 아닐 때 true.
  final bool inProgress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !inProgress,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await confirmLeaveWordGame(context)) navigator.pop();
      },
      child: child,
    );
  }
}

/// 머리줄과 그 아래 사이의 틈. 가로로 눕힌 폰에서는 좁힌다.
double wordGameHeaderGap(BuildContext context) =>
    isShortScreen(context) ? 4 : 20;

/// 게임 이름, 진행 글('3 / 10'), 닫기 단추, 진행 막대.
class WordGameHeader extends StatelessWidget {
  const WordGameHeader({
    super.key,
    required this.title,
    required this.progressText,
    required this.progress,
    this.notice,
  });

  final String title;
  final String progressText;

  /// 0~1.
  final double progress;

  /// 진행 막대 아래에 잠시 적는 알림(소리를 낼 수 없다는 말 같은 것). 없으면
  /// null. 토스트는 시트 뒤에 가려 여기 적는다.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Expanded(
            child: Text(title,
                key: const ValueKey('word-game-title'),
                style: context.texts.titleLarge,
                overflow: TextOverflow.ellipsis),
          ),
          Text(progressText,
              key: const ValueKey('word-game-progress'),
              semanticsLabel: wordGameProgressSpoken(progressText),
              style:
                  context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant)),
          IconButton(
            key: const ValueKey('close-word-game'),
            tooltip: '닫기',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ]),
        // 가로로 눕힌 폰에서는 막대를 뺀다. 자판까지 올라오면 200dp도 안 남는데,
        // 진행은 위의 숫자가 이미 말해 준다(손님 눈 목록 20 '겨', 12-25).
        if (!isShortScreen(context)) ...[
          const SizedBox(height: 8),
          // 진행은 위의 글이 말해 준다. 막대까지 '30%'로 또 읽히지 않게 한다.
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: progress.clamp(0, 1).toDouble(),
              borderRadius: BorderRadius.circular(AppRadius.full),
            ),
          ),
        ],
        if (notice != null) ...[
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(
              child: Text(notice!,
                  key: const ValueKey('word-game-sound-notice'),
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall
                      .copyWith(color: cs.onSurfaceVariant)),
            ),
            VoiceDownloadButton(notice: notice!),
          ]),
        ],
      ],
    );
  }
}

/// 한 판이 끝난 뒤의 화면: 결과 한 줄, 덧붙이는 말, 되짚을 줄들, 단추.
class WordGameResultView extends StatelessWidget {
  const WordGameResultView({
    super.key,
    required this.title,
    required this.note,
    this.perfect = false,
    this.showIcon = true,
    this.rows = const [],
    this.retryLabel,
    this.onRetry,
  });

  /// 예: '10문제 중 8개 맞혔어요'.
  final String title;

  /// 그 아래 작게 적는 말.
  final String note;

  /// 하나도 안 틀렸는지. 그림과 닫기 단추의 꼴이 달라진다.
  final bool perfect;

  /// 맨 위의 큰 그림을 보일지. 하나도 못 맞힌 판에는 끈다 - '0개 맞혔어요'
  /// 위에 큰 체크가 뜨면 잘한 것처럼 보인다(2026-12-11).
  final bool showIcon;

  /// 되짚을 줄들(왼쪽 글, 오른쪽 정답). 틀린 문제를 적는다.
  final List<(String, String)> rows;

  /// 다시 하기 단추의 글. null이면 단추를 두지 않는다.
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = context.texts.bodySmall.copyWith(color: cs.onSurfaceVariant);
    final hasRetry = retryLabel != null && onRetry != null;

    return ReviewSplit(
      gap: 20,
      content: [
        // 결과와 틀린 줄들은 자리가 모자라면 밀어 올려 본다. 단추는 늘 보인다.
        // 전에는 틀린 줄들만 밀렸다. 글자를 키운 작은 화면에서 자판이 아직
        // 내려가기 전이면 그 위의 그림·글만으로도 자리가 모자라 넘쳤다
        // (2026-12-11).
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showIcon) ...[
                  Icon(
                      perfect
                          ? Icons.emoji_events_rounded
                          : Icons.check_circle_rounded,
                      key: const ValueKey('word-game-result-icon'),
                      size: 48,
                      color: context.tokens.primary),
                  const SizedBox(height: 12),
                ],
                Text(title,
                    key: const ValueKey('word-game-result-title'),
                    textAlign: TextAlign.center,
                    style: context.texts.titleMedium),
                const SizedBox(height: 4),
                Text(note,
                    key: const ValueKey('word-game-result-note'),
                    textAlign: TextAlign.center,
                    style: muted),
                if (rows.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Column(
                    key: const ValueKey('word-game-wrong-list'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, (left, right)) in rows.indexed) ...[
                        if (i > 0) const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md, vertical: 10),
                          decoration: BoxDecoration(
                            color: context.tokens.surfaceContainer,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: LayoutBuilder(
                            builder: (context, box) => Row(
                              children: [
                                Expanded(
                                  child: WordGameText(left,
                                      style: context.texts.bodyMedium),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                // 정답 칸은 제 폭만 쓰고(절반까지), 남는 폭은
                                // 문제 글이 쓴다. 전에는 두 칸이 늘 반씩 나눠
                                // 가져, 정답이 한 낱말이어도 문제 글이 좁은
                                // 칸에서 여러 줄이 됐다.
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxWidth: box.maxWidth *
                                          wordGameResultAnswerShare),
                                  child: WordGameText(right,
                                      textAlign: TextAlign.end,
                                      style: context.texts.labelLarge.copyWith(
                                          color: context.tokens.primary)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
      actions: [
        if (hasRetry) ...[
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('word-game-retry-wrong'),
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
              child: Text(retryLabel!),
            ),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: hasRetry
              ? OutlinedButton(
                  key: const ValueKey('word-game-done'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const Text('닫기'),
                )
              : FilledButton(
                  key: const ValueKey('word-game-done'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  child: const Text('닫기'),
                ),
        ),
      ],
    );
  }
}
