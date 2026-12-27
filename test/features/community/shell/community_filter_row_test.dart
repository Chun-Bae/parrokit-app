// 커뮤니티 거르는 줄을 탭 이름으로 고르기(정리 잡 반복 287).
//
// 거르는 줄(`CommunityShellFiltersSection`)이 탭 번호를 따로 셈하고(게시판 0·질문 1·그 밖 투표), 화면이
// '문장 탭이 가운데 끼었으니 1을 뺀다'로 맞춰 넘겼다. 같은 차례를 두 곳에서 손으로 맞춘 것이다.
// 반복 287에서 `CommunityFilterRow`와 `filterRowForTab`(탭 이름으로 고름)으로 바꿨다 — 동작 같음.
//
// - 탭마다 고르는 줄이 전과 같다(전 계산식과 견준다)
// - 게시판 줄은 칩, 질문 줄은 상태 세그먼트, 투표 줄은 투표 세그먼트
// - 화면이 다시 '1을 뺀다'로 맞추지 않는다
//
// 실행: flutter test test/features/community/shell/community_filter_row_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/community/shell/domain/data/community_filters.dart';
import 'package:parrokit/features/community/shell/presentation/community_shell_screen.dart';
import 'package:parrokit/features/community/shell/presentation/sections/community_shell_filters_section.dart';

/// 바꾸기 전 계산: 화면이 넘기던 번호 → 줄이 고르던 것.
CommunityFilterRow _before(int tab) {
  final index = tab == CommunityShellScreen.boardTab ? 0 : tab - 1;
  if (index == 0) return CommunityFilterRow.board;
  if (index == 1) return CommunityFilterRow.question;
  return CommunityFilterRow.vote;
}

void main() {
  test('탭마다 고르는 줄', () {
    expect(filterRowForTab(CommunityShellScreen.boardTab),
        CommunityFilterRow.board);
    expect(filterRowForTab(CommunityShellScreen.questionTab),
        CommunityFilterRow.question);
    expect(
        filterRowForTab(CommunityShellScreen.voteTab), CommunityFilterRow.vote);
    // 문장 탭은 거르는 줄이 화면 안에 있어 여기 오지 않지만, 전처럼 게시판 줄.
    expect(filterRowForTab(CommunityShellScreen.sentenceTab),
        CommunityFilterRow.board);
  });

  test('네 탭 모두 전 계산과 같다', () {
    for (final tab in [
      CommunityShellScreen.boardTab,
      CommunityShellScreen.sentenceTab,
      CommunityShellScreen.questionTab,
      CommunityShellScreen.voteTab,
    ]) {
      expect(filterRowForTab(tab), _before(tab), reason: 'tab $tab');
    }
  });

  group('줄 모양', () {
    Future<void> pump(WidgetTester tester, CommunityFilterRow row) =>
        tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CommunityShellFiltersSection(
              row: row,
              selectedBoardFilter: CommunityFilters.board.first,
              selectedQuestionStatus: CommunityFilters.questionStatus.first,
              selectedQuestionSort: CommunityFilters.questionSort.first,
              selectedVoteFilter: CommunityFilters.vote.first,
              onBoardFilterSelected: (_) {},
              onQuestionStatusSelected: (_) {},
              onQuestionSortSelected: (_) {},
              onVoteFilterSelected: (_) {},
            ),
          ),
        ));

    testWidgets('게시판 줄은 게시판 칩', (tester) async {
      await pump(tester, CommunityFilterRow.board);
      expect(find.text('자유'), findsOneWidget);
      expect(find.text('답변 대기'), findsNothing);
      // 반복 741: 펼침 화살표는 '최신' 칩에만 붙는다(`label == '최신'`).
      // 게시판 칩에는 '최신'이 없어 화살표가 하나도 없다.
      expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
    });

    // 고른 갈래는 색으로만 보였다(손님 눈 목록 5 '허', 12-24).
    testWidgets('게시판 칩은 고른 갈래를 화면 읽기에 알린다', (tester) async {
      await pump(tester, CommunityFilterRow.board);
      final first = CommunityFilters.board.first;
      expect(tester.getSemantics(find.bySemanticsLabel(first)),
          containsSemantics(isButton: true, isSelected: true));
      expect(tester.getSemantics(find.bySemanticsLabel('자유')),
          containsSemantics(isButton: true, isSelected: false));
    });

    testWidgets('질문 줄은 상태 세그먼트', (tester) async {
      await pump(tester, CommunityFilterRow.question);
      expect(find.text('답변 대기'), findsOneWidget);
      expect(find.text('자유'), findsNothing);
    });

    // 화면·글씨를 가장 크게 한 폰(너비 320dp, 글씨 1.3배)에서 상태 세 칸의
    // 글자가 절반으로 줄고 '답변 대기채택 완료'처럼 붙어 보였다(손님 눈 목록 11
    // '르', 12-24 에뮬레이터).
    group('좁고 글씨가 클 때의 질문 줄', () {
      Future<void> at(WidgetTester tester, double width, double scale) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, CommunityFilterRow.question);
        await tester.pump();
      }

      testWidgets('정렬 단추는 그림만 두고, 무엇으로 정렬하는지는 이름에 남긴다', (tester) async {
        await at(tester, 320, 1.3);
        expect(tester.takeException(), isNull);
        final sort = find.byKey(const ValueKey('question-sort'));
        expect(find.descendant(of: sort, matching: find.byType(Text)),
            findsNothing);
        expect(
            find.descendant(
                of: sort, matching: find.byIcon(Icons.sort_rounded)),
            findsOneWidget);
        expect(find.byTooltip('정렬: ${CommunityFilters.questionSort.first}'),
            findsOneWidget);
      });

      testWidgets('상태 칸의 글자가 옆 칸 글자와 붙지 않는다', (tester) async {
        await at(tester, 320, 1.3);
        final texts = [
          for (final label in CommunityFilters.questionStatus)
            tester.getRect(find.text(label)),
        ];
        for (var i = 1; i < texts.length; i++) {
          expect(texts[i].left - texts[i - 1].right, greaterThanOrEqualTo(10),
              reason: '${CommunityFilters.questionStatus[i - 1]}와 '
                  '${CommunityFilters.questionStatus[i]} 사이');
        }
      });

      testWidgets('넓으면 전처럼 이름을 적는다', (tester) async {
        await at(tester, 411, 1.0);
        final sort = find.byKey(const ValueKey('question-sort'));
        expect(
            find.descendant(
                of: sort,
                matching: find.text(CommunityFilters.questionSort.first)),
            findsOneWidget);
        expect(find.byTooltip('정렬'), findsOneWidget);
      });

      test('줄이는 문턱', () {
        expect(questionSortIsCompact(288, 1.3), isTrue); // 320dp 폰, 큰 글씨
        expect(questionSortIsCompact(328, 1.3), isTrue); // 360dp 폰, 큰 글씨
        expect(questionSortIsCompact(379, 1.3), isFalse); // 411dp 폰, 큰 글씨
        expect(questionSortIsCompact(328, 1.0), isFalse); // 360dp 폰
        expect(questionSortIsCompact(288, 1.0), isFalse); // 320dp 폰
      });
    });

    testWidgets('투표 줄은 투표 세그먼트', (tester) async {
      await pump(tester, CommunityFilterRow.vote);
      expect(find.text('참여함'), findsOneWidget);
      expect(find.text('답변 대기'), findsNothing);
    });
  });

  test("화면이 다시 '1을 뺀다'로 맞추지 않는다", () {
    final code = File(
            'lib/features/community/shell/presentation/community_shell_screen.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    expect(code, isNot(contains('_tabController.index - 1')));
    expect(code, contains('filterRowForTab(_tabController.index)'));
  });

  // 게시판 갈래 칩은 `GestureDetector`라 자판 초점을 받지 못했다. Tab이 위 탭에서
  // 첫 글로 건너뛰어, 자판으로는 갈래를 고를 수 없었다(손님 눈 목록 13 '디',
  // 12-24 에뮬레이터).
  group('자판으로 게시판 갈래 고르기', () {
    late List<String> picked;

    Future<void> pump(WidgetTester tester) async {
      picked = [];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CommunityShellFiltersSection(
            row: CommunityFilterRow.board,
            selectedBoardFilter: CommunityFilters.board.first,
            selectedQuestionStatus: CommunityFilters.questionStatus.first,
            selectedQuestionSort: CommunityFilters.questionSort.first,
            selectedVoteFilter: CommunityFilters.vote.first,
            onBoardFilterSelected: picked.add,
            onQuestionStatusSelected: (_) {},
            onQuestionSortSelected: (_) {},
            onVoteFilterSelected: (_) {},
          ),
        ),
      ));
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    BoxDecoration ringOf(WidgetTester tester, String label) => tester
        .widget<DecoratedBox>(find
            .ancestor(
                of: find.text(label),
                matching: find.byWidgetPredicate((w) =>
                    w is DecoratedBox &&
                    w.position == DecorationPosition.foreground))
            .first)
        .decoration as BoxDecoration;

    testWidgets('Tab이 칩마다 서고, Enter로 고른다', (tester) async {
      await pump(tester);
      final first = CommunityFilters.board[0];
      final second = CommunityFilters.board[1];

      await press(tester, LogicalKeyboardKey.tab);
      expect(picked, isEmpty, reason: 'Tab만으로는 아무것도 고르지 않는다');
      await press(tester, LogicalKeyboardKey.enter);
      expect(picked, [first]);

      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.enter);
      expect(picked, [first, second]);
    });

    testWidgets('초점이 온 칩에만 띠가 보인다(고른 파란 칩 위에서도)', (tester) async {
      await pump(tester);
      final first = CommunityFilters.board[0];
      final second = CommunityFilters.board[1];
      expect(ringOf(tester, first).border, isNull);

      await press(tester, LogicalKeyboardKey.tab);
      final ring = ringOf(tester, first).border! as Border;
      // 고른 칩은 주 색이라 주 색 띠는 안 보인다. 글자 색으로 두른다.
      expect(ring.top.color, AppTheme.light.colorScheme.onSurface);
      expect(ringOf(tester, second).border, isNull);

      await press(tester, LogicalKeyboardKey.tab);
      expect(ringOf(tester, first).border, isNull);
      expect(ringOf(tester, second).border, isNotNull);
    });

    testWidgets('손가락으로 눌러도 전처럼 고른다', (tester) async {
      await pump(tester);
      await tester.tap(find.text(CommunityFilters.board[2]));
      await tester.pump();
      expect(picked, [CommunityFilters.board[2]]);
    });
  });

  // 정렬 단추는 제 바탕색을 칠해서 초점 덮개가 그 밑에 깔렸다. Tab이 서도 아무
  // 표시가 없었다(손님 눈 목록 14 '미', 12-24 에뮬레이터).
  testWidgets('질문 줄의 정렬 단추에 초점이 오면 띠가 보인다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: CommunityShellFiltersSection(
          row: CommunityFilterRow.question,
          selectedBoardFilter: CommunityFilters.board.first,
          selectedQuestionStatus: CommunityFilters.questionStatus.first,
          selectedQuestionSort: CommunityFilters.questionSort.first,
          selectedVoteFilter: CommunityFilters.vote.first,
          onBoardFilterSelected: (_) {},
          onQuestionStatusSelected: (_) {},
          onQuestionSortSelected: (_) {},
          onVoteFilterSelected: (_) {},
        ),
      ),
    ));
    BoxDecoration ring() => tester
        .widget<DecoratedBox>(find
            .ancestor(
                of: find.byKey(const ValueKey('question-sort')),
                matching: find.byWidgetPredicate((w) =>
                    w is DecoratedBox &&
                    w.position == DecorationPosition.foreground))
            .first)
        .decoration as BoxDecoration;
    bool onSort() =>
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<PopupMenuButton<String>>() !=
        null;

    expect(ring().border, isNull);
    // 상태 칸들을 지나 정렬 단추에 선다.
    for (var i = 0; i < 8 && !onSort(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      if (!onSort()) expect(ring().border, isNull);
    }
    expect(onSort(), isTrue, reason: 'Tab이 정렬 단추에 서야 한다');
    expect(ring().border, isNotNull);
  });
}
