// 댓글 쓰기·고치기·지우기·좋아요 취소를 화면 목록에 옮기는 손잡이(정리 잡 반복 232).
//
// `community_provider_comment.dart`는 92줄 중 36줄이 안 돌았다(고치기·지우기 통째로).
// 불러오기 경합·좋아요 되돌리기는 다른 테스트가 묶었다(`community_comments_race_test.dart`,
// `community_provider_rollback_test.dart`).
//
// 묶는 약속:
// - 쓰기: 성공하면 목록 끝에 붙이고 그 글의 댓글 수를 1 올린다, 답글 대상을 비운다 / 실패면 false·'올리지 못했어요'
// - 고치기: 앞뒤 공백을 떼고 보낸다, 빈 글은 안 보낸다, **지운 댓글은 고치지 않는다**(되살아나지 않게) /
//   실패면 false·'고치지 못했어요'
// - 지우기: 목록에서 빼지 않고 '삭제된 댓글'로 바꾼다 / 실패면 그대로 두고 false
// - 좋아요 취소: 수를 1 내린다
// - 불러오기 실패: '불러오지 못했어요'
//
// 실행: flutter test test/features/community/shell/presentation/community_comment_writes_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  List<Post> posts = [];
  List<Comment> comments = [];
  Object? failWith;
  final calls = <String>[];

  Future<void> _maybeFail() async {
    if (failWith != null) throw failWith!;
  }

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(posts: posts, lastDocument: null, hasMore: false);

  @override
  Future<List<Comment>> getComments(String postId) async {
    await _maybeFail();
    return comments;
  }

  @override
  Future<Set<String>> getLikedCommentIds(String userId) async => {'c1'};

  @override
  Future<Comment> addComment(String postId, Comment comment) async {
    calls.add('add $postId ${comment.postType} ${comment.parentId}');
    await _maybeFail();
    return comment.copyWith(id: 'new');
  }

  @override
  Future<void> updateComment(
      String postId, String commentId, String content) async {
    calls.add('update $postId $commentId "$content"');
    await _maybeFail();
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    calls.add('delete $postId $commentId');
    await _maybeFail();
  }

  @override
  Future<void> toggleCommentLike(
      String postId, String commentId, String userId, bool isLiked) async {
    calls.add('like $commentId $isLiked');
  }
}

Post _post(String id, {String type = 'board', int comments = 0}) => Post(
      id: id,
      postType: type,
      category: '자유',
      title: id,
      content: id,
      authorId: 'a',
      authorNickname: 'a',
      snippet: id,
      commentCount: comments,
    );

Comment _comment(String id, {String? status, int likes = 0}) => Comment(
      id: id,
      authorId: 'me',
      authorNickname: 'me',
      content: '원래 $id',
      postId: 'p',
      likeCount: likes,
      status: status ?? 'active',
    );

void main() {
  late _Repo repo;
  late CommunityProvider provider;

  setUp(() async {
    repo = _Repo();
    provider = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    repo.posts = [_post('p', type: 'question', comments: 2)];
    repo.comments = [
      _comment('c1', likes: 3),
      _comment('gone', status: deletedCommentStatus)
    ];
    await provider.fetchPosts(refresh: true);
    await provider.fetchComments('p', currentUserId: 'me');
    repo.calls.clear();
  });

  List<String> contents() =>
      [for (final c in provider.commentsOf('p')) c.content];

  group('쓰기', () {
    test('목록 끝에 붙이고 글의 댓글 수를 1 올리고, 글 종류를 따라 보낸다', () async {
      final ok = await provider.addComment('p', '안녕',
          authorId: 'me', authorNickname: 'me');
      expect(ok, isTrue);
      expect(repo.calls, ['add p question null']);
      expect(provider.commentsOf('p').last.id, 'new');
      expect(provider.posts.single.commentCount, 3);
    });

    test('답글이면 부모를 달고, 보낸 뒤 답글 대상을 비운다', () async {
      provider.setReplyingTo('p', provider.commentsOf('p').first);
      await provider.addComment('p', '답', authorId: 'me', authorNickname: 'me');
      expect(repo.calls, ['add p question c1']);
      expect(provider.replyingToIn('p'), isNull);
    });

    test('실패하면 false, 목록·댓글 수 그대로, 올리지 못했다고 적는다', () async {
      repo.failWith = Exception('boom');
      final ok = await provider.addComment('p', '안녕',
          authorId: 'me', authorNickname: 'me');
      expect(ok, isFalse);
      expect(provider.commentsOf('p'), hasLength(2));
      expect(provider.posts.single.commentCount, 2);
      expect(provider.errorMessage, '올리지 못했어요. 잠시 뒤 다시 해 주세요.');
    });
  });

  group('고치기', () {
    test('앞뒤 공백을 떼고 보내고, 목록 글을 바꾼다', () async {
      expect(await provider.updateComment('p', 'c1', '  고친 글 '), isTrue);
      expect(repo.calls, ['update p c1 "고친 글"']);
      expect(contents().first, '고친 글');
    });

    test('빈 글은 보내지 않는다', () async {
      expect(await provider.updateComment('p', 'c1', '   '), isFalse);
      expect(repo.calls, isEmpty);
    });

    test('지운 댓글은 고치지 않는다(삭제 자리에 글이 되살아나지 않게)', () async {
      expect(await provider.updateComment('p', 'gone', '되살림'), isFalse);
      expect(repo.calls, isEmpty);
      expect(provider.commentsOf('p').last.isDeleted, isTrue);
    });

    test('실패하면 false, 글 그대로, 고치지 못했다고 적는다', () async {
      repo.failWith = Exception('boom');
      expect(await provider.updateComment('p', 'c1', '고친 글'), isFalse);
      expect(contents().first, '원래 c1');
      expect(provider.errorMessage, '고치지 못했어요. 잠시 뒤 다시 해 주세요.');
    });
  });

  group('지우기', () {
    test('목록에서 빼지 않고 삭제된 댓글로 바꾼다', () async {
      expect(await provider.deleteComment('p', 'c1'), isTrue);
      expect(repo.calls, ['delete p c1']);
      expect(provider.commentsOf('p'), hasLength(2));
      expect(provider.commentsOf('p').first.isDeleted, isTrue);
      expect(contents().first, deletedCommentContent);
    });

    test('실패하면 그대로 두고 false', () async {
      repo.failWith = Exception('boom');
      expect(await provider.deleteComment('p', 'c1'), isFalse);
      expect(provider.commentsOf('p').first.isDeleted, isFalse);
      expect(provider.errorMessage, deleteFailedShortMessage);
    });
  });

  test('이미 누른 좋아요를 다시 누르면 취소하고 수를 1 내린다', () async {
    await provider.toggleCommentLike('p', 'c1', 'me');
    expect(repo.calls, ['like c1 false']);
    expect(provider.commentsOf('p').first.likeCount, 2);
    expect(provider.likedCommentIds, isNot(contains('c1')));
  });

  test('불러오기 실패면 목록을 비우고 불러오지 못했다고 적는다', () async {
    repo.failWith = Exception('boom');
    await provider.fetchComments('p');
    expect(provider.commentsOf('p'), isEmpty);
    expect(provider.errorMessage, '불러오지 못했어요. 잠시 뒤 다시 해 주세요.');
  });
}
