// 단어 창 오른쪽 아래의 '오늘 다시 볼 단어' 덱(사용자 요청).
//
// 전에는 목록 맨 위의 카드뿐이라 **내려가면 사라졌다**. 덱이 그 자리를
// 맡았고, 카드는 없앴다(사용자 요청 2026-12-01).
// 홈에도 띄워 봤지만 문장 기록 숫자를 덮어서 **단어 창에만** 둔다
// (사용자 결정 2026-12-01).
//
// 기한 판단과 복습 창 여는 길은 `word_review_entry.dart` 한 곳이다 - 목록
// 맨 위 줄과 덱이 따로 판단하면 **같은 화면에서 숫자가 갈라진다**.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  String read(String path) => File(path)
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  MyWord word(String id, {String language = '영어'}) =>
      MyWord(id: id, language: language, word: id, meaning: '뜻');

  group('오늘 다시 볼 단어를 고른다', () {
    test('복습 기록이 없는 단어는 오늘 볼 단어다', () {
      final due = dueFrom(
          words: [word('apple'), word('banana')], reviews: const {});

      expect(due.count, 2);
      expect(due.isEmpty, isFalse);
    });

    test('기한이 안 된 단어는 고르지 않는다', () async {
      SharedPreferences.setMockInitialValues({});
      final now = DateTime(2026, 5, 1);
      await WordReviewStore.record('guest', 'apple',
          rating: ReviewRating.known, now: now);
      final reviews = await WordReviewStore.loadAll('guest');

      final today =
          dueFrom(words: [word('apple')], reviews: reviews, now: now);
      final later = dueFrom(
          words: [word('apple')],
          reviews: reviews,
          now: now.add(const Duration(days: 2)));

      expect(today.count, 0, reason: '방금 맞춘 단어가 바로 또 나오면 안 된다');
      expect(later.count, 1);
    });

    test('단어가 없으면 0', () {
      expect(dueFrom(words: const [], reviews: const {}).count, 0);
    });

    test('기한이 지난 것부터 앞에 온다', () {
      // 복습 창이 이 차례대로 보여 준다. 오래 밀린 것이 먼저다.
      final now = DateTime(2026, 5, 10);
      final due = dueFrom(words: [
        word('new'),
        word('old'),
      ], reviews: {
        'old': WordReview(dueAt: now.subtract(const Duration(days: 5))),
      }, now: now);

      expect(due.words.map((w) => w.id), ['old', 'new']);
    });
  });

  group('덱', () {
    Widget host(int count, {VoidCallback? onTap}) => MaterialApp(
          home: Scaffold(
            body: WordReviewDeck(count: count, onTap: onTap ?? () {}),
          ),
        );

    testWidgets('개수를 적는다', (tester) async {
      await tester.pumpWidget(host(12));
      expect(find.text('12'), findsOneWidget);
      expect(find.text('단어'), findsOneWidget);
    });

    testWidgets('0개면 아무것도 그리지 않는다', (tester) async {
      // 띄워 놓고 '0 단어'라고 적으면 누를 것이 없는데 누르게 된다.
      await tester.pumpWidget(host(0));
      expect(find.byKey(const ValueKey('word-review-deck')), findsNothing);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('누르면 알린다', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(host(3, onTap: () => tapped++));
      await tester.tap(find.byKey(const ValueKey('word-review-deck')));
      expect(tapped, 1);
    });

    // 두께가 개수를 말한다: 한 장 / 두 장 / 세 장까지만.
    //
    // 세 장에서 멈추는 것은 **그리는 꼴 자체가 막는다**(뒤 장을 두 개만
    // 그린다). 그래서 '몇 개부터 두꺼워지나'를 숫자로 바꿔 보는 변이는
    // 아무것도 바꾸지 않는다 — 억지로 잡는 테스트를 만들지 않고, 대신
    // **눈에 보이는 단계**를 못 박는다.
    testWidgets('개수가 늘면 두꺼워지고 세 장에서 멈춘다', (tester) async {
      for (final (count, cards) in [(1, 1), (2, 2), (6, 3), (99, 3)]) {
        await tester.pumpWidget(host(count));
        expect(find.byType(Container), findsNWidgets(cards),
            reason: '$count개');
      }
    });
  });

  group('여는 자리가 한 곳이다', () {
    const entry =
        'lib/features/collection/shell/presentation/widgets/word_review_entry.dart';

    test('복습 창을 만드는 자리가 그 한 곳뿐이다', () {
      final makers = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => read(file.path).contains('WordReviewSheet('))
          .map((file) => file.path)
          .toSet()
        // 창 자체를 선언한 파일은 뺀다.
        ..remove(
            'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart');
      expect(makers, {entry},
          reason: 'openWordReview를 쓴다. 두 곳이 되면 넘기는 값이 갈라진다');
    });

    test('세는 자리도 그 한 곳뿐이다', () {
      final counters = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => read(file.path).contains('WordReviewStore.dueWords('))
          .map((file) => file.path)
          .toSet();
      expect(counters, {entry},
          reason: 'loadDueWords를 쓴다. 두 곳이 되면 홈과 보관함의 숫자가 갈라진다');
    });

    test('단어 창이 그 자리를 쓴다', () {
      final screen = read(
          'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart');
      expect(screen, contains('openWordReview('));
      expect(screen, contains('dueFrom('));
    });

    test('덱이 오늘 볼 단어 수를 쓴다', () {
      // 맨 위 카드를 없앤 뒤로(사용자 요청 2026-12-01) **개수를 말하는 자리가
      // 덱뿐**이다. 다른 수를 세면 눌러 들어간 복습 창과 어긋난다.
      final screen = read(
          'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart');
      final at = screen.indexOf('WordReviewDeck(');
      expect(at, greaterThan(-1), reason: '덱을 안 띄운다');
      expect(screen.substring(at, at + 120), contains('count: due.length'));
    });

    test('맨 위 카드는 없앴다', () {
      final screen = read(
          'lib/features/collection/shell/presentation/widgets/word_collection_preview.dart');
      expect(screen.contains('_ReviewSummary'), isFalse);
      expect(screen.contains('start-word-review'), isFalse);
    });

    test('홈에는 덱이 없다', () {
      // 홈에 띄워 봤더니 문장 기록 숫자를 덮었다(사용자 결정 2026-12-01).
      final home = read(
          'lib/features/home/dashboard/presentation/character_dashboard_screen.dart');
      expect(home.contains('WordReviewDeck'), isFalse);
    });
  });

  // 폰을 눕히면 목록 칸이 낮아져 덱이 위로 밀려 올라가 '단어 추가'와 '시험지
  // 만들기' 단추를 가렸다(손님 눈 목록 5 '고', 12-24 에뮬레이터).
  group('덱 자리', () {
    Future<void> pumpSlot(WidgetTester tester, double height) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: height,
                child: Stack(children: [
                  const Placeholder(),
                  ReviewDeckSlot(
                    child: WordReviewDeck(
                        count: 3, deckKey: const ValueKey('deck'), onTap: () {}),
                  ),
                ]),
              ),
            ),
          ),
        ));

    testWidgets('자리가 넉넉하면 오른쪽 아래에 띄운다', (tester) async {
      await pumpSlot(tester, 600);
      final deck = tester.getRect(find.byKey(const ValueKey('deck')));
      expect(deck.right, closeTo(400 - 16, 0.5));
      expect(deck.bottom, closeTo(600 - 24, 0.5));
    });

    testWidgets('자리가 낮으면 띄우지 않는다', (tester) async {
      await pumpSlot(tester, ReviewDeckSlot.minRoom - 1);
      expect(find.byKey(const ValueKey('deck')), findsNothing);
    });
  });
}
