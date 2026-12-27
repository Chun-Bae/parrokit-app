import 'package:flutter/material.dart';
import 'package:parrokit/core/shared/widgets/wrapping_header.dart';

import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_goal_text.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/day_practice_list.dart';

class StudyGardenPreview extends StatefulWidget {
  const StudyGardenPreview({
    super.key,
    required this.practiceCounts,
    required this.practiceGoals,
    required this.dailyGoal,
    this.wordReviewCounts = const {},
    this.accountId,
    this.now,
  });

  final Map<String, int> practiceCounts;
  final Map<String, int> practiceGoals;
  final int dailyGoal;

  /// 날짜(yyyy-MM-dd) → 그날 복습한 단어 수(사용자 요청).
  ///
  /// 칸 색과 '목표 완료'는 따라 말한 수만 본다. 단어 복습은 그 옆에
  /// 나란히 적기만 한다.
  final Map<String, int> wordReviewCounts;

  /// 고른 날의 문장을 찾을 계정. 비우면 횟수만 보인다.
  final String? accountId;

  /// '오늘'로 볼 때. 테스트에서 고정한다. 비우면 그릴 때마다 지금을 본다.
  final DateTime? now;

  @override
  State<StudyGardenPreview> createState() => _StudyGardenPreviewState();
}

class _StudyGardenPreviewState extends State<StudyGardenPreview>
    with NewDayOnResume {
  late DateTime month;
  DateTime? selected;

  /// 오늘 날짜. 그릴 때마다 다시 본다(5차 377).
  ///
  /// 전에는 initState에서 한 번만 정했다. 앱을 켜 둔 채 자정을 넘기면 어제가
  /// '오늘'로 남아, 새 날에 연습해도 그 칸이 '아직 오지 않은 날'로 흐리게
  /// 보이고 눌리지도 않았다.
  DateTime get today {
    final now = widget.now ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    month = DateTime(today.year, today.month);
  }

  // 연습 달력이 적는 열쇠 그대로 읽는다(정리 잡 반복 324).
  String dateKey(DateTime date) => PracticeCalendar.dateKey(date);

  int countFor(DateTime date) => widget.practiceCounts[dateKey(date)] ?? 0;

  int wordCountFor(DateTime date) =>
      widget.wordReviewCounts[dateKey(date)] ?? 0;

  int goalFor(DateTime date) =>
      widget.practiceGoals[dateKey(date)] ?? widget.dailyGoal;

  int intensity(DateTime date) {
    final count = countFor(date);
    if (count <= 0) return 0;
    final storedGoal = goalFor(date);
    final goal = storedGoal < 1 ? 1 : storedGoal;
    final ratio = count / goal;
    if (ratio >= 1) return 4;
    if (ratio >= 0.66) return 3;
    if (ratio >= 0.33) return 2;
    return 1;
  }

  /// 이번 달을 펼쳐 둔 채 달이 바뀌었으면 새 달로 넘긴다. 다른 달을 보던
  /// 중이면 그대로 둔다.
  @override
  void onNewDay(DateTime before) => setState(() {
        if (month == DateTime(before.year, before.month)) {
          month = DateTime(today.year, today.month);
          selected = null;
        }
      });

  /// 고른 날을 다시 누르면 닫는다.
  void pick(DateTime date) =>
      setState(() => selected = selected == date ? null : date);

  void moveMonth(int offset) {
    setState(() {
      month = DateTime(month.year, month.month + offset);
      selected = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomeTokens.of(context);
    final ink = palette.ink;
    final muted = palette.muted;
    final levels = palette.garden;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final offset = month.weekday % 7;
    final cells = ((offset + days + 6) ~/ 7) * 7;
    final monthDates =
        List.generate(days, (i) => DateTime(month.year, month.month, i + 1));
    final activeDays = monthDates.where((date) => countFor(date) > 0).length;
    final completedDays =
        monthDates.where((date) => countFor(date) >= goalFor(date)).length;
    // 머리의 수는 지금 펼친 달의 합이다. 날짜를 더해 보면 맞는다(5차 501).
    final monthTotal =
        monthDates.fold<int>(0, (sum, date) => sum + countFor(date));
    final monthWordTotal =
        monthDates.fold<int>(0, (sum, date) => sum + wordCountFor(date));
    final monthWordLabel = wordReviewMonthLabel(monthWordTotal);
    final isCurrentMonth =
        month.year == today.year && month.month == today.month;
    final selectedCount = selected == null ? null : countFor(selected!);
    final selectedWordLabel =
        selected == null ? null : wordReviewDayLabel(wordCountFor(selected!));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WrappingHeader(
            leading: [
              Text(
                '학습 캘린더',
                softWrap: false,
                style: context.texts.headlineSmall.copyWith(color: ink),
              ),
            ],
            trailing: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Text(
                  practiceCalendarMonthLabel(month.month, monthTotal),
                  style: context.texts.labelSmall.copyWith(color: ink),
                ),
              ),
              if (monthWordLabel != null) ...[
                const SizedBox(width: 6),
                Container(
                  key: const ValueKey('calendar-month-words'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(
                    monthWordLabel,
                    style: context.texts.labelSmall.copyWith(color: ink),
                  ),
                ),
              ],
            ],
          ),
          // "연습한 문장이 많을수록 날짜가 진해져요" 부제는 아래 범례
          // (안 한 날~목표 완료)와 같은 말이라 지웠다.
          const SizedBox(height: 16),
          Row(
            children: [
              IconButton(
                tooltip: '이전 달',
                onPressed: () => moveMonth(-1),
                icon: Icon(Icons.chevron_left_rounded, color: ink),
              ),
              Expanded(
                child: Text(
                  '${month.year}년 ${month.month}월',
                  textAlign: TextAlign.center,
                  style: context.texts.titleMedium.copyWith(color: ink),
                ),
              ),
              IconButton(
                tooltip: '다음 달',
                onPressed: isCurrentMonth ? null : () => moveMonth(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: ['일', '월', '화', '수', '목', '금', '토']
                .map(
                  (day) => Expanded(
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      style: context.texts.labelSmall.copyWith(color: muted),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // padding을 안 주면 GridView가 MediaQuery의 위쪽 안전 영역(노치
            // 높이)을 제 여백으로 넣는다. 요일 줄 아래에 빈 줄 하나만큼 틈이
            // 생겼던 이유다.
            padding: EdgeInsets.zero,
            itemCount: cells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final day = index - offset + 1;
              if (day < 1 || day > days) return const SizedBox.shrink();
              final date = DateTime(month.year, month.month, day);
              final future = date.isAfter(today);
              final count = countFor(date);
              final goal = goalFor(date);
              final level = intensity(date);
              final current = date == today;
              final chosen = date == selected;
              final complete = count >= goal;
              final wordLabel = wordReviewDayLabel(wordCountFor(date));
              final label = future
                  ? '${date.month}월 $day일, 아직 오지 않은 날'
                  : '${date.month}월 $day일, $count$practiceCountUnit 연습'
                      '${wordLabel == null ? '' : ', $wordLabel 복습'}'
                      '${complete ? ', 목표 완료' : ''}';

              return Semantics(
                label: label,
                button: !future,
                selected: chosen,
                onTap: future ? null : () => pick(date),
                excludeSemantics: true,
                child: Tooltip(
                  message: label,
                  child: Material(
                    color: levels[level].withValues(alpha: future ? 0.4 : 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      side: BorderSide(
                        color: chosen || current ? ink : Colors.transparent,
                        width: chosen ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: future ? null : () => pick(date),
                      child: Center(
                        child: complete
                            ? const Icon(Icons.check_rounded,
                                size: 16, color: Colors.white)
                            : Text(
                                '$day',
                                style: context.texts.bodySmall.copyWith(
                                  color: level >= 3
                                      ? Colors.white
                                      : ink.withValues(
                                          alpha: future ? 0.3 : 1,
                                        ),
                                  fontWeight: current
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 14,
            runSpacing: 8,
            children: [
              // 이 수는 따라 말한 날만 센다(칸 색·목표와 같다). 전에는 '학습 N일'
              // 이라 적었는데, 바로 아래 그래프의 '학습 N일'은 단어만 복습한
              // 날도 세어서 같은 말이 2일과 3일로 달랐다(손님 눈 목록 9 '수',
              // 12-24 에뮬레이터). 무엇을 센 것인지 적는다.
              Text(
                '따라 말한 날 $activeDays일 · 목표 완료 $completedDays일',
                style: context.texts.bodySmall.copyWith(color: ink),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 첫 칸은 '연습 안 한 날' 색이고 마지막 칸은 그날 목표를
                  // 다 채운 날이다. '적게~완료'로는 무엇의 눈금인지 알기
                  // 어려웠다(5차).
                  Text('안 한 날',
                      style: context.texts.labelSmall.copyWith(color: muted)),
                  const SizedBox(width: 5),
                  ...levels.map(
                    (color) => Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                    ),
                  ),
                  Text('목표 완료',
                      style: context.texts.labelSmall.copyWith(color: muted)),
                ],
              ),
            ],
          ),
          // 날짜를 고르기 전에는 '날짜를 누르면 … 볼 수 있어요'라고 적혀 있었다.
          // 날짜 칸이 단추 꼴이라 뺐다(군더더기 덜기, 12-27).
          if (selected != null) ...[
            const SizedBox(height: 12),
            Text(
              '${selected!.month}월 ${selected!.day}일 · '
              '${practiceOfGoalLabel(selectedCount!, goalFor(selected!))}'
              '${selectedWordLabel == null ? '' : ' · $selectedWordLabel'}'
              '${selectedCount >= goalFor(selected!) ? ' · 목표 완료' : ''}',
              key: const ValueKey('calendar-day-line'),
              style:
                  context.texts.labelSmall.copyWith(color: muted, height: 1.5),
            ),
          ],
          if ((widget.accountId, selected) case (final id?, final day?))
            DayPracticeList(accountId: id, day: day),
        ],
      ),
    );
  }
}
