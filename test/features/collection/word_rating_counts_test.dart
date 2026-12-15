// 단어 상세의 '다시·알아요·쉬워요' 횟수와 목록의 D-day(2026-12-09, 사용자 요청).
// - 복습에서 답할 때마다 고른 답의 횟수를 기록에 더한다. 이 칸이 생기기 전
//   기록에는 없어서 0부터 센다.
// - 단어 목록 줄은 'N일 뒤 다시' 대신 'D-day'·'D-N'으로 짧게 적는다.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  group('고른 답 세기', () {
    test('답할 때마다 고른 답만 하나씩 늘고, 다시 읽어도 남는다', () async {
      final now = DateTime(2026, 12, 9, 10);
      for (final rating in [
        ReviewRating.again,
        ReviewRating.known,
        ReviewRating.known,
        ReviewRating.easy,
        ReviewRating.again,
        ReviewRating.again,
      ]) {
        await WordReviewStore.record('a', 'w1', rating: rating, now: now);
      }
      final review = (await WordReviewStore.loadAll('a'))['w1']!;
      expect(
          [review.againCount, review.knownCount, review.easyCount], [3, 2, 1]);
    });

    test('칸이 생기기 전 기록은 0부터 센다', () async {
      SharedPreferences.setMockInitialValues({
        WordReviewStore.book.keyFor('a'): jsonEncode({
          'w1': {'step': 2, 'intervalDays': 3},
        }),
      });
      final old = (await WordReviewStore.loadAll('a'))['w1']!;
      expect([old.againCount, old.knownCount, old.easyCount], [0, 0, 0]);
      expect(old.step, 2);

      await WordReviewStore.record('a', 'w1',
          rating: ReviewRating.easy, now: DateTime(2026, 12, 9));
      final after = (await WordReviewStore.loadAll('a'))['w1']!;
      expect([after.againCount, after.knownCount, after.easyCount], [0, 0, 1]);
    });
  });

  group('D-day', () {
    final now = DateTime(2026, 12, 9, 22);
    test('오늘이거나 지났거나 기한이 없으면 D-day', () {
      expect(WordReviewStore.dDayLabel(null, now), 'D-day');
      expect(WordReviewStore.dDayLabel(DateTime(2026, 12, 9, 1), now), 'D-day');
      expect(WordReviewStore.dDayLabel(DateTime(2026, 12, 1), now), 'D-day');
    });

    test('날짜로 센다(시각은 보지 않는다)', () {
      expect(
          WordReviewStore.dDayLabel(DateTime(2026, 12, 10, 0, 5), now), 'D-1');
      expect(WordReviewStore.dDayLabel(DateTime(2026, 12, 29), now), 'D-20');
    });
  });

  testWidgets('단어 상세 아래에 고른 답의 횟수를 보이고, 목록은 D-N으로 적는다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await MyWordStore.add('guest', language: '영어', word: 'trend');
    final id = (await MyWordStore.load('guest')).single.id;
    final now = DateTime.now();
    await WordReviewStore.record('guest', id,
        rating: ReviewRating.again, now: now);
    await WordReviewStore.record('guest', id,
        rating: ReviewRating.known, now: now);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();

    final due = tester.widget<Text>(find.byKey(ValueKey('word-due-$id'))).data!;
    expect(due, matches(RegExp(r'^D-(day|\d+)$')));

    await tester.tap(find.text('trend'));
    await tester.pumpAndSettle();
    String count(String name) => tester
        .widget<Text>(find
            .descendant(
                of: find.byKey(ValueKey('word-detail-count-$name')),
                matching: find.byType(Text))
            .first)
        .data!;
    expect(count('again'), '1');
    expect(count('known'), '1');
    expect(count('easy'), '0');
  });

  // 게임별로 이 단어를 몇 번 풀었는지(2026-12-10, 사용자 요청).
  testWidgets('단어 상세에 게임마다 푼 횟수를 보인다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await MyWordStore.add('guest', language: '영어', word: 'trend');
    final id = (await MyWordStore.load('guest')).single.id;
    for (final game in [
      WordGame.matchCards,
      WordGame.matchCards,
      WordGame.typeSpelling,
    ]) {
      await WordReviewStore.countGamePlay('guest', id, game: game.name);
    }

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('trend'));
    await tester.pumpAndSettle();

    String count(WordGame game) => tester
        .widget<Text>(find
            .descendant(
                of: find.byKey(ValueKey('word-detail-game-${game.name}')),
                matching: find.byType(Text))
            .first)
        .data!;
    expect(find.text('게임에서 푼 횟수'), findsOneWidget);
    expect(count(WordGame.matchCards), '2');
    expect(count(WordGame.typeSpelling), '1');
    expect(count(WordGame.clozeExample), '0');
    for (final game in WordGame.values) {
      expect(
          find.byKey(ValueKey('word-detail-game-${game.name}')), findsOneWidget,
          reason: game.title);
    }
  });

  // 칸의 높이를 폭에 맞춰 두었더니, 좁은 폰에서 글자를 키우면 숫자와 게임 이름이
  // 칸 아래로 넘쳤다(2026-12-11, 폭 360 아래 + 글자 1.3배). 글자를 키운 만큼
  // 칸도 높인다.
  for (final size in const [Size(320, 568), Size(360, 640), Size(375, 667)]) {
    testWidgets(
        '게임별 푼 횟수 칸은 좁은 폰(${size.width.round()})에서 글자를 가장 크게 해도 넘치지 않는다',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await MyWordStore.add('guest', language: '영어', word: 'trend');

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: WordCollectionPreview()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('trend'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // 숫자와 게임 이름이 칸 안에 있다.
      for (final game in WordGame.values) {
        final box = find.byKey(ValueKey('word-detail-game-${game.name}'));
        final cell = tester.getRect(box);
        for (final text in find
            .descendant(of: box, matching: find.byType(Text))
            .evaluate()) {
          final rect = tester.getRect(find.byWidget(text.widget));
          expect(rect.top, greaterThanOrEqualTo(cell.top), reason: game.title);
          expect(rect.bottom, lessThanOrEqualTo(cell.bottom),
              reason: game.title);
        }
      }
    });
  }

  test('게임별 푼 횟수 칸: 글자를 키운 만큼만 높이고, 작게 볼 때는 줄이지 않는다', () {
    expect(wordDetailGameCountAspect(1), 1.9);
    expect(wordDetailGameCountAspect(0.85), 1.9);
    expect(wordDetailGameCountAspect(1.3), closeTo(1.9 / 1.3, 0.0001));
  });

  testWidgets('글자를 키우지 않으면 게임별 푼 횟수 칸의 꼴은 그대로다', (tester) async {
    tester.view.physicalSize = const Size(440, 956);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await MyWordStore.add('guest', language: '영어', word: 'trend');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(body: WordCollectionPreview()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('trend'));
    await tester.pumpAndSettle();
    final cell = tester.getSize(
        find.byKey(ValueKey('word-detail-game-${WordGame.clozeExample.name}')));
    expect(cell.width / cell.height, closeTo(1.9, 0.01));
  });

  testWidgets('단어 추가 시트에는 머리 아래 안내 글이 없다', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const Scaffold(
          body: AddWordSheet(accountId: 'guest', language: '영어')),
    ));
    await tester.pump();
    expect(find.textContaining('넣어도 저장돼요'), findsNothing);
  });
}
