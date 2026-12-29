// 문장 복습 창(사용자 요청 2026-12-02: "문장도 단어처럼 복습").
//
// 실행: flutter test test/features/collection/sentence_review_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/sentence_review_store.dart';
import 'package:parrokit/core/content/word_review_store.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'package:shared_preferences/shared_preferences.dart';

DefaultConversationSentence _s(String id, {String translation = ''}) =>
    DefaultConversationSentence(
        id: id,
        language: '영어',
        text: 'Sentence $id',
        translation: translation,
        pronunciation: '',
        topic: '일상');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // 소리 버튼(SpeakControls)이 TTS를 멈추고 설정한다. 테스트에서는 받아만 둔다.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<void> pump(
      WidgetTester tester, List<DefaultConversationSentence> sentences) async {
    // 창은 늘 높이가 정해진 곳(바닥 창·가운데 창)에 뜬다. 테스트도 그렇게 둔다.
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Align(
                alignment: Alignment.topCenter,
                child: SentenceReviewSheet(
                    accountId: 'guest', sentences: sentences)))));
    await tester.pump();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }

  testWidgets('뜻은 보기를 누른 뒤에만, 답은 뜻을 본 뒤에만', (tester) async {
    await pump(tester, [_s('a', translation: '뜻 a')]);
    expect(find.text('Sentence a'), findsOneWidget);
    expect(find.text('뜻 a'), findsNothing);
    expect(find.byKey(const ValueKey('sentence-review-known')), findsNothing);
    await tapKey(tester, 'reveal-sentence');
    expect(find.text('뜻 a'), findsOneWidget);
    // 고르기 전에 다음에 나올 날을 적는다(단어와 같은 규칙).
    expect(
        find.byKey(const ValueKey('sentence-review-next-알아요')), findsOneWidget);
    expect(find.text('내일'), findsOneWidget);
  });

  testWidgets('답하면 기록하고 다음 문장으로, 다 하면 마친 화면', (tester) async {
    await pump(tester, [_s('a'), _s('b')]);
    await tapKey(tester, 'reveal-sentence');
    await tapKey(tester, 'sentence-review-known');
    expect(find.text('Sentence b'), findsOneWidget);
    await tapKey(tester, 'reveal-sentence');
    await tapKey(tester, 'sentence-review-easy');
    expect(find.byKey(const ValueKey('sentence-review-done')), findsOneWidget);
    // 첫 바퀴를 마치면 '오늘 문장 복습을 마쳤어요'(정리 잡 반복 823 - 바퀴별
    // 글을 아무도 안 봐서 `round == 0`을 뒤집어도 통과했다).
    expect(find.text('오늘 문장 복습을 마쳤어요'), findsOneWidget);
    expect(find.text('알아요 2개'), findsOneWidget);

    final saved =
        await tester.runAsync(() => SentenceReviewStore.loadAll('guest'));
    expect(saved!.keys.toSet(), {'a', 'b'});
    expect(saved['b']!.intervalDays, WordReviewStore.easyFirstInterval);
  });

  testWidgets("'다시' 고른 문장만 한 번 더 돈다", (tester) async {
    await pump(tester, [_s('a'), _s('b')]);
    await tapKey(tester, 'reveal-sentence');
    await tapKey(tester, 'sentence-review-again');
    await tapKey(tester, 'reveal-sentence');
    await tapKey(tester, 'sentence-review-known');
    expect(find.text('2개를 다 봤어요'), findsOneWidget);
    expect(find.text('알아요 1개'), findsOneWidget);
    await tapKey(tester, 'sentence-review-again-round');
    expect(find.text("'다시' 고른 문장"), findsOneWidget);
    expect(find.text('Sentence a'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    // '다시' 바퀴를 마치면 그 바퀴의 글로 맺는다.
    await tapKey(tester, 'reveal-sentence');
    await tapKey(tester, 'sentence-review-known');
    expect(find.text('다시 본 문장까지 끝냈어요'), findsOneWidget);
    expect(find.text('오늘 문장 복습을 마쳤어요'), findsNothing);
  });

  // 화면 읽기는 단추 셋을 다 읽은 뒤에야 '오늘, 내일, 4일 뒤'를 읽었다. 어느
  // 단추의 날인지 알 수 없었다(손님 눈 목록 3 '머', 12-24).
  testWidgets('답 단추는 언제 다시 나오는지와 함께 한 마디로 읽히고 눌린다', (tester) async {
    await pump(tester, [_s('a', translation: '뜻 a'), _s('b')]);
    await tapKey(tester, 'reveal-sentence');

    for (final label in ['다시', '알아요', '쉬워요']) {
      final next = tester
          .widget<Text>(find.byKey(ValueKey('sentence-review-next-$label')))
          .data!;
      expect(find.semantics.byLabel('$label, $next'), findsOne,
          reason: '$label 단추와 "$next"가 한 마디다');
    }

    tester.semantics.tap(find.semantics.byLabel(RegExp('^알아요')));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(find.text('Sentence b'), findsOneWidget);
  });

  testWidgets('덱은 문장 이름으로 읽히고 0개면 없다', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      WordReviewDeck(
          count: 3,
          noun: '문장',
          deckKey: const ValueKey('sentence-review-deck'),
          onTap: () {}),
      WordReviewDeck(count: 0, noun: '문장', onTap: () {}),
    ]))));
    expect(
        find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.label == '오늘 다시 볼 문장 3개'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('sentence-review-deck')), findsOneWidget);
    expect(find.byKey(const ValueKey('word-review-deck')), findsNothing);
    // 카드에 보이는 글도 '문장'이다. 전에는 화면 읽기 이름만 바뀌고 카드에는
    // '단어'가 그대로 적혀 있었다(2026-12-03).
    expect(find.text('문장'), findsOneWidget);
    expect(find.text('단어'), findsNothing);
  });

  // 문장은 200자까지 적을 수 있다. 창 안이 내려가지 않아, 작은 폰에서 아주 긴
  // 문장이면 답 단추가 화면 밖으로 밀렸다(손님 눈 목록 8 '구', 12-24).
  testWidgets('작은 폰에서 아주 긴 문장도 답 단추가 화면 안에 있다', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final long = DefaultConversationSentence(
        id: 'long',
        language: '영어',
        text: List.filled(28, 'longer').join(' '), // 195자(200자까지 적는다)
        translation: List.filled(20, '긴 뜻').join(' '),
        pronunciation: '',
        topic: '일상');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => openSentenceReview(context,
                        accountId: 'guest', due: [long]),
                    child: const Text('열기'))))));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '뜻을 보기 전');

    await tapKey(tester, 'reveal-sentence');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '뜻을 본 뒤');
    final known =
        tester.getRect(find.byKey(const ValueKey('sentence-review-known')));
    expect(known.bottom, lessThanOrEqualTo(640));
    expect(known.top, greaterThan(0));
    // 문장은 다 읽을 수 있다(잘라 버리지 않는다).
    expect(find.text(long.text), findsOneWidget);
  });

  // '글자 가리기'와 '순서 맞추기' 칩이 있었다. 복습은 보고 떠올리고 답하는 것만
  // 둔다(사용자 요청 12-28).
  testWidgets('연습 방법을 고르는 칩이 없다', (tester) async {
    await pump(tester, [_s('a')]);
    expect(find.byType(FilterChip), findsNothing);
  });

  // '뜻 보기' 자리에 '알아요'가 들어선다. 빠르게 두 번 누르면 뜻을 보기도 전에
  // 답이 적히고 다음 문장으로 넘어갔다(손님 눈 목록 24 '버2', 12-25).
  // 답 단추 아래의 '내일' 글만큼 창이 자라, 누를 때마다 읽던 문장이 위로 튀었다.
  testWidgets('뜻을 펼쳐도 창 높이와 단추 자리가 그대로다', (tester) async {
    await pump(tester, [_s('a', translation: '뜻 a')]);
    final sheet = tester.getSize(find.byType(SentenceReviewSheet));
    final button =
        tester.getRect(find.byKey(const ValueKey('reveal-sentence')));
    await tapKey(tester, 'reveal-sentence');
    expect(tester.getSize(find.byType(SentenceReviewSheet)), sheet);
    final answer =
        tester.getRect(find.byKey(const ValueKey('sentence-review-again')));
    expect((answer.top, answer.bottom), (button.top, button.bottom));
  });

  testWidgets('뜻 보기를 두 번 눌러도 답을 적지 않는다', (tester) async {
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => SecondTapGuard(child: child!),
        home: Scaffold(
            body: Align(
                alignment: Alignment.topCenter,
                child: SentenceReviewSheet(accountId: 'guest', sentences: [
                  _s('a', translation: '뜻 a'),
                  _s('b', translation: '뜻 b'),
                ])))));
    await tester.pump();
    final at = tester.getCenter(find.byKey(const ValueKey('reveal-sentence')));
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(at);
    await tester.pump();
    expect(find.text('뜻 a'), findsOneWidget);
    expect(find.text('Sentence b'), findsNothing);

    // 잠깐 뒤에 누른 것은 듣는다.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(at);
    await tester.pump();
    expect(find.text('Sentence b'), findsOneWidget);
  });
}
