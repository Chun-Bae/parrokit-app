// 질문 올리기·답변 채택: 크래커가 오가는 두 서버 부르기(정리 잡 반복 251).
//
// 저장소의 `createQuestion`·`acceptAnswer` 부르기(16줄)와 Provider의 두 손잡이(28줄)가
// 테스트에서 한 줄도 돌지 않았다. 크래커는 서버가 깎고 준다. 앱이 보내는 값이
// 어긋나면 마감 시각이 9시간 밀리거나 엉뚱한 보상이 걸린다.
//
// - 질문: 글을 `post`로 싣고, 보상은 넘긴 크래커로 덮고, 마감은 UTC로 보낸다
// - 채택: 글 id·댓글 id만 보낸다(보상·답변자는 서버가 글과 댓글에서 읽는다)
// - 서버가 거절하면 서버 말을 담은 Exception(말이 비면 빈 Exception — 지금 동작)
// - Provider: 질문이 올라가면 목록을 처음부터 다시 읽고, 실패면 사람 말로 적는다
// - 채택: 성공하면 목록의 글을 '해결됨'·채택 댓글로, 댓글은 채택됨으로 바꾼다
// - 가짜 글은 서버에 쓰지 않는다
//
// 실행: flutter test test/features/community/question/community_question_crackers_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _Functions extends Fake implements FirebaseFunctions {
  Object? answer;
  Object? failWith;
  final calls = <(String, Map)>[];

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _Callable(this, name);
}

class _Callable extends Fake implements HttpsCallable {
  _Callable(this.owner, this.name);
  final _Functions owner;
  final String name;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    owner.calls.add((name, Map.of(parameters as Map)));
    if (owner.failWith != null) throw owner.failWith!;
    return _Result<T>(owner.answer as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

FirebaseFunctionsException _fnError(String code, [String? message]) =>
    // ignore: invalid_use_of_protected_member
    FirebaseFunctionsException(code: code, message: message ?? '');

/// 목록·댓글 읽기만 손으로 돌려준다. 서버 부르기는 진짜 저장소 코드로 돈다.
class _Repo extends CommunityRepository {
  _Repo(FirebaseFunctions functions)
      : super(firestore: FakeFirebaseFirestore(), functions: functions);

  List<Post> page = [];
  List<Comment> comments = [];
  int reads = 0;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    reads++;
    return PostPage(posts: page, lastDocument: null, hasMore: false);
  }

  @override
  Future<List<Comment>> getComments(String postId) async => comments;
}

Post _question(String id, {int reward = 30, DateTime? expireAt}) => Post(
      id: id,
      postType: questionPostType,
      category: '자유',
      title: '질문 $id',
      content: '내용',
      authorId: 'me',
      authorNickname: '나',
      snippet: '내용',
      rewardCrackers: reward,
      expireAt: expireAt,
    );

void main() {
  late _Functions functions;
  late _Repo repo;

  setUp(() {
    functions = _Functions();
    repo = _Repo(functions);
  });

  group('저장소: 질문 올리기', () {
    test('글을 싣고 보상은 넘긴 값으로, 마감은 UTC로', () async {
      final local = DateTime(2026, 12, 3, 21, 30);
      final post = _question('q1', reward: 10, expireAt: local);
      functions.answer = {'post': post.toJson()};
      final saved = await repo.addQuestion(post, 'me', 50);

      final (name, params) = functions.calls.single;
      expect(name, 'createQuestion');
      final sent = params['post'] as Map;
      expect(sent['id'], 'q1');
      expect(sent['rewardCrackers'], 50);
      expect(sent['expireAt'], local.toUtc().toIso8601String());
      expect(sent['expireAt'], endsWith('Z'));
      expect(saved.id, 'q1');
    });

    test('마감이 없으면 싣지 않는다', () async {
      final post = _question('q2');
      functions.answer = {'post': post.toJson()};
      await repo.addQuestion(post, 'me', 0);
      expect((functions.calls.single.$2['post'] as Map).containsKey('expireAt'),
          isFalse);
    });

    test('서버가 거절하면 서버 말을 담는다', () async {
      functions.failWith = _fnError('failed-precondition', '크래커가 모자라요.');
      await expectLater(repo.addQuestion(_question('q'), 'me', 30),
          throwsA(predicate((e) => '$e' == 'Exception: 크래커가 모자라요.')));
    });

    // 지금 동작: `FirebaseFunctionsException.message`는 만들 때 늘 글을 받는다.
    // 서버 말이 비면 빈 글이 와서 `?? '질문 등록에 실패했습니다.'`에 닿지 않는다.
    // 사람에게는 Provider가 정해 둔 말로 바꿔 보이므로(아래) 드러나지 않는다.
    test('지금 동작: 서버 말이 비면 빈 Exception', () async {
      functions.failWith = _fnError('internal');
      await expectLater(repo.addQuestion(_question('q'), 'me', 30),
          throwsA(predicate((e) => '$e' == 'Exception: ')));
    });
  });

  group('저장소: 답변 채택', () {
    test('글 id와 댓글 id만 보낸다', () async {
      await repo.acceptAnswer(
          postId: 'q1', commentId: 'c1', answererId: 'u2', rewardCrackers: 30);
      expect(functions.calls.single.$1, 'acceptAnswer');
      expect(functions.calls.single.$2, {'postId': 'q1', 'commentId': 'c1'});
    });

    test('서버가 거절하면 서버 말을 담는다', () async {
      functions.failWith = _fnError('permission-denied', '글쓴이만 채택할 수 있어요.');
      await expectLater(
          repo.acceptAnswer(
              postId: 'q1',
              commentId: 'c1',
              answererId: 'u2',
              rewardCrackers: 0),
          throwsA(predicate((e) => '$e'.contains('글쓴이만 채택할 수 있어요.'))));
    });
  });

  group('Provider', () {
    late CommunityProvider provider;
    setUp(() {
      provider = CommunityProvider(
        repository: repo,
        userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
      );
    });

    Future<bool> ask({String? postId}) => provider.addQuestion(
          title: '질문 제목입니다',
          content: '질문 내용입니다',
          category: '자유',
          authorId: 'me',
          authorNickname: '나',
          rewardCrackers: 20,
          expireAt: DateTime(2026, 12, 10),
          postId: postId,
        );

    test('질문이 올라가면 준 id로 싣고 목록을 처음부터 다시 읽는다', () async {
      functions.answer = {'post': _question('given').toJson()};
      expect(await ask(postId: 'given'), isTrue);
      final sent = functions.calls.single.$2['post'] as Map;
      expect(sent['id'], 'given');
      expect(sent['rewardCrackers'], 20);
      expect(sent['questionStatus'], 'waiting');
      expect(repo.reads, 1);
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, isFalse);
    });

    test('질문이 거절되면 false와 사람 말, 목록은 안 읽는다', () async {
      functions.failWith = _fnError('internal');
      expect(await ask(postId: 'x'), isFalse);
      expect(provider.errorMessage, '올리지 못했어요. 잠시 뒤 다시 해 주세요.');
      expect(repo.reads, 0);
      expect(provider.isLoading, isFalse);
    });

    test('채택하면 글은 해결됨·채택 댓글로, 댓글은 채택됨으로', () async {
      repo.page = [_question('q1')];
      repo.comments = [
        const Comment(
            id: 'c1', authorId: 'u2', authorNickname: '답', content: 'a'),
        const Comment(
            id: 'c2', authorId: 'u3', authorNickname: '답2', content: 'b'),
      ];
      await provider.fetchPosts(refresh: true, postType: questionPostType);
      await provider.fetchComments('q1');

      expect(
          await provider.acceptAnswer(
              postId: 'q1',
              commentId: 'c1',
              answererId: 'u2',
              rewardCrackers: 30),
          isTrue);
      final post = provider.posts.single;
      expect(post.questionStatus, 'resolved');
      expect(post.acceptedCommentId, 'c1');
      expect(provider.commentsOf('q1').map((c) => c.isAccepted), [true, false]);
      expect(provider.isLoading, isFalse);
    });

    test('채택이 거절되면 글·댓글을 그대로 두고 사람 말로', () async {
      repo.page = [_question('q1')];
      await provider.fetchPosts(refresh: true, postType: questionPostType);
      functions.failWith = _fnError('internal');
      expect(
          await provider.acceptAnswer(
              postId: 'q1',
              commentId: 'c1',
              answererId: 'u2',
              rewardCrackers: 30),
          isFalse);
      expect(provider.posts.single.questionStatus, 'waiting');
      expect(provider.errorMessage, '답변을 채택하지 못했어요. 잠시 뒤 다시 해 주세요.');
      expect(provider.isLoading, isFalse);
    });

    test('가짜 글은 서버에 쓰지 않는다', () async {
      expect(
          await provider.acceptAnswer(
              postId: 'debug-fake-q',
              commentId: 'c1',
              answererId: 'u2',
              rewardCrackers: 30),
          isFalse);
      expect(functions.calls, isEmpty);
    });
  });
}
