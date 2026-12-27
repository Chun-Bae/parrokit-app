// 날짜별 학습 그래프(사용자 요청).
//
// 캘린더 칸 색은 네 단계뿐이라 15번 한 날과 50번 한 날이 같아 보인다.
// 그래프는 날짜별 높이로 얼마나 했는지 보여 준다. 쉰 날도 0으로 넣어야
// 그래프에서 사라지지 않는다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/study_trend_chart.dart';

void main() {
  final now = DateTime(2026, 11, 21, 15, 30);

  group('날짜 만들기', () {
    test('오늘까지 거꾸로 세어 과거부터 늘어놓는다', () {
      final days = studyTrendDays(now: now, days: 7);

      expect(days.length, 7);
      expect(days.first.date, DateTime(2026, 11, 15));
      expect(days.last.date, DateTime(2026, 11, 21));
    });

    test('기록이 없는 날도 0으로 넣는다', () {
      final days = studyTrendDays(
        now: now,
        days: 3,
        practiceCounts: const {'2026-11-21': 4},
      );

      expect(days.map((d) => d.practiced).toList(), [0, 0, 4]);
      expect(days[0].isEmpty, isTrue);
      expect(days[2].isEmpty, isFalse);
    });

    test('따라 말하기와 단어 복습을 함께 센다', () {
      final days = studyTrendDays(
        now: now,
        days: 2,
        practiceCounts: const {'2026-11-21': 3},
        wordReviewCounts: const {'2026-11-21': 8, '2026-11-20': 2},
      );

      expect(days[0].total, 2);
      expect(days[1].practiced, 3);
      expect(days[1].words, 8);
      expect(days[1].total, 11);
    });

    test('시각이 몇 시든 날짜만 본다', () {
      final late = studyTrendDays(now: DateTime(2026, 11, 21, 23, 59), days: 1);
      final early = studyTrendDays(now: DateTime(2026, 11, 21, 0, 1), days: 1);

      expect(late.single.date, early.single.date);
    });
  });

  group('간추리는 말', () {
    test('한 날도 없으면 학습 0일', () {
      final days = studyTrendDays(now: now, days: 5);
      expect(studyTrendSummary(days), '학습 0일 · 따라 말하기 0번');
    });

    test('단어를 복습한 날만 단어를 적는다', () {
      final days = studyTrendDays(
        now: now,
        days: 3,
        practiceCounts: const {'2026-11-20': 2},
        wordReviewCounts: const {'2026-11-21': 5},
      );
      expect(studyTrendSummary(days), '학습 2일 · 따라 말하기 2번 · 단어 5개');
    });

    test('쉰 날은 쉰 날이라고 읽어 준다', () {
      final day = StudyTrendDay(date: _nov20, practiced: 0, words: 0);
      expect(studyTrendDayLabel(day, now: now), '11월 20일, 쉰 날');
    });

    test('한 날은 두 수를 함께 읽어 준다', () {
      final day = StudyTrendDay(date: _nov20, practiced: 3, words: 7);
      expect(studyTrendDayLabel(day, now: now), '11월 20일, 따라 말하기 3번, 단어 7개');
    });

    test('단어를 안 한 날은 단어를 안 적는다', () {
      final day = StudyTrendDay(date: _nov20, practiced: 3, words: 0);
      expect(studyTrendDayLabel(day, now: now), '11월 20일, 따라 말하기 3번');
    });
  });

  group('화면', () {
    Future<void> pump(
      WidgetTester tester, {
      Map<String, int> counts = const {},
      Map<String, int> words = const {},
    }) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StudyTrendChart(
                practiceCounts: counts,
                wordReviewCounts: words,
                now: now,
              ),
            ),
          ),
        ));

    testWidgets('기록이 없으면 그렇게 말한다', (tester) async {
      await pump(tester);
      expect(find.text(studyTrendEmptyHint), findsOneWidget);
    });

    testWidgets('기록이 있으면 간추린 줄을 적는다', (tester) async {
      await pump(tester,
          counts: const {'2026-11-21': 4}, words: const {'2026-11-20': 6});

      final text = tester
          .widget<Text>(find.byKey(const ValueKey('trend-summary')))
          .data!;
      expect(text, contains('학습 2일'));
      expect(text, contains('따라 말하기 4번'));
      expect(text, contains('단어 6개'));
    });

    // 30일 보기에서는 한 칸이 좁아 두 자리 날짜가 '2'와 '9' 두 줄로 쪼개졌다
    // (손님 눈 목록 9 '수', 12-24 에뮬레이터).
    // 화면 크기와 글씨를 모두 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서
    // 제목이 '학습 / 그래 / 프'로 꺾였다(손님 눈 목록 10 '푸', 12-24).
    testWidgets('좁고 글씨가 커도 제목은 한 줄이고 기간 칩은 누를 수 있다', (tester) async {
      Future<Rect> titleAt(double width) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        await pump(tester, counts: const {'2026-11-21': 4});
        await tester.pump();
        return tester.getRect(find.text(studyTrendTitle));
      }

      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final wide = await titleAt(900);
      final narrow = await titleAt(320);
      expect(tester.takeException(), isNull);
      expect(narrow.height, wide.height, reason: '제목이 여러 줄로 꺾였다');

      for (final days in studyTrendRanges) {
        final chip = tester.getRect(find.byKey(ValueKey('trend-range-$days')));
        expect(chip.top, greaterThanOrEqualTo(narrow.bottom), reason: '$days일');
        expect(chip.left, greaterThanOrEqualTo(0), reason: '$days일');
        expect(chip.right, lessThanOrEqualTo(320), reason: '$days일');
      }
      // 내려간 칩도 눌린다.
      await tester.tap(find.byKey(const ValueKey('trend-range-30')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('30일 보기에서도 날짜 눈금은 한 줄이다', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, counts: const {'2026-11-21': 4});
      await tester.tap(find.byKey(const ValueKey('trend-range-30')));
      await tester.pumpAndSettle();

      // 오늘(21일) 눈금. 두 자리다.
      final label = find.text('21');
      expect(label, findsOneWidget);
      final style = tester.widget<Text>(label).style!;
      final oneLine = (TextPainter(
              text: TextSpan(text: '21', style: style),
              textDirection: TextDirection.ltr)
            ..layout())
          .size;
      final size = tester.getSize(label);
      expect(size.height, closeTo(oneLine.height, 0.5));
      expect(size.width, greaterThanOrEqualTo(oneLine.width - 0.5),
          reason: '칸 너비에 눌려 글이 쪼개지면 안 된다');
      expect(tester.takeException(), isNull);
    });

    testWidgets('막대를 누르면 그날 수를 적고, 다시 누르면 돌아간다', (tester) async {
      await pump(tester, counts: const {'2026-11-21': 4});

      await tester.tap(find.byTooltip('11월 21일, 따라 말하기 4번'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('trend-summary'))).data,
        '11월 21일, 따라 말하기 4번',
      );
      // 반복 737: 누른 막대만 골랐다고 알린다(`day.date == selected`).
      final bars = tester
          .widgetList<Semantics>(find.byWidgetPredicate((w) =>
              w is Semantics && (w.properties.label ?? '').contains('월 ')))
          .toList();
      expect(
          bars
              .where((b) => b.properties.selected == true)
              .map((b) => b.properties.label),
          ['11월 21일, 따라 말하기 4번']);

      await tester.tap(find.byTooltip('11월 21일, 따라 말하기 4번'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('trend-summary'))).data,
        contains('학습 1일'),
      );
    });

    testWidgets('기간을 바꾸면 그만큼 본다', (tester) async {
      // 기본 14일 밖이라 처음에는 안 보이는 날.
      await pump(tester, counts: const {'2026-11-01': 9});

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('trend-summary'))).data,
        studyTrendEmptyHint,
      );

      await tester.tap(find.byKey(const ValueKey('trend-range-30')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const ValueKey('trend-summary'))).data,
        contains('따라 말하기 9번'),
      );
    });

    // 날짜 글자는 오늘과, 오늘에서 눈금 간격(14일이면 이틀)마다 적는다. 오늘만
    // 보는 테스트라 `i == last || (last - i) % step == 0`을 `&&`로 바꿔도
    // 통과했다(정리 잡 반복 680) - 그러면 오늘 날짜 하나만 남는다.
    testWidgets('날짜 글자는 오늘과 눈금 간격마다 적는다', (tester) async {
      await pump(tester);
      for (final day in ['21', '19', '17', '9']) {
        expect(find.text(day), findsOneWidget, reason: day);
      }
      for (final day in ['20', '18', '8']) {
        expect(find.text(day), findsNothing, reason: day);
      }
    });
  });

  // 날짜 눈금 간격(정리 잡 반복 607). 직접 보는 테스트가 없어서 `<=`를
  // `<`로 바꿔도 다 통과했다 - 그러면 7일 그래프가 이틀마다, 14일 그래프가
  // 닷새마다 날짜를 건너뛴다.
  test('7일까지는 매일, 14일까지는 이틀마다, 그 위는 닷새마다 적는다', () {
    expect(studyTrendLabelStep(7), 1);
    expect(studyTrendLabelStep(8), 2);
    expect(studyTrendLabelStep(14), 2);
    expect(studyTrendLabelStep(15), 5);
    expect(studyTrendLabelStep(30), 5);
  });

  // 따라 말하기(파랑)와 단어 복습(청록)은 색은 달라도 밝기가 거의 같았다. 폰을
  // 흑백으로 쓰면 막대의 두 부분도 범례의 두 점도 같은 회색이었다(손님 눈 목록
  // 10 '후', 12-24).
  group('색 없이도 갈린다', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final (name, tokens, brightness) in [
      ('밝은 쪽', HomeTokens.light, Brightness.light),
      ('어두운 쪽', HomeTokens.dark, Brightness.dark),
    ]) {
      test('$name: 두 색의 밝기가 눈에 띄게 다르다', () {
        final words = studyTrendWordColor(brightness);
        expect(ratio(tokens.primary, words), greaterThanOrEqualTo(2.3),
            reason: '흑백에서 같은 회색으로 보인다');
        // 카드 바탕과도 갈려야 막대가 보인다.
        expect(ratio(tokens.surface, words), greaterThanOrEqualTo(1.8));
      });
    }

    testWidgets('막대와 범례가 그 색을 쓴다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StudyTrendChart(
              practiceCounts: const {'2026-11-21': 4},
              wordReviewCounts: const {'2026-11-21': 6},
              now: now,
            ),
          ),
        ),
      ));
      final fills = [
        for (final box in tester.widgetList<Container>(find.byType(Container)))
          if (box.decoration case final BoxDecoration d) d.color,
      ];
      final words = studyTrendWordColor(Brightness.light);
      expect(fills.where((c) => c == words).length, greaterThanOrEqualTo(2),
          reason: '막대 윗부분과 범례 점');
      expect(fills, isNot(contains(HomeTokens.light.good)),
          reason: '예전 청록을 그대로 쓰는 곳이 남았다');
    });
  });
}

final _nov20 = DateTime(2026, 11, 20);
