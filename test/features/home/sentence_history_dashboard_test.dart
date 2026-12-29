import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/record_step_bar.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_mastery.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/sentence_history_dashboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 기본으로 주던 예시 문장을 없앴으므로(5차) 테스트가 내 문장을 넣어 둔다.
const _texts = [
  'Hello there!',
  'How was your day?',
  'Can I get a coffee?',
  'Nice to meet you.',
  'Thank you so much.',
];

String idOf(String text) => MySentenceStore.idFor('영어', text);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    for (final text in _texts) {
      await MySentenceStore.add('guest', language: '영어', text: text);
    }
  });

  testWidgets('듣기와 따라 말하기가 쌓이면 대시보드 숫자가 바로 오른다', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: 'guest', language: '영어')))));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    // 담기만 한 때는 0뿐인 숫자 칸이 없다.
    expect(find.text('새 문장 ${_texts.length}'), findsOneWidget);
    expect(find.text('연습한 문장'), findsNothing);

    await tester.runAsync(() async {
      await SentenceActivityStore.incrementListen(
          'guest', idOf('Hello there!'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('1번'), findsOneWidget);
    expect(find.text('듣기'), findsOneWidget);
    expect(find.text('연습한 문장'), findsOneWidget);
    // 막대의 색 칸이 높이 0이라 안 보였다(12-29 아이폰).
    final cells = find.descendant(
        of: find.byType(RecordStepBar), matching: find.byType(ColoredBox));
    expect(cells, findsNWidgets(2));
    expect(tester.getSize(cells.first).height, 10);
    expect(find.text('새 문장 4'), findsOneWidget);

    await tester.runAsync(() async {
      await SentenceActivityStore.incrementPractice(
          'guest', idOf('Hello there!'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.text('Hello there!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 같은 문장이 홈에서는 '익히는 중', 보관함에서는 'Lv.1 낯선'이었다
  // (12-29 아이폰, 단어 줄과 같은 문제).
  testWidgets('문장 줄에는 보관함과 같은 단계를 적는다', (tester) async {
    await tester.runAsync(() =>
        SentenceActivityStore.incrementPractice('guest', idOf('Hello there!')));
    final activity =
        (await SentenceActivityStore.loadAll('guest'))[idOf('Hello there!')]!;
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: 'guest', language: '영어')))));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('Lv.${affinityOf(activity).level}'), findsOneWidget);
    expect(find.text('익히는 중'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // 계정이나 배우는 말이 바뀌면 그쪽 문장으로 다시 읽는다(정리 잡 반복 828,
  // `==`·`!=` 바꾸기). 같은 자리에서 값만 바꿔 보는 테스트가 없어서
  // `didUpdateWidget`의 세 비교 중 계정·언어를 `==`로 뒤집어도 통과했다 -
  // 그러면 언어를 바꿔도 앞 언어의 문장 기록이 그대로 남는다.
  testWidgets('계정이나 배우는 말이 바뀌면 그쪽 문장 기록으로 바뀐다', (tester) async {
    await MySentenceStore.add('guest', language: '일본어', text: 'こんにちは');
    await MySentenceStore.add('u2', language: '일본어', text: 'Other account');
    await tester.runAsync(() async {
      await SentenceActivityStore.incrementPractice(
          'guest', idOf('Hello there!'));
      await SentenceActivityStore.incrementPractice(
          'guest', MySentenceStore.idFor('일본어', 'こんにちは'));
      await SentenceActivityStore.incrementPractice(
          'u2', MySentenceStore.idFor('일본어', 'Other account'));
    });
    Widget build(String accountId, String language) => MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: accountId, language: language))));
    Future<void> settle() async {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    await tester.pumpWidget(build('guest', '영어'));
    await settle();
    expect(find.text('Hello there!'), findsOneWidget);

    await tester.pumpWidget(build('guest', '일본어'));
    await settle();
    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('Hello there!'), findsNothing);

    // 언어는 그대로 두고 계정만 바꾼다.
    await tester.pumpWidget(build('u2', '일본어'));
    await settle();
    expect(find.text('Other account'), findsOneWidget);
    expect(find.text('こんにちは'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('새 디자인(compact)은 최근 문장을 3개까지만 보여주고 추천 문장은 뺀다', (tester) async {
    await tester.runAsync(() async {
      for (final text in _texts) {
        await SentenceActivityStore.incrementPractice('guest', idOf(text));
      }
    });
    Widget build(bool compact) => MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: 'guest', language: '영어', compact: compact))));

    int shown() =>
        _texts.where((t) => find.text(t).evaluate().isNotEmpty).length;

    await tester.pumpWidget(build(false));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(shown(), greaterThan(3));

    await tester.pumpWidget(build(true));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('최근 따라 말한 문장'), findsOneWidget);
    expect(find.text('따라 말해보면 좋은 문장'), findsNothing);
    expect(shown(), 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // '오늘 복습 N개'(사용자 요청 2026-12-03: "내 단어 기록에 오늘 복습 n개 버튼
  // 있는데, 내 문장 기록에도 만들어").
  // 카드가 바탕색을 칠해서 줄의 초점 덮개가 그 밑에 깔렸다. Tab이 줄에 서도 아무
  // 표시가 없었다(손님 눈 목록 15 '피', 12-24 에뮬레이터).
  testWidgets('최근 문장 줄에 Tab이 서면 띠가 보인다', (tester) async {
    await tester.runAsync(() =>
        SentenceActivityStore.incrementPractice('guest', idOf('Hello there!')));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SentenceHistoryDashboard(
                    accountId: 'guest', language: '영어', compact: true)))));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Hello there!'), findsOneWidget);

    BoxDecoration ring() => tester
        .widget<DecoratedBox>(find
            .ancestor(
                of: find.text('Hello there!'),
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
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('오늘 복습 버튼', () {
    const reviewKey = ValueKey('sentence-history-review');

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: SentenceHistoryDashboard(
                      accountId: 'guest', language: '영어', compact: true)))));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    testWidgets('복습할 문장 수를 적고, 누르면 문장 복습 창이 열린다', (tester) async {
      await tester.runAsync(() =>
          SentenceActivityStore.incrementPractice('guest', idOf(_texts.first)));
      await pump(tester);
      expect(find.byKey(reviewKey), findsOneWidget);
      expect(find.text('오늘 복습 ${_texts.length}개'), findsOneWidget);

      await tester.tap(find.byKey(reviewKey));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reveal-sentence')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('따라 말한 적이 없어도 담아 둔 문장이 있으면 버튼이 있다', (tester) async {
      await pump(tester);
      expect(find.text('새 문장 ${_texts.length}'), findsOneWidget);
      expect(find.text('오늘 복습 ${_texts.length}개'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('복습을 적으면 수가 줄고, 다 하면 버튼이 사라진다', (tester) async {
      await pump(tester);
      await tester.runAsync(() async {
        await SentenceReviewStore.record('guest', idOf(_texts.first),
            rating: ReviewRating.known);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.text('오늘 복습 ${_texts.length - 1}개'), findsOneWidget);

      await tester.runAsync(() async {
        for (final text in _texts.skip(1)) {
          await SentenceReviewStore.record('guest', idOf(text),
              rating: ReviewRating.known);
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(find.byKey(reviewKey), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('문장이 없으면 버튼이 없다', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pump(tester);
      expect(find.byKey(reviewKey), findsNothing);
      expect(find.text('문장을 담고 따라 말하면 여기에 기록돼요.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  // 담은 것이 없는데도 '전체 보기'가 있어, 누르면 빈 보관함이었다(12-29).
  testWidgets('전체 보기는 담은 문장이 있을 때만 개수와 함께 보인다', (tester) async {
    Future<void> pump(String language) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: SentenceHistoryDashboard(
                      accountId: 'guest',
                      language: language,
                      compact: true,
                      onViewAll: () {})))));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    await pump('영어');
    expect(find.text('${_texts.length}개 전체 보기'), findsOneWidget);
    await pump('일본어');
    expect(find.textContaining('전체 보기'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('최고 점수 꼬리말은 0점이면 붙이지 않는다', () {
    expect(bestScoreLabel(null), '');
    expect(bestScoreLabel(0), '');
    expect(bestScoreLabel(0.004), '');
    expect(bestScoreLabel(0.86), ' · 최고 86점');
  });
}
