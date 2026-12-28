import 'package:flutter/material.dart';
import 'package:parrokit/core/content/assist_usage_text.dart';
import 'package:parrokit/features/settings/more/presentation/web_document_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_assist.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAssist implements SentenceAssist {
  FakeAssist({
    this.translation = '미묘한 차이',
    this.pronunciation = '뉘앙스',
    this.examples = const [],
    this.quota = false,
    this.assistCredits = 0,
    this.dayLeft = 2,
  });
  final String translation;
  final String pronunciation;
  final List<SuggestedExample> examples;
  final bool quota;

  @override
  final int? assistCredits;

  /// 오늘 하루치가 몇 번 남았는지. 서버는 여기에 사 둔 몫을 더해 준다.
  final int dayLeft;
  final calls = <String>[];

  @override
  int? get remainingToday => dayLeft + (assistCredits ?? 0);
  @override
  int? get dailyLimit => 3;

  @override
  int? get examplesRemainingToday => null;

  @override
  int? get exampleDailyLimit => null;

  @override
  int? get maxExamplesPerWord => null;

  @override
  int? get exampleCredits => null;

  @override
  Future<void> refreshUsage() async {}
  @override
  Future<SentenceSuggestion> suggest(
      {required String language, required String text}) async {
    calls.add('$language:$text');
    if (quota) throw const SentenceAssistQuotaExceeded();
    return SentenceSuggestion(translation: translation, pronunciation: '');
  }

  @override
  Future<SentenceComplete> complete({
    required String language,
    String text = '',
    String translation = '',
    String pronunciation = '',
    bool word = false,
  }) async {
    calls.add('$language:$text');
    if (quota) throw const SentenceAssistQuotaExceeded();
    return SentenceComplete(
      text: text.isEmpty ? '만든 낱말' : text,
      translation: translation.isEmpty ? this.translation : translation,
      pronunciation: pronunciation.isEmpty ? '발음' : pronunciation,
    );
  }

  @override
  Future<WordSuggestion> suggestWord({
    required String language,
    required String word,
    String meaning = '',
    List<String> existingExamples = const [],
    int count = 1,
  }) async {
    calls.add('$language:$word');
    if (quota) throw const SentenceAssistQuotaExceeded();
    return WordSuggestion(
      translation: translation,
      pronunciation: pronunciation,
      examples: examples,
    );
  }
}

Future<void> openAddSheet(WidgetTester tester, FakeAssist assist) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: AddWordSheet(accountId: 'guest', language: '영어', assist: assist),
    ),
  ));
  await tester.pump();
}

Future<void> openWordTab(WidgetTester tester) async {
  tester.view.physicalSize = const Size(440, 956);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: const Scaffold(body: WordCollectionPreview()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  _reviewProgressTests();

  testWidgets('유의어를 적어 저장하면 상세에 칩으로 보인다', (tester) async {
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('add-word')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('word-input')), 'huge');
    // 칸이 바닥의 저장 줄 아래에 깔리면 enterText가 앞 칸에 적는다.
    await tester.ensureVisible(find.byKey(const ValueKey('add-synonym')));
    await tester.pumpAndSettle();
    // 쉼표 대신 '추가'로 하나씩 넣는다(5차, 사용자 요청).
    await tester.enterText(find.byKey(const ValueKey('word-synonyms')), 'big');
    await tester.tap(find.byKey(const ValueKey('add-synonym')));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('word-synonyms')), 'large');
    await tester.tap(find.byKey(const ValueKey('add-synonym')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('save-word')));
    await tester.tap(find.byKey(const ValueKey('save-word')));
    await tester.pumpAndSettle();

    expect((await MyWordStore.load('guest')).single.synonyms, ['big', 'large']);

    await tester.tap(find.text('huge'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('word-detail-synonyms')), findsOneWidget);
    expect(find.text('big'), findsOneWidget);
    expect(find.text('large'), findsOneWidget);
  });

  testWidgets('상세에서 유의어를 나중에 적을 수 있다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'huge');
    await openWordTab(tester);
    await tester.tap(find.text('huge'));
    await tester.pumpAndSettle();

    // 아직 없으면 머리째 없다. 전에는 '유의어 / 아직 적지 않았어요'가 뜻·발음의
    // 같은 말과 함께 세 줄 겹쳤다(12-28). 뜻 줄 하나만 그 말을 한다.
    expect(find.text('유의어'), findsNothing);
    expect(find.text('아직 적지 않았어요'), findsNothing);
    expect(find.text('발음을 아직 적지 않았어요'), findsNothing);
    expect(find.text('뜻을 아직 적지 않았어요'), findsOneWidget);
    // 469부터 뜻·발음·유의어·예문을 '고치기' 한 창에서 손본다.
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const ValueKey('edit-word-synonym-input')), 'big');
    await tester.tap(find.byKey(const ValueKey('edit-word-synonym-add')));
    await tester.pump();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-synonym-input')), 'large');
    await tester.tap(find.byKey(const ValueKey('edit-word-synonym-add')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();

    expect((await MyWordStore.load('guest')).single.synonyms, ['big', 'large']);
    expect(find.text('big'), findsOneWidget);
    expect(find.text('large'), findsOneWidget);
    // 적고 나면 머리와 칩이 나온다.
    expect(find.text('유의어'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-detail-synonyms')), findsOneWidget);
  });

  testWidgets('웹에서 찾기는 단어를 적어야 켜진다', (tester) async {
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('add-word')));
    await tester.pumpAndSettle();

    // 단어가 비었으면 단추를 흐리게 둔다(2026-12-09, 사용자 요청 - 채우기
    // 단추와 같다). 눌러도 웹 화면을 열지 않는다.
    ButtonStyleButton search() => tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('search-word-web')));
    expect(search().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('search-word-web')));
    await tester.pumpAndSettle();
    expect(find.byType(WebDocumentScreen), findsNothing);
    // 시트는 그대로 열려 있다.
    expect(find.byKey(const ValueKey('word-input')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('word-input')), 'bold');
    await tester.pump();
    expect(search().onPressed, isNotNull);
  });

  testWidgets('유의어가 없으면 상세에 그 칸을 두지 않는다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'slowly');
    await openWordTab(tester);
    await tester.tap(find.text('slowly'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('word-detail-synonyms')), findsNothing);
  });

  testWidgets('단어가 비면 저장이 꺼진 까닭을 버튼 아래에 적는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await openAddSheet(tester, FakeAssist());

    final save = find.byKey(const ValueKey('save-word'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text(addWordNeedsWordHint), findsNothing,
        reason: '아직 아무것도 안 적었으면 열린 칸 이름이 말해 준다');

    // 뜻만 적어 두면 왜 꺼져 있는지 말한다.
    await tester.enterText(
        find.byKey(const ValueKey('word-meaning')), '미묘한 차이');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text(addWordNeedsWordHint), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.pump();

    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(find.text(addWordNeedsWordHint), findsNothing,
        reason: '적고 나면 안내가 사라진다');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MyWordStore.cloud = null;
  });

  testWidgets('뜻이 비어 있는 단어도 상세에서 뜻을 적을 수 있다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어',
        word: 'slowly',
        example: 'Could you speak more slowly?');
    await openWordTab(tester);

    await tester.tap(find.text('slowly'));
    await tester.pumpAndSettle();
    expect(find.text('뜻을 아직 적지 않았어요'), findsOneWidget);

    // 전에는 '단어 지우기'뿐이라, 뜻을 안 적고 저장하면 지우고 다시 넣는
    // 수밖에 없었다.
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-meaning-input')), '천천히');
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();

    expect(find.text('천천히'), findsWidgets);
    expect(find.text('뜻을 아직 적지 않았어요'), findsNothing);
    expect((await MyWordStore.load('guest')).single.meaning, '천천히');
  });

  // 뜻을 비운 채 담은 사람(손님 눈 목록 36 '게2', 12-26). 전에는 목록에 표시가 없고
  // 모아 볼 길도 없어, 단어가 많으면 뜻을 채울 단어를 찾을 수 없었다.
  testWidgets("뜻 없는 단어는 줄에 표시되고 '뜻 없음'으로 모아 채운다", (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'night');
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);
    final chip = find.widgetWithText(ChoiceChip, '뜻 없음');
    expect(chip, findsOneWidget);
    expect(find.text('뜻 없음'), findsNWidgets(2), reason: '칩과 night 줄');

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('night'), findsOneWidget);
    expect(find.text('subtle'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);

    await tester.tap(find.text('night'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-meaning-input')), '밤');
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // 다 채우면 비고, 전체로 돌아가면 칩도 없어진다.
    expect(find.text(wordFilterEmptyText), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('word-filter-clear')));
    await tester.pumpAndSettle();
    expect(find.text('밤'), findsOneWidget);
    expect(find.text('뜻 없음'), findsNothing);
  });

  testWidgets("뜻 없는 단어가 없는 언어로 바꾸면 '전체'로 돌아간다", (tester) async {
    addTearDown(() => AppConfig.homeLanguage = '영어');
    await MyWordStore.add('guest', language: '영어', word: 'night');
    await MyWordStore.add('guest', language: '일본어', word: '夜', meaning: '밤');
    await openWordTab(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '뜻 없음'));
    await tester.pumpAndSettle();

    AppConfig.homeLanguage = '일본어';
    await tester.pumpAndSettle();
    expect(find.text('夜'), findsOneWidget);
    expect(find.text('뜻 없음'), findsNothing);
  });

  testWidgets('모두 뜻이 있으면 칩을 두지 않는다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);
    expect(find.text('뜻 없음'), findsNothing);
  });

  testWidgets('복습에서 만난 뜻 없는 단어는 그 자리에서 뜻을 적는다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'night');
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('review-write-meaning')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-meaning-input')), '밤');
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();

    // 보던 단어 그대로, 적은 뜻이 보이고 이어서 답한다.
    expect(find.byKey(const ValueKey('review-word')), findsOneWidget);
    expect(find.byKey(const ValueKey('review-write-meaning')), findsNothing);
    expect(find.text('밤'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
    expect(find.text('오늘 복습을 마쳤어요'), findsOneWidget);
    expect((await MyWordStore.load('guest')).single.meaning, '밤');
  });

  testWidgets('고치기 한 창에서 뜻·발음을 함께 바꾼다(5차 469)', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'nuance', meaning: '미묘한 차이');
    await openWordTab(tester);

    await tester.tap(find.text('nuance'));
    await tester.pumpAndSettle();
    // 항목마다 단추가 서 있던 것을 '고치기' 하나로 모았다.
    expect(find.byKey(const ValueKey('edit-word')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('edit-word')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-meaning-input')), '뉘앙스');
    await tester.enterText(
        find.byKey(const ValueKey('edit-word-pronunciation-input')), '뉘앙스');
    await tester.tap(find.byKey(const ValueKey('edit-word-save')));
    await tester.pumpAndSettle();

    final saved = (await MyWordStore.load('guest')).single;
    expect(saved.meaning, '뉘앙스');
    expect(saved.pronunciation, '뉘앙스');
  });

  testWidgets('단어가 없으면 빈 화면과 단어 추가를 보여주고 예시 데이터는 없다', (tester) async {
    await openWordTab(tester);
    expect(find.text('아직 모은 단어가 없어요'), findsOneWidget);
    expect(find.text('hesitate'), findsNothing);
    expect(find.textContaining('예시 화면'), findsNothing);
    expect(find.byKey(const ValueKey('word-review-deck')), findsNothing);
  });

  // 단어 칸에 긴 구를 넣으면 목록의 줄이 끝없이 늘었다(에뮬레이터, 12-28).
  testWidgets('긴 단어는 목록에서 두 줄까지만 보인다', (tester) async {
    // 단어는 80자까지 들어간다(wordMaxLength).
    final long = List.filled(8, 'longword').join(' ');
    await MyWordStore.add('guest', language: '영어', word: long, meaning: '긴 말');
    await openWordTab(tester);

    final text = tester.widget<Text>(find.text(long));
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
  });

  testWidgets('단어를 직접 추가하면 목록과 오늘 복습에 나온다', (tester) async {
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('add-word')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('save-word')))
            .onPressed,
        isNull);
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.enterText(
        find.byKey(const ValueKey('word-meaning')), '미묘한 차이');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-word')));
    await tester.pumpAndSettle();
    expect(find.text('nuance'), findsOneWidget);
    expect(find.text('미묘한 차이'), findsOneWidget);
    // 맨 위 카드는 없앴다(사용자 요청 2026-12-01). 덱이 그 자리를 맡는다 -
    // 목록을 내려가도 따라오고, 개수를 숫자와 두께로 함께 말한다.
    expect(find.byKey(const ValueKey('word-review-deck')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-review-deck')),
            matching: find.text('1')),
        findsOneWidget);
    // 복습 전 단어는 문장처럼 등급 Lv.1로 적는다(사용자 요청 2026-12-03.
    // 전에는 '복습 전'이라는 글과 점 다섯 개였다).
    expect(find.text('Lv.1 낯선'), findsOneWidget);
    expect(find.text('복습 전'), findsNothing);
    expect((await MyWordStore.load('guest')).single.word, 'nuance');
  });

  testWidgets('복습에서 알아요를 누르면 오늘 복습에서 빠진다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-word')), findsOneWidget);
    // 뜻을 보기 전에는 다시/알아요를 고를 수 없다.
    expect(find.byKey(const ValueKey('review-known')), findsNothing);
    expect(find.byKey(const ValueKey('review-again')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    expect(find.text('미묘한'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
    expect(find.text('오늘 복습을 마쳤어요'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finish-word-review')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-review-deck')), findsNothing);
    // 한 단계 올라간 것이 목록에도 등급으로 보인다.
    expect(find.text('Lv.2 익숙한'), findsOneWidget);
    final reviews = await WordReviewStore.loadAll('guest');
    expect(reviews.values.single.step, 1);
  });

  testWidgets('단어 상세에도 복습 단계가 보인다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);
    // 한 번 '알아요'로 골라 1단계로 올린다.
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finish-word-review')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('subtle'));
    await tester.pumpAndSettle();
    // 목록과 같은 등급을 뱃지·막대로 적는다(사용자 요청 2026-12-03).
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-detail-grade')),
            matching: find.text('등급 Lv.2 · 익숙한')),
        findsOneWidget);
    expect(find.textContaining('복습에서 1번 연달아 맞혔어요'), findsOneWidget);
    final meta =
        tester.widget<Text>(find.byKey(const ValueKey('word-detail-meta')));
    expect(meta.data, isNot(contains('복습 1단계')),
        reason: '등급과 단계를 두 숫자로 적지 않는다');
  });

  // 한 번도 복습 안 한 단어인데 기한이 있으면, 상세에서 '복습 전'이 통째로
  // 사라졌다. 목록 줄은 '복습 전 · 오늘 다시'라고 하는데 상세는 '오늘
  // 복습할 단어'뿐이었다(5차 482).
  testWidgets('복습 전 단어도 상세에 단계를 적는다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);

    await tester.tap(find.text('subtle'));
    await tester.pumpAndSettle();
    // 복습 전 단어도 상세에 등급(Lv.1)과 오를 길을 적는다.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-detail-grade')),
            matching: find.text('등급 Lv.1 · 낯선')),
        findsOneWidget);
    expect(find.text('복습에서 맞히면 한 단계씩 올라요'), findsOneWidget);
    final meta =
        tester.widget<Text>(find.byKey(const ValueKey('word-detail-meta')));
    expect(meta.data, contains('오늘 복습할 단어'));
  });

  testWidgets('복습 중에 닫기로 그만둘 수 있고 고른 답은 남는다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await MyWordStore.add('guest',
        language: '영어', word: 'vivid', meaning: '생생한');
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();

    // 첫 단어만 '알아요'로 고르고 닫는다.
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('close-word-review')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('review-word')), findsNothing);
    final reviews = await WordReviewStore.loadAll('guest');
    expect(reviews.values.where((r) => r.step == 1).length, 1);
    // 남은 한 개는 아직 오늘 복습에 있다.
    expect(find.byKey(const ValueKey('word-review-deck')), findsOneWidget);
  });

  testWidgets("'다시' 고른 단어는 창을 닫지 않고 한 번 더 본다", (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await MyWordStore.add('guest',
        language: '영어', word: 'linger', meaning: '머무르다');
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();
    // 들어오는 줄이 '단어 복습'이고 문장 쪽 창은 '오늘 문장 복습'이다. 여기만
    // '오늘 복습'이었다(에뮬레이터, 12-28).
    expect(find.text('오늘 단어 복습'), findsOneWidget);
    expect(find.text('오늘 복습'), findsNothing);

    // 하나는 '다시', 하나는 '알아요'.
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-again')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();

    expect(find.text('오늘 복습을 마쳤어요'), findsOneWidget);
    expect(find.text('알아요 1개 · 다시 1개'), findsOneWidget);

    // 전에는 '다시'를 골라도 창을 닫고 '시작'을 다시 눌러야 그 단어를
    // 또 볼 수 있었다.
    await tester.tap(find.byKey(const ValueKey('review-again-round')));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-word')), findsOneWidget);
    // 두 바퀴째인 것을 제목이 말해 준다. 전에는 '오늘 복습 1 / 1'이라
    // 처음부터 다시 도는 것처럼 보였다(5차).
    expect(find.text("'다시' 고른 단어"), findsOneWidget);
    expect(find.text('오늘 단어 복습'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();
    expect(find.text('알아요 1개 · 다시 0개'), findsOneWidget);
    expect(find.text('다시 본 단어까지 끝냈어요'), findsOneWidget);
    expect(find.byKey(const ValueKey('review-again-round')), findsNothing);
  });

  testWidgets('모두 알아요면 한 번 더 버튼이 없다', (tester) async {
    await MyWordStore.add('guest',
        language: '영어', word: 'subtle', meaning: '미묘한');
    await openWordTab(tester);
    await tester.tap(find.byKey(const ValueKey('word-review-deck')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reveal-word')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('review-known')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('review-again-round')), findsNothing);
    expect(find.byKey(const ValueKey('finish-word-review')), findsOneWidget);
  });

  testWidgets('단어 상세에서 지우면 목록에서 사라진다', (tester) async {
    await MyWordStore.add('guest', language: '영어', word: 'figure out');
    await openWordTab(tester);
    await tester.tap(find.text('figure out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-word')));
    await tester.pumpAndSettle();
    // 되돌릴 수 없어서 한 번 묻는다(5차 401).
    expect(find.byKey(const ValueKey('delete-word-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('delete-word-ok')));
    await tester.pumpAndSettle();
    expect(find.text('figure out'), findsNothing);
    expect(await MyWordStore.load('guest'), isEmpty);
  });

  testWidgets('뜻 채우기는 단어를 적어야 누를 수 있고 서버 뜻으로 채운다', (tester) async {
    final assist = FakeAssist();
    await openAddSheet(tester, assist);
    final fill = find.byKey(const ValueKey('fill-word-meaning'));
    // 222에서 입력칸 안의 아이콘을 이름 있는 버튼으로 바꿨다.
    // 472에서 예문 채우기를 떼어 내 단추가 둘이 됐다. 이것은 뜻·발음 쪽.
    // 단어 추가 시트는 낱말도 만들 수 있어 문장 쪽과 같은 이름을 쓴다
    // (5차 558). 고치기 시트는 낱말이 고정이라 '뜻·발음 생성' 그대로다.
    expect(find.text(fillBasicsLabel), findsOneWidget);
    expect(find.text(wordFillExamplesLabel), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(fill).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.pump();
    await tester.tap(fill);
    await tester.pumpAndSettle();
    expect(assist.calls, ['영어:nuance']);
    expect(find.text('미묘한 차이'), findsOneWidget);
  });

  testWidgets('단어가 없으면 단추만 흐리고 까닭은 적지 않는다(2026-12-09)', (tester) async {
    await openAddSheet(tester, FakeAssist());
    await tester.pumpAndSettle();

    // 전에는 '단어를 적으면 채울 수 있어요'를 적었다(5차 474). 써 보면 아는
    // 것이라 뺐다(2026-12-09, 사용자 요청).
    expect(find.text(wordFillNeedsWordHint), findsNothing);
    expect(find.byKey(const ValueKey('word-autofill-hint')), findsNothing);
    expect(find.byKey(const ValueKey('word-examples-hint')), findsNothing);
    for (final key in ['fill-word-meaning', 'fill-word-examples']) {
      final button =
          tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      expect(button.onPressed, isNull, reason: key);
    }

    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.pump();

    // 적고 나면 단추가 켜진다. 할 일을 풀어 적는 말은 뺐다(2026-12-09,
    // 사용자 요청).
    for (final key in ['fill-word-meaning', 'fill-word-examples']) {
      final button =
          tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key)));
      expect(button.onPressed, isNotNull, reason: key);
    }
    expect(find.text(wordFillNeedsWordHint), findsNothing);
    expect(find.text(wordFillBasicsHint), findsNothing);
    expect(find.text(wordFillExamplesHint), findsNothing);
  });

  // 두 한도를 시트 머리 오른쪽에 나란히 적는다(5차 558, 사용자 요청).
  testWidgets('남은 횟수를 머리에 두 쌍으로 적는다', (tester) async {
    await openAddSheet(tester, FakeAssist());
    await tester.pumpAndSettle();
    // FakeAssist는 하루 3회 중 2회가 남았다고 말한다.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-assist-usage')),
            matching: find.text('1/3')),
        findsOneWidget);
    // 예문 한도는 모른다고 말하므로 자리만 둔다.
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-examples-usage')),
            matching: find.text('—')),
        findsOneWidget);
  });

  // 하루치를 다 써도 사 둔 몫이 남아 있으면 더 쓸 수 있다. 좁은 자리라
  // '+N'을 따로 적지 않고 분모에 합친다(5차 561, 사용자 요청).
  testWidgets('사 둔 몫은 분모에 합쳐 적는다', (tester) async {
    await openAddSheet(tester, FakeAssist(dayLeft: 0, assistCredits: 5));
    await tester.pumpAndSettle();

    expect(
        find.descendant(
            of: find.byKey(const ValueKey('word-assist-usage')),
            matching: find.text('3/8')),
        findsOneWidget);
  });

  test('횟수를 모르면 확인 중, 못 받아오면 아무 말도 안 한다', () {
    expect(wordAssistUsageLabel(used: null, limit: 3), '횟수 확인 중…');
    expect(wordAssistUsageLabel(used: 2, limit: 3), '오늘 2/3번 사용');
    expect(wordAssistUsageLabel(used: null, limit: null, failed: true), '');
  });

  // 전에는 단추가 켜진 채였고 누른 뒤에야 까닭을 적었다. 이제 채울 자리가
  // 없으면 단추를 끄고 누르기 전부터 적는다(368에서 '누른 뒤에 적는'
  // 것까지는 고쳤다).
  testWidgets('뜻과 발음이 다 차 있으면 단추를 끄고 까닭을 적는다', (tester) async {
    final assist = FakeAssist();
    await openAddSheet(tester, assist);
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('fill-word-meaning')))
          .onPressed,
      isNotNull,
      reason: '단어만 적었을 때는 켜져야 한다',
    );

    await tester.enterText(find.byKey(const ValueKey('word-meaning')), '내 뜻');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('fill-word-meaning')))
          .onPressed,
      isNotNull,
      reason: '발음이 비었으니 그것을 채워 준다',
    );

    await tester.enterText(
        find.byKey(const ValueKey('word-pronunciation')), '내 발음');
    await tester.pump();

    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('fill-word-meaning')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('word-autofill-hint')))
          .data,
      wordFillBasicsDoneHint,
    );
    expect(assist.calls, isEmpty);
    expect(find.text('내 뜻'), findsOneWidget);
  });

  testWidgets('뜻이 비어 있을 때 횟수를 다 썼으면 그렇게 안내한다', (tester) async {
    final assist = FakeAssist(quota: true);
    await openAddSheet(tester, assist);
    await tester.enterText(find.byKey(const ValueKey('word-input')), 'nuance');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('fill-word-meaning')));
    await tester.pumpAndSettle();
    expect(assist.calls, ['영어:nuance']);
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('word-fill-note'))).data,
        contains('오늘 자동 채우기를 모두 썼어요'));
  });

  test('다음 복습 안내는 달력 날짜로 센다', () {
    final lateNight = DateTime(2026, 11, 14, 23);
    // 기한 글은 기한만 말한다. 기한이 없으면 목록처럼 오늘로 본다(5차 482).
    expect(wordDueLabel(null, lateNight), '오늘 복습할 단어');
    expect(wordReviewStepLabel(0), '복습 전');
    expect(wordReviewStepLabel(2), '복습 2단계');
    expect(wordDueLabel(DateTime(2026, 11, 15), lateNight), '내일 복습');
    expect(wordDueLabel(DateTime(2026, 11, 14), lateNight), '오늘 복습할 단어');
    final morning = DateTime(2026, 11, 14, 10);
    expect(wordDueLabel(DateTime(2026, 11, 16), morning), '2일 뒤 복습');
    expect(wordDueLabel(DateTime(2026, 11, 10), morning), '오늘 복습할 단어');
  });
}

void _reviewProgressTests() {
  group('복습 진행 막대', () {
    test('머리말 숫자와 같은 몫을 채운다', () {
      // '1 / 3'이면 1/3만큼. 전에는 끝낸 개수를 써서 첫 단어에서 0이었다.
      expect(wordReviewProgress(index: 0, total: 3), closeTo(1 / 3, 1e-9));
      expect(wordReviewProgress(index: 1, total: 3), closeTo(2 / 3, 1e-9));
      expect(wordReviewProgress(index: 2, total: 3), 1);
    });

    test('다 끝내도 넘치지 않는다', () {
      expect(wordReviewProgress(index: 3, total: 3), 1);
      expect(wordReviewProgress(index: 99, total: 3), 1);
    });

    test('볼 단어가 없으면 가득 찬 것으로 둔다', () {
      expect(wordReviewProgress(index: 0, total: 0), 1);
    });
  });
}
