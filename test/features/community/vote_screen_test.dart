// 투표 목록 화면: 필터마다 무엇이 보이고, 목록에서 투표·공감을 누르면(정리 잡 반복 366).
//
// 카드(`VoteCard`)는 투표 보기 테스트가 돌리지만 **목록 화면의 State는 한 줄도
// 돌지 않았다** — 어느 투표를 보여 줄지 가르는 규칙이 다 여기 있다. 틀리면
// - 참여한 투표가 '전체'에서 사라져 '진행 중인 투표가 없어요'가 된다(5차에 실제로 그랬다)
// - 마감된 투표에 또 투표하게 된다
// - 다른 투표에 표가 간다
//
// 실행: flutter test test/features/community/vote_screen_test.dart
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/vote/presentation/vote_confirm_text.dart';
import 'package:parrokit/features/community/vote/presentation/vote_screen.dart';

const _random = '랜덤';
const _all = '전체';
const _voted = '참여함';
const _closed = '마감';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me', displayName: '앵무');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 서버로 가는 부름을 적어만 둔다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 첫 페이지에 오는 투표.
  List<Post> posts = [];

  /// 첫 페이지에는 없지만 서버에 있는 투표(오래된 것).
  Map<String, Post> older = {};

  /// 둘째 페이지. 비어 있지 않으면 첫 페이지 뒤에 더 있다.
  List<Post> more = [];
  int _reads = 0;

  /// 내가 한 투표(글 id → 고른 항목).
  Map<String, int> myVotes = {};

  final calls = <String>[];

  /// 다음 투표가 던질 것. null이면 된다.
  Object? failure;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    calls.add('posts $postType');
    final first = _reads++ == 0;
    return PostPage(
        posts: first ? posts : more,
        lastDocument: null,
        hasMore: first && more.isNotEmpty);
  }

  @override
  Future<Post?> getPostById(String postId) async => older[postId];

  @override
  Future<List<String>> getVotedPostIds(String userId) async =>
      myVotes.keys.toList();

  @override
  Future<Map<String, int>> getMyVotes(
          String userId, List<String> postIds) async =>
      {
        for (final id in postIds)
          if (myVotes.containsKey(id)) id: myVotes[id]!,
      };

  @override
  Future<Map<String, bool>> getUserPostActions(
          String postId, String userId) async =>
      {'isLiked': false, 'isScrapped': false};

  @override
  Future<void> votePost(String postId, String userId, int optionIndex) async {
    calls.add('vote $postId $userId $optionIndex');
    final error = failure;
    if (error != null) throw error;
  }

  @override
  Future<void> toggleLike(String postId, String userId, bool isLiked) async =>
      calls.add('like $postId $userId $isLiked');

  @override
  Future<void> toggleScrap(
          String postId, String userId, bool isScrapped) async =>
      calls.add('scrap $postId $userId $isScrapped');
}

/// 항목 글은 투표마다 다르게 둔다('open1-가') - 한 화면에 카드가 여럿이다.
Post _vote(String id, {bool closed = false}) => Post(
      id: id,
      postType: 'vote',
      category: '투표',
      title: '투표 $id',
      content: '내용 $id',
      snippet: '내용 $id',
      authorId: 'writer',
      authorNickname: '글쓴이',
      voteOptions: [
        VoteOption(id: '0', text: '$id-가', count: 2),
        VoteOption(id: '1', text: '$id-나', count: 1),
      ],
      voteEndTime: DateTime.now().add(Duration(days: closed ? -2 : 2)),
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;
  late ValueNotifier<String> filter;
  late GoRouter router;

  setUp(() {
    user = _User();
    repo = _Repo()
      ..posts = [
        _vote('open1'),
        _vote('open2'),
        _vote('done1', closed: true),
        _vote('done2', closed: true),
      ]
      // open2와 done2에는 참여했다.
      ..myVotes = {'open2': 0, 'done2': 1};
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    filter = ValueNotifier(_all);
  });

  Future<void> ready(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 커뮤니티의 투표 탭에 들어온 꼴. 필터는 위(셸)가 넘겨 준다.
  Future<void> open(WidgetTester tester, {String on = _all}) async {
    filter.value = on;
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: filter,
            builder: (context, value, _) => VoteScreen(selectedFilter: value),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.communityVoteViewPath,
        builder: (context, state) => Scaffold(
            body: Text('투표 보기 ${state.pathParameters[AppRoutes.voteIdParam]}')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await ready(tester);
  }

  Future<void> switchTo(WidgetTester tester, String value) async {
    filter.value = value;
    await ready(tester);
  }

  /// 지금 화면에 보이는 투표의 id들(위에서부터).
  List<String> shown(WidgetTester tester) => [
        for (final card in tester.widgetList<VoteCard>(find.byType(VoteCard)))
          card.item.id,
      ];

  Finder inCard(String id, Finder what) => find.descendant(
      of: find.ancestor(
          of: find.text('투표 $id'), matching: find.byType(VoteCard)),
      matching: what);

  /// 항목을 눌러 확인 창에서 '투표하기'를 누른다.
  Future<void> vote(WidgetTester tester, String option) async {
    await tester.tap(find.text(option));
    await tester.pumpAndSettle();
    expect(find.text(voteConfirmMessage(option)), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '투표하기'));
    await tester.pumpAndSettle();
  }

  Iterable<String> votes() => repo.calls.where((c) => c.startsWith('vote '));

  group('필터마다 보이는 투표', () {
    testWidgets('전체: 진행 중인 것은 참여했어도 다 보이고 마감된 것은 없다', (tester) async {
      await open(tester, on: _all);
      expect(shown(tester), ['open1', 'open2']);
      expect(repo.calls, contains('posts vote'));
    });

    testWidgets('참여함: 내가 참여한 것만(마감됐어도) 보인다', (tester) async {
      await open(tester, on: _voted);
      expect(shown(tester), ['open2', 'done2']);
    });

    testWidgets('마감: 기간이 끝난 것만 보인다', (tester) async {
      await open(tester, on: _closed);
      expect(shown(tester), ['done1', 'done2']);
    });

    testWidgets('랜덤: 진행 중이고 아직 참여하지 않은 것만, 한 장씩 보인다', (tester) async {
      repo.posts = [_vote('open1'), _vote('open2'), _vote('open3')];
      await open(tester, on: _random);
      expect(shown(tester), ['open1']);
    });

    testWidgets('필터를 바꾸면 그 필터대로 다시 보인다', (tester) async {
      await open(tester, on: _all);
      await switchTo(tester, _closed);
      expect(shown(tester), ['done1', 'done2']);
      await switchTo(tester, _voted);
      expect(shown(tester), ['open2', 'done2']);
    });

    // 글 목록은 최신 것만 들고 있다. 오래전에 참여한 투표는 따로 읽어 온다.
    testWidgets('참여함은 첫 페이지에 없는 내 투표도 읽어 와 보인다', (tester) async {
      repo
        ..older = {'old1': _vote('old1', closed: true)}
        ..myVotes = {'open2': 0, 'old1': 1};
      await open(tester, on: _voted);
      expect(shown(tester), containsAll(['open2', 'old1']));
    });

    // 다른 필터로 열었다가 참여함으로 **바꿔도** 읽어 와야 한다.
    testWidgets('참여함으로 바꾸면 그때 첫 페이지에 없는 내 투표를 읽어 온다', (tester) async {
      repo
        ..older = {'old1': _vote('old1', closed: true)}
        ..myVotes = {'open2': 0, 'old1': 1};
      await open(tester, on: _all);
      expect(shown(tester), ['open1', 'open2']);

      await switchTo(tester, _voted);
      expect(shown(tester), containsAll(['open2', 'old1']));
    });

    testWidgets('이미 한 투표는 결과로 보이고 안 한 투표는 항목으로 보인다', (tester) async {
      await open(tester, on: _all);
      // open1은 항목, open2는 결과(2표 : 1표).
      expect(inCard('open1', find.textContaining('%')), findsNothing);
      expect(inCard('open2', find.text('67%')), findsOneWidget);
    });

    // 전에는 고르는 단추가 그대로 떠서, 참여하지 않은 사람은 결과를 볼 길이 없고
    // 누르면 끝난 뒤에도 표가 들어갔다(손님 눈 목록 40 '차3').
    testWidgets('마감된 투표는 참여하지 않았어도 결과로 보이고 고를 수 없다', (tester) async {
      await open(tester, on: _closed);
      expect(inCard('done1', find.text('67%')), findsOneWidget);
      expect(inCard('done1', find.text('33%')), findsOneWidget);
      expect(inCard('done1', find.text('마감 지남')), findsOneWidget);

      await tester.tap(find.text('done1-가'));
      await tester.pumpAndSettle();
      expect(find.text(voteConfirmTitle), findsNothing);
      expect(votes(), isEmpty);
    });

    testWidgets('로그인하지 않았으면 진행 중인 것은 다 보이고 참여함은 빈다', (tester) async {
      user.user = null;
      await open(tester, on: _random);
      expect(shown(tester), ['open1']);
      await switchTo(tester, _all);
      expect(shown(tester), ['open1', 'open2']);
      await switchTo(tester, _voted);
      expect(shown(tester), isEmpty);
    });
  });

  group('비었을 때 하는 말', () {
    testWidgets('참여한 것이 없을 때', (tester) async {
      repo.myVotes = {};
      await open(tester, on: _voted);
      expect(find.text('참여한 투표가 없어요.'), findsOneWidget);
    });

    testWidgets('마감된 것이 없을 때', (tester) async {
      repo.posts = [_vote('open1')];
      await open(tester, on: _closed);
      expect(find.text('마감된 투표가 없어요.'), findsOneWidget);
    });

    // 진행 중인 투표가 있는데 없다고 하면 거짓말이다(5차).
    testWidgets('랜덤에서 참여할 것을 다 했을 때는 없다고 하지 않는다', (tester) async {
      repo
        ..posts = [_vote('open2')]
        ..myVotes = {'open2': 0};
      await open(tester, on: _random);
      expect(find.text('참여할 투표를 다 했어요.'), findsOneWidget);
      expect(find.text('진행 중인 투표가 없어요.'), findsNothing);
    });

    // 필터는 읽어 온 페이지 안에서만 거른다. 더 오래된 쪽에 있을 수 있다.
    // 새로 붙은 투표의 내 선택도 다시 맞춘다(안 하면 한 투표가 안 한 것처럼 보인다).
    testWidgets('더 오래된 투표가 남았으면 더 볼 수 있고, 읽은 뒤 내 투표도 맞춘다', (tester) async {
      repo
        ..posts = [_vote('open1')]
        ..more = [_vote('old-done', closed: true), _vote('old-open')]
        ..myVotes = {'old-done': 0};
      await open(tester, on: _closed);
      expect(find.text('마감된 투표가 없어요.'), findsOneWidget);

      await tester.tap(find.text(loadOlderPostsLabel));
      await ready(tester);

      expect(shown(tester), ['old-done']);
      // 읽은 뒤에 내 투표를 다시 읽었다 - 내가 한 old-done이 결과로 보인다.
      expect(inCard('old-done', find.text('67%')), findsOneWidget);
    });

    testWidgets('진행 중인 투표가 정말 없을 때', (tester) async {
      repo.posts = [_vote('done1', closed: true)];
      await open(tester, on: _random);
      expect(find.text('진행 중인 투표가 없어요.'), findsOneWidget);
      await switchTo(tester, _all);
      expect(find.text('진행 중인 투표가 없어요.'), findsOneWidget);
    });
  });

  group('랜덤에서 넘기기', () {
    setUp(() {
      repo
        ..posts = [_vote('open1'), _vote('open3')]
        ..myVotes = {};
    });

    Future<void> next(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.arrow_forward_ios_rounded));
      await tester.pumpAndSettle();
    }

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
    }

    testWidgets('다음으로 넘기고 이전으로 돌아온다', (tester) async {
      await open(tester, on: _random);
      expect(shown(tester), ['open1']);
      // 첫 장에서 이전은 아무 일도 없다.
      await back(tester);
      expect(shown(tester), ['open1']);

      await next(tester);
      expect(shown(tester), ['open3']);
      await back(tester);
      expect(shown(tester), ['open1']);
    });

    testWidgets('끝까지 넘기면 다 봤다고 하고, 처음부터 다시 볼 수 있다', (tester) async {
      await open(tester, on: _random);
      await next(tester);
      await next(tester);

      expect(shown(tester), isEmpty);
      expect(find.text('모든 투표를 확인했어요!'), findsOneWidget);
      // 더 읽을 것이 없으면 '더 보기'는 없다.
      expect(find.text('이전 투표 더 보기'), findsNothing);

      await tester.tap(find.text('처음부터 다시 보기'));
      await tester.pumpAndSettle();
      expect(shown(tester), ['open1']);
    });

    testWidgets('옆으로 밀어도 다음 장으로 넘어간다', (tester) async {
      await open(tester, on: _random);
      await tester.drag(find.byType(VoteCard), const Offset(-360, 0));
      await tester.pumpAndSettle();
      expect(shown(tester), ['open3']);
    });

    testWidgets('다른 필터에 갔다 오면 첫 장부터 다시 보인다', (tester) async {
      await open(tester, on: _random);
      await next(tester);
      expect(shown(tester), ['open3']);

      await switchTo(tester, _all);
      await switchTo(tester, _random);
      expect(shown(tester), ['open1']);
    });

    // 못 한 투표를 참여한 것으로 치면 그 장이 랜덤에서 사라진다.
    testWidgets('투표를 못 했으면 그 장이 그대로 남는다', (tester) async {
      repo.failure = Exception('INTERNAL votePost');
      await open(tester, on: _random);
      await vote(tester, 'open1-나');

      expect(votes(), hasLength(1));
      expect(shown(tester), ['open1']);
      expect(find.text('open1-나'), findsOneWidget);
    });

    // 참여하면 '아직 안 한 것'에서 빠진다. 그 자리에 다음 투표가 온다.
    testWidgets('투표하면 그 장이 빠지고 다음 투표가 그 자리에 온다', (tester) async {
      await open(tester, on: _random);
      await vote(tester, 'open1-나');

      expect(votes(), ['vote open1 me 1']);
      expect(shown(tester), ['open3']);
    });
  });

  group('목록에서 투표', () {
    testWidgets('고른 그 투표의 그 항목에 내 이름으로 가고 결과가 보인다', (tester) async {
      repo
        ..posts = [_vote('open1'), _vote('open3')]
        ..myVotes = {};
      await open(tester, on: _all);
      await vote(tester, 'open3-가');

      expect(votes(), ['vote open3 me 0']);
      expect(inCard('open3', find.text('75%')), findsOneWidget);
      // 다른 투표는 그대로다.
      expect(inCard('open1', find.textContaining('%')), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('취소하면 투표하지 않는다', (tester) async {
      await open(tester, on: _all);
      await tester.tap(find.text('open1-가'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '취소'));
      await tester.pumpAndSettle();

      expect(votes(), isEmpty);
    });

    testWidgets('못 했으면 까닭을 알리고(원문 감춤) 고르기 전으로 돌아간다', (tester) async {
      repo.failure = Exception('INTERNAL votePost');
      await open(tester, on: _all);
      await vote(tester, 'open1-가');

      expect(find.text(communityErrorText(CommunityJob.vote, Exception('x'))),
          findsOneWidget);
      expect(find.textContaining('INTERNAL'), findsNothing);
      expect(inCard('open1', find.textContaining('%')), findsNothing);
      // 참여한 것으로 치지 않는다.
      await switchTo(tester, _voted);
      expect(shown(tester), ['open2', 'done2']);
    });

    testWidgets('참여하고 나면 참여함에 바로 보인다', (tester) async {
      await open(tester, on: _all);
      await vote(tester, 'open1-가');
      repo.myVotes['open1'] = 0;
      await switchTo(tester, _voted);
      expect(shown(tester), containsAll(['open1', 'open2', 'done2']));
    });

    // 전에는 확인 창에서 '투표하기'를 눌렀는데 아무 일도 없었다(반복 366에서
    // 찾음, 2026-12-03 고침). 투표 보기 화면처럼 로그인하라고 알린다.
    testWidgets('로그인하지 않았으면 투표하지 않고 로그인하라고 알린다', (tester) async {
      user.user = null;
      await open(tester, on: _all);
      await vote(tester, 'open1-가');

      expect(votes(), isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
    });
  });

  group('목록에서 공감·스크랩', () {
    testWidgets('누른 그 투표에 내 이름으로 켠다', (tester) async {
      await open(tester, on: _all);
      await tester.tap(inCard('open2', find.byIcon(Icons.thumb_up_outlined)));
      await tester.pumpAndSettle();
      // 첫 카드가 아닌 것을 누른다 - 늘 첫 글로 가는 실수를 가리려고.
      await tester.tap(inCard('open2', find.byIcon(Icons.bookmark_outline)));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('like open2 me true'));
      expect(repo.calls, contains('scrap open2 me true'));
    });

    // 전에는 말없이 돌아섰다(반복 366). 글 보기 화면들처럼 알린다.
    testWidgets('로그인하지 않았으면 켜지 않고 로그인하라고 알린다', (tester) async {
      user.user = null;
      await open(tester, on: _all);
      await tester.tap(inCard('open1', find.byIcon(Icons.thumb_up_outlined)));
      await tester.pumpAndSettle();
      await tester.tap(inCard('open1', find.byIcon(Icons.bookmark_outline)));
      await tester.pumpAndSettle();

      expect(
          repo.calls
              .where((c) => c.startsWith('like') || c.startsWith('scrap')),
          isEmpty);
      expect(find.text(communityLoginRequiredText), findsWidgets);
    });
  });

  group('랜덤에서 공감·스크랩', () {
    setUp(() {
      repo
        ..posts = [_vote('open1'), _vote('open3')]
        ..myVotes = {};
    });

    testWidgets('지금 보이는 그 투표에 내 이름으로 켠다', (tester) async {
      await open(tester, on: _random);
      // 둘째 장으로 넘긴 뒤에 누른다 - 첫 장에 가면 안 된다.
      await tester.tap(find.byIcon(Icons.arrow_forward_ios_rounded));
      await tester.pumpAndSettle();
      expect(shown(tester), ['open3']);

      await tester.tap(find.byIcon(Icons.thumb_up_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.bookmark_outline));
      await tester.pumpAndSettle();

      expect(repo.calls, contains('like open3 me true'));
      expect(repo.calls, contains('scrap open3 me true'));
    });

    testWidgets('로그인하지 않았으면 켜지 않고 로그인하라고 알린다', (tester) async {
      user.user = null;
      await open(tester, on: _random);
      await tester.tap(find.byIcon(Icons.thumb_up_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.bookmark_outline));
      await tester.pumpAndSettle();

      expect(
          repo.calls
              .where((c) => c.startsWith('like') || c.startsWith('scrap')),
          isEmpty);
      expect(find.text(communityLoginRequiredText), findsWidgets);
    });
  });

  // 랜덤 보기와 목록이 같은 네 줄을 저마다 적고 있었다(정리 잡 반복 367).
  test('공감·스크랩을 부르는 곳은 화면에 한 곳씩이다', () {
    final code =
        File('lib/features/community/vote/presentation/vote_screen.dart')
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'))
            .join('\n');
    // 글 보기 화면들과 같은 togglePostLike·togglePostScrap을 쓴다(2026-12-03).
    expect('togglePostLike(context, postId)'.allMatches(code).length, 1);
    expect('togglePostScrap(context, postId)'.allMatches(code).length, 1);
    expect(code, isNot(contains('.toggleLike(')));
    // 카드 둘(랜덤·목록)이 그 한 곳을 부른다.
    expect('_toggleLike(posts['.allMatches(code).length, 2);
    expect('_toggleScrap(posts['.allMatches(code).length, 2);
  });

  testWidgets('카드를 누르면 그 투표 보기로 간다', (tester) async {
    await open(tester, on: _all);
    await tester.tap(find.text('투표 open2'));
    await tester.pumpAndSettle();
    expect(find.text('투표 보기 open2'), findsOneWidget);
  });
}
