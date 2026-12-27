// 활동 목록: 스크랩한 글·공감한 글과 쪽 넘기기(정리 잡 반복 242).
//
// `activity_repository_impl.dart`에서 스크랩한 글 갈래가 통째로 안 돌았다. 쓴 글·댓글·투표·공감 담기는
// `activity_repository_impl_test.dart`가 묶었다.
//
// 묶는 약속:
// - 스크랩한 글은 **스크랩한 때** 최근부터 쪽을 자르고, 고른 게시판 글만, 지워진 글은 빼고
//   **지금 동작(결함 후보): 쪽 안은 글 쓴 때로 다시 줄 세우고 날짜도 글 쓴 날을 보인다**
//   (공감한 글도 같다. 공감한 댓글은 누른 때를 쓴다)
// - 한 쪽이 꽉 차면 더 있다고, 다음 쪽 커서는 마지막 기록(문서 id·그때)
// - 공감한 글도 같은 꼴
//
// 다음 쪽을 실제로 읽는 것은 못 묶는다: fake_cloud_firestore는 내림차순 `startAfter([Timestamp])`에
// 빈 결과를 돌려준다(재 봄). 실제 Firestore와 다른 가짜의 한계다.
// - 사용자 id가 비면 빈 쪽, 저장소가 넘어지면 던진다(화면이 '못 불러왔다'고 말한다)
//
// 실행: flutter test test/features/community/activity/data/repositories/activity_scraps_paging_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/community/activity/data/repositories/activity_repository_impl.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';

class _Broken extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw StateError('unavailable');
}

void main() {
  late FakeFirebaseFirestore firestore;
  late ActivityRepositoryImpl repo;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repo = ActivityRepositoryImpl(firestore: firestore);
  });

  Future<void> post(String id, {String type = 'board', DateTime? at}) =>
      firestore.collection('posts').doc(id).set({
        'postType': type,
        'category': 'free',
        'title': 'title $id',
        'content': 'content $id',
        'authorId': 'someone',
        'authorNickname': 'someone',
        'snippet': 's',
        'createdAt': at ?? DateTime(2026, 1, 1),
        'likeCount': 0,
        'commentCount': 0,
        'viewCount': 0,
      });

  Future<void> mark(String collection, String postId, int day) => firestore
      .collection('users')
      .doc('me')
      .collection(collection)
      .doc(postId)
      .set({'createdAt': DateTime(2026, 6, day)});

  List<String> ids(page) => [for (final i in page.items) i.id as String];

  group('스크랩한 글', () {
    test('스크랩한 때 최근부터, 고른 게시판 글만, 지워진 글은 뺀다', () async {
      await post('old');
      await post('new');
      await post('q', type: 'question');
      await mark(scrapsCollection, 'old', 1);
      await mark(scrapsCollection, 'new', 5);
      await mark(scrapsCollection, 'q', 9);
      await mark(scrapsCollection, 'gone', 7);

      final page = await repo.getActivities(
          userId: 'me', boardType: 'board', activityType: scrapedActivity);
      expect(ids(page), ['new', 'old']);
      expect(page.items.first.activityType, scrapedActivity);
      expect(page.items.first.title, 'title new');
    });

    test('지금 동작(결함 후보): 쪽은 스크랩한 때로 자르지만 쪽 안은 글 쓴 때로 다시 줄 세운다', () async {
      await post('scrapped-early-written-late', at: DateTime(2026, 3, 1));
      await post('scrapped-late-written-early', at: DateTime(2026, 2, 1));
      await mark(scrapsCollection, 'scrapped-early-written-late', 1);
      await mark(scrapsCollection, 'scrapped-late-written-early', 9);
      final page = await repo.getActivities(
          userId: 'me', boardType: 'board', activityType: scrapedActivity);
      expect(ids(page),
          ['scrapped-early-written-late', 'scrapped-late-written-early']);
      expect(page.items.first.createdAt, DateTime(2026, 3, 1),
          reason: '보이는 날짜도 스크랩한 날이 아니라 글 쓴 날');
    });

    test('한 쪽이 꽉 차면 더 있다고 하고, 마지막 스크랩을 다음 쪽 커서로', () async {
      for (var day = 1; day <= 5; day++) {
        await post('p$day');
        await mark(scrapsCollection, 'p$day', day);
      }
      final first = await repo.getActivities(
          userId: 'me',
          boardType: 'board',
          activityType: scrapedActivity,
          limit: 3);
      expect(ids(first), ['p5', 'p4', 'p3']);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor?.documentId, 'p3');
      expect(first.nextCursor?.sortValue, DateTime(2026, 6, 3));
    });

    test('스크랩이 없으면 빈 쪽, 커서도 없다', () async {
      final page = await repo.getActivities(
          userId: 'me', boardType: 'board', activityType: scrapedActivity);
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
      expect(page.nextCursor, isNull);
    });
  });

  test('공감한 글도 공감한 때 최근부터, 꽉 차면 더 있다고', () async {
    for (var day = 1; day <= 3; day++) {
      await post('l$day');
      await mark(likesCollection, 'l$day', day);
    }
    final first = await repo.getActivities(
        userId: 'me',
        boardType: 'board',
        activityType: likedActivity,
        limit: 2);
    expect(ids(first), ['l3', 'l2']);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor?.documentId, 'l2');
  });

  test('사용자 id가 비면 빈 쪽', () async {
    final page = await repo.getActivities(
        userId: '', boardType: 'board', activityType: scrapedActivity);
    expect(page.items, isEmpty);
  });

  // 전에는 빈 쪽을 돌려줘서, 못 읽은 것이 '아직 작성한 글이 없어요'가 됐다
  // (손님 눈 목록 28 '포2').
  test('저장소가 넘어지면 빈 쪽이 아니라 던진다', () async {
    final broken = ActivityRepositoryImpl(firestore: _Broken());
    await expectLater(
      broken.getActivities(
          userId: 'me', boardType: 'board', activityType: scrapedActivity),
      throwsA(predicate(looksOffline)),
    );
  });
}
