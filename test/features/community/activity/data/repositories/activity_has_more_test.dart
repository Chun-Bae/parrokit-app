// 활동 목록: 참여한 투표·쓴 댓글·공감한 댓글의 '더 있음'과 갈래(반복 706).
//
// `==`↔`!=`를 바꿔도 통과한 자리:
// - 세 갈래의 `hasMore = snap.docs.length == limit` — 스크랩·공감한 글은
//   `activity_scraps_paging_test.dart`가 묶었지만 이 셋은 아무도 안 봤다.
//   뒤집으면 꽉 찬 쪽에서 '더 없음', 덜 찬 쪽에서 '더 있음'이 된다
// - 공감한 댓글의 제목은 '좋아요한 댓글', 쓴 댓글은 '댓글 작성'
//
// 실행: flutter test test/features/community/activity/data/repositories/activity_has_more_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/activity/data/repositories/activity_repository_impl.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_page.dart';
import 'package:parrokit/features/community/shell/data/community_collections.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late ActivityRepositoryImpl repo;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    repo = ActivityRepositoryImpl(firestore: firestore);
  });

  Future<void> post(String id, String type) =>
      firestore.collection('posts').doc(id).set({
        'postType': type,
        'category': 'free',
        'title': 'title $id',
        'content': 'content $id',
        'authorId': 'someone',
        'authorNickname': 'someone',
        'snippet': 's',
        'createdAt': DateTime(2026, 1, 1),
        'likeCount': 0,
        'commentCount': 0,
        'viewCount': 0,
      });

  Future<void> comment(String postId, String id, int day,
          {String author = 'me', String type = 'board'}) =>
      firestore
          .collection('posts')
          .doc(postId)
          .collection(commentsCollection)
          .doc(id)
          .set({
        'authorId': author,
        'authorNickname': 'writer',
        'content': 'comment $id',
        'postType': type,
        'parentId': null,
        'createdAt': DateTime(2026, 6, day),
        'updatedAt': DateTime(2026, 6, day),
        'likeCount': 0,
      });

  CollectionReference mine(String collection) =>
      firestore.collection('users').doc('me').collection(collection);

  Future<ActivityPage> page(String board, String activity, int limit) =>
      repo.getActivities(
          userId: 'me', boardType: board, activityType: activity, limit: limit);

  group('참여한 투표', () {
    setUp(() async {
      for (var day = 1; day <= 3; day++) {
        await post('v$day', 'vote');
        await mine(votedPostsCollection).doc('v$day').set(
            {selectedOptionField: 0, votedAtField: DateTime(2026, 6, day)});
      }
    });

    test('꽉 찬 쪽이면 더 있다고 한다', () async {
      final first = await page('vote', writtenActivity, 2);
      expect(first.items.length, 2);
      expect(first.hasMore, isTrue);
      // 다음 쪽 자리는 이 쪽 마지막 것(정리 잡 반복 903).
      expect(first.nextCursor?.documentId, 'v2');
    });

    test('덜 찬 쪽이면 더 없다고 한다', () async {
      final all = await page('vote', writtenActivity, 5);
      expect(all.items.length, 3);
      expect(all.hasMore, isFalse);
    });
  });

  group('쓴 댓글', () {
    setUp(() async {
      await post('b1', 'board');
      for (var day = 1; day <= 3; day++) {
        await comment('b1', 'c$day', day);
      }
    });

    test('일반 게시판의 내 댓글을 최근부터 보이고, 제목은 댓글 작성', () async {
      final all = await page('board', commentedActivity, 5);
      expect([for (final i in all.items) i.id], ['c3', 'c2', 'c1']);
      expect(all.items.first.title, '댓글 작성');
      expect(all.hasMore, isFalse);
    });

    test('꽉 찬 쪽이면 더 있다고 한다', () async {
      final first = await page('board', commentedActivity, 2);
      expect(first.items.length, 2);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor?.documentId, 'c2');
    });
  });

  group('공감한 댓글', () {
    setUp(() async {
      await post('b1', 'board');
      for (var day = 1; day <= 3; day++) {
        await comment('b1', 'c$day', day, author: 'other');
        await mine(commentLikesCollection).doc('b1_c$day').set({
          'postId': 'b1',
          'commentId': 'c$day',
          'createdAt': DateTime(2026, 7, day),
        });
      }
    });

    test('제목은 좋아요한 댓글, 덜 찬 쪽이면 더 없다', () async {
      final all = await page('board', likedCommentActivity, 5);
      expect(all.items.length, 3);
      expect(all.items.first.title, '좋아요한 댓글');
      expect(all.hasMore, isFalse);
    });

    test('꽉 찬 쪽이면 더 있다고 한다', () async {
      final first = await page('board', likedCommentActivity, 2);
      expect(first.items.length, 2);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor?.documentId, 'b1_c2');
    });
  });

  // 쓴 글(정리 잡 반복 903). 이 갈래는 아무도 안 봐서 '시각 순 질의가 비었는지'를
  // 뒤집어도 통과했다 - 그러면 글이 딱 한 쪽만큼일 때 '더 있음'을 두 번째 길
  // (`_fetchFallbackPostDocs`, '한 쪽보다 많은지')로 답해 꽉 찬 쪽에서 '더 없음'이 된다.
  group('쓴 글', () {
    setUp(() async {
      for (var day = 1; day <= 2; day++) {
        await firestore.collection('posts').doc('m$day').set({
          'postType': 'board',
          'category': 'free',
          'title': 'mine $day',
          'content': 'content $day',
          'authorId': 'me',
          'authorNickname': 'me',
          'snippet': 's',
          'createdAt': DateTime(2026, 6, day),
          'likeCount': 0,
          'commentCount': 0,
          'viewCount': 0,
        });
      }
    });

    test('꽉 찬 쪽이면 더 있다고 하고 다음 쪽 자리를 준다', () async {
      final first = await page('board', writtenActivity, 2);
      expect([for (final i in first.items) i.id], ['m2', 'm1']);
      expect(first.hasMore, isTrue);
      expect(first.nextCursor?.documentId, 'm1');
    });
  });

  // 남의 것·다른 게시판 것은 섞지 않는다(정리 잡 반복 916). 쓴 댓글·쓴 글의 질의
  // 거르기(`where(authorId)`·`where(postType)`)를 빼도 통과했다 - 내 것만, 그
  // 게시판 것만 넣은 테스트뿐이었다. 빠지면 **남이 쓴 댓글이 '내 댓글'에** 뜨고,
  // 투표 글에 단 댓글·투표 글이 게시판 탭에 섞인다.
  group('내 것만, 이 게시판 것만', () {
    test('쓴 댓글: 남의 댓글과 다른 게시판 댓글은 빼고', () async {
      await post('b1', 'board');
      await post('v1', 'vote');
      await comment('b1', 'mine', 1);
      await comment('b1', 'theirs', 2, author: 'other');
      await comment('v1', 'onVote', 3, type: 'vote');
      final got = await page('board', commentedActivity, 10);
      expect([for (final i in got.items) i.id], ['mine']);
    });

    test('쓴 글: 다른 게시판 글은 빼고', () async {
      for (final (id, type) in [('mb', 'board'), ('mv', 'vote')]) {
        await firestore.collection('posts').doc(id).set({
          'postType': type,
          'category': 'free',
          'title': id,
          'content': 'c',
          'authorId': 'me',
          'authorNickname': 'me',
          'snippet': 's',
          'createdAt': DateTime(2026, 6, 1),
          'likeCount': 0,
          'commentCount': 0,
          'viewCount': 0,
        });
      }
      final got = await page('board', writtenActivity, 10);
      expect([for (final i in got.items) i.id], ['mb']);
    });
  });

  // 아무것도 없는 사람(정리 잡 반복 903). '이 쪽에 문서가 있을 때만 다음 쪽 자리를
  // 만든다'를 뒤집어도 통과했다 - 그러면 꽉 찬 쪽에 다음 자리가 없어 넘기기가
  // 멈추고, 빈 쪽은 `docs.last`에서 던진다.
  group('빈 쪽', () {
    for (final (board, activity) in [
      ('vote', writtenActivity),
      ('board', commentedActivity),
      ('board', likedCommentActivity),
    ]) {
      test('$board/$activity: 던지지 않고 다음 자리도 없다', () async {
        final empty = await page(board, activity, 2);
        expect(empty.items, isEmpty);
        expect(empty.hasMore, isFalse);
        expect(empty.nextCursor, isNull);
      });
    }
  });
}
