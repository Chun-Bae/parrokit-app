// 앱을 끄지 않고 다음 날 다시 열면 화면이 어제 그대로던 것(안드로이드 점검 199번).
//
// 홈의 '오늘 목표'가 어제 채운 수로, 캘린더의 '오늘'이 어제로, '오늘 복습'이
// 어제 센 수로 남았다. 돌아왔을 때 날짜가 바뀌었으면 다시 센다.
//
// 실행: flutter test test/core/shared/utils/new_day_on_resume_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_garden_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/word_history_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Probe extends StatefulWidget {
  const _Probe(this.days, {this.onZone, this.offset});
  final List<DateTime> days;
  final Duration? offset;
  final VoidCallback? onZone;
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with NewDayOnResume {
  @override
  Duration? get dayOffset => widget.offset;
  @override
  void onNewDay(DateTime before) => widget.days.add(before);
  @override
  void onZoneMoved() => widget.onZone?.call();
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 12, 23, 22);
    newDayClock = () => now;
  });
  tearDown(() => newDayClock = DateTime.now);

  /// 앱을 내렸다 다시 올린다.
  Future<void> leaveAndReturn(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
  }

  testWidgets('같은 날 돌아오면 가만히 있고, 날이 바뀌면 한 번만 알린다', (tester) async {
    final days = <DateTime>[];
    await tester.pumpWidget(_Probe(days));

    now = DateTime(2026, 12, 23, 23, 59);
    await leaveAndReturn(tester);
    expect(days, isEmpty);

    now = DateTime(2026, 12, 24, 0, 1);
    await leaveAndReturn(tester);
    await leaveAndReturn(tester);
    expect(days, [DateTime(2026, 12, 23)]);
  });

  // 서울에서 정한 아침 9시 알림이 방콕에서 7시에 울렸다(안드로이드 점검 204번).
  testWidgets('날짜는 같고 시간대만 바뀌면 그것만 한 번 알린다', (tester) async {
    var zone = const Duration(hours: 9);
    final realZone = newDayZone;
    newDayZone = () => zone;
    addTearDown(() => newDayZone = realZone);
    final days = <DateTime>[];
    var moved = 0;
    await tester.pumpWidget(_Probe(days, onZone: () => moved++));

    zone = const Duration(hours: 7);
    now = DateTime(2026, 12, 23, 20);
    await leaveAndReturn(tester);
    await leaveAndReturn(tester);
    expect(moved, 1);
    expect(days, isEmpty);

    // 날짜까지 바뀌면 새 날로만 알린다(두 번 깔지 않는다).
    zone = const Duration(hours: 9);
    now = DateTime(2026, 12, 24, 1);
    await leaveAndReturn(tester);
    expect(moved, 1);
    expect(days, [DateTime(2026, 12, 23)]);
  });

  /// 앱을 켜 둔 채 [time]이 흐른다.
  Future<void> stayFor(WidgetTester tester, Duration time) async {
    now = now.add(time);
    await tester.pump(time);
  }

  // 밤에 따라 말하는 사람은 앱을 내리지 않는다. 자정이 지나도 '5/5 오늘 목표
  // 완료'가 그대로였다(손님 눈 목록 31 '르2', 12-26).
  testWidgets('켜 둔 채 자정이 지나면 날마다 한 번씩 알린다', (tester) async {
    now = DateTime(2026, 12, 23, 23, 58);
    final days = <DateTime>[];
    await tester.pumpWidget(_Probe(days));

    await stayFor(tester, const Duration(minutes: 1));
    expect(days, isEmpty);
    await stayFor(tester, const Duration(minutes: 2));
    expect(days, [DateTime(2026, 12, 23)]);
    await stayFor(tester, const Duration(hours: 23));
    expect(days, hasLength(1));
    await leaveAndReturn(tester);
    expect(days, hasLength(1));
    await stayFor(tester, const Duration(hours: 1));
    expect(days, [DateTime(2026, 12, 23), DateTime(2026, 12, 24)]);
  });

  testWidgets('한국 자정에 돌아오는 것은 어느 나라에서든 그때 알린다', (tester) async {
    // 한국 시각 12월 24일 0시까지 30분 남았다. 기기의 날짜와는 상관없다.
    now = DateTime.utc(2026, 12, 23, 14, 30).toLocal();
    final days = <DateTime>[];
    await tester.pumpWidget(_Probe(days, offset: const Duration(hours: 9)));
    await stayFor(tester, const Duration(minutes: 29));
    expect(days, isEmpty);
    await stayFor(tester, const Duration(minutes: 2));
    expect(days, [DateTime(2026, 12, 23)]);
  });

  testWidgets('화면이 사라진 뒤 돌아와도 부르지 않는다', (tester) async {
    final days = <DateTime>[];
    await tester.pumpWidget(_Probe(days));
    await tester.pumpWidget(const SizedBox.shrink());
    now = DateTime(2026, 12, 24, 9);
    await leaveAndReturn(tester);
    expect(days, isEmpty);
  });

  group('학습 캘린더', () {
    Widget garden() => MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StudyGardenPreview(
                practiceCounts: const {},
                practiceGoals: const {},
                dailyGoal: 5,
                now: now,
              ),
            ),
          ),
        );

    testWidgets('이번 달을 펼친 채 달이 바뀌면 새 달로 넘어간다', (tester) async {
      now = DateTime(2026, 12, 31, 22);
      await tester.pumpWidget(garden());
      expect(find.text('2026년 12월'), findsOneWidget);

      now = DateTime(2027, 1, 1, 8);
      await tester.pumpWidget(garden());
      await leaveAndReturn(tester);
      expect(find.text('2027년 1월'), findsOneWidget);
    });

    testWidgets('지난달을 보던 중이면 그대로 둔다', (tester) async {
      now = DateTime(2026, 12, 31, 22);
      await tester.pumpWidget(garden());
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.text('2026년 11월'), findsOneWidget);

      now = DateTime(2027, 1, 1, 8);
      await tester.pumpWidget(garden());
      await leaveAndReturn(tester);
      expect(find.text('2026년 11월'), findsOneWidget);
    });
  });

  testWidgets('내 단어 기록은 다음 날 돌아오면 다시 센다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Map<String, Object> saved = {};
    await tester.runAsync(() async {
      await MyWordStore.add('guest', language: '영어', word: 'apple');
      await MyWordStore.add('guest', language: '영어', word: 'banana');
      final prefs = await SharedPreferences.getInstance();
      saved = {for (final key in prefs.getKeys()) key: prefs.get(key)!};
      SharedPreferences.setMockInitialValues({});
    });
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: WordHistoryDashboard(accountId: 'guest', language: '영어'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('아직 모은 단어가 없어요'), findsOneWidget);

    SharedPreferences.setMockInitialValues(saved);
    now = DateTime(2026, 12, 24, 8);
    await leaveAndReturn(tester);
    await tester.pumpAndSettle();
    expect(find.text('오늘 복습 2개'), findsOneWidget);
  });

  // 화면을 이름으로 적어 두면 새 화면을 놓친다. '오늘' 치를 세는 파일을 lib에서
  // 훑어, 다음 날 돌아왔을 때 다시 세는지 본다.
  test('오늘 치를 세는 화면은 모두 다음 날 다시 센다', () {
    const skipped = {
      // 세는 함수만 있다. 화면은 부르는 쪽이 그린다.
      'lib/features/collection/shell/presentation/widgets/word_review_entry.dart',
      // 고르고 닫는 창이라 하루를 넘기지 않는다.
      'lib/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart',
    };
    final countsToday =
        RegExp(r'dueSentences\(|dueFrom\(|[dD]ateKey\(DateTime\.now\(\)\)');
    final counting = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.startsWith('lib/features/') &&
            file.path.endsWith('.dart') &&
            !skipped.contains(file.path) &&
            countsToday.hasMatch(file.readAsStringSync()))
          file,
    ];
    expect(counting, hasLength(greaterThanOrEqualTo(5)));
    for (final file in counting) {
      expect(file.readAsStringSync(), contains('with NewDayOnResume'),
          reason: file.path);
    }
  });
}
