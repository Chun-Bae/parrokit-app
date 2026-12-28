// 다 외운 단어·문장을 지우지 않고 복습에서만 뺀다(손님 눈 목록 46 '무3', 12-27).
//
// 전에는 그만 보려면 지우는 수밖에 없었다.
//
// 실행: flutter test test/features/collection/review_rest_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MyWordStore.cloud = null;
    MySentenceStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Widget body) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: Scaffold(body: body)));
    await tester.pumpAndSettle();
  }

  Future<List<MyWord>> seedWords(List<String> texts) async {
    for (final text in texts) {
      await MyWordStore.add('guest', language: '영어', word: text, meaning: '뜻');
    }
    return MyWordStore.load('guest');
  }

  group('기록', () {
    final book = WordReviewStore.book;
    final now = DateTime(2026, 12, 27, 9);
    final word = MyWord(id: 'a', language: '영어', word: 'a');

    test('빼면 오늘 볼 것이 아니고, 넣으면 하던 데서 잇는다', () async {
      final known = await WordReviewStore.record('guest', 'a',
          rating: ReviewRating.known, now: now);
      final later = now.add(const Duration(days: 5));
      await book.setResting('guest', 'a', true, now: now);
      var all = await WordReviewStore.loadAll('guest');
      expect(WordReviewStore.dueWords([word], all, later), isEmpty);
      expect(WordTestFilter.due.matches(word, all['a'], later), isFalse);
      expect(WordReviewStore.dDayLabel(all['a']!.dueAt, later, resting: true),
          reviewRestingLabel);

      await book.setResting('guest', 'a', false, now: later);
      all = await WordReviewStore.loadAll('guest');
      expect(WordReviewStore.dueWords([word], all, later), [word]);
      expect((all['a']!.step, all['a']!.dueAt), (known.step, known.dueAt));
    });

    test('한 번도 안 본 단어도 뺀다', () async {
      await book.setResting('guest', 'a', true);
      expect(
          WordReviewStore.dueWords(
              [word], await WordReviewStore.loadAll('guest'), now),
          isEmpty);
    });

    test('뺀 단어를 게임에서 틀리면 다시 오늘 복습에 나온다', () async {
      await book.setResting('guest', 'a', true, now: now);
      expect(
          await WordReviewStore.bringForward('guest', 'a', now: now), isTrue);
      final all = await WordReviewStore.loadAll('guest');
      expect(all['a']!.resting, isFalse);
      expect(WordReviewStore.dueWords([word], all, now), [word]);
    });
  });

  // 복습 창 맨 아래에 '복습에서 빼기'가 있었다. 상세의 '오늘 복습에 나오기'가 같은
  // 일을 해서 뺐다(사용자 요청 12-28).
  testWidgets('복습 창에는 빼는 단추가 없다', (tester) async {
    final words = await seedWords(['alpha']);
    await show(
        tester,
        Align(
            alignment: Alignment.topCenter,
            child: WordReviewSheet(accountId: 'guest', words: words)));
    expect(find.textContaining('빼기'), findsNothing);
    await tap(tester, key('reveal-word'));
    expect(find.textContaining('빼기'), findsNothing);
  });

  testWidgets('단어 탭: 상세에서 빼면 덱에서 빠지고 칩으로 모아 다시 넣는다', (tester) async {
    await seedWords(['alpha', 'beta']);
    await show(tester, const WordCollectionPreview());
    final chip = find.widgetWithText(ChoiceChip, reviewRestingLabel);
    expect(chip, findsNothing);
    expect(find.bySemanticsLabel('오늘 다시 볼 단어 2개'), findsOneWidget);

    await tap(tester, find.text('alpha'));
    await tap(tester, key('review-switch'));
    expect(
        tester.widget<Text>(key('word-detail-meta')).data, reviewRestingLabel);
    Navigator.of(tester.element(key('review-switch'))).pop();
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('오늘 다시 볼 단어 1개'), findsOneWidget);
    await tap(tester, chip);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('beta'), findsNothing);

    await tap(tester, find.text('alpha'));
    expect(tester.widget<SwitchListTile>(key('review-switch')).value, isFalse);
    await tap(tester, key('review-switch'));
    Navigator.of(tester.element(key('review-switch'))).pop();
    await tester.pumpAndSettle();
    expect(key('word-filter-clear'), findsOneWidget, reason: '돌아갈 길이 있다');
    expect(find.bySemanticsLabel('오늘 다시 볼 단어 2개'), findsOneWidget);
  });

  testWidgets('문장 탭: 상세에서 빼고 칩으로 모은다', (tester) async {
    for (final text in ['See you', 'Good job']) {
      await MySentenceStore.add('guest',
          language: '영어', text: text, translation: '뜻');
    }
    await show(
        tester,
        SentenceCollectionPreview(
            repository: FirestoreSharedSentenceRepository(
                firestore: FakeFirebaseFirestore())));
    expect(find.bySemanticsLabel('오늘 다시 볼 문장 2개'), findsOneWidget);
    await tap(tester, find.text('See you'));
    await tap(tester, key('review-switch'));
    Navigator.of(tester.element(key('review-switch'))).pop();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('오늘 다시 볼 문장 1개'), findsOneWidget);
    await tap(tester, find.widgetWithText(ChoiceChip, reviewRestingLabel));
    expect(find.text('See you'), findsOneWidget);
    expect(find.text('Good job'), findsNothing);
    final all = await SentenceReviewStore.loadAll('guest');
    expect(all[MySentenceStore.idFor('영어', 'See you')]!.resting, isTrue);
  });
}
