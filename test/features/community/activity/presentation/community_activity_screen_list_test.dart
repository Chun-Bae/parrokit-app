// 내 활동 화면: 목록이 있을 때, 실패했을 때, 눌렀을 때(정리 잡 반복 372).
//
// 빈 화면의 글은 묶여 있었지만(`community_activity_screen_view_test`) 목록·실패·
// 누르기는 한 줄도 돌지 않았다. 틀리면
// - 내가 쓴 질문을 눌렀는데 게시판 글 보기로 가 '없는 글'이 뜬다
// - 실패했는데 다시 해 볼 길이 없다(전에는 화면을 닫았다 여는 수밖에 없었다)
// - 다른 사람의 활동을 읽는다
//
// 실행: flutter test test/features/community/activity/presentation/community_activity_screen_list_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/has_internet.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_cursor.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_page.dart';
import 'package:parrokit/features/community/activity/domain/repositories/activity_repository.dart';
import 'package:parrokit/features/community/activity/domain/usecases/get_activities_usecase.dart';
import 'package:parrokit/core/shared/widgets/app_segmented_tabs.dart';
import 'package:parrokit/features/community/activity/presentation/activity_screen.dart';
import 'package:parrokit/features/community/activity/presentation/providers/activity_provider.dart';
import 'package:parrokit/features/community/activity/presentation/widgets/activity_card.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 페이지를 차례로 내주고, 무엇을 물었는지 적는다.
class _Repo implements ActivityRepository {
  List<List<ActivityItem>> pages = [[]];
  final asked = <String>[];

  /// 여기 적은 게시판은 [pages] 대신 이 한 쪽을 준다.
  final only = <String, List<ActivityItem>>{};

  /// 다음 읽기가 던질 것. 한 번 던지고 비운다.
  Object? failOnce;

  /// 채워 두면 이어 읽기(둘째 페이지부터)가 이것이 끝날 때까지 돈다.
  Completer<void>? laterGate;

  int _reads = 0;

  @override
  Future<ActivityPage> getActivities({
    required String userId,
    required String boardType,
    required String activityType,
    int limit = 100,
    ActivityCursor? startAfter,
  }) async {
    asked.add('$userId $boardType $activityType ${startAfter?.documentId}');
    final error = failOnce;
    if (error != null) {
      failOnce = null;
      throw error;
    }
    if (only.isNotEmpty) {
      return ActivityPage(items: only[boardType] ?? const [], hasMore: false);
    }
    final index = startAfter == null ? 0 : ++_reads;
    if (startAfter == null) _reads = 0;
    if (startAfter != null) await laterGate?.future;
    final page = index < pages.length ? pages[index] : const <ActivityItem>[];
    return ActivityPage(
      items: page,
      hasMore: index < pages.length - 1,
      // 저장소는 거르기 전 문서로 다음 자리를 만들어, 남은 것이 없어도 준다.
      nextCursor: index >= pages.length - 1 && page.isEmpty
          ? null
          : ActivityCursor(
              sortValue: page.lastOrNull?.createdAt ?? DateTime(2026, 12, 1),
              documentId: page.lastOrNull?.id ?? 'empty$index'),
    );
  }
}

ActivityItem _item(String id,
        {String boardType = 'board',
        String postId = '',
        String type = 'written'}) =>
    ActivityItem(
      id: id,
      sourcePostId: postId.isEmpty ? 'post-$id' : postId,
      title: '활동 $id',
      content: '내용 $id',
      createdAt: DateTime(2026, 12, 1),
      boardType: boardType,
      activityType: type,
    );

class _Community extends ChangeNotifier implements CommunityProvider {
  @override
  List<Post> posts = [];

  final deleted = <String>{};

  @override
  bool isPostDeleted(String postId) => deleted.contains(postId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  late _Repo repo;
  late GoRouter router;

  setUp(() {
    user = _User();
    repo = _Repo();
  });

  GoRoute stub(String path, String Function(GoRouterState) label) => GoRoute(
      path: path,
      builder: (context, state) => Scaffold(body: Text(label(state))));

  Future<void> open(WidgetTester tester,
      {String boardType = 'board',
      String activityType = 'written',
      CommunityProvider? community}) async {
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => CommunityActivityScreen(
          boardType: boardType,
          activityType: activityType,
          activityProviderFactory: () => ActivityProvider(
              getActivitiesUseCase: GetActivitiesUseCase(repo)),
        ),
      ),
      // 쓰기 경로가 보기 경로(`/board/:id`)보다 먼저 와야 한다.
      stub(AppRoutes.communityBoardWritePath, (_) => '게시판 글쓰기 화면'),
      stub(AppRoutes.communityQuestionWritePath, (_) => '질문 쓰기 화면'),
      stub(AppRoutes.communityVoteWritePath, (_) => '투표 만들기 화면'),
      stub(AppRoutes.communityBoardViewPath,
          (s) => '글 보기 ${s.pathParameters.values.single}'),
      stub(AppRoutes.communityQuestionViewPath,
          (s) => '질문 보기 ${s.pathParameters.values.single}'),
      stub(AppRoutes.communityVoteViewPath,
          (s) => '투표 보기 ${s.pathParameters.values.single}'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        if (community != null)
          ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  group('읽기', () {
    testWidgets('로그인한 사람의, 넘겨받은 게시판·활동 종류를 읽는다', (tester) async {
      await open(tester, boardType: 'question', activityType: 'liked');
      expect(repo.asked, ['me question liked null']);
    });

    // 로그인하지 않은 채 열었을 때(정리 잡 반복 865). 위 테스트는 늘 'me'로 열어서,
    // 사용자 id의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 남(id 'x')의
    // 활동을 읽으러 간다. 지금 동작: 빈 id로 한 번 묻는다.
    testWidgets('지금 동작: 로그인하지 않았으면 빈 사용자 id로 묻는다', (tester) async {
      user.user = null;
      await open(tester);
      expect(repo.asked.first, ' board written null');
    });

    testWidgets('목록이 있으면 카드로 보여 준다', (tester) async {
      repo.pages = [
        [_item('a'), _item('b')]
      ];
      await open(tester);

      // '총 글 2개'는 뺐다(12-28). 받은 만큼만 세어 밀 때마다 늘었다.
      expect(find.textContaining('총 '), findsNothing);
      expect(find.byType(ActivityCard), findsNWidgets(2));
      expect(find.text('활동 a'), findsOneWidget);
      expect(find.text('활동 b'), findsOneWidget);
      expect(find.text('아직 작성한 글이 없어요.'), findsNothing);
    });
  });

  // 메뉴에는 활동마다 한 줄이고 게시판은 여기서 고른다(사용자 요청 12-28). 전에는
  // 메뉴가 열일곱 줄이었다.
  group('게시판 고르기', () {
    testWidgets('질문·투표를 누르면 그 게시판의 같은 활동을 읽는다', (tester) async {
      await open(tester);
      expect(find.widgetWithText(AppBar, '작성한 글'), findsOneWidget);
      repo.asked.clear();

      await tester.tap(find.text('질문'));
      await tester.pumpAndSettle();
      expect(find.text('아직 작성한 질문이 없어요.'), findsOneWidget);

      // 투표의 `written`은 '참여한 투표'라 값이 다르다.
      await tester.tap(find.text('투표'));
      await tester.pumpAndSettle();
      expect(find.text('아직 게시한 투표가 없어요.'), findsOneWidget);
      // 화면 이름은 메뉴에서 누른 줄 그대로다.
      expect(find.widgetWithText(AppBar, '작성한 글'), findsOneWidget);
      expect(repo.asked, [
        'me question written null',
        'me vote written_posted null',
      ]);

      // 이미 고른 칸은 다시 읽지 않는다.
      await tester.tap(find.text('투표'));
      await tester.pumpAndSettle();
      expect(repo.asked, hasLength(2));
    });

    // 늘 '게시판'으로 열려서, 질문만 쓴 사람은 '아직 작성한 글이 없어요.'를 먼저
    // 봤다(12-29 아이폰).
    testWidgets('게시판에 없으면 활동이 있는 칸이 열린다', (tester) async {
      repo.only['question'] = [_item('q', boardType: 'question')];
      await open(tester);

      expect(find.text('활동 q'), findsOneWidget);
      expect(
          tester
              .widget<AppSegmentedTabs>(find.byType(AppSegmentedTabs))
              .selectedIndex,
          1);
      expect(repo.asked, ['me board written null', 'me question written null']);

      // 손으로 고른 칸은 비어 있어도 그대로다.
      await tester.tap(find.text('게시판'));
      await tester.pumpAndSettle();
      expect(find.text('아직 작성한 글이 없어요.'), findsOneWidget);
      expect(repo.asked, hasLength(3));
    });

    testWidgets('셋 다 없으면 게시판으로 돌아와 없다고 한다', (tester) async {
      await open(tester, activityType: 'commented');
      expect(repo.asked, [
        'me board commented null',
        'me question commented null',
        'me vote commented null',
      ]);
      expect(find.text('아직 작성한 댓글이 없어요.'), findsOneWidget);
      expect(
          tester
              .widget<AppSegmentedTabs>(find.byType(AppSegmentedTabs))
              .selectedIndex,
          0);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('못 읽었으면 다음 칸으로 넘어가지 않는다', (tester) async {
      repo
        ..failOnce = Exception('unavailable')
        ..only['vote'] = [_item('v', boardType: 'vote')];
      await open(tester);
      expect(find.text(loadFailedMessage), findsOneWidget);
      expect(repo.asked, hasLength(1));

      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text('활동 v'), findsOneWidget);
    });

    testWidgets('빈 화면에서 쓰고 돌아오면 다시 읽는다', (tester) async {
      await open(tester);
      await tester.tap(find.text('글쓰기'));
      await tester.pumpAndSettle();
      expect(find.text('게시판 글쓰기 화면'), findsOneWidget);

      repo.only['board'] = [_item('new')];
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('활동 new'), findsOneWidget);
    });

    testWidgets('댓글·공감·스크랩은 게시판만 바꿔 읽는다', (tester) async {
      await open(tester, activityType: 'liked_comment');
      await tester.tap(find.text('질문'));
      await tester.pumpAndSettle();
      expect(repo.asked.last, 'me question liked_comment null');
      expect(find.text('아직 좋아요한 답변·답글이 없어요.'), findsOneWidget);
    });

    testWidgets("'참여한 투표'는 투표에만 있어 고르는 칸이 없다", (tester) async {
      await open(tester, boardType: 'vote', activityType: 'written');
      expect(find.widgetWithText(AppBar, '참여한 투표'), findsOneWidget);
      expect(find.byType(AppSegmentedTabs), findsNothing);
      expect(repo.asked, ['me vote written null']);
    });

    testWidgets('모르는 게시판으로 열면 게시판부터 본다', (tester) async {
      await open(tester, boardType: 'unknown');
      expect(repo.asked.first, 'me board written null');
    });
  });

  group('누르면', () {
    // 화면이 연 게시판이 아니라 **그 활동의** 게시판을 본다.
    testWidgets('그 활동이 달린 글의 종류에 맞는 보기로 간다', (tester) async {
      repo.pages = [
        [
          _item('b', boardType: 'board', postId: 'p1'),
          _item('q', boardType: 'question', postId: 'p2'),
          _item('v', boardType: 'vote', postId: 'p3'),
        ]
      ];
      await open(tester);

      for (final (title, shown) in [
        ('활동 b', '글 보기 p1'),
        ('활동 q', '질문 보기 p2'),
        ('활동 v', '투표 보기 p3'),
      ]) {
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();
        expect(find.text(shown), findsOneWidget, reason: title);
        router.pop();
        await tester.pumpAndSettle();
      }
    });
  });

  // 글을 고치거나 지우고 돌아오면 옛 제목이 남고, 지운 글이 그대로 있어서 다시
  // 누르면 '볼 수 없어요'였다(손님 눈 목록 32 '브2').
  group('돌아왔을 때', () {
    const post = Post(
      id: 'p1',
      postType: 'board',
      category: '자유',
      title: '고친 제목',
      content: '고친 내용',
      snippet: '고친 내용',
      authorId: 'me',
      authorNickname: '앵무',
      likeCount: 3,
    );
    late _Community community;

    Future<void> visit(WidgetTester tester) async {
      repo.pages = [
        [
          _item('p1', postId: 'p1'),
          _item('c1', postId: 'p1', type: 'commented'),
          _item('p2', postId: 'p2'),
        ]
      ];
      await open(tester, community: community);
      await tester.tap(find.text('활동 p1'));
      await tester.pumpAndSettle();
      expect(find.text('글 보기 p1'), findsOneWidget);
    }

    Future<void> back(WidgetTester tester) async {
      router.pop();
      await tester.pumpAndSettle();
    }

    setUp(() => community = _Community());

    testWidgets('고친 글은 새 제목으로 바뀌고, 다시 받지 않는다', (tester) async {
      await visit(tester);
      community.posts = [post];
      await back(tester);

      expect(find.text('활동 p1'), findsNothing);
      expect(find.text('고친 제목'), findsOneWidget);
      expect(find.text('고친 내용'), findsOneWidget);
      // 같은 글에 단 내 댓글 줄은 댓글을 적은 것이라 그대로다.
      expect(find.text('활동 c1'), findsOneWidget);
      expect(find.text('활동 p2'), findsOneWidget);
      expect(repo.asked, hasLength(1));
    });

    testWidgets('지운 글의 줄은 빠진다', (tester) async {
      await visit(tester);
      community.deleted.add('p1');
      await back(tester);

      expect(find.text('활동 p1'), findsNothing);
      expect(find.text('활동 c1'), findsNothing);
      expect(find.text('활동 p2'), findsOneWidget);
    });

    testWidgets('그 글을 모르면 그대로 둔다', (tester) async {
      await visit(tester);
      await back(tester);
      expect(find.text('활동 p1'), findsOneWidget);
    });
  });

  group('실패했을 때', () {
    testWidgets('원문 없이 못 불러왔다고 하고, 그 자리에서 다시 읽을 수 있다', (tester) async {
      repo
        ..failOnce = Exception('PERMISSION_DENIED users/me/activities')
        ..pages = [
          [_item('a')]
        ];
      await open(tester);

      expect(find.text(loadFailedMessage), findsOneWidget);
      expect(find.textContaining('PERMISSION'), findsNothing);
      expect(find.byType(ActivityCard), findsNothing);

      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();

      expect(find.text(loadFailedMessage), findsNothing);
      expect(find.text('활동 a'), findsOneWidget);
      expect(repo.asked, hasLength(2));
    });
  });

  group('이어 읽기', () {
    List<ActivityItem> many(String prefix, int count) =>
        [for (var i = 1; i <= count; i++) _item('$prefix$i')];

    testWidgets('더 있으면 끝에 도는 표시가 있고, 끝에 가까워지면 저절로 읽는다', (tester) async {
      repo.pages = [many('a', 30), many('b', 3)];
      await open(tester);
      expect(repo.asked, hasLength(1));

      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();

      expect(repo.asked, hasLength(2));
      // 앞 페이지의 마지막 것 뒤부터 읽는다.
      expect(repo.asked.last, 'me board written a30');
      // 새로 붙은 것은 아래에 있다 - 다시 끝까지 밀면 보인다.
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(find.text('활동 b3'), findsOneWidget);
      // 더 없으니 끝의 도는 표시도 없다.
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(repo.asked, hasLength(2));
    });

    // 전에는 못 읽은 것을 저장소가 삼켜 '더 없음'이 됐다(손님 눈 목록 28 '포2').
    testWidgets('이어 읽다 끊기면 읽은 것은 그대로 두고, 목록 끝에서 다시 부른다', (tester) async {
      // 끊긴 동안 인터넷이 돌아왔는지 스스로 묻는다. 여기서는 단추를 누른다.
      final realLookup = internetLookup;
      internetLookup = () async => false;
      addTearDown(() => internetLookup = realLookup);
      repo.pages = [many('a', 30), many('b', 3)];
      await open(tester);
      repo.failOnce = Exception('unavailable');
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();

      expect(find.text('활동 a30'), findsOneWidget);
      expect(find.text(loadFailedMessage), findsOneWidget);
      expect(repo.asked, hasLength(2), reason: '밀 때마다 부르지 않는다');

      await tester.tap(find.text('다시 불러오기'));
      await tester.pumpAndSettle();
      expect(find.text(loadFailedMessage), findsNothing);
    });

    testWidgets('이어 읽는 동안 목록 끝에 도는 표시가 있다', (tester) async {
      repo
        ..pages = [many('a', 30), many('b', 3)]
        ..laterGate = Completer<void>();
      await open(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.asked, hasLength(2));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // 앞에 읽은 것은 그대로 보인다(화면 전체가 도는 표시로 바뀌지 않는다).
      expect(find.text('활동 a30'), findsOneWidget);

      // 읽는 동안 또 밀어도 한 번만 읽는다.
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pump();
      expect(repo.asked, hasLength(2));

      repo.laterGate!.complete();
      await tester.pumpAndSettle();
    });

    // 공감·스크랩은 스무 개를 받아 고른 게시판 것만 남긴다. 다 다른 게시판
    // 것이면 빈 쪽인데 더 있다. 전에는 '없어요'라고 했다(12-28).
    testWidgets('첫 쪽에 남은 것이 없어도 더 있으면 이어 읽는다', (tester) async {
      repo.pages = [[], [], many('a', 1)];
      await open(tester, activityType: 'scraped');
      expect(repo.asked, hasLength(3));
      expect(find.text('활동 a1'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    // 전에는 밀 것이 없어 도는 표시만 남았다.
    testWidgets('화면을 못 채워도 더 있으면 이어 읽는다', (tester) async {
      repo.pages = [many('a', 1), many('b', 1)];
      await open(tester, activityType: 'liked');
      expect(find.text('활동 a1'), findsOneWidget);
      expect(find.text('활동 b1'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('더 없으면 끝까지 밀어도 읽지 않는다', (tester) async {
      repo.pages = [many('a', 30)];
      await open(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pumpAndSettle();

      expect(repo.asked, hasLength(1));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });

  group('비었을 때의 쓰기 단추', () {
    testWidgets('작성한 글이 없으면 게시판 글쓰기로 간다', (tester) async {
      await open(tester);
      expect(find.text('글쓰기'), findsOneWidget);
      await tester.tap(find.text('글쓰기'));
      await tester.pumpAndSettle();
      expect(find.text('게시판 글쓰기 화면'), findsOneWidget);
    });

    testWidgets('작성한 질문이 없으면 질문 쓰기로 간다', (tester) async {
      await open(tester, boardType: 'question');
      await tester.tap(find.text('질문하기'));
      await tester.pumpAndSettle();
      expect(find.text('질문 쓰기 화면'), findsOneWidget);
    });

    testWidgets('올린 투표가 없으면 투표 만들기로 간다', (tester) async {
      await open(tester, boardType: 'vote', activityType: 'written_posted');
      await tester.tap(find.text('투표 만들기'));
      await tester.pumpAndSettle();
      expect(find.text('투표 만들기 화면'), findsOneWidget);
    });

    // '참여한 투표'는 내가 만든 것이 아니라 참여한 것이다.
    testWidgets('참여한 투표가 없을 때는 만들기 단추를 두지 않는다', (tester) async {
      await open(tester, boardType: 'vote', activityType: 'written');
      expect(find.text('아직 참여한 투표가 없어요.'), findsOneWidget);
      expect(find.text('투표 만들기'), findsNothing);
    });

    testWidgets('공감·스크랩처럼 쓰는 활동이 아니면 단추가 없다', (tester) async {
      for (final type in ['liked', 'scraped', 'commented']) {
        await open(tester, activityType: type);
        expect(find.text('글쓰기'), findsNothing, reason: type);
      }
    });

    // 전에는 그 밑에 "공감한 글이 여기에 모여요." 같은 설명이 한 줄 더
    // 있었다. 화면 이름과 같은 말이라 뺐다(12-28).
    testWidgets('무엇이 없는지 한 줄만 적는다', (tester) async {
      await open(tester, activityType: 'liked');
      expect(find.text('아직 공감한 글이 없어요.'), findsOneWidget);
      expect(find.textContaining('모여요'), findsNothing);
    });
  });
}
