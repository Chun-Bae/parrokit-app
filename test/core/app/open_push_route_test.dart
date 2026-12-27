// 커뮤니티 푸시를 눌러 글로 바로 들어온 사람(손님 눈 목록 28 '호2').
//
// - 글을 읽다가 다른 글의 알림을 누르고 뒤로 돌아오면, 댓글 여섯 개짜리 글이
//   '댓글 0 · 첫 댓글을 남겨 보세요'였다. 두 글이 댓글 자리를 같이 썼다.
// - 보고 있는 글의 알림을 누르면 같은 글이 한 겹 더 열려, 뒤로를 눌러도 또 나왔다.
// - 눌러서 다 읽고 나와도 종의 빨간 숫자가 그대로였다.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/app/router/open_push_route.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/comment.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/board/presentation/board_view_screen.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notices extends ChangeNotifier implements CommunityNotificationProvider {
  final read = <(String, bool)>[];

  @override
  Future<bool> markAsRead(String notificationId, {bool quiet = false}) async {
    read.add((notificationId, quiet));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final posts = <String, Post>{};
  final comments = <String, List<Comment>>{};
  Object? failure;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async =>
      PostPage(
          posts: posts.values.toList(), lastDocument: null, hasMore: false);

  @override
  Future<Post?> getPostById(String postId) async {
    if (failure case final error?) throw error;
    return posts[postId];
  }

  @override
  Future<List<Comment>> getComments(String postId) async {
    if (failure case final error?) throw error;
    return comments[postId] ?? [];
  }

  @override
  Future<Set<String>> getLikedCommentIds(String userId) async => {};

  @override
  Future<Map<String, bool>> getUserPostActions(
          String postId, String userId) async =>
      {'isLiked': postId == 'a', 'isScrapped': false};

  @override
  Future<void> incrementViewCount(String postId) async {}
}

Post _post(String id, {int likes = 0}) => Post(
      id: id,
      postType: 'board',
      category: '자유',
      title: '글 $id',
      content: '내용 $id',
      snippet: '내용 $id',
      authorId: 'writer',
      authorNickname: '글쓴이',
      likeCount: likes,
    );

Comment _comment(String id) => Comment(
    id: id, authorId: 'other', authorNickname: '지나가는새', content: '댓글 $id');

void main() {
  late _Repo repo;
  late _Notices notices;
  late CommunityProvider community;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = _Repo()
      ..posts.addAll({'a': _post('a'), 'b': _post('b')})
      ..comments.addAll({
        'a': [_comment('a1'), _comment('a2')],
        'b': [_comment('b1')],
      });
    notices = _Notices();
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
  });

  Widget app() {
    final router = GoRouter(navigatorKey: rootNavigatorKey, routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('홈'))),
      GoRoute(
        path: '/community/board/:id',
        builder: (_, state) =>
            BoardViewScreen(postId: state.pathParameters['id']!),
      ),
    ]);
    addTearDown(router.dispose);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
        ChangeNotifierProvider<CommunityNotificationProvider>.value(
            value: notices),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    );
  }

  Future<void> tapPush(WidgetTester tester, String id,
      {String? noticeId}) async {
    await openPushRoute('/community/board/$id', notificationId: noticeId);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('글을 읽다 다른 글 알림을 누르고 돌아오면 읽던 글과 댓글이 그대로다', (tester) async {
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    expect(find.text('댓글 2'), findsOneWidget);
    community.setReplyingTo('a', _comment('a1'));
    await tester.pump();

    await tapPush(tester, 'b');
    expect(find.text('댓글 1'), findsOneWidget);
    expect(find.text('댓글 b1'), findsOneWidget);
    expect(community.replyingToIn('b'), isNull);

    await back(tester);
    expect(find.text('글 a'), findsOneWidget);
    expect(find.text('댓글 2'), findsOneWidget);
    expect(find.text('댓글 a2'), findsOneWidget);
    expect(find.text('댓글 b1'), findsNothing);
    expect(community.replyingToIn('a')?.id, 'a1');
    expect(community.isPostLiked('a'), isTrue);

    await back(tester);
    expect(find.text('홈'), findsOneWidget);
  });

  testWidgets('보고 있는 글의 알림이면 한 겹 더 열지 않고 새 댓글만 받는다', (tester) async {
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    await tester.enterText(find.byType(TextField), '쓰던 댓글');
    community.setReplyingTo('a', _comment('a1'));
    await tester.pump();

    repo.comments['a'] = [_comment('a1'), _comment('a2'), _comment('a3')];
    repo.posts['a'] = _post('a', likes: 7);
    await tapPush(tester, 'a');

    expect(find.text('댓글 3'), findsOneWidget);
    expect(find.text('댓글 a3'), findsOneWidget);
    expect(community.posts.single.likeCount, 7);
    expect(find.text('쓰던 댓글'), findsOneWidget);
    expect(community.replyingToIn('a')?.id, 'a1');

    community.setReplyingTo('a', null);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await back(tester);
    expect(find.text('홈'), findsOneWidget);
  });

  testWidgets('보고 있는 글을 다시 못 받으면 보던 댓글을 둔다', (tester) async {
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    repo.failure = Exception('unavailable');
    await tapPush(tester, 'a');
    expect(find.text('댓글 2'), findsOneWidget);
    expect(community.commentsFailedIn('a'), isFalse);
  });

  testWidgets('못 불러온 글의 알림을 다시 누르면 처음부터 다시 부른다', (tester) async {
    final realLookup = internetLookup;
    internetLookup = () async => false;
    addTearDown(() => internetLookup = realLookup);
    repo.failure = Exception('unavailable');
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    expect(find.text('다시 불러오기'), findsOneWidget);

    repo.failure = null;
    await tapPush(tester, 'a');
    expect(find.text('댓글 2'), findsOneWidget);
    await back(tester);
    expect(find.text('홈'), findsOneWidget);
  });

  testWidgets('아까 받아 둔 글이면 새것으로 바꾼다', (tester) async {
    await community.fetchPosts(postType: 'board', refresh: true);
    repo.posts['a'] = _post('a', likes: 7);
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    expect(community.posts.firstWhere((p) => p.id == 'a').likeCount, 7);
  });

  testWidgets('그 사이 지워진 글이면 볼 수 없다고 한다', (tester) async {
    await community.fetchPosts(postType: 'board', refresh: true);
    repo.posts.remove('a');
    await tester.pumpWidget(app());
    await tapPush(tester, 'a');
    expect(find.text('글을 볼 수 없어요'), findsOneWidget);
  });

  testWidgets('누른 알림을 말없이 읽음으로 바꾼다', (tester) async {
    await tester.pumpWidget(app());
    await tapPush(tester, 'a', noticeId: 'comment_a_a2_me');
    await tapPush(tester, 'a');
    expect(notices.read, [('comment_a_a2_me', true)]);
  });

  testWidgets('화면이 올라오기 전에 눌렀으면 올라온 뒤에 연다', (tester) async {
    final opening = openPushRoute('/community/board/b');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 200));
    await opening;
    await tester.pumpAndSettle();
    expect(find.text('댓글 b1'), findsOneWidget);
    await back(tester);
    expect(find.text('홈'), findsOneWidget);
  });

  test('글을 가리키는 길에서만 글을 꺼낸다', () {
    expect(communityPostIdOf('/community/board/abc'), 'abc');
    expect(communityPostIdOf('/community/vote/v1'), 'v1');
    expect(communityPostIdOf('/community/notification'), isNull);
    expect(communityPostIdOf('/more'), isNull);
  });

  // 먼저 연 글이 목록 맨 끝에 붙어 있다가, 다음 페이지에 또 와서 두 번 보였다.
  test('먼저 연 글이 목록에 또 와도 한 번만 보인다', () async {
    await community.fetchPostDetails('b');
    await community.fetchPosts();
    expect([for (final p in community.posts) p.id], ['a', 'b']);
  });
}
