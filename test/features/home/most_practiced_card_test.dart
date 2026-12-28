// 홈 맨 아래 '많이 연습한 문장' 순위(사용자 요청 2026-12-28).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/most_practiced_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _id(String text, [String language = '영어']) =>
    MySentenceStore.idFor(language, text);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
  });

  group('순위 매기기', () {
    late List<DefaultConversationSentence> sentences;

    setUp(() async {
      for (final text in ['a', 'b', 'c', 'd', 'e', 'f', 'g']) {
        await MySentenceStore.add('guest', language: '영어', text: text);
      }
      sentences = await MySentenceStore.load('guest');
    });

    SentenceActivity act(int practice, int listen) =>
        SentenceActivity(practiceCount: practice, listenCount: listen);

    test('둘을 더해 많은 순서이고, 같으면 따라 말하기가 많은 쪽이 먼저다', () {
      final ranked = mostPracticedSentences(sentences, {
        _id('a'): act(1, 1),
        _id('b'): act(0, 9),
        _id('c'): act(6, 3),
        _id('d'): act(4, 0),
      });
      expect([for (final r in ranked) r.sentence.text], ['c', 'b', 'd', 'a']);
      expect((ranked.first.practiced, ranked.first.listened), (6, 3));
    });

    test('한 번도 안 한 문장은 빼고, 다섯까지만 보인다', () {
      expect(mostPracticedSentences(sentences, {_id('a'): act(0, 0)}), isEmpty);
      expect(
          mostPracticedSentences(sentences, {
            for (final s in sentences) s.id: act(1, 0),
          }),
          hasLength(5));
    });
  });

  group('화면', () {
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    Future<void> pump(WidgetTester tester, {String language = '영어'}) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: MostPracticedCard(
                      accountId: 'guest', language: language)))));
      await settle(tester);
    }

    Future<void> add(WidgetTester tester, String text,
            {int practice = 0, int listen = 0, String language = '영어'}) =>
        tester.runAsync(() async {
          await MySentenceStore.add('guest', language: language, text: text);
          for (var i = 0; i < practice; i++) {
            await SentenceActivityStore.incrementPractice(
                'guest', _id(text, language));
          }
          for (var i = 0; i < listen; i++) {
            await SentenceActivityStore.incrementListen(
                'guest', _id(text, language));
          }
        });

    testWidgets('기록이 없으면 카드를 두지 않는다', (tester) async {
      await add(tester, 'Hello');
      await pump(tester);
      expect(find.text('많이 연습한 문장'), findsNothing);
      expect(tester.getSize(find.byType(MostPracticedCard)).height, 0);
    });

    testWidgets('막대 길이는 횟수에 맞고, 다른 언어의 문장은 안 섞인다', (tester) async {
      await add(tester, 'Hello', practice: 3, listen: 1);
      await add(tester, 'Good morning', listen: 2);
      await add(tester, 'こんにちは', practice: 4, language: '일본어');
      await pump(tester);

      expect(find.text('많이 연습한 문장'), findsOneWidget);
      expect(find.text('こんにちは'), findsNothing);
      expect(find.text('4번'), findsOneWidget);
      expect(find.text('2번'), findsOneWidget);
      double bar(String text) => tester
          .getSize(find.descendant(
              of: find.byKey(ValueKey('most-practiced-${_id(text)}')),
              matching: find.byType(ClipRRect)))
          .width;
      expect(bar('Good morning'), closeTo(bar('Hello') / 2, 1));
      // 폭만 맞고 높이가 0이라 화면에는 막대가 하나도 안 보였다(12-28).
      final colors = find.descendant(
          of: find.byKey(ValueKey('most-practiced-${_id('Hello')}')),
          matching: find
              .byWidgetPredicate((w) => w is ColoredBox && w.child == null));
      final said = tester.getSize(colors.at(0));
      final heard = tester.getSize(colors.at(1));
      expect((said.height, heard.height), (10, 10));
      expect(said.width, closeTo(heard.width * 3, 1));
      expect(find.bySemanticsLabel('Hello, 따라 말하기 3번, 듣기 1번'), findsOneWidget);
    });

    testWidgets('따라 말하면 바로 다시 센다', (tester) async {
      await add(tester, 'Hello', practice: 1);
      await pump(tester);
      expect(find.text('1번'), findsOneWidget);

      await tester.runAsync(
          () => SentenceActivityStore.incrementPractice('guest', _id('Hello')));
      await settle(tester);
      expect(find.text('2번'), findsOneWidget);
    });

    testWidgets('누르면 그 문장이 열린다', (tester) async {
      await add(tester, 'Hello', practice: 1);
      await pump(tester);
      await tester.tap(find.byKey(ValueKey('most-practiced-${_id('Hello')}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Hello'), findsWidgets);
    });

    // 줄 아래를 가려 두고 누르기를 안 줘서, 단추라고 읽히는데 열리지 않았다.
    testWidgets('화면 읽기로 눌러도 열린다', (tester) async {
      await add(tester, 'Hello', practice: 1);
      await pump(tester);
      tester.semantics.tap(find.semantics.byLabel('Hello, 따라 말하기 1번, 듣기 0번'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('좁고 글씨가 커도 넘치지 않는다', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await add(tester,
          'We have to return my umbrella before the store closes tonight.',
          practice: 12, listen: 340);
      await pump(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('352번'), findsOneWidget);
    });
  });
}
