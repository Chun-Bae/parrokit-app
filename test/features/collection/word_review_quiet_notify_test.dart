// 복습 창은 답 하나마다 '단어가 바뀌었다'고 알리지 않고, 창을 닫을 때 한 번만
// 알린다(사용자 결정 2026-12-14).
//
// 그 알림(MyWordStore.revision)마다 단어 탭과 홈의 단어 기록 카드가 단어와
// 기록을 전부 다시 읽고, 로그인 계정은 서버에서 단어 전체를 다시 받았다 -
// 스무 개를 복습하면 스무 번.
//
// 실행: flutter test test/features/collection/word_review_quiet_notify_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

MyWord _word(String id, String word) =>
    MyWord(id: id, language: '영어', word: word, meaning: '뜻 $word');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(WidgetTester tester, List<MyWord> words) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => openWordReview(context,
                accountId: 'guest',
                due: DueWords(words: words, reviews: const {})),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('close-word-review')));
    await tester.pumpAndSettle();
    // 끝내지 않고 닫았을 때의 덮개가 3초 뒤 닫힌다.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  testWidgets('답하는 동안에는 알리지 않고, 닫을 때 한 번 알린다. 기록은 다 남는다', (tester) async {
    final words = [
      _word('a', 'subtle'),
      _word('b', 'vivid'),
      _word('c', 'calm')
    ];
    await open(tester, words);
    final before = MyWordStore.revision.value;
    await answer(tester, 'review-known');
    await answer(tester, 'review-known');
    expect(MyWordStore.revision.value, before, reason: '답마다 알리지 않는다');

    await close(tester);
    expect(MyWordStore.revision.value, before + 1, reason: '닫을 때 한 번');
    final saved = await WordReviewStore.loadAll('guest');
    expect(saved.keys, containsAll(['a', 'b']));
  });

  testWidgets('하나도 안 풀고 닫으면 알리지 않는다', (tester) async {
    await open(tester, [_word('a', 'subtle'), _word('b', 'vivid')]);
    final before = MyWordStore.revision.value;
    await close(tester);
    expect(MyWordStore.revision.value, before);
  });

  test('창 밖에서 쓰면(알림 끄기를 안 하면) 전처럼 바로 알린다', () async {
    final before = MyWordStore.revision.value;
    await WordReviewStore.record('guest', 'x', rating: ReviewRating.known);
    expect(MyWordStore.revision.value, before + 1);
    await WordReviewStore.record('guest', 'y',
        rating: ReviewRating.known, notify: false);
    expect(MyWordStore.revision.value, before + 1);
  });
}
