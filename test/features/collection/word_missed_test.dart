// 자꾸 틀리는 단어만 따로 보는 사람(손님 눈 목록 46 '수3', 12-27).
//
// 전에는 단어를 하나씩 열어 '다시' 횟수를 봐야 했고, 게임에서 틀린 것은 아무 데도
// 남지 않았다.
//
// 실행: flutter test test/features/collection/word_missed_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_test_maker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<WordReview?> review([String id = 'a']) async =>
      (await WordReviewStore.loadAll('guest'))[id];
  Future<void> rate(ReviewRating rating, [String id = 'a']) =>
      WordReviewStore.record('guest', id, rating: rating);

  /// 게임에서 한 문제를 푼다. 화면이 부르는 차례대로다.
  Future<void> play({required bool right, String id = 'a'}) async {
    await WordReviewStore.countGamePlay('guest', id, game: 'typeSpelling');
    if (!right) await WordReviewStore.countGameMiss('guest', id);
  }

  group('틀린 단어인지', () {
    test('복습에서 틀리면 들어오고 세 번 맞히면 빠진다', () async {
      await rate(ReviewRating.known);
      expect((await review())!.isMissed, isFalse, reason: '틀린 적 없음');
      await rate(ReviewRating.again);
      for (var rights = 0; rights < 3; rights++) {
        expect((await review())!.isMissed, isTrue, reason: '$rights번 맞힘');
        await rate(ReviewRating.known);
      }
      expect((await review())!.isMissed, isFalse);
      expect((await review())!.missCount, 1, reason: '횟수는 남는다');
    });

    test('게임에서 틀려도 들어오고, 등급은 그대로다', () async {
      for (var i = 0; i < 5; i++) {
        await rate(ReviewRating.known);
      }
      await play(right: false);
      final missed = (await review())!;
      expect((missed.isMissed, missed.missCount, missed.step), (true, 1, 5));
      expect(missed.gamePlayCount('typeSpelling'), 1);
      // 복습과 게임에서 맞힌 것을 함께 센다.
      await play(right: true);
      await rate(ReviewRating.known);
      expect((await review())!.isMissed, isTrue);
      await play(right: true);
      expect((await review())!.isMissed, isFalse);
      // 또 틀리면 처음부터 센다.
      await play(right: true);
      await play(right: false);
      expect((await review())!.isMissed, isTrue);
      expect((await review())!.missCount, 2);
    });

    test('복습한 적 없이 게임만 하는 사람도 된다', () async {
      await play(right: false);
      expect((await review())!.isMissed, isTrue);
      expect((await review())!.dueAt, isNull);
      for (var i = 0; i < 3; i++) {
        await play(right: true);
      }
      expect((await review())!.isMissed, isFalse);
    });

    test('게임에서 맞힌 뒤 복습에서 틀리면 다시 센다', () async {
      await play(right: false);
      await play(right: true);
      await play(right: true);
      await rate(ReviewRating.again);
      await rate(ReviewRating.known);
      expect((await review())!.isMissed, isTrue);
    });
  });

  test('게임 조건과 시험지가 틀린 단어만 고른다', () async {
    await play(right: false, id: 'a');
    await play(right: false, id: 'a');
    await play(right: false, id: 'b');
    await play(right: true, id: 'c');
    final reviews = await WordReviewStore.loadAll('guest');
    final words = [
      for (final id in ['c', 'b', 'a'])
        MyWord(id: id, language: '영어', word: id, meaning: '뜻 $id'),
    ];
    const filter = WordGameFilter(missedOnly: true);
    expect(filter.isActive, isTrue);
    expect(
        filter
            .apply(words, reviews: reviews, dueIds: const {}).map((w) => w.id),
        ['b', 'a']);
    expect(WordGameFilter.decode(filter.encode()).missedOnly, isFalse,
        reason: '다음에 열 때 남지 않는다');
    expect([
      for (final w in words)
        if (WordTestFilter.missed.matches(w, reviews[w.id], DateTime.now()))
          w.id
    ], [
      'b',
      'a'
    ]);
  });

  group('단어 탭', () {
    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(440, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: WordCollectionPreview())));
      await tester.pumpAndSettle();
    }

    final chip = find.widgetWithText(ChoiceChip, wordMissedLabel);

    Future<Map<String, String>> seed() async {
      for (var i = 0; i < 12; i++) {
        await MyWordStore.add('guest',
            language: '영어', word: 'word$i', meaning: '뜻 $i');
      }
      return {for (final w in await MyWordStore.load('guest')) w.word: w.id};
    }

    testWidgets('틀린 단어가 없으면 칩도 없다', (tester) async {
      await seed();
      await open(tester);
      expect(chip, findsNothing);
    });

    testWidgets('많이 틀린 것부터 몇 번 틀렸는지와 함께 보이고, 복습·게임도 그것만이다', (tester) async {
      final ids = await seed();
      await play(right: false, id: ids['word3']!);
      await rate(ReviewRating.again, ids['word7']!);
      await rate(ReviewRating.again, ids['word7']!);
      await open(tester);
      await tap(tester, chip);

      expect(find.textContaining('번 틀림'), findsNWidgets(2));
      expect(tester.getCenter(find.text('word7')).dy,
          lessThan(tester.getCenter(find.text('word3')).dy));
      expect(
          tester.widget<Text>(key('word-due-${ids['word7']}')).data, '2번 틀림');
      expect(
          tester.widget<Text>(key('word-due-${ids['word3']}')).data, '1번 틀림');
      expect(find.bySemanticsLabel('오늘 다시 볼 단어 2개'), findsOneWidget);

      await tap(tester, key('word-game-picker'));
      expect(key('word-game-on-missed'), findsOneWidget);
      expect(find.text('2 / 12개'), findsOneWidget);
      // 칸을 펼치면 스위치로도 끈다.
      await tap(tester, key('word-game-settings'));
      await tap(tester, key('word-game-filter-missed'));
      expect(find.text('2 / 12개'), findsNothing);
      Navigator.of(tester.element(key('word-game-settings'))).pop();
      await tester.pumpAndSettle();

      // 머리줄에는 그림만 있어 무엇인지 알 수 없었다. 이름이 보이는 메뉴에
      // 있다(12-29).
      expect(key('word-test-maker'), findsNothing);
      await tap(tester, key('word-manage'));
      expect(
          find.descendant(
              of: key('word-test-maker'), matching: find.text('시험지 만들기')),
          findsOneWidget);
      await tap(tester, key('word-test-maker'));
      final maker =
          tester.widget<WordTestMakerSheet>(find.byType(WordTestMakerSheet));
      expect(maker.initialFilters, {WordTestFilter.missed});
    });

    testWidgets('상세에 게임에서 틀린 횟수가 적힌다', (tester) async {
      final ids = await seed();
      await play(right: false, id: ids['word3']!);
      await open(tester);
      await tap(tester, find.text('word3'));
      expect(find.text('게임에서 푼 횟수 · 틀린 횟수 1'), findsOneWidget);
    });
  });
}
