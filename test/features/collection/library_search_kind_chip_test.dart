// 보관함 검색의 종류 칩(반복 703).
//
// 고른 칩만 켜져야 하고, 다른 종류에는 있는데 고른 종류에만 없으면
// '단어가 없어요'처럼 고른 종류를 말해야 한다. 기존 테스트는 어디에도
// 없는 경우와, 결과가 있을 때만 그 글을 보는 경우만 봤다.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:parrokit/core/content/clip_sentence_match.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';

final _data = LibrarySearchData(
  sentences: const [],
  words: [
    MyWord(id: 'w1', language: '영어', word: 'meet', meaning: '만나다'),
  ],
  clips: const [(1, '여행 영어')],
  segments: const [
    ClipSegmentRef(
      clipId: 1,
      clipTitle: '여행 영어',
      segmentId: 10,
      startMs: 0,
      endMs: 1000,
      original: 'Where is the station?',
      translation: '역이 어디예요?',
    ),
  ],
);

Future<void> openAndSearch(WidgetTester tester, String query) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SizedBox(
        height: 500,
        child: LibrarySearchSheet(
          accountId: 'guest',
          onOpenClip: (_, {segment}) {},
          load: () async => _data,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(
      find.byKey(const ValueKey('library-search-field')), query);
  await tester.pump();
}

bool chipSelected(WidgetTester tester, String name) => tester
    .widget<ChoiceChip>(find.byKey(ValueKey('library-search-kind-$name')))
    .selected;

/// 많이 모은 사람: 같은 말이 든 문장이 [count]개.
LibrarySearchData _many(int count) => LibrarySearchData(
      sentences: [
        for (var i = 1; i <= count; i++)
          DefaultConversationSentence(
            id: 's$i',
            language: '영어',
            text: 'Two coffees number $i',
            translation: '커피 $i',
            pronunciation: '',
            topic: '일상',
          ),
      ],
      words: [MyWord(id: 'w1', language: '영어', word: 'coffee', meaning: '커피')],
      clips: const [],
      segments: const [],
    );

void main() {
  // 손님 눈 목록 5 '커'(12-24 에뮬레이터): 문장 346개에서 흔한 말을 찾으면
  // 20개에서 잘리고 그 뒤를 볼 길이 없었다. 칩에도 '20+개'라고만 적혔다.
  testWidgets('전체에서는 20개만, 종류 칩을 고르면 다 보여 준다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 500,
          child: LibrarySearchSheet(
            accountId: 'guest',
            onOpenClip: (_, {segment}) {},
            load: () async => _many(35),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), 'coffee');
    await tester.pump();

    // 칩에는 자르기 전의 수가 적힌다.
    expect(find.text('문장 35개'), findsOneWidget);
    expect(find.text('전체 36개'), findsOneWidget);
    // 전체에서는 구역 머리가 더 있다고 알린다.
    expect(find.text('문장 20+'), findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey('library-search-kind-sentences')));
    await tester.pump();
    expect(find.text('문장 35'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Two coffees number 35'),
      300,
      scrollable: find
          .descendant(
              of: find.byKey(const ValueKey('library-search-results')),
              matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Two coffees number 35'), findsOneWidget);
  });

  // 전에는 '전체 1개 · 문장 1개 · 단어 0개 · 클립 0개'처럼 늘 넷이 떴다. 한
  // 종류에서만 찾았으면 고를 것이 없다(에뮬레이터, 12-28).
  testWidgets('한 종류에서만 찾으면 칩을 두지 않고, 자르지 않고 다 보여 준다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 500,
          child: LibrarySearchSheet(
            accountId: 'guest',
            onOpenClip: (_, {segment}) {},
            load: () async => _many(35),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    // 'number'는 문장에만 있다(단어는 coffee).
    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), 'number');
    await tester.pump();

    expect(find.byKey(const ValueKey('library-search-kinds')), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    // 나머지를 볼 칩이 없으니 20개에서 자르지 않는다.
    expect(find.text('문장 35'), findsOneWidget);
    expect(find.text('문장 20+'), findsNothing);
  });

  // 찾은 것이 있는 종류만 칩으로 둔다(12-28). 'e'는 단어(meet)와 클립(Where…)
  // 두 곳에서 찾는다.
  testWidgets('처음엔 전체 칩만 켜지고, 누른 칩으로 옮겨 간다', (tester) async {
    await openAndSearch(tester, 'e');
    expect(find.byKey(const ValueKey('library-search-kind-sentences')),
        findsNothing,
        reason: '문장에서는 못 찾았으니 그 칩은 없다');

    expect(chipSelected(tester, 'all'), isTrue);
    expect(chipSelected(tester, 'words'), isFalse);

    await tester.tap(find.byKey(const ValueKey('library-search-kind-words')));
    await tester.pump();

    expect(chipSelected(tester, 'all'), isFalse);
    expect(chipSelected(tester, 'words'), isTrue);
  });

  testWidgets('다른 종류에는 있고 고른 종류에만 없으면 고른 종류를 말한다', (tester) async {
    await openAndSearch(tester, 'e');
    await tester.tap(find.byKey(const ValueKey('library-search-kind-words')));
    await tester.pump();
    // 낱말을 바꿔 클립에서만 찾게 한다. 골라 둔 '단어' 칩은 찾은 것이 없어도
    // 남는다 - 무엇을 골라 두었는지 보여야 옮길 수 있다.
    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), '역이');
    await tester.pump();
    expect(chipSelected(tester, 'words'), isTrue);

    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('library-search-empty')))
            .data,
        "'역이'에 맞는 단어가 없어요.");
  });

  // 검색어 앞뒤 빈칸(정리 잡 반복 881). 위 테스트는 빈칸 없는 말만 쳐서, 빈 화면
  // 판단과 '없어요' 글의 `.trim()`을 빼도 통과했다 - 그러면 빈칸만 쳐도 "'   ' 검색
  // 결과가 없어요."가 뜨고, 없다는 글에 친 빈칸이 그대로 끼어든다.
  testWidgets('빈칸만 치면 처음 안내, 없다는 글에는 뗀 검색어를 쓴다', (tester) async {
    await openAndSearch(tester, '   ');
    expect(find.text(librarySearchScopeHint), findsOneWidget);
    expect(find.byKey(const ValueKey('library-search-empty')), findsNothing);

    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), '  zzz  ');
    await tester.pump();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('library-search-empty')))
            .data,
        "'zzz' 검색 결과가 없어요.");

    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), 'e');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('library-search-kind-words')));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('library-search-field')), ' 역이 ');
    await tester.pump();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('library-search-empty')))
            .data,
        "'역이'에 맞는 단어가 없어요.");
  });

  // 반복 749: 커버리지(반복 743)에서 안 돌던 두 길. 검색 칸의 지우기 단추와,
  // 단어를 열었다 닫으면 목록을 다시 읽는 것(그 사이 고쳤을 수 있다).
  group('지우기·다시 읽기', () {
    late int loads;

    Future<void> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      loads = 0;
      tester.view.physicalSize = const Size(440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 900,
            child: LibrarySearchSheet(
              accountId: 'guest',
              onOpenClip: (_, {segment}) {},
              load: () async {
                loads++;
                return _data;
              },
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('지우기를 누르면 칸이 비고 처음 안내로 돌아간다', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), '역이');
      await tester.pump();
      expect(find.text(librarySearchScopeHint), findsNothing);

      await tester.tap(find.byTooltip('지우기'));
      await tester.pump();
      expect(
          tester
              .widget<TextField>(
                  find.byKey(const ValueKey('library-search-field')))
              .controller!
              .text,
          isEmpty);
      expect(find.text(librarySearchScopeHint), findsOneWidget);
      expect(find.byTooltip('지우기'), findsNothing);
    });

    testWidgets('단어를 열었다 닫으면 목록을 다시 읽는다', (tester) async {
      await open(tester);
      expect(loads, 1);
      await tester.enterText(
          find.byKey(const ValueKey('library-search-field')), 'meet');
      await tester.pump();
      await tester.tap(find.text('meet').last);
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(loads, 2);
    });
  });
}
