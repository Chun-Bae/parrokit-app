// 발음이 비어 있는 일본어·중국어 문장(손님 눈 목록 24 '서2', 12-25).
//
// 둘러보기에서 저장하면 발음이 빠지던 때(12-25에 고침)가 있어, 발음 없이 저장된
// 문장이 남아 있다. 상세에는 빈 줄만 있고 채울 길이 안 보였다.
//
// 실행: flutter test test/features/collection/sentence_pronunciation_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

void main() {
  const add = ValueKey('add-pronunciation');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<void> openDetails(WidgetTester tester,
      {String language = '일본어',
      String pronunciation = '',
      bool saved = true}) async {
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    unawaited(showSentenceDetails(
      page,
      accountId: 'guest',
      saved: saved,
      sentence: DefaultConversationSentence(
        id: 's1',
        language: language,
        text: language == '영어' ? 'Hello there!' : '駅はどこですか?',
        translation: '뜻',
        pronunciation: pronunciation,
        topic: '여행',
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('발음이 비면 추가 단추가 있고, 누르면 발음 칸에서 시작한다', (tester) async {
    await openDetails(tester);
    await tester.tap(find.byKey(add));
    await tester.pumpAndSettle();
    expect(find.text('문장 고치기'), findsOneWidget);
    bool focused(String key) => tester
        .state<EditableTextState>(find.descendant(
            of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)))
        .widget
        .focusNode
        .hasFocus;
    expect(focused('edit-sentence-pron'), isTrue);
    expect(focused('edit-sentence-text'), isFalse);
  });

  // 문장 추가 창은 원문 → 뜻 → 발음인데 고치기 창만 문장 → 발음 → 뜻이었고,
  // 첫 칸 이름도 '문장 *'으로 달랐다(에뮬레이터, 12-28). 단어 창도 단어 → 뜻 →
  // 발음이다.
  testWidgets('고치기 창의 칸 차례와 이름이 추가 창과 같다', (tester) async {
    await openDetails(tester);
    await tester.tap(find.byKey(add));
    await tester.pumpAndSettle();

    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
    expect(top('edit-sentence-text'), lessThan(top('edit-sentence-meaning')));
    expect(top('edit-sentence-meaning'), lessThan(top('edit-sentence-pron')));
    expect(find.text('원문 *'), findsOneWidget);
    expect(find.text('문장 *'), findsNothing);

    TextField field(String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key)));
    // 자판의 다음으로 원문 → 뜻 → 발음까지 가고, 발음에서 끝난다.
    expect(field('edit-sentence-text').textInputAction, TextInputAction.next);
    expect(
        field('edit-sentence-meaning').textInputAction, TextInputAction.next);
    expect(field('edit-sentence-pron').textInputAction, TextInputAction.done);
  });

  testWidgets('발음이 있거나 영어거나 남의 문장이면 단추가 없다', (tester) async {
    await openDetails(tester, pronunciation: '에키와 도코데스카');
    expect(find.text('에키와 도코데스카'), findsOneWidget);
    expect(find.byKey(add), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());

    await openDetails(tester, language: '영어');
    expect(find.byKey(add), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());

    await openDetails(tester, saved: false);
    expect(find.byKey(add), findsNothing);
  });

  // 더보기의 '발음 보기'(목록 45 '초3', 12-27).
  testWidgets("'발음 보기'를 끄면 발음도 추가 단추도 없고, 켜면 바로 돌아온다", (tester) async {
    addTearDown(() => AppConfig.showPronunciation.value = true);
    AppConfig.showPronunciation.value = false;
    await openDetails(tester, pronunciation: '에키와 도코데스카');
    expect(find.text('駅はどこですか?'), findsWidgets);
    expect(find.text('에키와 도코데스카'), findsNothing);
    AppConfig.showPronunciation.value = true;
    await tester.pumpAndSettle();
    expect(find.text('에키와 도코데스카'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());

    AppConfig.showPronunciation.value = false;
    await openDetails(tester);
    expect(find.byKey(add), findsNothing);
  });

  testWidgets("'발음 보기'를 끄면 단어 상세와 복습의 뜻에도 발음이 없다", (tester) async {
    addTearDown(() => AppConfig.showPronunciation.value = true);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: Builder(builder: (context) {
        page = context;
        return const SizedBox.expand();
      })),
    ));
    unawaited(showWordDetails(page,
        accountId: 'guest',
        word: MyWord(
            id: 'w1',
            word: '駅',
            meaning: '역',
            pronunciation: '에키',
            example: '',
            language: '일본어')));
    await tester.pumpAndSettle();
    expect(find.text('에키'), findsOneWidget);
    AppConfig.showPronunciation.value = false;
    await tester.pumpAndSettle();
    expect(find.text('에키'), findsNothing);
    expect(find.text('역'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());

    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceReviewSheet(accountId: 'guest', sentences: const [
      DefaultConversationSentence(
          id: 's1',
          language: '일본어',
          text: '駅です',
          translation: '역이에요',
          pronunciation: '에키데스',
          topic: '여행')
    ]))));
    await tester.tap(find.byKey(const ValueKey('reveal-sentence')));
    await tester.pump();
    expect(find.text('역이에요'), findsOneWidget);
    expect(find.text('에키데스'), findsNothing);
    AppConfig.showPronunciation.value = true;
    await tester.pump();
    expect(find.text('에키데스'), findsOneWidget);
  });

  // '하2'에서 고친 것. 보관함 쪽 저장은 발음을 빠뜨렸다.
  testWidgets('둘러보기에서 저장하면 발음도 따라온다', (tester) async {
    final firestore = FakeFirebaseFirestore();
    await seedSentence(
      firestore,
      'my-seed',
      ownerId: 'mina',
      authorName: 'Mina',
      language: '영어',
      text: 'Could I get this to go?',
      translation: '이거 포장해 주실 수 있나요?',
      pronunciation: '쿠드 아이 겟 디스 투 고',
      topic: '카페',
      visibility: 'public',
    );
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
                repository:
                    FirestoreSharedSentenceRepository(firestore: firestore),
                exploreOnly: true))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('내 문장에 저장').first);
    await tester.pumpAndSettle();
    final mine = await MySentenceStore.load('guest');
    expect(mine.single.pronunciation, '쿠드 아이 겟 디스 투 고');
  });
}
