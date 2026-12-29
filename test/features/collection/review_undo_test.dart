// 복습에서 잘못 누른 답을 되돌린다(손님 눈 목록 46 '부3', 12-27).
//
// '쉬워요'를 잘못 누르면 그 단어가 며칠 뒤로 가 버리고 고칠 길이 없었다.
//
// 실행: flutter test test/features/collection/review_undo_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/content/practice_reward.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final undo = find.byKey(const ValueKey('review-undo'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  Future<void> host(WidgetTester tester, Widget sheet) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: Align(alignment: Alignment.topCenter, child: sheet))));
    await tester.pumpAndSettle();
  }

  group('단어', () {
    MyWord word(String id) =>
        MyWord(id: id, language: '영어', word: 'word $id', meaning: '뜻 $id');
    var grants = 0;

    Future<void> open(WidgetTester tester, List<String> ids) async {
      grants = 0;
      await host(
          tester,
          WordReviewSheet(
            accountId: 'guest',
            words: [for (final id in ids) word(id)],
            reviews: await WordReviewStore.loadAll('guest'),
            grantReward: (_, __) async {
              grants++;
              return const RewardGrant(crackers: 5);
            },
          ));
    }

    testWidgets('답하기 전에는 없고, 누르면 그 단어와 기록이 돌아온다', (tester) async {
      // 전에 두 번 맞힌 단어다.
      for (var i = 0; i < 2; i++) {
        await WordReviewStore.record('guest', 'a', rating: ReviewRating.known);
      }
      final before = (await WordReviewStore.loadAll('guest'))['a']!;
      await open(tester, ['a', 'b']);
      expect(undo, findsNothing);

      await tap(tester, 'reveal-word');
      await tap(tester, 'review-easy');
      expect(find.text('word b'), findsOneWidget);
      expect((await WordReviewStore.loadAll('guest'))['a']!.easyCount, 1);

      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(find.text('word a'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('review-again')), findsOneWidget,
          reason: '바로 다시 고를 수 있다');
      expect(undo, findsNothing);
      final back = (await WordReviewStore.loadAll('guest'))['a']!;
      expect((back.step, back.dueAt, back.ease, back.easyCount),
          (before.step, before.dueAt, before.ease, 0));

      await tap(tester, 'review-again');
      final after = (await WordReviewStore.loadAll('guest'))['a']!;
      expect((after.step, after.againCount, after.easyCount), (0, 1, 0));
    });

    testWidgets('크래커와 학습 기록은 한 번만 센다', (tester) async {
      await open(tester, ['a', 'b']);
      for (final key in ['review-easy', 'review-again']) {
        await tap(tester, 'reveal-word');
        await tap(tester, key);
      }
      expect(find.text('알아요 1개'), findsOneWidget);
      expect(find.text("'다시' 고른 1개 한 번 더"), findsOneWidget);
      // 다 끝난 화면에서 둘 다 거꾸로 되돌린다.
      await tester.tap(undo);
      await tester.pumpAndSettle();
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(find.text('word a'), findsOneWidget);
      expect(await WordReviewStore.loadAll('guest'), isEmpty,
          reason: '처음 본 단어는 기록이 없던 때로');

      await tap(tester, 'review-known');
      await tap(tester, 'reveal-word');
      await tap(tester, 'review-known');
      // 이제 '다시'가 없으니 받은 크래커를 보여 준다.
      expect(find.byKey(const ValueKey('reward-celebration')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('알아요 2개'), findsOneWidget);
      expect(grants, 2);
      final calendar = await PracticeCalendar.load('guest');
      expect(calendar.wordCounts.values, [2]);
    });

    testWidgets("'다시' 바퀴로 넘어가면 앞 바퀴는 되돌리지 않는다", (tester) async {
      await open(tester, ['a']);
      await tap(tester, 'reveal-word');
      await tap(tester, 'review-again');
      expect(undo, findsOneWidget);
      await tap(tester, 'review-again-round');
      expect(undo, findsNothing);
    });
  });

  group('문장', () {
    DefaultConversationSentence sentence(String id) =>
        DefaultConversationSentence(
            id: id,
            language: '영어',
            text: 'Sentence $id',
            translation: '뜻 $id',
            pronunciation: '',
            topic: '일상');

    testWidgets('마지막 답도 끝난 화면에서 되돌린다', (tester) async {
      await host(tester,
          SentenceReviewSheet(accountId: 'guest', sentences: [sentence('a')]));
      expect(undo, findsNothing);
      await tap(tester, 'reveal-sentence');
      await tap(tester, 'sentence-review-easy');
      expect(
          find.byKey(const ValueKey('sentence-review-done')), findsOneWidget);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(find.text('뜻 a'), findsOneWidget);
      expect(await SentenceReviewStore.loadAll('guest'), isEmpty);
      await tap(tester, 'sentence-review-again');
      // 다 '다시'면 마친 것이 아니다. 개수는 단추에만 적는다(12-29).
      expect(find.text('1개를 다 봤어요'), findsOneWidget);
      expect(find.byKey(const ValueKey('sentence-review-tally')), findsNothing);
      expect(find.text("'다시' 고른 1개 한 번 더"), findsOneWidget);
      expect((await SentenceReviewStore.loadAll('guest'))['a']!.easyCount, 0);
    });

    testWidgets('답하는 동안에는 알리지 않고 닫을 때 한 번 알린다', (tester) async {
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => openSentenceReview(context,
                          accountId: 'guest',
                          due: [sentence('a'), sentence('b')]),
                      child: const Text('열기'))))));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      final before = SentenceReviewStore.revision.value;
      await tap(tester, 'reveal-sentence');
      await tap(tester, 'sentence-review-easy');
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(SentenceReviewStore.revision.value, before);
      await tap(tester, 'close-sentence-review');
      expect(SentenceReviewStore.revision.value, before + 1);
      expect(await SentenceReviewStore.loadAll('guest'), isEmpty);
    });
  });

  testWidgets('가장 좁은 폰에 큰 글씨여도 머리가 넘치지 않는다', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 720)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await host(
        tester,
        SentenceReviewSheet(accountId: 'guest', sentences: [
          for (final id in ['a', 'b'])
            DefaultConversationSentence(
                id: id,
                language: '영어',
                text: 'Sentence $id',
                translation: '뜻',
                pronunciation: '',
                topic: '일상')
        ]));
    await tap(tester, 'reveal-sentence');
    await tap(tester, 'sentence-review-again');
    expect(undo, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
