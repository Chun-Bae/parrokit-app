// 홈 '공유 문장' 카드의 좋아요·저장 단추와 불러오기 실패 화면(정리 잡 반복 400).
//
// 좋아요는 누르자마자 화면에 반영하고, 서버에 못 적으면 되돌린다. 저장은 내
// 문장에 넣고 가져간 사람 수를 센다 - 내가 올린 문장은 세지도, 빼지도 않는다.
//
// 실행: flutter test test/features/home/trending_sentences_actions_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_share_text.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/trending_sentences_preview.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 좋아요를 적지 못하는 저장소.
class _LikeFails extends FirestoreSharedSentenceRepository {
  _LikeFails({super.firestore});

  @override
  Future<void> setLiked({
    required String sharedId,
    required String viewerId,
    required bool liked,
  }) async =>
      throw StateError('서버가 막혔다');
}

/// 처음 한 번은 목록을 못 읽는 저장소.
class _PopularFails extends FirestoreSharedSentenceRepository {
  _PopularFails({super.firestore});

  int failures = 1;

  @override
  Future<List<SharedSentence>> popular({
    required String language,
    required String viewerId,
    int limit = 5,
  }) async {
    if (failures > 0) {
      failures--;
      throw StateError('서버가 막혔다');
    }
    return super.popular(language: language, viewerId: viewerId, limit: limit);
  }
}

/// 가져간 수를 세 달라고 부른 횟수를 센다.
class _ImportSpy extends FirestoreSharedSentenceRepository {
  _ImportSpy({super.firestore});

  int calls = 0;

  @override
  Future<bool> recordImport({
    required String sharedId,
    required String viewerId,
  }) {
    calls++;
    return super.recordImport(sharedId: sharedId, viewerId: viewerId);
  }
}

/// 인터넷이 없어 가져간 수를 못 올리고 답도 없는 저장소.
class _ImportHangs extends FirestoreSharedSentenceRepository {
  _ImportHangs({super.firestore});

  @override
  Future<bool> recordImport({
    required String sharedId,
    required String viewerId,
  }) =>
      Completer<bool>().future;
}

// 내 문장 저장소에 cloud를 두지 않아 'me'도 기기에 적는다. 기기 쪽은 원본 id를
// 적지 않으므로, 저장 표시는 같은 언어·같은 글로 찾는다(savedCopyOfShared).
late FakeFirebaseFirestore firestore;

Widget app(SharedSentenceRepository repo,
    {bool signedIn = true, String language = '영어'}) {
  final preview = MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: TrendingSentencesPreview(
          language: language,
          onViewAll: () {},
          repository: repo,
        ),
      ),
    ),
  );
  if (!signedIn) return preview;
  return ChangeNotifierProvider<UserProvider>.value(
      value: _User(), child: preview);
}

Future<Map<String, dynamic>> doc(String id) async =>
    (await firestore.collection('sentences').doc(id).get()).data()!;

Future<bool> likedByMe(String id) async => (await firestore
        .collection('users')
        .doc('me')
        .collection('sentence_likes')
        .doc(id)
        .get())
    .exists;

Finder likeIcon(IconData icon) =>
    find.descendant(of: find.byTooltip('좋아요'), matching: find.byIcon(icon));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
  });

  group('좋아요', () {
    testWidgets('로그인하지 않았으면 안내만 하고 세지 않는다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Like me', likeCount: 3, ownerId: 'mina');
      await tester.pumpWidget(app(
          FirestoreSharedSentenceRepository(firestore: firestore),
          signedIn: false));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('좋아요'));
      await tester.pump();

      expect(find.text(likeNeedsLoginMessage), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(likeIcon(Icons.favorite_border_rounded), findsOneWidget);
      expect((await doc('b'))['likeCount'], 3);
    });

    testWidgets('누르면 바로 하나 늘고 서버에도 적는다. 다시 누르면 뺀다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Like me', likeCount: 3, ownerId: 'mina');
      await tester.pumpWidget(
          app(FirestoreSharedSentenceRepository(firestore: firestore)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('좋아요'));
      await tester.pumpAndSettle();
      expect(find.text('4'), findsOneWidget);
      expect(likeIcon(Icons.favorite_rounded), findsOneWidget);
      expect((await doc('b'))['likeCount'], 4);
      expect(await likedByMe('b'), isTrue);

      await tester.tap(find.byTooltip('좋아요'));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(likeIcon(Icons.favorite_border_rounded), findsOneWidget);
      expect((await doc('b'))['likeCount'], 3);
      expect(await likedByMe('b'), isFalse);
    });

    testWidgets('서버에 못 적으면 되돌리고 알린다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Like me', likeCount: 3, ownerId: 'mina');
      await tester.pumpWidget(app(_LikeFails(firestore: firestore)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('좋아요'));
      await tester.pumpAndSettle();

      expect(find.text(likeFailedMessage), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(likeIcon(Icons.favorite_border_rounded), findsOneWidget);
    });
  });

  group('저장', () {
    testWidgets('남의 문장을 저장하면 가져간 사람으로 한 번 센다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Take me', ownerId: 'mina');
      await tester.pumpWidget(
          app(FirestoreSharedSentenceRepository(firestore: firestore)));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('내 문장에 저장'));
      await tester.pumpAndSettle();

      expect(find.text(sentenceSavedToMineMessage), findsOneWidget);
      final mine = await MySentenceStore.load('me');
      expect(mine.map((e) => e.text), ['Take me']);
      expect((await doc('b'))['importCount'], 1);

      // 카드가 들고 있는 수도 하나 올라, 상세를 열면 바로 보인다(정리 잡 반복
      // 830 - 그 카드를 고르는 `item.id == sentence.id`를 뒤집어도 통과했다).
      await tester.tap(find.text('Take me'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('detail-import-count')))
              .data,
          '1');
    });

    testWidgets('저장한 문장을 다시 누르면 내 문장에서 뺀다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Take me', ownerId: 'mina');
      await tester.pumpWidget(
          app(FirestoreSharedSentenceRepository(firestore: firestore)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('내 문장에 저장'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('내 문장에서 빼기'));
      await tester.pumpAndSettle();

      expect(find.text(sentenceRemovedFromMineMessage), findsOneWidget);
      expect(await MySentenceStore.load('me'), isEmpty);
      expect(find.byTooltip('내 문장에 저장'), findsOneWidget);
    });

    testWidgets('잘못 뺐으면 되돌리기로 연습하던 그 문장이 돌아온다', (tester) async {
      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Take me', ownerId: 'mina');
      await tester.pumpWidget(
          app(FirestoreSharedSentenceRepository(firestore: firestore)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('내 문장에 저장'));
      await tester.pumpAndSettle();
      final saved = (await MySentenceStore.load('me')).single;

      await tester.tap(find.byTooltip('내 문장에서 빼기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();

      final back = (await MySentenceStore.load('me')).single;
      expect(back.id, saved.id);
      expect(find.byTooltip('내 문장에서 빼기'), findsOneWidget);
      // 되돌린 것은 새로 가져간 것이 아니다.
      expect((await doc('b'))['importCount'], 1);
    });

    testWidgets('내가 올린 문장은 세지 않고, 빼지도 않는다', (tester) async {
      await seedSentence(firestore, 'mine',
          visibility: 'public', text: 'My own', ownerId: 'me');
      final repo = _ImportSpy(firestore: firestore);
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('내 문장에 저장'));
      await tester.pumpAndSettle();
      expect((await doc('mine'))['importCount'], 0);
      // 저장소도 제 글은 안 세지만, 화면이 아예 묻지 않는다.
      expect(repo.calls, 0);

      await tester.tap(find.byTooltip('내 문장에서 빼기'));
      await tester.pumpAndSettle();
      expect(find.text(sentenceIsMineMessage), findsOneWidget);
      expect((await MySentenceStore.load('me')).map((e) => e.text), ['My own']);
    });
  });

  testWidgets('목록을 못 읽으면 알리고, 다시 시도하면 읽는다', (tester) async {
    await seedSentence(firestore, 'b',
        visibility: 'public', text: 'Back again', ownerId: 'mina');
    await tester.pumpWidget(app(_PopularFails(firestore: firestore)));
    await tester.pumpAndSettle();

    expect(find.text('공유된 문장을 불러오지 못했어요'), findsOneWidget);
    expect(find.text('Back again'), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(find.text('공유된 문장을 불러오지 못했어요'), findsNothing);
    expect(find.text('Back again'), findsOneWidget);
  });

  // 정리 잡 반복 484: 언어를 바꾸면 그 언어로 다시 읽고, 카드를 누르면 상세를 연다.
  testWidgets('배우는 말을 바꾸면 그 말의 공유 문장으로 다시 읽는다', (tester) async {
    await seedSentence(firestore, 'en',
        visibility: 'public', text: 'Hello there', ownerId: 'mina');
    await seedSentence(firestore, 'ja',
        visibility: 'public', text: 'こんにちは', ownerId: 'mina', language: '일본어');
    final repo = FirestoreSharedSentenceRepository(firestore: firestore);
    await tester.pumpWidget(app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Hello there'), findsOneWidget);
    expect(find.text('こんにちは'), findsNothing);

    await tester.pumpWidget(app(repo, language: '일본어'));
    await tester.pumpAndSettle();
    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('Hello there'), findsNothing);
  });

  testWidgets('카드를 누르면 그 문장의 상세를 연다', (tester) async {
    await seedSentence(firestore, 'b',
        visibility: 'public', text: 'Take me', ownerId: 'mina');
    await tester.pumpWidget(
        app(FirestoreSharedSentenceRepository(firestore: firestore)));
    await tester.pumpAndSettle();
    expect(find.text('Take me'), findsOneWidget);

    await tester.tap(find.text('Take me'));
    await tester.pumpAndSettle();
    // 카드 아래에 상세 시트가 떠서 같은 글이 하나 더 보인다.
    expect(find.text('Take me'), findsNWidgets(2));
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  // 다른 곳에서 공유 문장이 바뀌면 조용히 다시 읽는다(정리 잡 반복 546).
  // 조용히 읽다 실패하면 보던 목록을 그대로 둔다 - 실패 안내로 바꾸면 홈에서
  // 멀쩡히 보이던 카드가 갑자기 사라진다.
  group('조용히 다시 읽기', () {
    testWidgets('다른 곳에서 바뀌면 다시 읽어 새 문장이 보인다', (tester) async {
      await seedSentence(firestore, 'a',
          visibility: 'public', text: 'First one', ownerId: 'mina');
      await tester
          .pumpWidget(app(_PopularFails(firestore: firestore)..failures = 0));
      await tester.pumpAndSettle();
      expect(find.text('First one'), findsOneWidget);

      await seedSentence(firestore, 'b',
          visibility: 'public', text: 'Second one', ownerId: 'mina');
      SharedSentenceRepository.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('Second one'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('조용히 읽다 실패하면 보던 목록을 그대로 둔다', (tester) async {
      await seedSentence(firestore, 'a',
          visibility: 'public', text: 'First one', ownerId: 'mina');
      final repo = _PopularFails(firestore: firestore)..failures = 0;
      await tester.pumpWidget(app(repo));
      await tester.pumpAndSettle();

      repo.failures = 1;
      SharedSentenceRepository.revision.value++;
      await tester.pumpAndSettle();
      expect(find.text('First one'), findsOneWidget);
      expect(find.text('공유된 문장을 불러오지 못했어요'), findsNothing);
    });
  });

  // 손님 눈 목록 23 '하2'(12-25)
  testWidgets('가져간 수를 못 올려도 저장했다고 바로 알린다', (tester) async {
    await seedSentence(firestore, 'b',
        visibility: 'public', text: 'Keep me', likeCount: 3, ownerId: 'mina');
    await tester.pumpWidget(app(_ImportHangs(firestore: firestore)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('내 문장에 저장'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(sentenceSavedToMineMessage), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
