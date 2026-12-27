// 문장에 적어 둔 메모를 나중에 찾는 사람(12-27, 손님 눈 목록 44 '로3').
//
// 전에는 메모가 문장 상세 안에서만 보였다. 목록에도, 보관함 검색에도 안 나와서
// 어느 문장에 적었는지 잊으면 하나씩 열어 보는 수밖에 없었다.
//
// 실행: flutter test test/features/collection/sentence_memo_find_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/widgets/speak_controls.dart';
import 'package:parrokit/features/collection/shell/presentation/library_search.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_pick_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

Finder key(String value) => find.byKey(ValueKey(value));

DefaultConversationSentence _sentence(String id, String text,
        [String translation = '']) =>
    DefaultConversationSentence(
        id: id,
        language: '영어',
        text: text,
        translation: translation,
        pronunciation: '',
        topic: myOwnSentenceTopic);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MySentenceStore.cloud = null;
  });

  String idOf(String text, [String language = '영어']) =>
      MySentenceStore.idFor(language, text);

  Future<void> seed(String text,
      {String memo = '', String language = '영어'}) async {
    await MySentenceStore.add('guest',
        language: language, text: text, translation: '뜻 $text');
    if (memo.isNotEmpty) {
      await SentenceActivityStore.setMemo('guest', idOf(text, language), memo);
    }
  }

  group('검색', () {
    LibrarySearchResults search(String query, Map<String, String> memos) =>
        searchLibrary(
            query,
            LibrarySearchData(sentences: [
              _sentence('a', 'Good morning'),
              _sentence('b', 'See you at the airport'),
            ], memos: memos));

    test('메모에만 있는 말로도 찾고, 그 메모를 보여 준다', () {
      final found = search('여권', {'a': '여권 챙기기'});
      expect(found.sentences.map((s) => s.id), ['a']);
      expect(found.memoLines, {'a': '여권 챙기기'});
    });

    test('문장이 맞은 것이 메모만 맞은 것보다 먼저다', () {
      final found = search('airport', {'a': 'airport에서 쓰기', 'b': 'airport'});
      expect(found.sentences.map((s) => s.id), ['b', 'a']);
      expect(found.memoLines.keys, ['a']);
    });

    test('여러 줄이면 맞은 줄을, 길면 찾은 말 가까이부터 보여 준다', () {
      expect(search('둘째', {'a': '첫째 줄\n둘째 줄\n셋째 줄'}).memoLines['a'], '둘째 줄');
      final long = '${List.filled(30, '앞말').join(' ')} 여권 챙기기';
      expect(search('여권', {'a': long}).memoLines['a'], '…앞말 앞말 여권 챙기기');
    });

    test('수를 자를 때 메모로 찾은 것도 함께 센다', () {
      final data = LibrarySearchData(
        sentences: [for (var i = 0; i < 5; i++) _sentence('$i', 'Line $i')],
        memos: {for (var i = 0; i < 5; i++) '$i': '여권'},
      );
      final cut = searchLibrary('여권', data, limit: 3);
      expect(cut.sentences.length, 3);
      expect(cut.moreSentences, isTrue);
      expect(searchLibrary('여권', data, limit: 5).moreSentences, isFalse);
    });

    testWidgets('검색 창이 저장된 메모를 읽고, 거기서 고친 메모로 다시 찾는다', (tester) async {
      await seed('Good morning', memo: '호텔 아침에 쓰기');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: LibrarySearchSheet(
                  accountId: 'guest', onOpenClip: (_, {segment}) {}))));
      await tester.pumpAndSettle();
      await tester.enterText(key('library-search-field'), '호텔');
      await tester.pumpAndSettle();
      expect(find.text('메모 · 호텔 아침에 쓰기'), findsOneWidget);
      // '문장'만 골라도 메모가 그대로 보인다.
      await tester.tap(key('library-search-kind-sentences'));
      await tester.pumpAndSettle();
      expect(find.text('메모 · 호텔 아침에 쓰기'), findsOneWidget);

      await SentenceActivityStore.setMemo(
          'guest', idOf('Good morning'), '비행기에서 쓰기');
      await tester.pumpAndSettle();
      expect(find.text('Good morning'), findsNothing);
      await tester.enterText(key('library-search-field'), '비행기');
      await tester.pumpAndSettle();
      expect(find.text('메모 · 비행기에서 쓰기'), findsOneWidget);
    });
  });

  group('문장 탭', () {
    late FakeFirebaseFirestore firestore;
    setUp(() => firestore = FakeFirebaseFirestore());

    Widget app({bool explore = false}) => MaterialApp(
        home: Scaffold(
            body: SentenceCollectionPreview(
                repository:
                    FirestoreSharedSentenceRepository(firestore: firestore),
                exploreOnly: explore)));

    Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

    testWidgets('메모가 있는 문장은 목록에 메모가 보이고, 칩으로 그 문장만 본다', (tester) async {
      await seed('Good morning', memo: '호텔에서\n쓰기');
      await seed('See you');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(key('sentence-memo-line'), findsOneWidget);
      expect(find.text('호텔에서 쓰기'), findsOneWidget);

      await tester.tap(chip(memoSentenceChip));
      await tester.pumpAndSettle();
      expect(find.text('Good morning'), findsOneWidget);
      expect(find.text('See you'), findsNothing);

      // 고른 채 메모를 지우면 까닭을 말하고, 전체로 돌아갈 수 있다.
      await SentenceActivityStore.setMemo('guest', idOf('Good morning'), '');
      await tester.pumpAndSettle();
      expect(find.text('메모를 적은 문장이 없어요'), findsOneWidget);
      await tester.tap(find.descendant(
          of: key('my-sentences-empty'), matching: find.text('전체 보기')));
      await tester.pumpAndSettle();
      expect(find.text('See you'), findsOneWidget);
      expect(chip(memoSentenceChip), findsNothing);
    });

    testWidgets('메모가 없거나 다른 언어에만 있으면 칩을 두지 않는다', (tester) async {
      await seed('Good morning');
      await seed('おはよう', memo: '아침 인사', language: '일본어');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(chip(memoSentenceChip), findsNothing);
      expect(chip('여행'), findsOneWidget);
    });

    testWidgets('메모 칩은 둘러보기를 거르지 않고, 둘러보기 화면에는 없다', (tester) async {
      await seed('Good morning', memo: '아침');
      await seedSentence(firestore, 'my-seed',
          ownerId: 'mina',
          text: 'To go, please.',
          topic: '카페',
          visibility: 'public');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(chip(memoSentenceChip));
      await tester.pumpAndSettle();
      expect(find.text('To go, please.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(explore: true));
      await tester.pumpAndSettle();
      expect(chip(memoSentenceChip), findsNothing);
    });

    testWidgets('적어 둔 메모는 상세 위쪽에 있고, 없던 문장은 적는 동안 아래에 그대로다', (tester) async {
      await seed('Good morning', memo: '아침');
      await seed('See you');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final words = find.byType(TextWordPicks);
      double top(Finder finder) => tester.getTopLeft(finder).dy;

      await tester.tap(find.text('Good morning'));
      await tester.pumpAndSettle();
      expect(key('sentence-memo'), findsOneWidget);
      expect(top(key('sentence-memo')), lessThan(top(words)));
      Navigator.of(tester.element(words)).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('See you'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('sentence-memo'));
      await tester.enterText(key('sentence-memo'), '헤어질 때');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(top(key('sentence-memo')), greaterThan(top(words)));
      expect(key('sentence-memo'), findsOneWidget);
    });

    testWidgets('막 지운 메모가 다 듣고 난 뒤 되살아나지 않는다', (tester) async {
      await seed('Good morning', memo: '아침');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Good morning'));
      await tester.pumpAndSettle();
      final memo = key('sentence-memo');
      await tester.ensureVisible(memo);
      await tester.enterText(memo, '');
      // 저장되기(0.8초) 전에 다 들으면 기록을 다시 읽는다.
      tester
          .widget<SpeakControls>(find.byType(SpeakControls).first)
          .onListened!();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<TextField>(memo).controller!.text, '');
      await tester.pump(const Duration(seconds: 1));
      expect(
          (await SentenceActivityStore.load('guest', idOf('Good morning')))
              .memo,
          '');
    });
  });
}
