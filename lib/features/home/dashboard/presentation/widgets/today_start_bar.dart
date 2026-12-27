import 'package:parrokit/features/home/dashboard/presentation/learning_hub_text.dart';
import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/content/practice_goal_text.dart';

/// 새 디자인 홈의 "오늘" 한 줄. 무대 바로 아래에 오늘 목표 진행과 학습 시작
/// 버튼을 함께 둔다. 전에는 학습하러 가기 버튼이 내 문장 기록 카드 아래에
/// 있어서 한 화면을 내려야 보였고, 오늘 목표는 맨 아래 캘린더에만 있었다.
class TodayStartBar extends StatelessWidget {
  const TodayStartBar({
    super.key,
    required this.completed,
    required this.goal,
    required this.onStart,
    this.onEditGoal,
  });

  /// 오늘 한 수. 아직 모르면 null이고 '–'로 적는다.
  final int? completed;
  final int goal;
  final VoidCallback onStart;

  /// 목표 수를 바꾸는 창을 연다. 새 홈으로 옮기면서 이 길이 끊겨 목표가
  /// 5에 묶여 있었다(5차).
  final VoidCallback? onEditGoal;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final safeGoal = goal < 1 ? 1 : goal;
    final done = (completed ?? 0) >= safeGoal;
    final progress = ((completed ?? 0) / safeGoal).clamp(0.0, 1.0);
    final tone = done ? palette.good : palette.primary;

    // 다시 그렸다(사용자 요청 2026-12-02 "오늘 목표 정하기도 너무 구린데",
    // 2026-12-03 "이거 디자인좀 바꾸자"). 전에는 작은 글·가는 막대·파란
    // 글자 링크가 한 줄에 붙어 있어 양식의 한 칸처럼 보였다. 이제 왼쪽
    // 고리가 오늘 얼마나 했는지를 먼저 보여 주고, 목표 바꾸기는 누를 수
    // 있어 보이는 알약 단추가 됐다. 적는 말과 세는 것은 그대로다.
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: LayoutBuilder(builder: (context, box) {
        // 아주 좁은 화면(가로 320쯤)에서는 고리를 빼고 글과 단추에 자리를
        // 준다. 고리는 꾸밈이고, 수와 '목표 바꾸기'는 꼭 보여야 한다.
        // 글씨를 키운 사람에게도 그만큼 일찍 뺀다. 전에는 1.3배에서 '오늘 목표 ·
        // 따라 …'로 잘려 무엇을 세는지 안 보였다.
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final showRing = box.maxWidth >= _ringMinWidth * scale;
        // 가로 360쯤에서는 고리와 단추를 조금 줄여 '오늘 목표 · 따라
        // 말하기'가 잘리지 않게 한다.
        final tight = box.maxWidth < _roomyWidth;
        return Row(children: [
          if (showRing) ...[
            _GoalRing(
              progress: progress,
              done: done,
              tone: tone,
              track: palette.surfaceAlt,
              size: tight ? 42 : 48,
            ),
            SizedBox(width: tight ? 8 : 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // 무엇을 세는지 적는다. 이 수는 무대에서 앵무새를 따라 말한
                // 것만 센다. 옆의 '학습하기'(영상 학습)는 세지 않아서, 영상을
                // 보고 와도 그대로라 헷갈렸다(5차).
                LayoutBuilder(builder: (context, room) {
                  final text = done ? '오늘 목표 완료' : '오늘 목표 · 따라 말하기';
                  final style = context.texts.labelMedium
                      .copyWith(color: done ? palette.good : palette.muted);
                  final label = Text(text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: style);
                  // 한두 글자만 넘치면 줄을 바꾸지 않고 조금 줄여 한 줄에 둔다.
                  // 가로 360 폰에서 '오늘 목표 · 따라 말하'와 '기'로 꺾여 한 글자만
                  // 아랫줄에 떨어졌다(손님 눈 목록 6 '보', 12-24 에뮬레이터).
                  // 더 많이 넘치면(글씨를 키운 사람) 전처럼 두 줄로 둔다.
                  final natural =
                      _widthOf(context, TextSpan(text: text, style: style));
                  final squeeze = natural > room.maxWidth &&
                      natural <= room.maxWidth * _labelSqueeze;
                  if (!squeeze) return label;
                  return FittedBox(
                    key: const ValueKey('today-label-squeezed'),
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child:
                        Text(text, maxLines: 1, softWrap: false, style: style),
                  );
                }),
                const SizedBox(height: 2),
                LayoutBuilder(builder: (context, room) {
                  final count = TextSpan(children: [
                    TextSpan(
                        text: '${completed ?? '–'}',
                        style: context.texts.headlineSmall.copyWith(
                            color: palette.ink, fontWeight: FontWeight.w800)),
                    TextSpan(
                        text: ' / $safeGoal$practiceCountUnit',
                        style: context.texts.bodyMedium
                            .copyWith(color: palette.muted)),
                  ]);
                  // 수는 잘리면 안 된다. 글까지 든 단추가 옆에 못 들어가면
                  // 단추를 아이콘만으로 줄인다. 그래도 모자라면(글자를 아주
                  // 크게 쓰는 기기) 수를 줄여 그린다.
                  final iconOnly = onEditGoal != null &&
                      _widthOf(context, count) +
                              8 +
                              _EditGoalChip.fullWidthOf(context) >
                          room.maxWidth;
                  return Row(children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(count, maxLines: 1, softWrap: false),
                      ),
                    ),
                    if (onEditGoal != null) ...[
                      const SizedBox(width: 8),
                      _EditGoalChip(onTap: onEditGoal!, iconOnly: iconOnly),
                    ],
                  ]);
                }),
              ],
            ),
          ),
          SizedBox(width: tight ? 6 : 8),
          FilledButton.icon(
            key: const ValueKey('today-start'),
            onPressed: onStart,
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.onAccent,
              iconColor: palette.onAccent,
              minimumSize: const Size(0, 52),
              padding: tight
                  ? const EdgeInsets.fromLTRB(8, 0, 12, 0)
                  : const EdgeInsets.fromLTRB(12, 0, 16, 0),
              shape: const StadiumBorder(),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(learningHubTitle,
                style: context.texts.titleMedium
                    .copyWith(color: palette.onAccent)),
          ),
        ]);
      }),
    );
  }

  static double _widthOf(BuildContext context, InlineSpan span) {
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// 글이 자리보다 이만큼까지만 넓으면 줄을 바꾸지 않고 줄여 그린다.
  static const double _labelSqueeze = 1.12;

  /// 이보다 좁으면 고리를 그리지 않는다(카드 안쪽 너비).
  static const double _ringMinWidth = 270;

  /// 이보다 넓으면 고리와 단추를 제 크기로 그린다(카드 안쪽 너비).
  static const double _roomyWidth = 320;
}

/// 오늘 목표를 얼마나 채웠는지 보여 주는 고리. 가운데는 '따라 말하기'를 뜻하는
/// 마이크, 다 채우면 체크다.
class _GoalRing extends StatelessWidget {
  const _GoalRing({
    required this.progress,
    required this.done,
    required this.tone,
    required this.track,
    this.size = 48,
  });

  final double progress;
  final bool done;
  final Color tone;
  final Color track;

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('today-goal-ring'),
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size - 6,
          height: size - 6,
          child: CircularProgressIndicator(
            value: progress,
            strokeWidth: 6,
            strokeCap: StrokeCap.round,
            color: tone,
            backgroundColor: track,
          ),
        ),
        Icon(done ? Icons.check_rounded : Icons.mic_rounded,
            size: size * 0.46, color: tone),
      ]),
    );
  }
}

/// '목표 바꾸기'. 파란 글자 링크 대신 누를 수 있어 보이는 알약 단추.
class _EditGoalChip extends StatelessWidget {
  const _EditGoalChip({required this.onTap, this.iconOnly = false});

  final VoidCallback onTap;

  /// 자리가 좁을 때 글을 빼고 아이콘만 둔다(화면 읽기 이름은 그대로).
  final bool iconOnly;

  static const String label = '목표 바꾸기';

  /// 글까지 넣었을 때의 너비. 글자 크기 설정을 따라 늘어난다.
  static double fullWidthOf(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _textStyle(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return 8 + 14 + 3 + width + 10 + 1;
  }

  static TextStyle _textStyle(BuildContext context) =>
      context.texts.labelSmall.copyWith(
          color: HomeTokens.of(context).primary, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return Semantics(
      button: true,
      label: label,
      // 안의 글도 같은 말이라 화면 읽기가 '목표 바꾸기 목표 바꾸기'로 두 번
      // 읽었다(손님 눈 목록 3 '머'). 아래를 가리고 누르기는 직접 준다.
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: palette.surfaceAlt,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('edit-daily-goal'),
          onTap: onTap,
          child: Padding(
            padding: iconOnly
                ? const EdgeInsets.all(7)
                : const EdgeInsets.fromLTRB(8, 5, 10, 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.tune_rounded, size: 14, color: palette.primary),
              if (!iconOnly) ...[
                const SizedBox(width: 3),
                Text(label, style: _textStyle(context)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
