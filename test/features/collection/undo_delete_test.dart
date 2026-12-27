// 실수로 지운 문장·단어를 되돌린다(12-26, 손님 눈 목록 33 '크2').
//
// 전에는 지운 뒤 돌아올 길이 없었다. 같은 글을 다시 적어도 id가 달라서 연습
// 기록·메모·복습 단계가 이어지지 않았다.
//
// 실행: flutter test test/features/collection/undo_delete_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/content/word_cloud_store.dart';
import 'package:parrokit/core/shared/utils/undo_toast.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

/// 지우기를 서버가 거절한다.
class _Refuses extends FirestoreWordCloud {
  _Refuses({required super.firestore});

  @override
  Future<void> remove(String id) async => throw Exception('denied');
}

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    MySentenceStore.cloud = SentenceCloudStore(firestore: firestore);
    MyWordStore.cloud = FirestoreWordCloud(firestore: firestore);
  });

  tearDown(() {
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
  });

  Future<DefaultConversationSentence> sentence(String account) async =>
      (await MySentenceStore.load(account)).first;

  Future<void> pumpButton(
    WidgetTester tester,
    Future<void> Function(BuildContext context) onTap,
  ) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => onTap(context),
            child: const Text('열기'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  group('문장', () {
    test('같은 id와 넣은 때로 돌아와 메모가 이어지고, 나만 보는 문장이 된다', () async {
      await seedSentence(firestore, 'my-a',
          text: 'First',
          authorId: 'mina',
          sourceSharedId: 'shared-1',
          visibility: 'public',
          likeCount: 4,
          createdAt: DateTime(2026, 12, 1));
      await seedSentence(firestore, 'my-b',
          text: 'Second', createdAt: DateTime(2026, 12, 2));
      await SentenceActivityStore.setMemo('u1', 'my-a', '회의 때 쓴 말');
      final first = await sentence('u1');

      await MySentenceStore.remove('u1', first.id);
      expect((await MySentenceStore.load('u1')).map((s) => s.id), ['my-b']);
      final before = SentenceActivityStore.revision.value;
      await MySentenceStore.restore('u1', first);

      expect((await MySentenceStore.load('u1')).map((s) => s.id),
          ['my-a', 'my-b']);
      expect(SentenceActivityStore.revision.value, greaterThan(before));
      final data =
          (await firestore.collection('sentences').doc('my-a').get()).data()!;
      expect(data['visibility'], 'private');
      // 규칙이 새 문서의 좋아요 수를 0으로만 받는다.
      expect(data['likeCount'], 0);
      // 남의 문장을 가져온 것이면 원작자와 원본도 그대로다.
      expect(data['authorId'], 'mina');
      expect(data['sourceSharedId'], 'shared-1');
      expect((await SentenceActivityStore.load('u1', 'my-a')).memo, '회의 때 쓴 말');
    });

    test('그사이 같은 문장을 다시 넣었으면 둘로 만들지 않는다', () async {
      await seedSentence(firestore, 'my-a', text: 'First');
      final first = await sentence('u1');
      await MySentenceStore.remove('u1', first.id);
      await MySentenceStore.add('u1', language: '영어', text: 'First');
      await MySentenceStore.restore('u1', first);
      expect(await MySentenceStore.load('u1'), hasLength(1));
    });

    test('로그인하지 않아도 있던 자리로 돌아온다', () async {
      for (final text in ['One', 'Two', 'Three']) {
        await MySentenceStore.add('guest', language: '영어', text: text);
        // 넣은 때는 1000분의 1초까지만 적힌다.
        await Future<void>.delayed(const Duration(milliseconds: 3));
      }
      final two = (await MySentenceStore.load('guest'))[1];
      await MySentenceStore.remove('guest', two.id);
      await MySentenceStore.restore('guest', two);
      expect((await MySentenceStore.load('guest')).map((s) => s.text),
          ['One', 'Two', 'Three']);
    });

    testWidgets('상세에서 지우면 어느 문장인지 보이고, 되돌리기로 돌아온다', (tester) async {
      await seedSentence(firestore, 'my-a', text: 'See you at noon');
      final mine = await sentence('u1');
      await pumpButton(
          tester,
          (context) =>
              showSentenceDetails(context, sentence: mine, accountId: 'u1'));
      await tester.ensureVisible(find.text('내 문장에서 지우기'));
      await tester.tap(find.text('내 문장에서 지우기'));
      await tester.pumpAndSettle();

      final dialog = find.byKey(const ValueKey('delete-dialog'));
      expect(
          find.descendant(of: dialog, matching: find.text('See you at noon')),
          findsOneWidget);
      await tester.tap(find.descendant(of: dialog, matching: find.text('지우기')));
      await tester.pumpAndSettle();
      expect(await MySentenceStore.load('u1'), isEmpty);
      expect(find.text(sentenceDeletedMessage), findsOneWidget);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect((await MySentenceStore.load('u1')).single.id, 'my-a');
      expect(find.text(undoneMessage), findsOneWidget);
    });

    testWidgets('공유 중이던 문장은 되돌린 뒤 공유가 꺼졌다고 알린다', (tester) async {
      await seedSentence(firestore, 'my-a',
          text: 'Shared one', visibility: 'public');
      final mine = await sentence('u1');
      await pumpButton(
          tester,
          (context) => showSentenceDetails(context,
              sentence: mine,
              accountId: 'u1',
              authorName: '앵무',
              repository:
                  FirestoreSharedSentenceRepository(firestore: firestore)));
      await tester.ensureVisible(find.text('내 문장에서 지우기'));
      await tester.tap(find.text('내 문장에서 지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(find.text(sharedSentenceRestoredMessage), findsOneWidget);
    });
  });

  group('단어', () {
    test('같은 id로 서버에 돌아오고, 서버가 모르면 이 기기에 둔다', () async {
      await MyWordStore.add('u1', language: '영어', word: 'apple', meaning: '사과');
      final apple = (await MyWordStore.load('u1')).single;
      expect(await MyWordStore.remove('u1', apple.id), isTrue);
      expect(await MyWordStore.load('u1'), isEmpty);
      await MyWordStore.restore('u1', apple);
      final back = (await MyWordStore.load('u1')).single;
      expect(back.id, apple.id);
      expect(back.meaning, '사과');
      expect(
          (await firestore.collection('words').get()).docs.single.id, apple.id);
      // 두 번 눌러도 하나다.
      await MyWordStore.restore('u1', apple);
      expect(await MyWordStore.load('u1'), hasLength(1));

      await MyWordStore.add('guest', language: '영어', word: 'pear');
      final pear = (await MyWordStore.load('guest')).single;
      await MyWordStore.remove('guest', pear.id);
      await MyWordStore.restore('guest', pear);
      expect((await MyWordStore.load('guest')).single.id, pear.id);
    });

    testWidgets('상세에서 지우고 되돌리기를 누르면 돌아온다', (tester) async {
      await MyWordStore.add('u1', language: '영어', word: 'apple');
      final apple = (await MyWordStore.load('u1')).single;
      await pumpButton(tester,
          (context) => showWordDetails(context, word: apple, accountId: 'u1'));
      await tester.ensureVisible(find.text('단어 지우기'));
      await tester.tap(find.text('단어 지우기'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('delete-word-ok')));
      await tester.pumpAndSettle();
      expect(await MyWordStore.load('u1'), isEmpty);

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect((await MyWordStore.load('u1')).single.id, apple.id);
    });

    testWidgets('서버가 거절하면 지웠다고 하지 않는다', (tester) async {
      await MyWordStore.add('u1', language: '영어', word: 'apple');
      final apple = (await MyWordStore.load('u1')).single;
      MyWordStore.cloud = _Refuses(firestore: firestore);
      await pumpButton(
          tester,
          (context) =>
              removeWordWithUndo(ScaffoldMessenger.of(context), 'u1', apple));
      expect(find.text("'apple' 단어를 지웠어요."), findsNothing);
      expect(find.text('지우지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
      expect(find.text('되돌리기'), findsNothing);
    });
  });
}
