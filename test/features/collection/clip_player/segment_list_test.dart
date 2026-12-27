// 클립 플레이어 아래의 구간 목록(정리 잡 반복 390).
//
// 자막 구간을 눌러 그 구간부터 듣는 자리다. 화면 테스트가 없었다. 틀리면
// 누른 줄과 다른 구간이 재생되거나, 지금 나오는 구간이 아닌 줄이 강조된다.
//
// 실행: flutter test test/features/collection/clip_player/segment_list_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_time_format.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/segment_list.dart';

const _segments = [
  Segment(
      id: 11,
      clipId: 1,
      startMs: 0,
      endMs: 3000,
      original: 'Good morning.',
      pron: '굿 모닝',
      trans: '좋은 아침이에요.'),
  // 발음·해석을 안 적은 구간.
  Segment(
      id: 12,
      clipId: 1,
      startMs: 3000,
      endMs: 7500,
      original: 'How are you?',
      pron: '  ',
      trans: ''),
  // 2초보다 짧은 구간.
  Segment(
      id: 13,
      clipId: 1,
      startMs: 7500,
      endMs: 8900,
      original: 'Fine.',
      pron: '',
      trans: '좋아요.'),
];

void main() {
  Future<List<int>> open(WidgetTester tester,
      {List<Segment> segments = _segments, int current = 0}) async {
    final tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SegmentList(
          segments: segments,
          currentIndex: current,
          onTapItem: tapped.add,
        ),
      ),
    ));
    return tapped;
  }

  /// 그 원문이 든 줄.
  Finder row(String original) => find.widgetWithText(ListTile, original);

  /// 줄의 재생 표시 색(강조되지 않은 줄은 투명).
  Color? arrowColor(WidgetTester tester, String original) => tester
      .widget<Icon>(find.descendant(
          of: row(original), matching: find.byIcon(Icons.play_arrow_rounded)))
      .color;

  testWidgets("'발음 보기'를 끄면 발음 줄이 없다", (tester) async {
    addTearDown(() => AppConfig.showPronunciation.value = true);
    await open(tester);
    expect(find.text('굿 모닝'), findsOneWidget);
    AppConfig.showPronunciation.value = false;
    await tester.pump();
    expect(find.text('굿 모닝'), findsNothing);
    expect(find.text('좋은 아침이에요.'), findsOneWidget);
  });

  testWidgets('구간마다 번호·시각·원문이 보이고, 발음·해석은 적은 것만 보인다', (tester) async {
    await open(tester);

    expect(find.byType(ListTile), findsNWidgets(3));
    for (var i = 0; i < _segments.length; i++) {
      final s = _segments[i];
      expect(
          find.descendant(
              of: row(s.original),
              matching: find
                  .text('#${i + 1}  ${segmentRangeLabel(s.startMs, s.endMs)}')),
          findsOneWidget);
    }
    // 2초보다 짧은 구간은 0.1초까지 적는다.
    expect(segmentRangeLabel(7500, 8900), contains('.'));

    expect(find.text('굿 모닝'), findsOneWidget);
    expect(find.text('좋은 아침이에요.'), findsOneWidget);
    expect(find.text('좋아요.'), findsOneWidget);
    // 빈 줄은 자리도 차지하지 않는다: 줄 안의 글은 칩과 원문뿐이다.
    expect(
        find.descendant(of: row('How are you?'), matching: find.byType(Text)),
        findsNWidgets(2));
    expect(find.descendant(of: row('Fine.'), matching: find.byType(Text)),
        findsNWidgets(3));
  });

  testWidgets('지금 나오는 구간만 강조된다', (tester) async {
    await open(tester, current: 1);
    final primary =
        Theme.of(tester.element(find.byType(SegmentList))).colorScheme.primary;

    expect(arrowColor(tester, 'How are you?'), primary);
    expect(arrowColor(tester, 'Good morning.'), Colors.transparent);
    expect(arrowColor(tester, 'Fine.'), Colors.transparent);

    Color? chipColor(int number) =>
        tester.widget<Text>(find.textContaining('#$number  ')).style?.color;
    expect(chipColor(2), primary);
    expect(chipColor(1), isNot(primary));
    expect(chipColor(3), isNot(primary));
  });

  testWidgets('구간 밖 번호면 어느 줄도 강조되지 않는다', (tester) async {
    await open(tester, current: -1);

    for (final s in _segments) {
      expect(arrowColor(tester, s.original), Colors.transparent);
    }
  });

  for (var i = 0; i < _segments.length; i++) {
    testWidgets('${i + 1}째 구간을 누르면 그 구간 번호($i)를 알린다', (tester) async {
      final tapped = await open(tester, current: (i + 1) % _segments.length);
      await tester.tap(find.text(_segments[i].original));

      expect(tapped, [i]);
    });
  }

  testWidgets('지금 나오는 구간을 눌러도 알린다(처음부터 다시 듣기)', (tester) async {
    final tapped = await open(tester, current: 2);
    await tester.tap(find.text('Fine.'));

    expect(tapped, [2]);
  });

  testWidgets('구간이 없으면 줄이 없다', (tester) async {
    await open(tester, segments: const []);

    expect(find.byType(ListTile), findsNothing);
  });

  // 줄이 열 개만 돼도 재생이 화면 밖 줄로 내려가, 손으로 밀며 쫓아가야 했다
  // (손님 눈 목록 28 '초2', 12-26).
  group('재생이 넘어가면 지금 줄이 보이게 따라간다', () {
    final many = [
      for (var i = 0; i < 60; i++)
        Segment(
            id: i,
            clipId: 1,
            startMs: i * 1000,
            endMs: i * 1000 + 900,
            original: 'Line ${i + 1}',
            pron: '',
            // 줄마다 높이가 다르다.
            trans: i % 3 == 0 ? '긴 해석 ' * 20 : '해석'),
    ];

    Future<ValueNotifier<int>> play(WidgetTester tester,
        {int from = 0, bool screenReader = false}) async {
      final current = ValueNotifier(from);
      addTearDown(current.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(accessibleNavigation: screenReader),
          child: Scaffold(
            body: SingleChildScrollView(
              key: const ValueKey('page'),
              child: Column(children: [
                const SizedBox(height: 280, child: Text('영상')),
                SizedBox(
                  height: 300,
                  child: ValueListenableBuilder(
                    valueListenable: current,
                    builder: (_, now, __) => SegmentList(
                      segments: many,
                      currentIndex: now,
                      onTapItem: (i) => current.value = i,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return current;
    }

    /// 그 줄이 목록 안에 다 보이는지.
    bool shown(WidgetTester tester, int index) {
      final line = find.widgetWithText(ListTile, 'Line ${index + 1}');
      if (line.evaluate().isEmpty) return false;
      final list = tester.getRect(find.byType(SegmentList));
      final rect = tester.getRect(line);
      return rect.top >= list.top - 1 && rect.bottom <= list.bottom + 1;
    }

    testWidgets('다음 줄로, 먼 줄로, 처음으로 가도 보인다', (tester) async {
      final current = await play(tester);
      for (final to in [1, 2, 3, 4, 40, 59, 0, 30]) {
        current.value = to;
        await tester.pumpAndSettle();
        expect(shown(tester, to), isTrue, reason: '${to + 1}째 줄');
      }
      // 목록만 움직인다. 바깥까지 밀면 짧은 창에서 영상이 사라진다.
      expect(tester.getTopLeft(find.text('영상')).dy, 0);
    });

    testWidgets('가운데 줄부터 열려도 보인다', (tester) async {
      await play(tester, from: 35);
      expect(shown(tester, 35), isTrue);
    });

    testWidgets('손으로 밀어 찾는 동안은 기다렸다가 따라간다', (tester) async {
      final current = await play(tester);
      await tester.drag(find.byType(SegmentList), const Offset(0, -1500));
      await tester.pumpAndSettle();
      expect(shown(tester, 0), isFalse);
      current.value = 1;
      await tester.pumpAndSettle();
      expect(shown(tester, 1), isFalse, reason: '찾는 중에 끌고 가지 않는다');
      await tester.pump(SegmentList.holdAfterTouch);
      await tester.pumpAndSettle();
      expect(shown(tester, 1), isTrue);
    });

    testWidgets('찾던 줄을 누르면 거기서부터 바로 따라간다', (tester) async {
      final current = await play(tester);
      await tester.drag(find.byType(SegmentList), const Offset(0, -1500));
      await tester.pumpAndSettle();
      final picked =
          [for (var i = 0; i < 60; i++) i].firstWhere((i) => shown(tester, i));
      await tester.tap(find.text('Line ${picked + 1}'));
      await tester.pumpAndSettle();
      expect(current.value, picked);
      current.value = picked + 5;
      await tester.pumpAndSettle();
      expect(shown(tester, picked + 5), isTrue);
    });

    testWidgets('화면 읽기를 쓰면 저절로 움직이지 않는다', (tester) async {
      final current = await play(tester, screenReader: true);
      current.value = 30;
      await tester.pumpAndSettle();
      expect(shown(tester, 0), isTrue);
    });
  });
}
