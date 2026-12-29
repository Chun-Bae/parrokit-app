// 모은 단어를 여행·회사처럼 주제로 나눠 보려는 사람(12-27, 손님 눈 목록 44 '도3').
//
// 단어에도 주제 칸은 있었지만 붙이는 길이 없어 모두 '내 단어'였고, 단어 탭의 칩은
// '문장에서'·'직접 추가'만 걸렀다.
//
// 실행: flutter test test/features/collection/word_topic_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:parrokit/core/content/word_game_filter.dart';
import 'package:parrokit/core/content/word_test_sheet.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_edit_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_game_picker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_pick_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_test_maker_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_review_deck.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'word_collection_test.dart' show FakeAssist;

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MyWordStore.cloud = null;
  });
  tearDown(() => MyWordStore.cloud = null);

  Future<Map<String, String>> topics([String account = 'guest']) async =>
      {for (final w in await MyWordStore.load(account)) w.word: w.topic};

  Future<MyWord> word(String text, [String account = 'guest']) async =>
      (await MyWordStore.load(account)).firstWhere((w) => w.word == text);

  Future<void> seed(String text, {String topic = myOwnWordTopic}) =>
      MyWordStore.add('guest',
          language: '영어', word: text, meaning: '뜻 $text', topic: topic);

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('저장소', () {
    test('서버: 고른 단어의 주제만 바뀌고 다른 칸은 그대로다', () async {
      final firestore = FakeFirebaseFirestore();
      MyWordStore.cloud = FirestoreWordCloud(firestore: firestore);
      for (final text in ['ticket', 'menu', 'desk']) {
        await MyWordStore.add('u1', language: '영어', word: text, meaning: '뜻');
      }
      final id = (await word('ticket', 'u1')).id;
      Future<Map<String, dynamic>> doc() async =>
          (await firestore.collection('words').doc(id).get()).data()!;
      final before = await doc();
      final changed = await MyWordStore.setTopics(
          'u1', {id: '여행', (await word('menu', 'u1')).id: '카페'});
      expect(changed, hasLength(2));
      expect(await topics('u1'),
          {'ticket': '여행', 'menu': '카페', 'desk': myOwnWordTopic});
      expect(await doc(), {...before, 'topic': '여행'});
    });

    test('서버: 창을 연 뒤 다른 기기에서 바꾼 주제는 안 건드린다', () async {
      final firestore = FakeFirebaseFirestore();
      MyWordStore.cloud = FirestoreWordCloud(firestore: firestore);
      await MyWordStore.add('u1', language: '영어', word: 'ticket');
      final opened = await word('ticket', 'u1');
      Future<void> save({required String meaning, required String topic}) =>
          MyWordStore.saveEdits('u1', opened.id,
              from: opened,
              word: opened.word,
              language: opened.language,
              meaning: meaning,
              pronunciation: '',
              synonyms: const [],
              examples: const [],
              topic: topic);
      await MyWordStore.setTopics('u1', {opened.id: '여행'});
      await save(meaning: '표', topic: opened.topic);
      expect((await word('ticket', 'u1')).topic, '여행');
      await save(meaning: '표', topic: '회사');
      expect((await word('ticket', 'u1')).topic, '회사');
    });
  });

  group('단어 탭', () {
    Future<void> open(WidgetTester tester,
        {ValueNotifier<String>? chip}) async {
      tall(tester);
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: WordCollectionPreview(chip: chip))));
      await tester.pumpAndSettle();
    }

    Finder chipOf(String label) => find.widgetWithText(ChoiceChip, label);
    String count(WidgetTester tester) =>
        tester.widget<Text>(key('word-count')).data!;

    testWidgets('쓰는 주제만 칩으로 보이고, 고르면 목록과 오늘 복습이 줄어든다', (tester) async {
      await seed('desk');
      await seed('ticket', topic: '여행');
      await seed('passport', topic: '여행');
      await open(tester);
      expect(chipOf('카페'), findsNothing);
      expect(find.text('3'), findsWidgets);
      await tap(tester, chipOf('여행'));
      expect(find.text('ticket'), findsOneWidget);
      expect(find.text('desk'), findsNothing);
      expect(count(tester), '2 / 3');
      expect(
          tester.widget<WordReviewDeck>(find.byType(WordReviewDeck)).count, 2);
    });

    List<String?> chips(WidgetTester tester) => [
          for (final chip
              in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
            (chip.label as Text).data,
        ];

    // '문장에서'와 '직접 추가'는 늘 떠 있었다. 한 가지뿐이면 골라도 '전체'와
    // 같은 목록이라, 두 가지가 다 있을 때만 둔다(군더더기 덜기, 12-28).
    testWidgets('주제를 안 쓰고 직접 넣은 단어뿐이면 칩이 없다', (tester) async {
      await seed('desk');
      await open(tester);
      expect(chips(tester), isEmpty);
    });

    testWidgets('문장에서 건진 단어와 직접 넣은 단어가 다 있으면 그 둘로 거른다', (tester) async {
      await seed('desk');
      await MyWordStore.add('guest',
          language: '영어',
          word: 'ticket',
          meaning: '표',
          example: 'One ticket, please.',
          sourceSentenceId: 's1');
      await open(tester);
      expect(chips(tester), ['전체', '문장에서', '직접 추가']);
    });

    testWidgets('단어가 하나도 없으면 칩이 없다', (tester) async {
      await open(tester);
      expect(chips(tester), isEmpty);
    });

    testWidgets('여러 단어를 골라 주제를 붙이고 되돌린다', (tester) async {
      await seed('desk', topic: '회사');
      await seed('ticket');
      await open(tester);
      await tap(tester, key('word-manage'));
      await tap(tester, key('word-pick-topic'));
      expect(find.text('주제를 바꿀 단어'), findsOneWidget);
      expect(find.text('회사 · 뜻 desk'), findsOneWidget);
      await tap(tester, key('pick-delete-all'));
      await tap(tester, key('topic-여행'));
      await tap(tester, key('pick-topic-go'));
      expect(await topics(), {'desk': '여행', 'ticket': '여행'});
      expect(find.text("단어 2개를 '여행' 주제로 옮겼어요."), findsOneWidget);
      await tap(tester, find.text('되돌리기'));
      expect(await topics(), {'desk': '회사', 'ticket': myOwnWordTopic});
    });

    testWidgets('주제를 떼면 처음 값으로 돌아간다', (tester) async {
      await seed('desk', topic: '회사');
      await seed('chair', topic: '회사');
      await open(tester);
      await tap(tester, key('word-manage'));
      await tap(tester, key('word-pick-topic'));
      await tap(tester, key('pick-delete-all'));
      await tap(tester, key('topic-없음'));
      expect(find.text('2개 주제 떼기'), findsOneWidget);
      await tap(tester, key('pick-topic-go'));
      expect(await topics(), {'desk': myOwnWordTopic, 'chair': myOwnWordTopic});
      expect(find.text('단어 2개의 주제를 뗐어요.'), findsOneWidget);
    });

    // 전에는 '1개 바꾸기'가 까닭 없이 꺼져 있었다(12-29).
    testWidgets('무엇을 더 골라야 하는지 단추가 말하고, 뗄 주제가 없으면 없음이 없다', (tester) async {
      await seed('ticket');
      await seed('passport');
      await open(tester);
      await tap(tester, key('word-manage'));
      await tap(tester, key('word-pick-topic'));
      FilledButton go() => tester.widget<FilledButton>(key('pick-topic-go'));
      expect(key('topic-없음'), findsNothing);
      expect(find.text('단어를 골라 주세요'), findsOneWidget);
      await tap(tester, key('pick-delete-all'));
      expect(find.text('주제를 골라 주세요'), findsOneWidget);
      expect(go().onPressed, isNull);
      await tap(tester, key('topic-여행'));
      expect(find.text("2개 '여행' 주제로 바꾸기"), findsOneWidget);
      // 고른 칩을 다시 누르면 고르기 전이다. 뗄 것이 없는데 '떼기'가 되지 않는다.
      await tap(tester, key('topic-여행'));
      expect(find.text('주제를 골라 주세요'), findsOneWidget);
      expect(go().onPressed, isNull);
    });

    testWidgets('낱말로 찾은 것만 한 번에 주제를 바꾼다', (tester) async {
      for (var i = 0; i < 10; i++) {
        await seed(i < 3 ? 'coffee$i' : 'desk$i');
      }
      await open(tester);
      await tap(tester, key('word-manage'));
      await tap(tester, key('word-pick-topic'));
      await tester.enterText(key('pick-search'), 'coffee');
      await tester.pumpAndSettle();
      await tap(tester, find.text('3개 선택'));
      await tap(tester, key('topic-카페'));
      await tap(tester, find.text("3개 '카페' 주제로 바꾸기"));
      final now = await topics();
      expect([
        for (final word in now.keys)
          if (now[word] == '카페') word
      ], unorderedEquals(['coffee0', 'coffee1', 'coffee2']));
    });

    testWidgets('보던 주제로 추가 창이 열리고, 다른 주제로 담으면 전체로 돌아온다', (tester) async {
      await seed('ticket', topic: '여행');
      final chip = ValueNotifier<String>('여행');
      await open(tester, chip: chip);

      Future<void> add(String text, {String? topic}) async {
        await tap(tester, key('add-word'));
        await tester.enterText(key('word-input'), text);
        await tester.pumpAndSettle();
        if (topic != null) await tap(tester, key('topic-$topic'));
        await tap(tester, key('save-word'));
      }

      await add('passport');
      expect((await topics())['passport'], '여행');
      expect(chip.value, '여행');
      await add('menu', topic: '카페');
      expect((await topics())['menu'], '카페');
      expect(chip.value, allSentenceTopics);
      expect(find.text('menu'), findsOneWidget);
    });

    testWidgets('다른 언어로 바꿔 그 주제가 없으면 전체로 푼다', (tester) async {
      await seed('ticket', topic: '여행');
      await MyWordStore.add('guest', language: '일본어', word: '切符');
      final chip = ValueNotifier<String>('여행');
      await open(tester, chip: chip);
      AppConfig.homeLanguage = '일본어';
      await tester.pumpAndSettle();
      expect(chip.value, allSentenceTopics);
      expect(find.text('切符'), findsOneWidget);
    });
  });

  testWidgets('고치기에서 주제를 바꾸고, 다시 누르면 뗀다', (tester) async {
    tall(tester);
    await seed('ticket', topic: '여행');
    MyWord? saved;
    Future<void> open() async {
      final before = await word('ticket');
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await showWordEditSheet(context,
                  word: before, accountId: 'guest', assist: FakeAssist()),
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tap(tester, find.text('열기'));
    }

    await open();
    await tap(tester, key('topic-회사'));
    await tap(tester, find.text('저장'));
    expect((await word('ticket')).topic, '회사');
    expect(saved!.topic, '회사');
    await open();
    await tap(tester, key('topic-회사'));
    await tap(tester, find.text('저장'));
    expect((await word('ticket')).topic, myOwnWordTopic);
  });

  testWidgets('문장에서 고른 단어는 그 문장의 주제로 담긴다', (tester) async {
    tall(tester);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => pickAndSaveWord(context,
                accountId: 'guest',
                language: '영어',
                word: 'gate',
                text: 'Where is the gate?',
                translation: '탑승구가 어디예요?',
                sourceSentenceId: 's1',
                topic: '여행'),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tap(tester, find.text('열기'));
    await tap(tester, key('same-word-add-new'));
    await tap(tester, key('save-word'));
    expect(await topics(), {'gate': '여행'});
  });

  group('게임과 시험지', () {
    List<MyWord> words() => [
          for (var i = 0; i < 12; i++)
            MyWord(
                id: 'w$i',
                language: '영어',
                word: 'word$i',
                meaning: '뜻$i',
                topic: i < 4 ? '여행' : myOwnWordTopic),
        ];

    Future<WordGameStart?> Function() picker(
        WidgetTester tester, String topic) {
      WordGameStart? start;
      return () async {
        tall(tester);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => start = await openWordGamePicker(context,
                    words: words(),
                    reviews: const {},
                    language: '영어',
                    topic: topic),
                child: const Text('열기'),
              ),
            ),
          ),
        ));
        await tap(tester, find.text('열기'));
        await tap(tester, key('word-game-meaningChoice'));
        return start;
      };
    }

    testWidgets('보던 주제의 단어만 문제로 내고, 조건을 적어 두지는 않는다', (tester) async {
      SharedPreferences.setMockInitialValues({
        WordGameFilterStore.key: const WordGameFilter(count: 5).encode(),
      });
      final start = (await picker(tester, '여행')())!;
      expect(start.questions, hasLength(4));
      expect({for (final q in start.questions) q.wordId},
          {'w0', 'w1', 'w2', 'w3'});
      expect((await WordGameFilterStore.load()).topic, '');
    });

    testWidgets('주제 칩의 ×로 풀면 모든 단어에서 낸다', (tester) async {
      tall(tester);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: WordGamePickerSheet(
                  words: words(),
                  reviews: const {},
                  language: '영어',
                  topic: '여행'))));
      await tester.pumpAndSettle();
      expect(find.text('4 / 12개'), findsOneWidget);
      await tap(tester, find.byTooltip('여행 조건 빼기'));
      expect(key('word-game-on-topic'), findsNothing);
      await tap(tester, key('word-game-settings'));
      await tap(tester, key('word-game-filter-topic-여행'));
      expect(find.text('4 / 12개'), findsOneWidget);
    });

    testWidgets('시험지는 보던 주제로 열리고 다른 언어로 바꾸면 푼다', (tester) async {
      tall(tester);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: WordTestMakerSheet(words: [
        ...words(),
        MyWord(id: 'j', language: '일본어', word: '切符', meaning: '표'),
      ], reviews: const {}, initialLanguage: '영어', initialTopic: '여행'))));
      await tester.pumpAndSettle();
      expect(find.text('모두 4'), findsOneWidget);
      await tap(tester, key('word-test-topic-모두'));
      expect(find.text('모두 12'), findsOneWidget);
      await tap(tester, key('word-test-topic-여행'));
      await tap(tester, key('word-test-language-일본어'));
      expect(find.textContaining('1문제'), findsOneWidget);
      expect(key('word-test-topic-모두'), findsNothing);
    });

    test('주제가 비어 있으면 모두 뽑는다', () {
      const options = WordTestOptions(language: '영어');
      expect(
          wordTestPool(words(), const {}, options, DateTime(2026, 12, 27))
              .words,
          hasLength(12));
    });
  });
}
