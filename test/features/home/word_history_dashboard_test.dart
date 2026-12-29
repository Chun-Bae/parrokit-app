// 홈 '내 단어 기록' 카드(사용자 요청 2026-12-02).
//
// 실행: flutter test test/features/home/word_history_dashboard_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/record_step_bar.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/word_history_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, {DateTime? added, String meaning = ''}) =>
    MyWord(id: id, language: '영어', word: id, meaning: meaning, addedAt: added);

void main() {
  final now = DateTime(2026, 12, 2, 12);

  group('익숙함', () {
    test('복습 안 한 단어는 새 단어, 간격이 두 주를 넘으면 익힘, 그 사이는 익히는 중', () {
      expect(familiarityOf(null), WordFamiliarity.fresh);
      expect(familiarityOf(const WordReview()), WordFamiliarity.fresh);
      final reviewed = now;
      expect(
          familiarityOf(
              WordReview(step: 2, lastReviewedAt: reviewed, intervalDays: 3)),
          WordFamiliarity.learning);
      expect(
          familiarityOf(WordReview(
              step: 4,
              lastReviewedAt: reviewed,
              intervalDays: masteredIntervalDays)),
          WordFamiliarity.mastered);
      expect(
          familiarityOf(WordReview(
              step: 0,
              lastReviewedAt: reviewed,
              intervalDays: masteredIntervalDays)),
          WordFamiliarity.learning,
          reason: '방금 틀린(step 0) 단어는 간격이 남아 있어도 익힘이 아니다');
    });
  });

  group('요약', () {
    test('모은 수·오늘 복습·익힘 수와 최근 셋(넣은 날 최근부터)', () {
      final words = [
        _word('a', added: DateTime(2026, 11, 1)),
        _word('b', added: DateTime(2026, 11, 3)),
        _word('c', added: DateTime(2026, 11, 2)),
        _word('d', added: DateTime(2026, 11, 4)),
      ];
      final reviews = {
        'a': WordReview(
            step: 5,
            lastReviewedAt: DateTime(2026, 11, 20),
            intervalDays: 20,
            dueAt: DateTime(2026, 12, 10)),
        'b': WordReview(
            step: 1,
            lastReviewedAt: DateTime(2026, 11, 30),
            intervalDays: 1,
            dueAt: DateTime(2026, 12, 1)),
      };
      final s = WordHistorySummary.build(words, reviews, now: now);
      expect(s.total, 4);
      expect(s.counts[WordFamiliarity.mastered], 1);
      expect(s.counts[WordFamiliarity.learning], 1);
      expect(s.counts[WordFamiliarity.fresh], 2);
      // 기한 지난 b와 아직 안 본 c·d가 오늘 볼 것, a는 12/10이라 아니다.
      expect({for (final w in s.due.words) w.id}, {'b', 'c', 'd'});
      expect([for (final w in s.recent) w.id], ['d', 'b', 'c']);
    });

    test('넣은 날이 없으면 저장된 차례의 뒤쪽이 최근', () {
      final s = WordHistorySummary.build(
          [_word('x'), _word('y'), _word('z'), _word('w')], const {},
          now: now);
      expect([for (final w in s.recent) w.id], ['w', 'z', 'y']);
    });

    test('빈 목록', () {
      final s = WordHistorySummary.build(const [], const {}, now: now);
      expect(s.isEmpty, isTrue);
      expect(s.due.isEmpty, isTrue);
    });
  });

  group('카드', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pump(WidgetTester tester, {VoidCallback? onViewAll}) async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(extensions: [HomeTokens.light]),
          home: Scaffold(
              body: SingleChildScrollView(
                  child: WordHistoryDashboard(
                      accountId: 'guest',
                      language: '영어',
                      onViewAll: onViewAll)))));
      await tester.pumpAndSettle();
    }

    // 문장 기록의 줄과 같다 — 카드 바탕색에 초점 덮개가 깔려 안 보였다(손님 눈
    // 목록 15 '피', 12-24 에뮬레이터).
    testWidgets('최근 단어 줄에 Tab이 서면 띠가 보인다', (tester) async {
      await tester.runAsync(() => MyWordStore.add('guest',
          language: '영어', word: 'apple', meaning: '사과'));
      await pump(tester);
      BoxDecoration ring() => tester
          .widget<DecoratedBox>(find
              .ancestor(
                  of: find.text('apple'),
                  matching: find.byWidgetPredicate((w) =>
                      w is DecoratedBox &&
                      w.position == DecorationPosition.foreground))
              .first)
          .decoration as BoxDecoration;
      expect(ring().border, isNull);

      var reached = false;
      for (var i = 0; i < 8 && !reached; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        reached = ring().border != null;
      }
      expect(reached, isTrue, reason: 'Tab이 줄에 서면 띠가 보여야 한다');
    });

    testWidgets('단어가 없으면 안내 한 줄', (tester) async {
      await pump(tester);
      expect(find.text('내 단어 기록'), findsOneWidget);
      expect(find.text('문장에서 단어를 저장하면 여기에 모여요.'), findsOneWidget);
      expect(find.byKey(const ValueKey('word-history-review')), findsNothing);
    });

    testWidgets('단어가 있으면 숫자·최근 단어·오늘 복습 버튼, 다른 언어는 안 센다', (tester) async {
      await tester.runAsync(() async {
        await MyWordStore.add('guest',
            language: '영어', word: 'apple', meaning: '사과');
        await MyWordStore.add('guest', language: '영어', word: 'banana');
        await MyWordStore.add('guest', language: '일본어', word: 'りんご');
      });
      await pump(tester);
      expect(find.text('apple'), findsOneWidget);
      expect(find.text('사과'), findsOneWidget);
      expect(find.text('りんご'), findsNothing);
      // 오늘 복습할 수는 단추에만 적는다. 숫자 칸에도 같은 수가 있었다
      // (군더더기 덜기, 12-27).
      expect(find.text('새 단어 2'), findsOneWidget);
      expect(find.text('오늘 복습'), findsNothing);
      expect(find.text('오늘 복습 2개'), findsOneWidget);
    });

    // 계정이나 배우는 말이 바뀌면 그쪽 단어로 다시 센다(정리 잡 반복 829,
    // `==`·`!=` 바꾸기 - 문장 기록 대시보드의 반복 828과 같은 꼴). 같은 자리에서
    // 값만 바꿔 보는 테스트가 없어서 두 비교를 뒤집어도 통과했다.
    testWidgets('계정이나 배우는 말이 바뀌면 그쪽 단어로 바뀐다', (tester) async {
      await tester.runAsync(() async {
        await MyWordStore.add('guest', language: '영어', word: 'apple');
        await MyWordStore.add('guest', language: '일본어', word: 'りんご');
        await MyWordStore.add('u2', language: '일본어', word: 'みかん');
      });
      Future<void> show(String accountId, String language) async {
        await tester.pumpWidget(MaterialApp(
            theme: ThemeData(extensions: [HomeTokens.light]),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: WordHistoryDashboard(
                        accountId: accountId, language: language)))));
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pumpAndSettle();
      }

      await show('guest', '영어');
      expect(find.text('apple'), findsOneWidget);
      await show('guest', '일본어');
      expect(find.text('りんご'), findsOneWidget);
      expect(find.text('apple'), findsNothing);
      // 언어는 그대로 두고 계정만 바꾼다.
      await show('u2', '일본어');
      expect(find.text('みかん'), findsOneWidget);
      expect(find.text('りんご'), findsNothing);
    });

    testWidgets('다 복습해 오늘 볼 것이 없으면 복습 버튼이 없다', (tester) async {
      await tester.runAsync(() async {
        await MyWordStore.add('guest', language: '영어', word: 'apple');
        final id = (await MyWordStore.loadFor('guest', '영어')).single.id;
        await WordReviewStore.record('guest', id, rating: ReviewRating.known);
      });
      await pump(tester);
      expect(find.byKey(const ValueKey('word-history-review')), findsNothing);
      expect(find.text('익히는 중 1'), findsOneWidget);
    });

    // 같은 단어가 홈에서는 '익히는 중', 보관함에서는 'Lv.2 익숙한'이었다
    // (12-29 아이폰).
    testWidgets('단어 줄에는 보관함과 같은 단계를 적는다', (tester) async {
      await tester.runAsync(() async {
        await MyWordStore.add('guest', language: '영어', word: 'apple');
        final id = (await MyWordStore.loadFor('guest', '영어')).single.id;
        await WordReviewStore.record('guest', id, rating: ReviewRating.known);
        await MyWordStore.add('guest', language: '영어', word: 'kiwi');
      });
      await pump(tester);
      expect(find.text('Lv.2'), findsOneWidget);
      expect(find.text('Lv.1'), findsOneWidget);
      expect(find.text('익히는 중'), findsNothing);
      expect(find.text('새 단어'), findsNothing);
    });

    testWidgets('단어를 더하면 저절로 다시 센다', (tester) async {
      await pump(tester);
      expect(find.text('문장에서 단어를 저장하면 여기에 모여요.'), findsOneWidget);
      await tester.runAsync(
          () => MyWordStore.add('guest', language: '영어', word: 'kiwi'));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.text('kiwi'), findsOneWidget);
    });

    // 막대의 색 칸이 높이 0이라 한 번도 보인 적이 없었다(12-29 아이폰).
    testWidgets('막대가 개수만큼 나뉘어 보이고, 모은 수는 전체 보기에 적는다', (tester) async {
      await tester.runAsync(() async {
        for (final word in ['apple', 'kiwi', 'plum']) {
          await MyWordStore.add('guest', language: '영어', word: word);
        }
        final id = (await MyWordStore.loadFor('guest', '영어')).first.id;
        await WordReviewStore.record('guest', id, rating: ReviewRating.known);
      });
      await pump(tester, onViewAll: () {});
      final cells = find.descendant(
          of: find.byType(RecordStepBar), matching: find.byType(ColoredBox));
      expect(cells, findsNWidgets(2), reason: '익힘은 0개라 칸이 없다');
      final learning = tester.getSize(cells.at(0));
      final fresh = tester.getSize(cells.at(1));
      expect(learning.height, 10);
      expect(fresh.height, 10);
      expect(fresh.width, closeTo(learning.width * 2, 1));
      expect(find.text('3개 전체 보기'), findsOneWidget);
    });

    testWidgets('전체 보기는 단어가 있을 때만 있고, 누르면 넘겨준 일을 한다', (tester) async {
      var opened = 0;
      await pump(tester, onViewAll: () => opened++);
      expect(find.textContaining('전체 보기'), findsNothing);
      await tester.runAsync(() async {
        await MyWordStore.add('guest', language: '영어', word: 'apple');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('1개 전체 보기'));
      expect(opened, 1);
    });
  });
}
