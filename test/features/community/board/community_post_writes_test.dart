// 게시글 목록 넘기기·한 글 읽기·쓰기·고치기·지우기를 화면 목록에 옮기는 손잡이(정리 잡 반복 234).
//
// `community_provider_post.dart`는 94줄 중 34줄이 안 돌았다. 탭 바꾸기 경합과 목록에 없는 글
// 고치기·지우기는 다른 테스트가 묶었다(`community_tab_switch_test.dart`,
// `community_provider_rollback_test.dart`).
//
// 묶는 약속:
// - 게시판 말머리 거르기('전체'는 게시판 글 모두, 다른 종류 글은 빼고)
// - 다음 쪽: 앞 쪽 커서로 이어 읽어 덧붙이고, 더 없으면 부르지 않는다
// - 한 글 읽기: 목록에 있으면 안 부르고, 없으면 붙인다(차단한 사람 글은 빼고)
// - 쓰기: 성공하면 목록을 처음부터 다시 읽는다 / 실패면 false·사람 말
// - 고치기: 목록을 다시 읽지 않고 그 글만 바꾼다(최신 20개 밖의 글도 화면에 남게)
// - 지우기: 성공하면 목록에서 빼고 / 실패면 남겨 둔다
//
// 실행: flutter test test/features/community/board/community_post_writes_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 커서로 쓸 진짜 스냅샷을 만드는 곳(DocumentSnapshot은 봉인돼 가짜를 못 만든다).
  final _cursors = FakeFirebaseFirestore();

  /// 차례로 돌려줄 쪽. (글, 다음 커서 이름, 더 있는지)
  final pages = <(List<Post>, String?, bool)>[];
  final startAfters = <String?>[];
  final byId = <String, Post>{};
  final calls = <String>[];
  Object? failWith;
  int reads = 0;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    reads++;
    startAfters.add(startAfter?.id);
    if (failWith != null) throw failWith!;
    if (pages.isEmpty) {
      return PostPage(posts: const [], lastDocument: null, hasMore: false);
    }
    final (posts, cursor, more) = pages.removeAt(0);
    return PostPage(
        posts: posts,
        lastDocument: cursor == null
            ? null
            : await _cursors.collection('cursors').doc(cursor).get(),
        hasMore: more);
  }

  @override
  Future<Post?> getPostById(String postId) async {
    calls.add('byId $postId');
    if (failWith != null) throw failWith!;
    return byId[postId];
  }

  @override
  String generatePostId() => 'new-id';

  @override
  Future<Post> addPost(Post post) async {
    calls.add('add ${post.id} ${post.title}');
    if (failWith != null) throw failWith!;
    return post;
  }

  @override
  Future<void> updatePost(String postId, Map<String, dynamic> data) async {
    calls.add('update $postId ${data['title']}');
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> deletePost(String postId) async {
    calls.add('delete $postId');
    if (failWith != null) throw failWith!;
  }
}

Post _post(String id,
        {String type = 'board', String category = '자유', String author = 'a'}) =>
    Post(
      id: id,
      postType: type,
      category: category,
      title: id,
      content: '내용 $id',
      authorId: author,
      authorNickname: author,
      snippet: id,
    );

void main() {
  late _Repo repo;
  late CommunityProvider provider;

  setUp(() {
    repo = _Repo();
    provider = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  List<String> ids() => [for (final p in provider.posts) p.id];

  test('게시판 말머리 거르기: 전체는 게시판 글 모두, 다른 종류는 뺀다', () async {
    repo.pages.add((
      [
        _post('a', category: '자유'),
        _post('b', category: '질문'),
        _post('q', type: 'question', category: '자유'),
      ],
      null,
      false
    ));
    await provider.fetchPosts(refresh: true);
    expect([for (final p in provider.getBoardPostsByFilter('전체')) p.id],
        ['a', 'b']);
    expect([for (final p in provider.getBoardPostsByFilter('자유')) p.id], ['a']);
  });

  test('다음 쪽은 앞 쪽 커서로 이어 읽어 덧붙이고, 더 없으면 부르지 않는다', () async {
    repo.pages
      ..add(([_post('1'), _post('2')], 'c1', true))
      ..add(([_post('3')], 'c2', false));
    await provider.fetchPosts(refresh: true);
    await provider.loadMorePosts();
    expect(ids(), ['1', '2', '3']);
    expect(repo.startAfters, [null, 'c1']);
    expect(provider.hasMorePosts, isFalse);
    await provider.loadMorePosts();
    expect(repo.reads, 2, reason: '더 없으면 부르지 않는다');
  });

  test('목록 읽기가 실패하면 불러오지 못했다고 적고 로딩을 끈다', () async {
    repo.failWith = Exception('boom');
    await provider.fetchPosts(refresh: true);
    expect(provider.errorMessage, '불러오지 못했어요. 잠시 뒤 다시 해 주세요.');
    expect(provider.isLoading, isFalse);
  });

  group('한 글 읽기', () {
    test('목록에 있으면 부르지 않는다', () async {
      repo.pages.add(([_post('a')], null, false));
      await provider.fetchPosts(refresh: true);
      await provider.fetchPostDetails('a');
      expect(repo.calls, isEmpty);
    });

    test('없으면 읽어 붙이고, 차단한 사람 글은 붙이지 않는다', () async {
      repo.byId['x'] = _post('x');
      repo.byId['y'] = _post('y', author: 'blocked');
      provider.setBlockedUserIds(['blocked']);
      await provider.fetchPostDetails('x');
      await provider.fetchPostDetails('y');
      await provider.fetchPostDetails('none');
      expect(ids(), ['x']);
    });

    test('실패하면 불러오지 못했다고 적는다', () async {
      repo.failWith = Exception('boom');
      await provider.fetchPostDetails('x');
      expect(provider.errorMessage, '불러오지 못했어요. 잠시 뒤 다시 해 주세요.');
    });
  });

  group('쓰기·고치기', () {
    test('쓰기에 성공하면 목록을 처음부터 다시 읽는다', () async {
      repo.pages.add(([_post('new-id')], null, false));
      final ok = await provider.addPost('제목', '내용입니다 충분히', '자유',
          authorId: 'me', authorNickname: 'me');
      expect(ok, isTrue);
      expect(repo.calls, ['add new-id 제목']);
      expect(repo.startAfters, [null]);
      expect(ids(), ['new-id']);
      expect(provider.isLoading, isFalse);
    });

    test('쓰기가 실패하면 false, 올리지 못했다고 적는다', () async {
      repo.failWith = Exception('boom');
      final ok = await provider.addPost('제목', '내용입니다 충분히', '자유',
          authorId: 'me', authorNickname: 'me');
      expect(ok, isFalse);
      expect(provider.errorMessage, '올리지 못했어요. 잠시 뒤 다시 해 주세요.');
      expect(provider.isLoading, isFalse);
    });

    test('고치기에 성공하면 보내고 그 글만 바꾼다, 실패면 고치지 못했다고', () async {
      repo.pages.add(([_post('a')], null, false));
      await provider.fetchPosts(refresh: true);
      final ok = await provider.editPost('a',
          title: '새 제목',
          content: '고친 내용 충분히',
          category: '자유',
          tags: const [],
          existingImageUrls: const [],
          newImageFiles: const [],
          authorId: 'a');
      expect(ok, isTrue);
      expect(repo.calls, ['update a 새 제목']);
      expect(repo.reads, 1);
      final edited = provider.posts.single;
      expect(edited.title, '새 제목');
      expect(edited.content, '고친 내용 충분히');
      expect(edited.snippet, '고친 내용 충분히');
      // '(수정됨)'이 바로 붙는다.
      expect(edited.editHistory, hasLength(1));

      repo.failWith = Exception('boom');
      final failed = await provider.editPost('a',
          title: '또',
          content: '고친 내용 충분히',
          category: '자유',
          tags: const [],
          existingImageUrls: const [],
          newImageFiles: const [],
          authorId: 'a');
      expect(failed, isFalse);
      expect(provider.errorMessage, '고치지 못했어요. 잠시 뒤 다시 해 주세요.');
    });
  });

  // 고친 뒤 목록을 처음부터 다시 받아서, 최신 20개 밖의 글(내 활동·알림에서 연
  // 글)은 목록에서 빠지고 보던 화면이 '지워졌거나 비공개로 바뀌었어요'가 됐다
  // (손님 눈 목록 32 '브2').
  test('내 활동에서 연 옛 글을 고쳐도 그 글과 읽던 목록이 남는다', () async {
    repo.pages.add(([_post('new1'), _post('new2')], null, false));
    await provider.fetchPosts(refresh: true);
    repo.byId['old'] = _post('old');
    await provider.fetchPostDetails('old');

    // 다시 받으면 올 목록. 옛 글은 없다.
    repo.pages.add(([_post('new1')], null, false));
    final ok = await provider.editPost('old',
        title: '새 제목',
        content: '고친 내용 충분히',
        category: '자유',
        tags: const ['쉐도잉'],
        existingImageUrls: const [],
        newImageFiles: const [],
        authorId: 'a');

    expect(ok, isTrue);
    expect(ids(), ['new1', 'new2', 'old']);
    expect(provider.posts.last.title, '새 제목');
    expect(provider.posts.last.tags, ['쉐도잉']);
  });

  group('지우기', () {
    setUp(() async {
      repo.pages.add(([_post('a'), _post('b')], null, false));
      await provider.fetchPosts(refresh: true);
    });

    test('성공하면 목록에서 뺀다', () async {
      expect(provider.isPostDeleted('a'), isFalse);
      expect(await provider.deletePost('a'), isTrue);
      expect(provider.isPostDeleted('a'), isTrue);
      expect(repo.calls, ['delete a']);
      expect(ids(), ['b']);
      expect(provider.isLoading, isFalse);
    });

    test('실패하면 남겨 두고 짧은 실패 말', () async {
      repo.failWith = Exception('boom');
      expect(await provider.deletePost('a'), isFalse);
      expect(provider.isPostDeleted('a'), isFalse);
      expect(ids(), ['a', 'b']);
      expect(provider.errorMessage, deleteFailedShortMessage);
    });
  });
}
