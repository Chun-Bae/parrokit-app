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
    expect(find.text('알아요 2개 · 다시 0개'), findsOneWidget);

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
    expect(find.text('알아요 1개 · 다시 1개'), findsOneWidget);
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

  // 글자를 보지 않고 소리만 듣고 떠올릴 길이 없었다(손님 눈 목록 45 '조3',
  // 12-27).
  group('글자 가리기', () {
    late List<String> spoken;

    setUp(() {
      spoken = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('flutter_tts'),
              (call) async {
        if (call.method == 'isLanguageAvailable') return true;
        if (call.method == 'speak') {
          final said = call.arguments;
          spoken.add('${said is Map ? said['text'] : said}');
        }
        return 1;
      });
    });

    testWidgets('켜면 문장이 가려지고 소리가 나고, 뜻을 보면 문장도 보인다', (tester) async {
      await pump(tester, [_s('a', translation: '뜻 a'), _s('b')]);
      expect(spoken, isEmpty, reason: '켜기 전에는 스스로 읽지 않는다');

      await tapKey(tester, 'sentence-review-hide-text');
      expect(find.text('Sentence a'), findsNothing);
      expect(
          find.byKey(const ValueKey('sentence-review-hidden')), findsOneWidget);
      expect(spoken, ['Sentence a']);

      await tapKey(tester, 'reveal-sentence');
      expect(find.text('Sentence a'), findsOneWidget);
      expect(find.text('뜻 a'), findsOneWidget);
      expect(spoken, ['Sentence a'], reason: '펼칠 때 또 읽지 않는다');

      // 다음 문장도 가려진 채 읽어 준다.
      await tapKey(tester, 'sentence-review-known');
      expect(find.text('Sentence b'), findsNothing);
      expect(spoken, ['Sentence a', 'Sentence b']);

      // 끄면 바로 보이고 읽지 않는다.
      await tapKey(tester, 'sentence-review-hide-text');
      expect(find.text('Sentence b'), findsOneWidget);
      expect(spoken, hasLength(2));
    });

    testWidgets("'다시' 바퀴에서 같은 문장이 또 나와도 읽어 준다", (tester) async {
      await pump(tester, [_s('a')]);
      await tapKey(tester, 'sentence-review-hide-text');
      await tapKey(tester, 'reveal-sentence');
      await tapKey(tester, 'sentence-review-again');
      await tapKey(tester, 'sentence-review-again-round');
      expect(find.text('Sentence a'), findsNothing);
      expect(spoken, ['Sentence a', 'Sentence a']);
    });
  });

  // 말할 수 없는 곳에서도 문장을 스스로 만들어 본다(목록 45 '호3', 12-27).
  group('순서 맞추기', () {
    DefaultConversationSentence long(String id, String text) =>
        DefaultConversationSentence(
            id: id,
            language: '영어',
            text: text,
            translation: '뜻 $id',
            pronunciation: '발음 $id',
            topic: '일상');

    Future<void> tapPieces(WidgetTester tester, List<int> pieces) async {
      for (final piece in pieces) {
        await tester.tap(find.byKey(ValueKey('arrange-piece-$piece')));
        await tester.pump();
      }
    }

    testWidgets('뜻을 보고 낱말을 차례로 누르면 문장이 펼쳐진다', (tester) async {
      await pump(tester,
          [long('a', 'Can I get this?'), long('b', 'See you at noon.')]);
      await tapKey(tester, 'sentence-review-arrange');
      expect(find.text('Can I get this?'), findsNothing);
      expect(find.text('뜻 a'), findsOneWidget);
      expect(find.text('발음 a'), findsNothing, reason: '순서를 알려 준다');
      expect(find.text('정답 보기'), findsOneWidget);

      await tapPieces(tester, [0, 1, 2]);
      expect(find.byKey(const ValueKey('sentence-review-known')), findsNothing);
      await tapPieces(tester, [3]);
      expect(find.text('Can I get this?'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('sentence-review-solved')), findsOneWidget);
      expect(find.text('발음 a'), findsOneWidget);

      // 다음 문장도 흩어져 나온다.
      await tapKey(tester, 'sentence-review-known');
      expect(find.byKey(const ValueKey('arrange-answer')), findsOneWidget);
      expect(find.text('뜻 b'), findsOneWidget);
      // 모르겠으면 정답을 본다. 맞춘 표시는 없다.
      await tapKey(tester, 'reveal-sentence');
      expect(find.text('See you at noon.'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('sentence-review-solved')), findsNothing);
    });

    testWidgets('틀리면 자리가 다른 조각만 표시하고, 눌러 되돌린다', (tester) async {
      await pump(tester, [long('a', 'Can I get this?')]);
      await tapKey(tester, 'sentence-review-arrange');
      await tapPieces(tester, [0, 2, 1, 3]);
      expect(find.byKey(const ValueKey('sentence-review-known')), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsNWidgets(3),
          reason: '닫기 단추와 틀린 조각 둘');

      // 뺀 자리는 비어 있고, 남은 틀린 조각은 표시가 남는다.
      await tester.tap(find.byKey(const ValueKey('arrange-placed-1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('arrange-gap-1')), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('arrange-placed-2')));
      await tester.pump();
      // 다음 조각은 앞의 빈자리부터 채운다.
      await tapPieces(tester, [1]);
      expect(find.byKey(const ValueKey('arrange-gap-1')), findsNothing);
      expect(find.byKey(const ValueKey('arrange-gap-2')), findsOneWidget);
      await tapPieces(tester, [2]);
      expect(find.text('Can I get this?'), findsOneWidget);
    });

    testWidgets('맨 뒤 조각을 빼면 빈자리도 남지 않는다', (tester) async {
      await pump(tester, [long('a', 'Can I get this?')]);
      await tapKey(tester, 'sentence-review-arrange');
      await tapPieces(tester, [0, 1, 2]);
      for (final spot in [1, 2]) {
        await tester.tap(find.byKey(ValueKey('arrange-placed-$spot')));
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('arrange-placed-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('arrange-gap-1')), findsNothing);
      await tapPieces(tester, [1, 2, 3]);
      expect(find.text('Can I get this?'), findsOneWidget);
    });

    testWidgets('같은 낱말이 둘이면 어느 것을 먼저 놓아도 된다', (tester) async {
      await pump(tester, [long('a', 'the more the better')]);
      await tapKey(tester, 'sentence-review-arrange');
      await tapPieces(tester, [2, 1, 0, 3]);
      expect(find.text('the more the better'), findsOneWidget);
    });

    testWidgets('한 낱말짜리는 그대로 보이고, 글자 가리기와 하나만 켜진다', (tester) async {
      await pump(tester, [long('a', 'Hello!')]);
      await tapKey(tester, 'sentence-review-arrange');
      expect(find.text('Hello!'), findsOneWidget);
      bool on(String key) =>
          tester.widget<FilterChip>(find.byKey(ValueKey(key))).selected;
      await tapKey(tester, 'sentence-review-hide-text');
      expect(on('sentence-review-hide-text'), isTrue);
      expect(on('sentence-review-arrange'), isFalse);
      await tapKey(tester, 'sentence-review-arrange');
      expect(on('sentence-review-hide-text'), isFalse);
    });

    testWidgets('작은 폰에서 긴 문장도 단추가 화면 안에 있다', (tester) async {
      tester.view.physicalSize = const Size(360, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pump(tester, [
        long('a',
            List.filled(5, 'I would really like to order a coffee').join(' '))
      ]);
      await tapKey(tester, 'sentence-review-arrange');
      expect(tester.takeException(), isNull);
      expect(
          tester
              .getBottomLeft(find.byKey(const ValueKey('reveal-sentence')))
              .dy,
          lessThanOrEqualTo(560));
    });
  });

  // 눕힌 폰과 화면 읽기로 새 연습을 하는 사람(목록 46 '주3', 12-27).
  group('눕힌 폰과 화면 읽기', () {
    const one = [
      DefaultConversationSentence(
          id: 'a',
          language: '영어',
          text: 'Can I get this?',
          translation: '뜻 a',
          pronunciation: '',
          topic: '일상'),
    ];
    Finder key(String value) => find.byKey(ValueKey(value));
    void size(WidgetTester tester, double width, double height) {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('눕힌 폰에서도 누를 조각이 보인다', (tester) async {
      size(tester, 800, 360);
      await pump(tester, one);
      await tapKey(tester, 'sentence-review-arrange');
      expect(tester.takeException(), isNull);
      for (final id in [
        for (var i = 0; i < 4; i++) 'arrange-piece-$i',
        'reveal-sentence',
        'sentence-review-arrange',
        'speak-review-sentence',
      ]) {
        expect(key(id).hitTestable(), findsOneWidget, reason: id);
      }
      // 맞히면 답 단추가 들어선다.
      for (var i = 0; i < 4; i++) {
        await tester.tap(key('arrange-piece-$i'));
        await tester.pump();
      }
      expect(key('sentence-review-known').hitTestable(), findsOneWidget);
      // 연습 칩은 답을 고르는 동안 자리를 비켜 문장이 다 보인다.
      expect(key('sentence-review-arrange'), findsNothing);
      expect(key('review-rest').hitTestable(), findsOneWidget);
    });

    testWidgets('폰을 눕혔다 세워도 놓은 조각이 그대로다', (tester) async {
      size(tester, 400, 800);
      await pump(tester, one);
      await tapKey(tester, 'sentence-review-arrange');
      await tester.tap(key('arrange-piece-2'));
      await tester.pump();
      for (final (w, h) in [(800.0, 360.0), (400.0, 800.0)]) {
        size(tester, w, h);
        await tester.pump();
        expect(key('arrange-placed-0'), findsOneWidget, reason: '$w');
        expect(key('arrange-piece-2'), findsNothing, reason: '$w');
      }
    });

    testWidgets('글자를 가린 채 눕혀도 소리가 또 나지 않는다', (tester) async {
      final spoken = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('flutter_tts'), (call) async {
        if (call.method == 'speak') spoken.add(call.arguments);
        return call.method == 'isLanguageAvailable' ? true : 1;
      });
      size(tester, 400, 800);
      await pump(tester, one);
      await tapKey(tester, 'sentence-review-hide-text');
      expect(spoken, hasLength(1));
      size(tester, 800, 360);
      await tester.pump();
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(spoken, hasLength(1));
    });

    testWidgets('놓은 자리와 맞았는지를 말로 알리고, 놓은 조각은 다르게 읽는다', (tester) async {
      final handle = tester.ensureSemantics();
      List<String> said() =>
          [for (final a in tester.takeAnnouncements()) a.message];
      Future<void> tap(String id) async {
        await tester.tap(key(id));
        await tester.pump();
      }

      await pump(tester, one);
      await tapKey(tester, 'sentence-review-arrange');
      said();
      await tap('arrange-piece-0');
      expect(said(), ['1번째 Can']);
      expect(find.bySemanticsLabel('1번째 Can, 빼기'), findsOneWidget);
      expect(find.bySemanticsLabel('get'), findsOneWidget);
      await tap('arrange-piece-2');
      await tap('arrange-piece-1');
      said();
      await tap('arrange-piece-3');
      expect(said(), ['2개는 자리가 틀렸어요']);
      await tap('arrange-placed-1');
      expect(said(), ['get 뺐어요']);
      expect(find.bySemanticsLabel('2번째 빈자리'), findsOneWidget);
      await tap('arrange-placed-2');
      await tap('arrange-piece-1');
      said();
      await tap('arrange-piece-2');
      expect(said(), ['맞았어요']);

      handle.dispose();
    });

    testWidgets('글자를 가리면 가렸다고 읽는다', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, one);
      await tapKey(tester, 'sentence-review-hide-text');
      expect(find.bySemanticsLabel('문장을 가렸어요'), findsOneWidget);
      handle.dispose();
    });
  });

  // '뜻 보기' 자리에 '알아요'가 들어선다. 빠르게 두 번 누르면 뜻을 보기도 전에
  // 답이 적히고 다음 문장으로 넘어갔다(손님 눈 목록 24 '버2', 12-25).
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
