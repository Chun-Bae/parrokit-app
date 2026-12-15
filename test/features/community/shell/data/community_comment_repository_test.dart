// 댓글 저장소: 읽기·쓰기·고치기·지우기·좋아요(정리 잡 반복 262).
//
// `community_repository_comment.dart`(88줄 중 19줄 안 돎)는 Provider 테스트가 저장소를 가짜로
// 바꿔 Firestore 쓰기 모양을 안 봤다. 좋아요 취소와 내 좋아요 목록은 한 번도 안 돌았다.
// 틀리면 좋아요 수가 어긋나거나 다시 열었을 때 누른 하트가 비어 보인다.
//
// 가짜 Firestore 위의 진짜 `CommunityRepository`로 돈다.
//
// - 읽기: 쓴 차례대로, 글쓴이 닉네임은 사람 문서에서 덮는다. 못 읽으면 사람 말을 담은 Exception
// - 쓰기: 댓글 문서와 글의 댓글 수 +1을 함께
// - 고치기: 글과 고친 때만 / 지우기: 문서는 남기고 상태·글만 '삭제됨'으로
// - 좋아요: 누르면 내 좋아요 문서(`글id_댓글id`)와 수 +1, 취소하면 문서를 지우고 수 −1
// - 내 좋아요 목록: 문서의 commentId, 없으면 문서 id. 못 읽으면 빈 목록
//
// 실행: flutter test test/features/community/shell/data/community_comment_repository_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';

class _Broken extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw StateError('offline');
}

void main() {
  late FakeFirebaseFirestore fs;
  late CommunityRepository repo;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    repo = CommunityRepository(firestore: fs);
    await fs.collection('posts').doc('p1').set({'commentCount': 2});
    await fs.collection('profiles').doc('a1').set({'displayName': '새이름'});
  });

  DocumentReference<Map<String, dynamic>> commentRef(String id) =>
      fs.collection('posts').doc('p1').collection('comments').doc(id);
  Future<int> commentCount() async =>
      (await fs.collection('posts').doc('p1').get()).data()!['commentCount']
          as int;

  group('읽기', () {
    test('쓴 차례대로, 닉네임은 사람 문서에서 덮는다', () async {
      await commentRef('c2').set({
        'authorId': 'a1',
        'authorNickname': '옛이름',
        'content': '둘째',
        'createdAt': '2026-12-02T00:00:00.000',
      });
      await commentRef('c1').set({
        'authorId': 'a2',
        'authorNickname': '그대로',
        'content': '첫째',
        'createdAt': '2026-12-01T00:00:00.000',
      });
      final comments = await repo.getComments('p1');
      expect(comments.map((c) => c.id), ['c1', 'c2']);
      expect(comments.map((c) => c.authorNickname), ['그대로', '새이름']);
    });

    test('못 읽으면 사람 말을 담은 Exception', () async {
      final broken = CommunityRepository(firestore: _Broken());
      await expectLater(
          broken.getComments('p1'),
          throwsA(predicate(
              (e) => e is Exception && '$e'.contains('댓글을 불러오는데 실패했습니다'))));
    });
  });

  test('쓰기: 댓글 문서와 댓글 수 +1을 함께', () async {
    final saved = await repo.addComment(
        'p1',
        const Comment(
            id: '', authorId: 'a1', authorNickname: '새이름', content: '안녕'));
    expect(saved.id, isNotEmpty);
    expect(saved.createdAt, isNotNull);
    final doc = await commentRef(saved.id).get();
    expect(doc.data()!['content'], '안녕');
    expect(await commentCount(), 3);
  });

  test('고치기: 글과 고친 때만 바꾼다', () async {
    await commentRef('c1').set({'content': '오타', 'likeCount': 4});
    await repo.updateComment('p1', 'c1', '고침');
    final data = (await commentRef('c1').get()).data()!;
    expect(data['content'], '고침');
    expect(data['likeCount'], 4);
    expect(DateTime.tryParse(data['updatedAt'] as String), isNotNull);
  });

  test('지우기: 문서는 남기고 상태·글만 삭제됨으로', () async {
    await commentRef('c1').set({'content': '원래 글', 'likeCount': 4});
    await repo.deleteComment('p1', 'c1');
    final data = (await commentRef('c1').get()).data()!;
    expect(data['status'], deletedCommentStatus);
    expect(data['content'], deletedCommentContent);
    expect(data['likeCount'], 4);
  });

  test('없는 댓글을 고치거나 지우면 사람 말을 담은 Exception', () async {
    await expectLater(repo.updateComment('p1', 'none', 'x'),
        throwsA(predicate((e) => '$e'.contains('댓글 수정에 실패했습니다'))));
    await expectLater(repo.deleteComment('p1', 'none'),
        throwsA(predicate((e) => '$e'.contains('댓글 삭제에 실패했습니다'))));
  });

  group('좋아요', () {
    DocumentReference<Map<String, dynamic>> likeRef() => fs
        .collection('users')
        .doc('me')
        .collection('comment_likes')
        .doc('p1_c1');
    Future<int> likes() async =>
        (await commentRef('c1').get()).data()!['likeCount'] as int;

    setUp(() => commentRef('c1').set({'content': 'x', 'likeCount': 1}));

    test('누르면 내 좋아요 문서와 수 +1, 취소하면 지우고 −1', () async {
      await repo.toggleCommentLike('p1', 'c1', 'me', true);
      final like = (await likeRef().get()).data()!;
      expect([like['postId'], like['commentId']], ['p1', 'c1']);
      expect(await likes(), 2);

      await repo.toggleCommentLike('p1', 'c1', 'me', false);
      expect((await likeRef().get()).exists, isFalse);
      expect(await likes(), 1);
    });

    test('넘어지면 사람 말을 담은 Exception', () async {
      final broken = CommunityRepository(firestore: _Broken());
      await expectLater(broken.toggleCommentLike('p1', 'c1', 'me', true),
          throwsA(predicate((e) => '$e'.contains('댓글 좋아요 처리에 실패했습니다'))));
    });
  });

  group('내 좋아요 목록', () {
    test('commentId 칸, 없거나 비면 문서 id', () async {
      final likes =
          fs.collection('users').doc('me').collection('comment_likes');
      await likes.doc('p1_c1').set({'postId': 'p1', 'commentId': 'c1'});
      await likes.doc('old-c9').set({'postId': 'p1'});
      await likes.doc('old-c8').set({'commentId': ''});
      expect(await repo.getLikedCommentIds('me'), {'c1', 'old-c9', 'old-c8'});
    });

    test('못 읽으면 빈 목록', () async {
      final broken = CommunityRepository(firestore: _Broken());
      expect(await broken.getLikedCommentIds('me'), isEmpty);
    });
  });
}
