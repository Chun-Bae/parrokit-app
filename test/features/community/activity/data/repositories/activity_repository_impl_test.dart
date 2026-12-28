import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/community/activity/data/repositories/activity_repository_impl.dart';

void main() {
  group('ActivityRepositoryImpl', () {
    late FakeFirebaseFirestore firestore;
    late ActivityRepositoryImpl repository;

    setUp(() {
      firestore = FakeFirebaseFirestore();
      repository = ActivityRepositoryImpl(firestore: firestore);
    });

    // 게시판·질문의 '내가 쓴 글'은 `posts`를 **글쓴이 칸으로** 거른다. 투표·
    // 댓글 갈래만 시험하고 이 갈래는 결과를 안 봐서, 거르는 칸을 바꿔도
    // 통과했다(정리 잡 반복 158에서 변이가 살아남아 알았다).
    test('board/written은 내가 쓴 글만 가져온다', () async {
      await _seedPost(firestore,
          postId: 'mine', postType: 'board', authorId: 'u1');
      await _seedPost(firestore,
          postId: 'theirs', postType: 'board', authorId: 'u2');

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'board',
        activityType: 'written',
      );

      expect(page.items.map((item) => item.id), ['mine']);
    });

    test('vote/written은 작성글이 아닌 참여한 투표를 조회한다', () async {
      await _seedPost(firestore, postId: 'vote_1', postType: 'vote');
      await _seedPost(firestore, postId: 'vote_2', postType: 'vote');

      await firestore
          .collection('users')
          .doc('u1')
          .collection('voted_posts')
          .doc('vote_1')
          .set({'selectedOption': 0, 'votedAt': DateTime(2026, 6, 1)});

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'vote',
        activityType: 'written',
      );

      expect(page.items.length, 1);
      expect(page.items.first.id, 'vote_1');
      expect(page.items.first.sourcePostId, 'vote_1');
      expect(page.items.first.boardType, 'vote');
    });

    test('vote/written은 votedAt 내림차순으로 정렬된다', () async {
      await _seedPost(firestore, postId: 'vote_old', postType: 'vote');
      await _seedPost(firestore, postId: 'vote_new', postType: 'vote');

      await firestore
          .collection('users')
          .doc('u1')
          .collection('voted_posts')
          .doc('vote_old')
          .set({'selectedOption': 0, 'votedAt': DateTime(2026, 5, 1)});
      await firestore
          .collection('users')
          .doc('u1')
          .collection('voted_posts')
          .doc('vote_new')
          .set({'selectedOption': 0, 'votedAt': DateTime(2026, 6, 1)});

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'vote',
        activityType: 'written',
      );

      expect(page.items.length, 2);
      expect(page.items[0].id, 'vote_new');
      expect(page.items[1].id, 'vote_old');
    });

    // 첫 쪽은 가장 최근 것(정리 잡 반복 935). 목록을 끝에서 다시 최신순으로 정렬해서
    // 쿼리 정렬을 오름차순으로 뒤집어도 한 쪽 안에서는 차이가 없었다 - 투표·답변·좋아요한
    // 댓글 세 갈래가 살아남았다. 뒤집히면 **쪽 크기보다 많을 때 첫 쪽에 가장 오래된 것이
    // 나오고 최근 것은 뒤로 밀린다.**
    group('쪽 크기보다 많으면 첫 쪽은 가장 최근 것', () {
      test('vote/written', () async {
        for (final (id, month) in [('vote_old', 5), ('vote_new', 6)]) {
          await _seedPost(firestore, postId: id, postType: 'vote');
          await firestore
              .collection('users')
              .doc('u1')
              .collection('voted_posts')
              .doc(id)
              .set({'selectedOption': 0, 'votedAt': DateTime(2026, month, 1)});
        }
        final page = await repository.getActivities(
            userId: 'u1', boardType: 'vote', activityType: 'written', limit: 1);
        expect(page.items.map((a) => a.id), ['vote_new']);
      });

      test('question/commented', () async {
        await _seedPost(firestore, postId: 'q1', postType: 'question');
        for (final (id, month) in [('a_old', 5), ('a_new', 6)]) {
          await _seedComment(firestore,
              postId: 'q1',
              commentId: id,
              authorId: 'u1',
              postType: 'question',
              createdAt: DateTime(2026, month, 1));
        }
        final page = await repository.getActivities(
            userId: 'u1',
            boardType: 'question',
            activityType: 'commented',
            limit: 1);
        expect(page.items.map((a) => a.id), ['a_new']);
      });

      test('liked_comment', () async {
        await _seedPost(firestore, postId: 'b1', postType: 'board');
        for (final (id, month) in [('c_old', 5), ('c_new', 6)]) {
          await _seedComment(firestore,
              postId: 'b1', commentId: id, authorId: 'u2', postType: 'board');
          await firestore
              .collection('users')
              .doc('u1')
              .collection('comment_likes')
              .doc('b1_$id')
              .set({
            'postId': 'b1',
            'commentId': id,
            'createdAt': DateTime(2026, month, 1),
          });
        }
        final page = await repository.getActivities(
            userId: 'u1',
            boardType: 'board',
            activityType: 'liked_comment',
            limit: 1);
        expect(page.items.map((a) => a.id), ['c_new']);
      });
    });

    // 전에는 답글이 따로 한 줄(`commented_reply`)이었다(12-28에 합쳤다).
    test('question/commented는 답변과 그 밑의 답글을 함께 조회한다', () async {
      await _seedPost(firestore, postId: 'q1', postType: 'question');

      await _seedComment(
        firestore,
        postId: 'q1',
        commentId: 'answer_1',
        authorId: 'u1',
        postType: 'question',
        parentId: null,
      );
      await _seedComment(
        firestore,
        postId: 'q1',
        commentId: 'reply_1',
        authorId: 'u1',
        postType: 'question',
        parentId: 'answer_1',
      );

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'question',
        activityType: 'commented',
      );

      expect({for (final item in page.items) item.id}, {'answer_1', 'reply_1'});
      expect({for (final item in page.items) item.sourcePostId}, {'q1'});
    });

    test('liked_comment는 boardType으로 필터되고 sourcePostId를 유지한다', () async {
      await _seedPost(firestore, postId: 'b1', postType: 'board');
      await _seedPost(firestore, postId: 'q1', postType: 'question');

      await _seedComment(
        firestore,
        postId: 'b1',
        commentId: 'c_board',
        authorId: 'u2',
        postType: 'board',
      );
      await _seedComment(
        firestore,
        postId: 'q1',
        commentId: 'c_question',
        authorId: 'u3',
        postType: 'question',
      );

      await firestore
          .collection('users')
          .doc('u1')
          .collection('comment_likes')
          .doc('b1_c_board')
          .set({
        'postId': 'b1',
        'commentId': 'c_board',
        'createdAt': DateTime(2026, 6, 1),
      });
      await firestore
          .collection('users')
          .doc('u1')
          .collection('comment_likes')
          .doc('q1_c_question')
          .set({
        'postId': 'q1',
        'commentId': 'c_question',
        'createdAt': DateTime(2026, 6, 1),
      });

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'board',
        activityType: 'liked_comment',
      );

      expect(page.items.length, 1);
      expect(page.items.first.id, 'c_board');
      expect(page.items.first.sourcePostId, 'b1');
      expect(page.items.first.boardType, 'board');
    });

    test('liked_comment는 동일 commentId가 있어도 postId로 정확히 조회한다', () async {
      await _seedPost(firestore, postId: 'b1', postType: 'board');
      await _seedPost(firestore, postId: 'b2', postType: 'board');

      await _seedComment(
        firestore,
        postId: 'b1',
        commentId: 'c_same',
        authorId: 'u2',
        postType: 'board',
      );
      await _seedComment(
        firestore,
        postId: 'b2',
        commentId: 'c_same',
        authorId: 'u3',
        postType: 'board',
      );

      await firestore
          .collection('users')
          .doc('u1')
          .collection('comment_likes')
          .doc('b1_c_same')
          .set({
        'postId': 'b1',
        'commentId': 'c_same',
        'createdAt': DateTime(2026, 6, 1),
      });

      final page = await repository.getActivities(
        userId: 'u1',
        boardType: 'board',
        activityType: 'liked_comment',
      );

      expect(page.items.length, 1);
      expect(page.items.first.id, 'c_same');
      expect(page.items.first.sourcePostId, 'b1');
    });

    test('board/written은 cursor로 다음 페이지를 이어서 조회한다', () async {
      await _seedPost(
        firestore,
        postId: 'board_old',
        postType: 'board',
        authorId: 'u1',
        createdAt: DateTime(2026, 6, 1, 10),
      );
      await _seedPost(
        firestore,
        postId: 'board_new',
        postType: 'board',
        authorId: 'u1',
        createdAt: DateTime(2026, 6, 2, 10),
      );

      final firstPage = await repository.getActivities(
        userId: 'u1',
        boardType: 'board',
        activityType: 'written',
        limit: 1,
      );

      expect(firstPage.items.length, 1);
      expect(firstPage.hasMore, isTrue);
      expect(firstPage.nextCursor, isNotNull);
      expect(firstPage.items.first.id, 'board_new');

      final secondPage = await repository.getActivities(
        userId: 'u1',
        boardType: 'board',
        activityType: 'written',
        limit: 1,
        startAfter: firstPage.nextCursor,
      );

      expect(secondPage.items.length, 1);
      expect(secondPage.hasMore, isFalse);
      expect(secondPage.items.first.id, 'board_old');
    });
  });
}

Future<void> _seedPost(
  FakeFirebaseFirestore firestore, {
  required String postId,
  required String postType,
  String? authorId,
  DateTime? createdAt,
}) async {
  await firestore.collection('posts').doc(postId).set({
    'postType': postType,
    'category': 'free',
    'title': '$postType-title',
    'content': '$postType-content',
    'authorId': authorId ?? 'author_$postId',
    'authorNickname': 'author',
    'snippet': 'snippet',
    'createdAt': createdAt ?? DateTime(2026, 6, 1),
    'updatedAt': createdAt ?? DateTime(2026, 6, 1),
    'likeCount': 0,
    'commentCount': 0,
    'viewCount': 0,
  });
}

Future<void> _seedComment(
  FakeFirebaseFirestore firestore, {
  required String postId,
  required String commentId,
  required String authorId,
  required String postType,
  String? parentId,
  DateTime? createdAt,
}) async {
  await firestore
      .collection('posts')
      .doc(postId)
      .collection('comments')
      .doc(commentId)
      .set({
    'authorId': authorId,
    'authorNickname': 'writer',
    'content': 'comment-$commentId',
    'postType': postType,
    'parentId': parentId,
    'createdAt': createdAt ?? DateTime(2026, 6, 1),
    'updatedAt': createdAt ?? DateTime(2026, 6, 1),
    'likeCount': 0,
  });
}
