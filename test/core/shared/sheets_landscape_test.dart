// 가로로 눕힌 폰과 큰 글씨에서 작은 창들(손님 눈 목록 20 '녀', 12-25).
//
// 목표 창은 정하는 단추가 화면 밖으로 반쯤 나갔고 밀 수도 없었다. 메뉴·확인
// 창도 같은 꼴(구르지 않는 Column)이라 낮은 화면에서 마지막 줄이 잘렸다.
//
// 실행: flutter test test/core/shared/sheets_landscape_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/shared/widgets/app_time_picker_sheet.dart';
import 'package:parrokit/core/shared/widgets/leave_confirm_sheet.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_options_sheet.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/widgets/video_picker_sheet.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/daily_goal_sheet.dart';
import 'package:parrokit/features/settings/more/presentation/widgets/backup_parts_sheet.dart';

// 마지막은 화면을 위아래로 나눠 두 앱을 쓰는 폰의 반쪽이다. 낮은데 좁기까지 하다
// (손님 눈 목록 22 '바2').
const _screens = [Size(914, 411), Size(640, 360), Size(411, 452)];

Future<void> _open(
  WidgetTester tester,
  Size screen,
  void Function(BuildContext) show, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = screen;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: Builder(
        builder: (context) =>
            TextButton(onPressed: () => show(context), child: const Text('열기')),
      ),
    ),
  ));
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void _goal(BuildContext context) => showAppSheet<int>(
      context: context,
      scrolls: true,
      builder: (_) => const DailyGoalSheet(initialGoal: 5, completedToday: 0),
    );

void _time(BuildContext context) => showAppTimePickerSheet(
      context: context,
      initial: const TimeOfDay(hour: 20, minute: 0),
      title: '알림 받을 시각',
    );

/// 제스처 막대 위까지 온전히 보인다.
void _seen(WidgetTester tester, Size screen, Finder finder) {
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(24), reason: '$finder');
  expect(rect.bottom, lessThanOrEqualTo(screen.height - 24), reason: '$finder');
}

void main() {
  for (final screen in _screens) {
    group('${screen.width.toInt()}x${screen.height.toInt()}', () {
      testWidgets('목표 창: 밀지 않아도 숫자와 정하는 단추가 보인다', (tester) async {
        await _open(tester, screen, _goal);
        for (final key in [
          'daily-goal-close',
          'daily-goal-minus',
          'daily-goal-plus',
          'daily-goal-preview',
          'daily-goal-preset-30',
          'daily-goal-save',
        ]) {
          _seen(tester, screen, find.byKey(ValueKey(key)));
        }
        await tester.tap(find.byKey(const ValueKey('daily-goal-save')));
        await tester.pumpAndSettle();
        expect(find.byType(DailyGoalSheet), findsNothing);
      });

      testWidgets('시각 창: 밀지 않아도 바퀴와 두 단추가 보인다', (tester) async {
        await _open(tester, screen, _time);
        _seen(tester, screen, find.text('알림 받을 시각'));
        _seen(tester, screen, find.byKey(const ValueKey('time-sheet-cancel')));
        _seen(tester, screen, find.byKey(const ValueKey('time-sheet-done')));
        await tester.tap(find.byKey(const ValueKey('time-sheet-done')));
        await tester.pumpAndSettle();
        expect(find.text('알림 받을 시각'), findsNothing);
      });

      // 큰 글씨에서는 한 화면에 못 들어와도 밀어서 끝까지 갈 수 있다.
      for (final (name, show, last) in [
        ('목표', _goal, find.byKey(const ValueKey('daily-goal-save'))),
        ('시각', _time, find.byKey(const ValueKey('time-sheet-done'))),
        (
          '백업 고르기',
          (BuildContext c) => showBackupPartsSheet(c, restoring: true),
          find.byKey(const ValueKey('backup-parts-confirm'))
        ),
        (
          '나가기 확인',
          (BuildContext c) => showLeaveConfirmSheet(c,
              title: '만들던 것을 두고 나갈까요?',
              body: '지금 나가면 고른 영상과 적은 자막이 모두 사라져요.',
              stayLabel: '계속하기'),
          find.text('나가기')
        ),
        (
          '커뮤니티 더보기',
          (BuildContext c) => showCommunityOptionsSheet(
                context: c,
                actions: [
                  for (final label in ['고치기', '지우기', '신고하기', '가리기', '공유'])
                    CommunityOptionAction(label: label, onTap: () async {}),
                ],
              ),
          find.text('닫기')
        ),
        (
          '영상 고르기',
          (BuildContext c) => showVideoPickerSheet(
              context: c, onPickFile: () {}, onPickPhotos: () {}),
          find.text('사진에서 고르기')
        ),
      ]) {
        testWidgets('$name 창: 큰 글씨에서도 마지막 단추까지 간다', (tester) async {
          await _open(tester, screen, show, textScale: 1.3);
          await tester.ensureVisible(last);
          await tester.pumpAndSettle();
          _seen(tester, screen, last);
          expect(last.hitTestable(), findsOneWidget);
        });
      }
    });
  }

  // 작은 폰의 반쪽 화면은 아주 낮다. 좁아서 나란히 놓을 수도 없으니 밀어서 간다.
  testWidgets('작은 폰의 반쪽 화면에서도 목표·시각 창의 마지막 단추까지 간다', (tester) async {
    const screen = Size(360, 300);
    for (final (show, last) in [
      (_goal, 'daily-goal-save'),
      (_time, 'time-sheet-done'),
    ]) {
      await _open(tester, screen, show);
      final finder = find.byKey(ValueKey(last));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      _seen(tester, screen, finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('내용이 다 들어오면 전처럼 아래로 끌어 닫는다', (tester) async {
    await _open(tester, const Size(411, 914), _goal);
    await tester.drag(
        find.byKey(const ValueKey('daily-goal-preview')), const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(find.byType(DailyGoalSheet), findsNothing);
  });

  // 새 창을 만들며 빠뜨리지 않게: 창을 띄우는 파일은 스스로 구르는 내용을
  // 그리거나 `scrolls: true`로 띄운다. 창의 내용을 다른 파일에 둔 곳은 그 파일을
  // 적는다.
  test('창을 띄우는 파일에는 구를 길이 있다', () {
    const scrolls = [
      'scrolls: true',
      'SingleChildScrollView',
      'ListView',
      'CustomScrollView',
      'DraggableScrollableSheet',
      'SheetFormLayout',
      'SheetScrollBody',
    ];
    final missing = [
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')))
        if (file.readAsStringSync() case final source
            when RegExp(r'\bshowAppSheet(<[^(]*>)?\(').hasMatch(source) &&
                !scrolls.any(source.contains))
          file.path,
    ];
    expect(missing, unorderedEquals(_contentElsewhere));
  });
}

/// 창의 내용이 다른 파일에 있고, 그 파일이 스스로 구르는 곳.
const _contentElsewhere = [
  // 복습 창([WordReviewSheet])은 word_collection_preview.dart에 있다.
  'lib/features/collection/shell/presentation/widgets/word_review_entry.dart',
];
