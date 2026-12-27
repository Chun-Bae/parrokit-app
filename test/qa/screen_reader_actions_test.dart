// 화면 읽기(TalkBack·VoiceOver)로 누를 수 있어야 하는 단추들
// (손님 눈 목록 3 '머', 2026-12-24).
//
// 에뮬레이터에서 화면 읽기가 받는 목록을 뽑아 보니 아래 탭 다섯과 홈의 재생
// 단추 일곱이 '단추'라고만 읽히고 누르기가 없었다. `Semantics`의
// `excludeSemantics: true`가 안쪽 InkWell의 누르기까지 가린 탓이다. 같은 꼴이
// 하루 목표 고르기, 클립 편집의 A·B, 댓글 좋아요에도 있었다.
//
// 실행: flutter test test/qa/screen_reader_actions_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/navigation/app_bottom_navbar.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/features/collection/clip/player/presentation/widgets/toggle_pill.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';

void main() {
  testWidgets('아래 탭은 화면 읽기로 눌린다', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        bottomNavigationBar:
            AppBottomNavBar(currentIndex: 2, onTap: tapped.add),
      ),
    ));
    await tester.pump();

    const labels = ['쇼츠', '커뮤니티', '홈', '보관함', '더보기'];
    for (final label in labels) {
      tester.semantics.tap(find.semantics.byLabel(label));
    }
    expect(tapped, [0, 1, 2, 3, 4]);
  });

  group('오늘 다시 볼 덱', () {
    Future<void> pumpDeck(WidgetTester tester, VoidCallback onTap) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Stack(children: [
              ListView(children: const [
                ListTile(title: Text('첫 문장')),
                ListTile(title: Text('둘째 문장')),
              ]),
              Positioned(
                right: 16,
                bottom: 24,
                child: WordReviewDeck(
                  count: 3,
                  noun: '문장',
                  deckKey: const ValueKey('deck'),
                  onTap: onTap,
                ),
              ),
            ]),
          ),
        ));

    testWidgets('이름은 한 번만 읽히고 화면 읽기로 눌린다', (tester) async {
      var taps = 0;
      await pumpDeck(tester, () => taps++);

      // 전에는 '오늘 다시 볼 문장 3개, 3, 문장'으로 읽혔다.
      tester.semantics.tap(find.semantics.byLabel('오늘 다시 볼 문장 3개'));
      expect(taps, 1);
    });

    // 전에는 덱 이름이 목록 전체 크기의 마디에 붙어, 화면 읽기의 테두리가
    // 목록을 통째로 감쌌다.
    testWidgets('제 크기의 마디로 선다(목록 전체를 감싸지 않는다)', (tester) async {
      await pumpDeck(tester, () {});

      final node =
          tester.getSemantics(find.bySemanticsLabel('오늘 다시 볼 문장 3개'));
      final drawn = tester.getSize(find.byKey(const ValueKey('deck')));
      expect(node.rect.size, drawn);
    });
  });

  // 손님 눈 목록 4 '처'(12-24): 고른 칸·켜짐 여부가 색으로만 보였다.
  group('상태를 알린다', () {
    testWidgets('세그먼트는 고른 칸과 묶음 이름을 읽힌다', (tester) async {
      var picked = -1;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AppSegmentedTabs(
            semanticLabel: '테마',
            selectedIndex: 1,
            onChanged: (i) => picked = i,
            segments: const [
              AppSegment(label: '시스템'),
              AppSegment(label: '라이트'),
              AppSegment(label: '다크'),
            ],
          ),
        ),
      ));

      SemanticsNode node(String label) =>
          find.semantics.byLabel(label).evaluate().single;
      // 묶음 이름이 앞에 붙는다. 한 화면에 '시스템'이 둘(테마·글자 크기) 있었다.
      expect(node('테마\n라이트'),
          containsSemantics(isSelected: true, isButton: true));
      expect(node('테마\n시스템'), containsSemantics(isSelected: false));
      expect(node('테마\n다크'), containsSemantics(isButton: true));

      tester.semantics.tap(find.semantics.byLabel('테마\n다크'));
      expect(picked, 2);
    });

    testWidgets('묶음 이름이 없으면 칸 이름만 읽힌다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: AppSegmentedTabs(
            selectedIndex: 0,
            onChanged: (_) {},
            segments: const [AppSegment(label: '문장'), AppSegment(label: '단어')],
          ),
        ),
      ));
      expect(find.semantics.byLabel('문장').evaluate().single,
          containsSemantics(isSelected: true));
      expect(find.semantics.byLabel('단어').evaluate().single,
          containsSemantics(isSelected: false));
    });

    testWidgets('클립 보기의 알약 단추는 켜짐·꺼짐을 읽힌다', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Row(children: [
            TogglePill(
                icon: Icons.repeat, label: '반복', active: true, onTap: () {}),
            TogglePill(
                icon: Icons.subtitles,
                label: '자막',
                active: false,
                onTap: () {}),
          ]),
        ),
      ));
      SemanticsNode node(String label) =>
          find.semantics.byLabel(label).evaluate().single;
      expect(node('반복'),
          containsSemantics(hasToggledState: true, isToggled: true));
      expect(node('자막'),
          containsSemantics(hasToggledState: true, isToggled: false));
    });
  });

  // 같은 꼴이 다시 생기지 않게 코드를 훑는다. `excludeSemantics: true`로
  // 아래를 가리면서 `button: true`라고 하면 누르기(`onTap`)를 직접 줘야 한다.
  test('아래를 가린 단추는 누르기를 직접 준다', () {
    final bad = <String>[];
    for (final file in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))) {
      final code = file.readAsStringSync();
      for (final match in RegExp(r'\bSemantics\(').allMatches(code)) {
        // 첫 child: 앞까지가 이 Semantics에 준 값이다.
        var depth = 1;
        var end = match.end;
        for (; end < code.length && depth > 0; end++) {
          final ch = code[end];
          if (ch == '(') depth++;
          if (ch == ')') depth--;
          if (depth == 1 && code.startsWith('child:', end)) break;
        }
        final head = code.substring(match.end, end);
        if (head.contains('excludeSemantics: true') &&
            head.contains('button: true') &&
            !head.contains('onTap')) {
          final line = '\n'.allMatches(code.substring(0, match.start)).length;
          bad.add('${file.path}:${line + 1}');
        }
      }
    }
    expect(bad, isEmpty, reason: '화면 읽기에 단추라고 읽히는데 눌리지 않는다');
  });
}
