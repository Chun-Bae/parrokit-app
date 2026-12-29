// 내 문장을 여행·회사처럼 주제로 나눠 모으는 사람(12-27, 손님 눈 목록 43 '허3').
//
// 전에는 문장에 주제를 붙이는 길이 없어 모두 '내 문장'으로 들어갔고, 목록 위의
// 주제 칩은 둘러보기만 걸렀다. '여행'을 눌러도 내 문장은 그대로였다.
//
// 실행: flutter test test/features/collection/sentence_topic_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/add_sentence_controller.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/pick_delete_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/add_sentence_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MySentenceStore.cloud = null;
    firestore = FakeFirebaseFirestore();
  });
  tearDown(() => MySentenceStore.cloud = null);

  Future<Map<String, String>> topics(String account) async => {
        for (final s in await MySentenceStore.load(account)) s.text: s.topic,
      };

  Future<void> seed(String text, {String topic = myOwnSentenceTopic}) =>
      MySentenceStore.add('guest',
          language: '영어', text: text, translation: '뜻 $text', topic: topic);

  group('저장소', () {
    test('주제를 바꾸고, 주지 않으면 그대로 둔다', () async {
      await seed('Hello', topic: '카페');
      final opened = (await MySentenceStore.load('guest')).single;
      await MySentenceStore.update('guest', opened.id,
          text: 'Hello!', language: '영어', translation: '안녕');
      expect(await topics('guest'), {'Hello!': '카페'});
      await MySentenceStore.update('guest', opened.id,
          text: 'Hello!', language: '영어', translation: '안녕', topic: '여행');
      expect(await topics('guest'), {'Hello!': '여행'});
    });

    test('서버: 바꾼 문장만 바뀌고 공유와 글은 그대로다', () async {
      MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
      await seedSentence(firestore, 'my-a', text: 'One', visibility: 'public');
      await seedSentence(firestore, 'my-b', text: 'Two');
      await seedSentence(firestore, 'my-c', text: 'Three');
      final before = await topics('u1');

      expect(
          await MySentenceStore.setTopics('u1', {'my-a': '여행', 'my-b': '여행'}),
          {'my-a', 'my-b'});
      expect(await topics('u1'), {...before, 'One': '여행', 'Two': '여행'});
      final shared =
          (await firestore.collection('sentences').doc('my-a').get()).data()!;
      expect([shared['visibility'], shared['text']], ['public', 'One']);

      // 창을 연 뒤 다른 기기에서 주제를 바꿨으면, 여기서 안 건드린 주제는 둔다.
      final opened = (await MySentenceStore.load('u1'))
          .firstWhere((s) => s.text == 'Three');
      await MySentenceStore.setTopics('u1', {'my-c': '회사'});
      await MySentenceStore.update('u1', 'my-c',
          from: opened,
          text: 'Three!',
          language: '영어',
          translation: opened.translation,
          pronunciation: opened.pronunciation,
          topic: opened.topic);
      expect((await topics('u1'))['Three!'], '회사');
    });
  });

  group('추가 창', () {
    late ({AddedSentence sentence, bool added, bool updated})? result;

    Future<void> open(WidgetTester tester, {String topic = '여행'}) async {
      result = null;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final sentence = await showAppSheet<AddedSentence>(
                  context: context,
                  builder: (_) => AddSentenceScreen(
                      accountId: 'guest', language: '영어', initialTopic: topic),
                );
                if (sentence == null) return;
                result = await saveAddedSentence('guest', sentence);
              },
              child: const Text('열기'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    Future<void> write(WidgetTester tester, String text, String meaning) async {
      await tester.enterText(key('sentence-text'), text);
      await tester.enterText(key('sentence-translation'), meaning);
      await tester.pump();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(key('save-sentence'));
      await tester.pumpAndSettle();
    }

    /// 이미 있는 글을 적고, 뜨는 '불러오시겠어요?'에 아니라고 답한 뒤 뜻을 적는다.
    Future<void> writeSaved(
        WidgetTester tester, String text, String meaning) async {
      await tester.enterText(key('sentence-text'), text);
      await tester.tap(key('sentence-translation'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('아니요'));
      await tester.pumpAndSettle();
      await tester.enterText(key('sentence-translation'), meaning);
      await tester.pump();
    }

    testWidgets('보던 주제가 골라져 있고, 다시 누르면 뗀다', (tester) async {
      await open(tester);
      expect(tester.widget<ChoiceChip>(key('topic-여행')).selected, isTrue);
      await write(tester, 'Where is gate 5?', '5번 문이 어디예요?');
      await save(tester);
      expect(await topics('guest'), {'Where is gate 5?': '여행'});

      await open(tester);
      await write(tester, 'Good night', '잘 자요');
      await tester.tap(key('topic-여행'));
      await tester.pump();
      await save(tester);
      expect((await topics('guest'))['Good night'], myOwnSentenceTopic);
    });

    testWidgets('이미 있는 문장에 주제만 새로 골랐으면 묻지 않고 붙인다', (tester) async {
      await tester.runAsync(() => seed('Hello'));
      await open(tester, topic: '카페');
      await writeSaved(tester, 'Hello', '뜻 Hello');
      await save(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(result!.updated, isTrue);
      expect(await topics('guest'), {'Hello': '카페'});
    });

    testWidgets('주제를 고르지 않고 뜻만 바꾸면 있던 주제를 떼지 않는다', (tester) async {
      await tester.runAsync(() => seed('Hello', topic: '회사'));
      await open(tester, topic: myOwnSentenceTopic);
      await writeSaved(tester, 'Hello', '새 뜻');
      await save(tester);
      expect(key('replace-saved-sentence'), findsOneWidget);
      await tester.tap(key('saved-sentence-ok'));
      await tester.pumpAndSettle();
      final saved = (await MySentenceStore.load('guest')).single;
      expect([saved.translation, saved.topic], ['새 뜻', '회사']);
    });

    testWidgets('저장해 둔 문장을 불러오면 그 문장의 주제가 골라진다', (tester) async {
      await tester.runAsync(() => seed('Hello', topic: '회사'));
      await open(tester, topic: myOwnSentenceTopic);
      await tester.enterText(key('sentence-text'), 'Hello');
      await tester.tap(key('sentence-translation'));
      await tester.pumpAndSettle();
      await tester.tap(key('saved-sentence-ok'));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(key('topic-회사')).selected, isTrue);
    });
  });

  group('목록', () {
    Future<void> show(WidgetTester tester) async {
      // 머리줄·둘러보기·목록이 한 번에 보이는 높이.
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SentenceCollectionPreview(
                  repository: FirestoreSharedSentenceRepository(
                      firestore: firestore)))));
      await tester.pumpAndSettle();
    }

    Finder chip(String name) => find.widgetWithText(ChoiceChip, name);

    // 문장이 셋뿐인 사람에게도 주제 칩이 다 나와, 누르면 거의 다 빈 화면이었다(12-29).
    testWidgets('주제 칩은 내 문장이 나뉘어 있는 것만 있다', (tester) async {
      await tester.runAsync(() => seed('Boarding pass', topic: '여행'));
      await show(tester);
      expect(find.byType(ChoiceChip), findsNothing, reason: "'전체'와 같다");

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        await seed('Plain');
        await seed('To go, please', topic: '카페');
      });
      await show(tester);
      expect([
        for (final c in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
          (c.label as Text).data,
      ], unorderedEquals([allSentenceTopics, '여행', '카페']));
    });

    testWidgets('칩을 누르면 내 문장도 그 주제만 보이고, 비면 모두 보기로 돌아간다', (tester) async {
      await tester.runAsync(() async {
        await seed('Plain');
        await seed('Boarding pass', topic: '여행');
      });
      await show(tester);
      expect(find.text('Plain'), findsOneWidget);
      expect(find.text('Boarding pass'), findsOneWidget);

      await tester.tap(chip('여행'));
      await tester.pumpAndSettle();
      expect(find.text('Boarding pass'), findsOneWidget);
      expect(find.text('Plain'), findsNothing);
      // 다 켜져 있으면 '앵무새 1/1'은 옆의 수와 같아 적지 않는다(12-28).
      expect(find.textContaining(RegExp(r'앵무새 \d+/\d+')), findsNothing);

      // 보던 주제의 마지막 문장을 지워도 칩은 남아, 왜 비었는지 보인다.
      final id = await tester.runAsync(() async =>
          (await MySentenceStore.load('guest'))
              .firstWhere((s) => s.topic == '여행')
              .id);
      await tester.runAsync(() => MySentenceStore.remove('guest', id!));
      await tester.pumpAndSettle();
      expect(chip('여행'), findsOneWidget);
      expect(find.text(noSentenceInTopicMessage('여행')), findsOneWidget);
      expect(key('my-sentences-starter'), findsNothing);
      await tester.tap(key('my-sentences-all-topics'));
      await tester.pumpAndSettle();
      expect(find.text('Plain'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('오늘 복습도 고른 주제의 것만 센다', (tester) async {
      await tester.runAsync(() async {
        await seed('Plain');
        await seed('Boarding pass', topic: '여행');
      });
      await show(tester);
      Finder deck(String count) => find.descendant(
          of: key('sentence-review-deck'), matching: find.text(count));
      expect(deck('2'), findsOneWidget);
      await tester.tap(chip('여행'));
      await tester.pumpAndSettle();
      expect(deck('1'), findsOneWidget);
    });

    testWidgets('둘러보기 화면이 주제 때문에 비면 모두 보기로 돌아간다', (tester) async {
      await seedSentence(firestore, 'my-s',
          ownerId: 'mina',
          text: 'To go, please',
          topic: '카페',
          visibility: 'public');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SentenceCollectionPreview(
                  exploreOnly: true,
                  repository: FirestoreSharedSentenceRepository(
                      firestore: firestore)))));
      await tester.pumpAndSettle();
      expect(find.text('To go, please'), findsOneWidget);
      await tester.tap(chip('일상'));
      await tester.pumpAndSettle();
      expect(find.text('To go, please'), findsNothing);
      await tester.tap(find.text(showAllSentenceTopicsLabel));
      await tester.pumpAndSettle();
      expect(find.text('To go, please'), findsOneWidget);
    });

    testWidgets('문장이 하나도 없으면 주제 칩 없이 처음 안내만 있다', (tester) async {
      await show(tester);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('아직 모은 문장이 없어요'), findsOneWidget);
      expect(key('my-sentences-all-topics'), findsNothing);
    });

    testWidgets('보던 주제를 떼고 담으면 전체로 돌아가 방금 담은 문장이 보인다', (tester) async {
      await tester.runAsync(() async {
        await seed('Plain');
        await seed('Boarding pass', topic: '여행');
      });
      await show(tester);
      await tester.tap(chip('여행'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('문장 추가'));
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(key('topic-여행')).selected, isTrue);
      await tester.enterText(key('sentence-text'), 'Good night');
      await tester.enterText(key('sentence-translation'), '잘 자요');
      await tester.tap(key('topic-여행'));
      await tester.pump();
      await tester.tap(key('save-sentence'));
      await tester.pumpAndSettle();
      expect(find.text('Good night'), findsOneWidget);
      expect(find.text('Boarding pass'), findsOneWidget);
    });

    testWidgets('고치기에서 주제만 바꿔 저장한다', (tester) async {
      await tester.runAsync(() => seed('Boarding pass'));
      await show(tester);
      await tester.tap(find.text('Boarding pass'));
      await tester.pumpAndSettle();
      await tester.tap(key('edit-sentence'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('topic-여행'));
      await tester.tap(key('topic-여행'));
      await tester.pump();
      await tester.tap(key('save-sentence-edit'));
      await tester.pumpAndSettle();
      expect(find.text("'여행' 주제로 옮겼어요."), findsOneWidget);
      expect(await topics('guest'), {'Boarding pass': '여행'});
    });

    testWidgets('여러 개를 골라 주제를 붙이고, 되돌린다', (tester) async {
      await tester.runAsync(() async {
        await seed('One');
        await seed('Two', topic: '카페');
      });
      await show(tester);
      await tester.tap(find.byTooltip('문장 관리'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(pickTopicLabel));
      await tester.pumpAndSettle();
      expect(find.text('카페 · 뜻 Two'), findsOneWidget);

      FilledButton go() => tester.widget<FilledButton>(key('pick-topic-go'));
      await tester.tap(key('pick-delete-all'));
      await tester.pump();
      expect(go().onPressed, isNull, reason: '주제를 아직 안 골랐다');
      expect(find.text('주제를 골라 주세요'), findsOneWidget);
      final travel = find.descendant(
          of: find.byType(BottomSheet), matching: key('topic-여행'));
      await tester.tap(travel);
      await tester.pump();
      // 고른 것을 또 눌러도 '없음'으로 바뀌지 않는다.
      await tester.tap(travel);
      await tester.pump();
      await tester.tap(find.text("2개 '여행' 주제로 바꾸기"));
      await tester.pumpAndSettle();
      expect(await topics('guest'), {'One': '여행', 'Two': '여행'});
      expect(find.text("문장 2개를 '여행' 주제로 옮겼어요."), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(await topics('guest'), {'One': myOwnSentenceTopic, 'Two': '카페'});
    });
  });
}
