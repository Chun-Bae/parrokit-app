// 하트를 누른 문장만 모아 보려는 사람(12-27, 손님 눈 목록 44 '소3').
//
// 전에는 하트가 줄 끝의 표시로만 남고 모아 볼 곳이 없었다. 둘러보기에서 남의
// 문장에 누른 하트는 새 문장에 밀리면 다시 찾을 길이 없었다.
//
// 실행: flutter test test/features/collection/liked_sentence_filter_test.dart
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/sentence_activity_store.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/shared_sentence_match.dart';
import 'package:parrokit/core/content/shared_sentence_repository.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_collection_preview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/sentence_seed.dart';

Finder key(String value) => find.byKey(ValueKey(value));
Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

void main() {
  late FakeFirebaseFirestore firestore;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
    MySentenceStore.cloud = null;
    firestore = FakeFirebaseFirestore();
  });

  String idOf(String text) => MySentenceStore.idFor('영어', text);

  Future<void> seed(String text, {bool liked = false}) async {
    await MySentenceStore.add('guest',
        language: '영어', text: text, translation: '뜻 $text');
    if (liked) await SentenceActivityStore.setLiked('guest', idOf(text), true);
  }

  Future<void> share(String id, String text, {DateTime? at}) =>
      seedSentence(firestore, id,
          ownerId: 'mina',
          text: text,
          topic: '카페',
          visibility: 'public',
          createdAt: at);

  /// 누가 보든 [likedIds]에 하트를 누른 것으로 돌려주는 둘러보기.
  Widget app({bool explore = false, Set<String> likedIds = const {}}) =>
      MaterialApp(
          home: Scaffold(
              body: SentenceCollectionPreview(
                  repository: _LikedRepository(firestore, likedIds),
                  exploreOnly: explore)));

  group('문장 탭', () {
    testWidgets('좋아요 칩은 하트를 누른 문장만 보여 주고, 다 비면 전체로 돌아간다', (tester) async {
      await seed('Good morning', liked: true);
      await seed('See you');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(chip(likedSentenceChip));
      await tester.pumpAndSettle();
      expect(find.text('Good morning'), findsOneWidget);
      expect(find.text('See you'), findsNothing);

      await SentenceActivityStore.setLiked(
          'guest', idOf('Good morning'), false);
      await tester.pumpAndSettle();
      expect(find.text('좋아요를 누른 문장이 없어요'), findsOneWidget);
      expect(find.text('문장 추가'), findsNothing);
      await tester.tap(find.descendant(
          of: key('my-sentences-empty'), matching: find.text('전체 보기')));
      await tester.pumpAndSettle();
      expect(find.text('See you'), findsOneWidget);
      expect(chip(likedSentenceChip), findsNothing);
    });

    testWidgets('하트가 하나도 없으면 칩을 두지 않는다', (tester) async {
      await seed('Good morning');
      await share('my-a', 'To go, please.');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(chip(likedSentenceChip), findsNothing);
    });

    testWidgets('둘러보기에서 누른 하트도 칩으로 다시 찾는다', (tester) async {
      await seed('Good morning');
      await share('my-a', 'To go, please.');
      await share('my-b', 'For here, please.');
      await tester.pumpWidget(app(likedIds: {'my-a'}));
      await tester.pumpAndSettle();
      expect(find.text('For here, please.'), findsOneWidget);
      await tester.tap(chip(likedSentenceChip));
      await tester.pumpAndSettle();
      expect(find.text('To go, please.'), findsOneWidget);
      expect(find.text('For here, please.'), findsNothing);
    });
  });

  testWidgets('둘러보기 화면: 내 문장에만 하트가 있으면 칩이 없고, 있으면 거른다', (tester) async {
    await seed('Good morning', liked: true);
    await share('my-a', 'To go, please.');
    await share('my-b', 'For here, please.');
    await tester.pumpWidget(app(explore: true));
    await tester.pumpAndSettle();
    expect(chip(likedSentenceChip), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(explore: true, likedIds: {'my-b'}));
    await tester.pumpAndSettle();
    await tester.tap(chip(likedSentenceChip));
    await tester.pumpAndSettle();
    expect(find.text('For here, please.'), findsOneWidget);
    expect(find.text('To go, please.'), findsNothing);
  });

  test('하트를 누른 공유 문장은 새 문장 뒤로 밀려도 목록에 남는다', () async {
    for (var i = 0; i < 5; i++) {
      await share('my-$i', 'Line $i', at: DateTime(2026, 12, 1 + i));
    }
    final repo = FirestoreSharedSentenceRepository(firestore: firestore);
    await repo.setLiked(sharedId: 'my-0', viewerId: 'v', liked: true);
    final list = await repo.list(language: '영어', viewerId: 'v', limit: 3);
    expect(list.map((s) => s.id), ['my-4', 'my-3', 'my-2', 'my-0']);
    expect(list.last.liked, isTrue);
  });

  test('하트를 누른 공유 문장을 저장하면 내 문장에도 하트가 남는다', () async {
    SharedSentence shared(String text, {required bool liked}) => SharedSentence(
        id: 'my-x',
        language: '영어',
        text: text,
        translation: '',
        pronunciation: '',
        topic: '카페',
        authorId: 'mina',
        authorName: 'Mina',
        likeCount: 1,
        importCount: 0,
        liked: liked);
    await seed('To go, please.');
    await seed('See you');
    await keepSharedLike('guest', shared('To go, please.', liked: true));
    await keepSharedLike('guest', shared('See you', liked: false));
    final all = await SentenceActivityStore.loadAll('guest');
    expect(all[idOf('To go, please.')]?.liked, isTrue);
    expect(all[idOf('See you')]?.liked ?? false, isFalse);
    // 저장하지 못한 문장이면 아무것도 남기지 않는다.
    await keepSharedLike('guest', shared('Never saved', liked: true));
    expect((await SentenceActivityStore.loadAll('guest')).length, all.length);
  });
}

class _LikedRepository extends FirestoreSharedSentenceRepository {
  _LikedRepository(FakeFirebaseFirestore firestore, this.likedIds)
      : super(firestore: firestore);

  final Set<String> likedIds;

  @override
  Future<List<SharedSentence>> list({
    required String language,
    required String viewerId,
    int limit = 30,
  }) async =>
      [
        for (final item in await super
            .list(language: language, viewerId: viewerId, limit: limit))
          item.copyWith(liked: likedIds.contains(item.id)),
      ];
}
