// 커뮤니티 Provider의 공용 상태: 로그아웃 비우기·차단 거르기·글쓴이 정보(정리 잡 반복 269).
//
// `community_provider.dart`(81줄 중 20줄 안 돎)에서 로그아웃 때 부르는 `clear()`, 차단한
// 사람 거르기(`setBlockedUserIds`)의 몇 갈래, 글쓴이 정보 읽기의 '없음'·'실패' 갈래가
// 돌지 않았다. 틀리면 로그아웃 뒤 앞 사람의 공감·투표 표시가 남거나, 차단한 사람 글이 보인다.
//
// - 비우기: 글·로딩·오류·더 보기·댓글·댓글 공감·답글 대상·공감·스크랩·투표를 모두 비우고 알린다
// - 차단: 고르면 지금 글·댓글에서 그 사람 것을 뺀다 / 같은 목록이면 아무 일 없음 / 빈 id는 버린다
// - 글쓴이: 사람 문서가 없으면 '알 수 없음'으로 / 읽다 넘어지면 두지 않아 다음에 다시 읽는다
//
// 실행: flutter test test/features/community/shell/presentation/community_provider_state_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

Post _post(String id, String author) => Post(
      id: id,
      postType: 'board',
      category: '자유',
      title: id,
      content: '',
      authorId: author,
      authorNickname: author,
      snippet: id,
    );

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());
  List<Post> posts = [];
  List<Comment> comments = [];

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(posts: posts, lastDocument: null, hasMore: true);

  @override
  Future<List<Comment>> getComments(String postId) async => comments;

  /// 글 하나만 부를 때 주는 것. null이면 지워진 글이다.
  Post? single;

  @override
  Future<Post?> getPostById(String postId) async => single;
}

/// 몇 번 읽었는지 세는 사람 문서 서비스. [fail]이면 넘어진다.
class _Users extends FirebaseUserService {
  _Users(FakeFirebaseFirestore fs) : super(firestore: fs);
  int reads = 0;
  bool fail = false;

  // 남의 것은 공개 프로필에서 읽는다(users/{uid}는 주인만 읽는다).
  @override
  Future<AppUser?> loadPublicProfile({required String uid}) async {
    reads++;
    if (fail) throw StateError('offline');
    return super.loadPublicProfile(uid: uid);
  }
}

void main() {
  late _Repo repo;
  late FakeFirebaseFirestore fs;
  late _Users users;
  late CommunityProvider provider;

  setUp(() async {
    repo = _Repo();
    fs = FakeFirebaseFirestore();
    await fs.collection('profiles').doc('known').set({'displayName': '아는 사람'});
    users = _Users(fs);
    provider = CommunityProvider(repository: repo, userService: users);
  });

  test('비우기: 앞 사람의 상태를 모두 비우고 알린다', () async {
    repo.posts = [_post('p1', 'known')];
    repo.comments = [
      const Comment(
          id: 'c1', authorId: 'known', authorNickname: 'k', content: 'x')
    ];
    await provider.fetchPosts(refresh: true);
    await provider.fetchComments('p1');
    provider.setReplyingTo('p1', provider.commentsOf('p1').single);
    provider.myVotes['v1'] = 0;
    provider.likedCommentIds.add('c1');
    await provider.loadUserActionsForPosts(['p1']);
    var notified = 0;
    provider.addListener(() => notified++);

    provider.clear();

    expect(provider.posts, isEmpty);
    expect(provider.commentsOf('p1'), isEmpty);
    expect(provider.likedCommentIds, isEmpty);
    expect(provider.replyingToIn('p1'), isNull);
    expect(provider.myVotes, isEmpty);
    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNull);
    expect(provider.hasMorePosts, isTrue);
    expect(provider.isPostLiked('p1'), isFalse);
    expect(notified, 1);
  });

  group('차단', () {
    setUp(() async {
      repo.posts = [_post('p1', 'friend'), _post('p2', 'troll')];
      repo.comments = [
        const Comment(
            id: 'c1', authorId: 'troll', authorNickname: 't', content: 'x'),
        const Comment(
            id: 'c2', authorId: 'friend', authorNickname: 'f', content: 'y'),
      ];
      await provider.fetchPosts(refresh: true);
      await provider.fetchComments('p1');
    });

    // 댓글은 화면이 이름과 글을 가린다. 목록에서 빼면 그 댓글에 달린 남의
    // 답글까지 사라졌다가 글을 다시 열면 돌아왔다(손님 눈 목록 40 '차3').
    test('고르면 지금 글에서 그 사람 것을 빼고, 댓글은 자리를 두고 알린다', () async {
      var notified = 0;
      provider.addListener(() => notified++);
      provider.setBlockedUserIds(['troll', '']);
      expect(provider.posts.map((p) => p.id), ['p1']);
      expect(provider.commentsOf('p1').map((c) => c.id), ['c1', 'c2']);
      expect(provider.isAuthorBlocked('troll'), isTrue);
      expect(provider.isAuthorBlocked(''), isFalse, reason: '빈 id는 버린다');
      await Future<void>.delayed(Duration.zero);
      expect(notified, 1);
    });

    test('차단한 사람의 글은 지워진 글과 가른다', () async {
      provider.setBlockedUserIds(['troll']);
      expect(provider.isPostByBlocked('p2'), isTrue, reason: '목록에 있던 글');
      expect(provider.isPostByBlocked('p1'), isFalse);

      // 스크랩한 글이나 옛 알림에서 바로 연 글.
      repo.single = _post('p9', 'troll');
      await provider.fetchPostDetails('p9');
      expect(provider.posts.any((p) => p.id == 'p9'), isFalse);
      expect(provider.isPostByBlocked('p9'), isTrue);

      // 정말 지워진 글.
      repo.single = null;
      await provider.fetchPostDetails('gone');
      expect(provider.isPostByBlocked('gone'), isFalse);

      // 차단을 풀면 다시 열린다.
      provider.setBlockedUserIds(const []);
      expect(provider.isPostByBlocked('p9'), isFalse);
      repo.single = _post('p9', 'troll');
      await provider.fetchPostDetails('p9');
      expect(provider.posts.any((p) => p.id == 'p9'), isTrue);
    });

    test('같은 목록이면 아무 일 없다', () async {
      provider.setBlockedUserIds(['troll']);
      await Future<void>.delayed(Duration.zero);
      var notified = 0;
      provider.addListener(() => notified++);
      provider.setBlockedUserIds(['troll', '']);
      await Future<void>.delayed(Duration.zero);
      expect(notified, 0);
    });
  });

  group('글쓴이 정보', () {
    test('사람 문서가 없으면 알 수 없음으로 두고 다시 읽지 않는다', () async {
      repo.posts = [_post('p1', 'ghost'), _post('p2', 'known')];
      await provider.fetchPosts();
      expect(provider.getCachedUser('ghost')?.displayName, '알 수 없음');
      expect(provider.getCachedUser('known')?.displayName, '아는 사람');
      final before = users.reads;
      await provider.fetchPosts();
      expect(users.reads, before, reason: '이미 둔 사람은 다시 안 읽는다');
    });

    test('읽다 넘어지면 두지 않아 다음에 다시 읽는다', () async {
      users.fail = true;
      repo.posts = [_post('p1', 'known')];
      await provider.fetchPosts();
      expect(provider.getCachedUser('known'), isNull);
      users.fail = false;
      await provider.fetchPosts();
      expect(provider.getCachedUser('known')?.displayName, '아는 사람');
    });
  });
}
