import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:parrokit/core/shared/theme/app_radius.dart';
import 'package:parrokit/core/shared/theme/app_spacing.dart';
import 'package:parrokit/core/shared/theme/components/typography/app_texts_theme.dart';
import 'package:parrokit/core/shared/utils/short_screen.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

/// 시각 고르기 시트. 돌리는 휠(아이폰 알람과 같은 모양)로 고른다.
///
/// Material의 showTimePicker는 시계판·숫자 입력 전환이 있는 큰 대화상자라
/// 앱의 다른 시트와 따로 놀았다(5차, 사용자 의견). 고른 시각을 돌려주고,
/// 닫기만 하면 null.
///
/// 분은 [timeSheetMinuteStep]분씩 돈다. 1분씩이라 8시에서 8시 30분으로 가려면
/// 서른 칸을 돌려야 했는데, 알림은 어차피 앞뒤로 15분까지 흔들려 온다(12-29).
Future<TimeOfDay?> showAppTimePickerSheet({
  required BuildContext context,
  required TimeOfDay initial,
  required String title,
}) {
  return showAppSheet<TimeOfDay>(
    context: context,
    scrolls: true,
    fullHeight: false,
    builder: (context) => _AppTimePickerSheet(
      initial: initial,
      title: title,
    ),
  );
}

/// 시각 바퀴의 분이 한 칸에 도는 폭.
const int timeSheetMinuteStep = 5;

class _AppTimePickerSheet extends StatefulWidget {
  const _AppTimePickerSheet({
    required this.initial,
    required this.title,
  });

  final TimeOfDay initial;
  final String title;

  @override
  State<_AppTimePickerSheet> createState() => _AppTimePickerSheetState();
}

class _AppTimePickerSheetState extends State<_AppTimePickerSheet> {
  /// 전에 1분 단위로 정해 둔 시각(밤 10:48)은 바로 앞 칸(10:45)에서 시작한다.
  /// 바퀴는 칸에 맞지 않는 분으로는 열리지 않는다.
  late TimeOfDay _value = widget.initial.replacing(
      minute:
          widget.initial.minute - widget.initial.minute % timeSheetMinuteStep);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // 휠은 '오늘 그 시각'을 보여 주면 된다(날짜는 쓰지 않는다).
    final today = DateTime.now();
    final initialDateTime = DateTime(
        today.year, today.month, today.day, _value.hour, _value.minute);
    // 고른 시각은 바퀴 가운데에 크게 있다. 제목 옆에 또 적지 않는다(12-29).
    final head = Align(
      alignment: Alignment.centerLeft,
      child: Text(widget.title,
          style:
              context.texts.titleLarge.copyWith(fontWeight: FontWeight.w800)),
    );
    final wheel = SizedBox(
      height: 196,
      child: CupertinoTheme(
        // 휠 글자는 앱 테마(다크 포함)를 따라야 한다.
        data: CupertinoThemeData(
          brightness: Theme.of(context).brightness,
          textTheme: CupertinoTextThemeData(
            dateTimePickerTextStyle: context.texts.titleLarge
                .copyWith(color: cs.onSurface, fontSize: 21),
          ),
        ),
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.time,
          // 폰을 24시간제로 쓰면 바퀴도 0~23시로 돈다(오전·오후 칸 없이).
          use24hFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          minuteInterval: timeSheetMinuteStep,
          initialDateTime: initialDateTime,
          onDateTimeChanged: (at) =>
              _value = TimeOfDay(hour: at.hour, minute: at.minute),
        ),
      ),
    );
    final buttons = Row(
      children: [
        Expanded(
          child: OutlinedButton(
            key: const ValueKey('time-sheet-cancel'),
            onPressed: () => Navigator.of(context).pop(),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            child: const Text('취소'),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 2,
          child: FilledButton(
            key: const ValueKey('time-sheet-done'),
            onPressed: () => Navigator.of(context).pop(_value),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            child: const Text('이 시각으로'),
          ),
        ),
      ],
    );
    // 가로로 눕힌 폰은 낮아서 위아래로 쌓으면 단추가 화면 밖으로 나간다
    // (손님 눈 목록 20 '녀', 12-25). 바퀴 옆에 단추를 둔다.
    if (isSideBySide(context, scrolls: true)) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.md),
          child: Row(children: [
            Expanded(child: wheel),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                head,
                const SizedBox(height: AppSpacing.lg),
                buttons,
              ]),
            ),
          ]),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, 0),
            child: head,
          ),
          wheel,
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md),
            child: buttons,
          ),
        ],
      ),
    );
  }
}
