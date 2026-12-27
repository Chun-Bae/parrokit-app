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
import 'package:parrokit/core/content/parrot_xp_day.dart';
import 'package:parrokit/core/content/speaking_xp.dart';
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

  // 전에는 한 창에서 열 개를 채워야 줘서, 몇 개씩 풀고 닫는 사람은 하루에 몇 개를
  // 풀어도 '첫 복습 묶음' XP를 못 받았다(손님 눈 목록 27 '보2', 12-26).
  testWidgets('네 개씩 나눠 풀고 닫아도 오늘 열 개째에 첫 복습 묶음 XP를 준다', (tester) async {
    Future<int> xp() async =>
        (await SharedPreferences.getInstance()).getInt(parrotXpKey('guest')) ??
        0;
    // 맞힌 답마다 1씩도 들어온다(12-28). 열 개째에 Lv.2(15)가 되게 2에서 시작한다.
    await addParrotXp('guest', 2);
    const each = wordReviewAnswerXp;
    final words = [for (var i = 0; i < 30; i++) _word('w$i', 'word$i')];
    for (var start = 0; start < 8; start += 4) {
      await open(tester, words.sublist(start));
      for (var i = 0; i < 4; i++) {
        await answer(tester, 'review-known');
      }
      await close(tester);
    }
    expect(await xp(), 2 + 8 * each, reason: '여덟 개째');
    await open(tester, words.sublist(8));
    await answer(tester, 'review-known');
    expect(await xp(), 2 + 9 * each, reason: '아홉 개째');
    await answer(tester, 'review-known');
    expect(await xp(), 2 + 10 * each + firstWordsXp, reason: '열 개째');
    // 그 3으로 레벨이 올랐으면 복습 창 안에서 알린다. 전에는 말없이 올랐다.
    expect(find.text(parrotLevelUpText(2)), findsOneWidget);
    expect(find.byKey(const ValueKey('reveal-word')), findsOneWidget,
        reason: '하던 복습을 막지 않는다');
    await answer(tester, 'review-known');
    expect(await xp(), 2 + 11 * each + firstWordsXp, reason: '묶음 몫은 하루에 한 번만');
    await tester.pump(const Duration(seconds: 5));
    expect(find.text(parrotLevelUpText(2)), findsNothing);
    await close(tester);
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

  // 단어는 80자까지 적을 수 있다. 창 안이 내려가지 않아, 작은 폰에 글씨를 키우면
  // 답 단추가 화면 밖으로 밀렸다(손님 눈 목록 8 '구', 12-24).
  testWidgets('작은 폰·큰 글씨에서 아주 긴 단어도 답 단추가 화면 안에 있다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final word = List.filled(10, 'longest').join(' '); // 79자
    await open(tester, [_word('a', word)]);
    expect(tester.takeException(), isNull, reason: '뜻을 보기 전');

    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '뜻을 본 뒤');
    final known = tester.getRect(find.byKey(const ValueKey('review-known')));
    expect(known.bottom, lessThanOrEqualTo(640));
    expect(known.top, greaterThan(0));
    expect(find.text(word), findsOneWidget);
    await close(tester);
  });
}
