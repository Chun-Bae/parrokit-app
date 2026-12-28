import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:parrokit/core/content/practice_goal_text.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';

/// 하루 목표를 고르는 바텀시트(사용자 요청 2026-12-02: "오늘 목표 정하기도 너무
/// 구린데 꾸며봐").
///
/// 전에는 숫자 입력칸 하나짜리 대화상자(`DailyGoalDialog`)였다. 키보드가 떠야
/// 했고, 몇이 적당한지 아무 실마리가 없었다. 이제:
/// - 가운데 큰 숫자와 −/+ (누르고 있으면 빠르게)
/// - 자주 쓰는 목표 다섯(가볍게·보통·꾸준히·집중·도전)을 한 번에
/// - 목표만큼 칸이 그려지는 미리보기 - 오늘 채운 만큼 칠해져 있다
class DailyGoalSheet extends StatefulWidget {
  const DailyGoalSheet({
    super.key,
    required this.initialGoal,
    this.completedToday = 0,
  });

  final int initialGoal;

  /// 오늘 이미 따라 말한 수. 미리보기 칸을 그만큼 칠한다.
  final int completedToday;

  static const int minGoal = 1;
  static const int maxGoal = 100;

  @override
  State<DailyGoalSheet> createState() => _DailyGoalSheetState();
}

/// 자주 쓰는 목표.
const List<({int goal, String label})> dailyGoalPresets = [
  (goal: 3, label: '가볍게'),
  (goal: 5, label: '보통'),
  (goal: 10, label: '꾸준히'),
  (goal: 20, label: '집중'),
  (goal: 30, label: '도전'),
];

/// 목표 아래 한 줄. 오늘 한 것이 있을 때만 적는다. 오늘 이미 넘었으면 그렇다고
/// 말한다.
///
/// 전에는 오늘 한 것이 없어도 '따라 말하기 5번이면 오늘 목표 완료'라고 적었다.
/// 바로 위의 큰 숫자('5 번 따라 말하기')와 같은 말이다(12-28).
String? dailyGoalHint({required int goal, required int completed}) {
  if (completed <= 0) return null;
  if (completed >= goal) return '오늘은 벌써 채웠어요. 내일부터 이 목표로 세요.';
  final left = goal - completed;
  return '오늘 $completed$practiceCountUnit 했어요 · $left$practiceCountUnit 더 하면 완료';
}

class _DailyGoalSheetState extends State<DailyGoalSheet> {
  late int goal = widget.initialGoal
      .clamp(DailyGoalSheet.minGoal, DailyGoalSheet.maxGoal)
      .toInt();
  Timer? _repeat;

  void _set(int value) {
    final next =
        value.clamp(DailyGoalSheet.minGoal, DailyGoalSheet.maxGoal).toInt();
    if (next == goal) return;
    HapticFeedback.selectionClick();
    setState(() => goal = next);
  }

  void _startRepeat(int step) {
    _repeat?.cancel();
    _repeat = Timer.periodic(
        const Duration(milliseconds: 90), (_) => _set(goal + step));
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final done = widget.completedToday >= goal;
    final short = isShortScreen(context);
    final gap = short ? 12.0 : 18.0;
    final amount = <Widget>[
      // 큰 숫자와 −/+.
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _StepButton(
            key: const ValueKey('daily-goal-minus'),
            label: '한 번 줄이기',
            icon: Icons.remove_rounded,
            enabled: goal > DailyGoalSheet.minGoal,
            onTap: () => _set(goal - 1),
            onHoldStart: () => _startRepeat(-1),
            onHoldEnd: _stopRepeat,
          ),
          SizedBox(
            width: 150,
            child: Column(children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                transitionBuilder: (child, animation) => ScaleTransition(
                    scale: Tween(begin: 0.85, end: 1.0).animate(animation),
                    child: FadeTransition(opacity: animation, child: child)),
                child: Text('$goal',
                    key: ValueKey('daily-goal-value-$goal'),
                    style: context.texts.headlineLarge.copyWith(
                        fontSize: 56,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        color: palette.ink,
                        letterSpacing: -1.5)),
              ),
              const SizedBox(height: 4),
              Text('$practiceCountUnit 따라 말하기',
                  style:
                      context.texts.labelMedium.copyWith(color: palette.muted)),
            ]),
          ),
          _StepButton(
            key: const ValueKey('daily-goal-plus'),
            label: '한 번 늘리기',
            icon: Icons.add_rounded,
            enabled: goal < DailyGoalSheet.maxGoal,
            onTap: () => _set(goal + 1),
            onHoldStart: () => _startRepeat(1),
            onHoldEnd: _stopRepeat,
          ),
        ],
      ),
      SizedBox(height: gap),
      _GoalPreview(goal: goal, completed: widget.completedToday),
      if (dailyGoalHint(goal: goal, completed: widget.completedToday)
          case final hint?) ...[
        const SizedBox(height: 8),
        Text(
          hint,
          key: const ValueKey('daily-goal-hint'),
          textAlign: TextAlign.center,
          style: context.texts.labelSmall
              .copyWith(color: done ? palette.good : palette.muted),
        ),
      ],
    ];
    final choose = <Widget>[
      // 자주 쓰는 목표.
      Row(children: [
        for (final preset in dailyGoalPresets) ...[
          if (preset != dailyGoalPresets.first) const SizedBox(width: 6),
          Expanded(
            child: _PresetChip(
              key: ValueKey('daily-goal-preset-${preset.goal}'),
              goal: preset.goal,
              label: preset.label,
              selected: preset.goal == goal,
              onTap: () => _set(preset.goal),
            ),
          ),
        ],
      ]),
      SizedBox(height: gap + 2),
      FilledButton(
        key: const ValueKey('daily-goal-save'),
        onPressed: () => Navigator.pop(context, goal),
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg)),
        ),
        child: Text(
            goal == widget.initialGoal
                ? '이대로 둘게요'
                : '하루 $goal$practiceCountUnit으로 정하기',
            style: context.texts.titleMedium.copyWith(color: palette.onAccent)),
      ),
    ];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 제목 아래의 '하루에 몇 번 따라 말할까요?'는 뺐다(12-28).
                    // 제목과 아래 큰 숫자('5 번 따라 말하기')가 같은 말을 한다.
                    Text(dailyGoalDialogTitle,
                        style: context.texts.titleLarge
                            .copyWith(color: palette.ink)),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('daily-goal-close'),
                tooltip: '닫기',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.close_rounded, color: palette.muted),
              ),
            ]),
            SizedBox(height: short ? 6 : 18),
            // 가로로 눕힌 폰은 낮아서 위아래로 쌓으면 정하는 단추가 화면 밖으로
            // 나갔다(손님 눈 목록 20 '녀', 12-25). 양옆으로 나눈다.
            if (isSideBySide(context, scrolls: true))
              Row(children: [
                Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: amount),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: choose),
                ),
              ])
            else ...[
              ...amount,
              SizedBox(height: gap),
              ...choose,
            ],
          ],
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  /// 화면 읽기가 읽을 이름. 그림(−/+)뿐이라 이름이 없으면 무슨 단추인지 모른다
  /// (손님 눈 목록 6 '도', 12-24 에뮬레이터).
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      excludeSemantics: true,
      child: GestureDetector(
        onLongPressStart: enabled ? (_) => onHoldStart() : null,
        onLongPressEnd: (_) => onHoldEnd(),
        onLongPressCancel: onHoldEnd,
        child: Material(
          color: enabled
              ? palette.surfaceAlt
              : palette.surfaceAlt.withValues(alpha: 0.5),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Icon(icon,
                  size: 26,
                  color: enabled
                      ? palette.primary
                      : palette.muted.withValues(alpha: 0.5)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 목표만큼 칸을 그리고 오늘 채운 만큼 칠한다. 많으면 10칸을 한 줄로
/// 묶어(한 칸 = 여러 번) 넘치지 않게 한다.
class _GoalPreview extends StatelessWidget {
  const _GoalPreview({required this.goal, required this.completed});

  final int goal;
  final int completed;

  /// 칸을 이보다 많이 그리지 않는다.
  static const int maxCells = 10;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final cells = goal < maxCells ? goal : maxCells;
    final filledCells =
        goal == 0 ? 0 : ((completed / goal) * cells).floor().clamp(0, cells);
    final done = completed >= goal;
    return Row(
      key: const ValueKey('daily-goal-preview'),
      children: [
        for (var i = 0; i < cells; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 10,
              decoration: BoxDecoration(
                color: i < filledCells
                    ? (done ? palette.good : palette.primary)
                    : palette.surfaceAlt,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    super.key,
    required this.goal,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final int goal;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '$label, 하루 $goal$practiceCountUnit',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? palette.primary : palette.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Text('$goal',
                  style: context.texts.titleMedium.copyWith(
                      fontWeight: FontWeight.w800,
                      color: selected ? palette.onAccent : palette.ink)),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall.copyWith(
                      color: selected
                          ? palette.onAccent.withValues(alpha: 0.9)
                          : palette.muted)),
            ]),
          ),
        ),
      ),
    );
  }
}
