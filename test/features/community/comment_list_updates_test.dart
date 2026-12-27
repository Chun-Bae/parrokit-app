// 댓글 쓰기·고치기·지우기가 화면 목록의 맞는 자리를 바꾸는지(반복 708).
//
// `community_provider_comment.dart`에서 `==`↔`!=`를 바꿔도 통과한 아홉 자리:
// - 쓰기: 글 목록에서 그 글을 찾아(`p.id == postId`) 글 종류를 댓글에 싣고, 그 글의
//   댓글 수만 하나 올린다. 뒤집으면 엉뚱한 글의 수가 오르거나, 질문 글 댓글이
//   게시판 댓글로 적히거나, 수가 안 오른다
// - 고치기: 지운 댓글이면 막는다(`found != -1 && isDeleted`). 뒤집으면 지운 댓글에
//   글이 되살아난다. 고친 글은 그 댓글에만 넣는다
// - 지우기: 그 댓글만 '삭제된 댓글'로 바꾼다
//
// 실행: flutter test test/features/community/comment_list_updates_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  List<Post> posts = [];
  List<Comment> comments = [];
  final calls = <String>[];

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(posts: posts, lastDocument: null, hasMore: false);

  @override
  Future<List<Comment>> getComments(String postId) async => comments;

  @override
  Future<Comment> addComment(String postId, Comment comment) async {
    calls.add('add $postId ${comment.postType}');
    return comment.copyWith(id: 'new');
  }

  @override
  Future<void> updateComment(
      String postId, String commentId, String content) async {
    calls.add('update $commentId $content');
  }

  @override
  Future<void> deleteComment(String postId, String commentId) async {
    calls.add('delete $commentId');
  }
}

Post _post(String id, int comments) => Post(
      id: id,
      postType: 'question',
      category: '자유',
      title: id,
      content: '내용 $id',
      authorId: 'a',
      authorNickname: 'a',
      snippet: id,
      commentCount: comments,
    );

Comment _comment(String id, {String status = 'active'}) => Comment(
      id: id,
      authorId: 'me',
      authorNickname: '나',
      content: '글 $id',
      postId: 'q2',
      postType: 'question',
      status: status,
    );

void main() {
  late _Repo repo;
  late CommunityProvider provider;

  setUp(() async {
    repo = _Repo()
      ..posts = [_post('q1', 4), _post('q2', 7)]
      ..comments = [
        _comment('gone', status: deletedCommentStatus),
        _comment('live')
      ];
    provider = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    await provider.fetchPosts(postType: 'question', refresh: true);
    await provider.fetchComments('q2');
  });

  int countOf(String id) =>
      provider.posts.firstWhere((p) => p.id == id).commentCount;

  test('쓰면 그 글의 종류를 싣고 그 글의 댓글 수만 하나 올린다', () async {
    final ok = await provider.addComment('q2', '좋아요',
        authorId: 'me', authorNickname: '나');

    expect(ok, isTrue);
    expect(repo.calls, ['add q2 question']);
    expect(countOf('q2'), 8);
    expect(countOf('q1'), 4);
    expect(provider.commentsOf('q2').last.id, 'new');
  });

  test('지운 댓글은 고치지 않는다', () async {
    final ok = await provider.updateComment('q2', 'gone', '되살리기');

    expect(ok, isFalse);
    expect(repo.calls, isEmpty);
    expect(provider.commentsOf('q2').first.content, '글 gone');
  });

  test('고친 글은 그 댓글에만 들어간다', () async {
    final ok = await provider.updateComment('q2', 'live', '고친 글');

    expect(ok, isTrue);
    expect(repo.calls, ['update live 고친 글']);
    expect([for (final c in provider.commentsOf('q2')) c.content],
        ['글 gone', '고친 글']);
  });

  test('지우면 그 댓글만 삭제된 댓글이 된다', () async {
    repo.comments = [_comment('a'), _comment('b')];
    await provider.fetchComments('q2');

    final ok = await provider.deleteComment('q2', 'b');

    expect(ok, isTrue);
    expect([for (final c in provider.commentsOf('q2')) c.isDeleted],
        [false, true]);
    expect(provider.commentsOf('q2').last.content, deletedCommentContent);
  });
}
