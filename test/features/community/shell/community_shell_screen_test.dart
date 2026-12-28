// 커뮤니티 셸: 탭마다 '+' 단추가 하는 일, 고른 거르기가 목록에 닿는지,
// 무엇을 올릴지 고르는 시트(정리 잡 반복 371).
//
// 목록 셋(게시판·질문·투표)은 '거르기는 위(셸)가 넘겨 준다'고 보고 따로
// 묶었다. 그런데 **넘겨 주는 쪽은 한 줄도 돌지 않았다**(셸 163줄, 시트 52줄).
// 여기서 틀리면
// - 질문 탭에서 '질문하기'를 눌렀는데 게시판 글쓰기로 간다
// - 칩을 눌러도 목록이 안 바뀐다
// - 탭을 옮겼다 오면 고른 것이 풀린다
//
// 문장 탭은 열지 않는다(그 화면은 제 테스트가 따로 있다).
//
// 실행: flutter test test/features/community/shell/community_shell_screen_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/widgets/expandable_action_fab.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/data/models/vote_option.dart';
import 'package:parrokit/features/community/board/presentation/board_screen.dart';
import 'package:parrokit/features/community/question/presentation/question_screen.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/community_shell_screen.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/community/shell/presentation/sections/community_shell_filters_section.dart';
import 'package:parrokit/features/community/vote/presentation/vote_screen.dart';

class _User extends ChangeNotifier implements UserProvider {
  int unread = 0;

  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  int get unreadNotificationCount => unread;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 글 종류마다 정해 둔 글을 내주고, 무엇을 읽었는지 적는다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  final reads = <String>[];

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    reads.add(postType);
    return PostPage(
      posts: [
        for (final post in _all)
          if (post.postType == postType) post,
      ],
      lastDocument: null,
      hasMore: false,
    );
  }

  @override
  Future<List<String>> getVotedPostIds(String userId) async => const [];

  @override
  Future<Map<String, int>> getMyVotes(
          String userId, List<String> postIds) async =>
      const {};

  @override
  Future<Map<String, bool>> getUserPostActions(
          String postId, String userId) async =>
      {'isLiked': false, 'isScrapped': false};
}

Post _post(String id, String type,
        {String category = '자유', String status = 'waiting', int likes = 0}) =>
    Post(
      id: id,
      postType: type,
      category: category,
      title: '$id 제목',
      content: '$id 내용',
      snippet: '$id 내용',
      authorId: 'writer',
      authorNickname: '글쓴이',
      questionStatus: status,
      likeCount: likes,
      createdAt: DateTime(2026, 12, 1),
      voteOptions: type == 'vote'
          ? const [
              VoteOption(id: '0', text: '가', count: 1),
              VoteOption(id: '1', text: '나', count: 0),
            ]
          : null,
      voteEndTime:
          type == 'vote' ? DateTime.now().add(const Duration(days: 2)) : null,
    );

final _all = [
  _post('b1', 'board'),
  _post('b2', 'board', category: '꿀팁'),
  _post('q1', 'question'),
  _post('q2', 'question', status: 'resolved', likes: 5),
  _post('v1', 'vote'),
  _post('v2', 'vote'),
];

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;
  late GoRouter router;

  setUp(() {
    user = _User();
    repo = _Repo();
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    // 마지막에 본 탭과 고른 갈래는 앱이 켜져 있는 동안 남는다. 테스트끼리
    // 물들지 않게 잊는다.
    CommunityShellScreen.forgetChoices();
  });

  Future<void> ready(WidgetTester tester) async {
    // 탭이 넘어가고 새 탭이 지어진 뒤에야 그 탭이 읽기 시작한다.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  GoRoute stub(String path, String label) => GoRoute(
      path: path, builder: (context, state) => Scaffold(body: Text(label)));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
          path: '/', builder: (context, state) => const CommunityShellScreen()),
      stub(AppRoutes.communityBoardWritePath, '게시판 글쓰기 화면'),
      stub(AppRoutes.communityQuestionWritePath, '질문 쓰기 화면'),
      stub(AppRoutes.communityVoteWritePath, '투표 만들기 화면'),
      stub(AppRoutes.communityNotificationPath, '알림 화면'),
      stub(AppRoutes.communityMenuPath, '커뮤니티 메뉴 화면'),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await ready(tester);
  }

  Future<void> goTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(Tab, label));
    await ready(tester);
  }

  String fabLabel(WidgetTester tester) => tester
      .widget<ExpandableActionFab>(find.byType(ExpandableActionFab))
      .label;

  Future<void> tapFab(WidgetTester tester) async {
    await tester.tap(find.byType(ExpandableActionFab));
    await tester.pumpAndSettle();
  }

  Finder inFilters(String label) => find.descendant(
      of: find.byType(CommunityShellFiltersSection),
      matching: find.text(label));

  group("탭마다 '+' 단추가 하는 일", () {
    testWidgets('게시판 탭에서 시작하고, 누르면 무엇을 올릴지 묻는다', (tester) async {
      await open(tester);

      expect(find.text('b1 제목'), findsOneWidget);
      expect(fabLabel(tester), '글쓰기');

      await tapFab(tester);
      expect(find.text('무엇을 올릴까요?'), findsOneWidget);
      for (final line in ['글쓰기', '문장 공유하기', '질문하기', '투표 만들기']) {
        expect(
            find.descendant(
                of: find.byType(BottomSheet), matching: find.text(line)),
            findsOneWidget);
      }
    });

    // 질문 탭에 와서 눌렀는데 게시판·질문·투표를 다시 고르게 하지 않는다.
    testWidgets('질문 탭에서는 묻지 않고 질문 쓰기로 바로 간다', (tester) async {
      await open(tester);
      await goTab(tester, '질문');
      expect(fabLabel(tester), '질문하기');

      await tapFab(tester);
      expect(find.text('질문 쓰기 화면'), findsOneWidget);
      expect(find.text('무엇을 올릴까요?'), findsNothing);
    });

    testWidgets('투표 탭에서는 묻지 않고 투표 만들기로 바로 간다', (tester) async {
      await open(tester);
      await goTab(tester, '투표');
      expect(fabLabel(tester), '투표 만들기');

      await tapFab(tester);
      expect(find.text('투표 만들기 화면'), findsOneWidget);
    });
  });

  // 화면을 위아래로 나누면 펼친 단추가 가운데의 '아직 질문이 없어요'를 덮었다(손님 눈
  // 목록 28 '구2', 12-26).
  testWidgets('낮고 좁은 화면에서는 단추를 동그라미로 접고, 화면 읽기는 그대로 읽는다', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await goTab(tester, '질문');
    double width() => tester.getSize(find.byType(ExpandableActionFab)).width;
    expect(width(), greaterThan(100));

    tester.view.physicalSize = const Size(411, 452);
    await tester.pumpAndSettle();
    expect(width(), lessThan(64));
    expect(find.bySemanticsLabel('질문하기'), findsOneWidget);
    await tapFab(tester);
    expect(find.text('질문 쓰기 화면'), findsOneWidget);

    router.pop();
    tester.view.physicalSize = const Size(800, 360);
    await tester.pumpAndSettle();
    expect(width(), greaterThan(100), reason: '눕힌 폰은 넓어서 안 가린다');
    handle.dispose();
  });

  group('무엇을 올릴지 고르는 시트', () {
    Future<void> pick(WidgetTester tester, String line) async {
      await open(tester);
      await tapFab(tester);
      await tester.tap(find.descendant(
          of: find.byType(BottomSheet), matching: find.text(line)));
      await tester.pumpAndSettle();
    }

    testWidgets('글쓰기를 고르면 시트를 닫고 게시판 글쓰기로 간다', (tester) async {
      await pick(tester, '글쓰기');
      expect(find.text('게시판 글쓰기 화면'), findsOneWidget);

      // 돌아오면 시트는 남아 있지 않다.
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('무엇을 올릴까요?'), findsNothing);
      expect(find.byType(CommunityShellScreen), findsOneWidget);
    });

    testWidgets('질문하기를 고르면 질문 쓰기로 간다', (tester) async {
      await pick(tester, '질문하기');
      expect(find.text('질문 쓰기 화면'), findsOneWidget);
    });

    testWidgets('투표 만들기를 고르면 투표 만들기로 간다', (tester) async {
      await pick(tester, '투표 만들기');
      expect(find.text('투표 만들기 화면'), findsOneWidget);
    });
  });

  // 머리줄이 바탕색을 칠해서 탭의 초점 덮개가 그 밑에 깔려 안 보였다 — Tab으로
  // 탭을 옮겨 다녀도 어느 탭에 있는지 표시가 없었다(손님 눈 목록 13 '디', 12-24
  // 에뮬레이터).
  testWidgets('탭 줄은 자판 초점일 때만 덮개를 그리고, 제 잉크 바탕 위에 그린다', (tester) async {
    await open(tester);
    final bar = tester.widget<TabBar>(find.byType(TabBar));
    expect(bar.overlayColor!.resolve({WidgetState.focused}),
        isNot(Colors.transparent));
    // 손가락으로 누를 때는 전처럼 아무것도 덮지 않는다.
    expect(
        bar.overlayColor!.resolve({WidgetState.pressed}), Colors.transparent);
    expect(bar.overlayColor!.resolve(<WidgetState>{}), Colors.transparent);
    expect(bar.splashFactory, NoSplash.splashFactory);
    final ink = tester.widget<Material>(find
        .ancestor(of: find.byType(TabBar), matching: find.byType(Material))
        .first);
    expect(ink.type, MaterialType.transparency);
  });

  group('고른 거르기가 목록에 닿는다', () {
    testWidgets('게시판 갈래 칩', (tester) async {
      await open(tester);
      expect(
          tester.widget<BoardScreen>(find.byType(BoardScreen)).selectedFilter,
          '전체');

      await tester.tap(inFilters('꿀팁'));
      await tester.pump();

      expect(
          tester.widget<BoardScreen>(find.byType(BoardScreen)).selectedFilter,
          '꿀팁');
      expect(find.text('b2 제목'), findsOneWidget);
      expect(find.text('b1 제목'), findsNothing);
    });

    testWidgets('질문의 상태와 정렬은 따로 고른다', (tester) async {
      await open(tester);
      await goTab(tester, '질문');
      QuestionScreen screen() =>
          tester.widget<QuestionScreen>(find.byType(QuestionScreen));
      expect((screen().selectedStatus, screen().selectedSort), ('전체', '최신 순'));

      await tester.tap(inFilters('채택 완료'));
      await tester.pumpAndSettle();
      expect(
          (screen().selectedStatus, screen().selectedSort), ('채택 완료', '최신 순'));
      expect(find.text('q2 제목'), findsOneWidget);
      expect(find.text('q1 제목'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('question-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('공감 순').last);
      await tester.pumpAndSettle();
      expect(
          (screen().selectedStatus, screen().selectedSort), ('채택 완료', '공감 순'));
    });

    testWidgets('투표 필터', (tester) async {
      await open(tester);
      await goTab(tester, '투표');
      VoteScreen screen() => tester.widget<VoteScreen>(find.byType(VoteScreen));
      expect(screen().selectedFilter, '랜덤');
      // 랜덤은 한 장씩 보인다.
      expect(find.byType(VoteCard), findsOneWidget);

      await tester.tap(inFilters('전체'));
      await ready(tester);
      expect(screen().selectedFilter, '전체');
      expect(find.byType(VoteCard), findsNWidgets(2));
    });

    testWidgets('탭을 옮겼다 와도 고른 것이 남는다', (tester) async {
      await open(tester);
      await tester.tap(inFilters('꿀팁'));
      await tester.pump();

      await goTab(tester, '질문');
      await goTab(tester, '게시판');

      expect(
          tester.widget<BoardScreen>(find.byType(BoardScreen)).selectedFilter,
          '꿀팁');
    });
  });

  group('머리줄', () {
    /// 알림 종 위에 얹힌 수.
    Finder badge() => find.descendant(
        of: find
            // 안 읽은 것이 있으면 이름 뒤에 수가 붙는다('알림, 읽지 않은 알림 3개').
            .ancestor(
                of: find.byTooltip(RegExp('^알림')), matching: find.byType(Stack))
            .first,
        matching: find.byType(Text));

    String badgeText(WidgetTester tester) => tester.widget<Text>(badge()).data!;

    testWidgets('안 읽은 알림이 없으면 수를 달지 않는다', (tester) async {
      await open(tester);
      expect(find.byTooltip('알림'), findsOneWidget);
      expect(badge(), findsNothing);
    });

    testWidgets('안 읽은 알림 수를 달고, 아흔아홉을 넘으면 99+로 적는다', (tester) async {
      user.unread = 3;
      await open(tester);
      expect(badgeText(tester), '3');

      user
        ..unread = 120
        ..notifyListeners();
      await tester.pump();
      expect(badgeText(tester), '99+');

      user
        ..unread = 99
        ..notifyListeners();
      await tester.pump();
      expect(badgeText(tester), '99');
    });

    // 종 위의 수는 숫자만 그려서 화면 읽기가 '알림' 다음에 뜻 없는 '3'을 따로
    // 읽었다(손님 눈 목록 9 '쿠', 12-24). 종과 한 덩이로, 무엇의 수인지 읽는다.
    testWidgets('화면 읽기는 종과 안 읽은 수를 한 덩이로 읽는다', (tester) async {
      final handle = tester.ensureSemantics();
      user.unread = 3;
      await open(tester);
      expect(find.byTooltip('알림, 읽지 않은 알림 3개'), findsOneWidget);
      // 숫자만 든 마디는 없다(그림은 그대로 있다).
      expect(find.bySemanticsLabel('3'), findsNothing);
      expect(badgeText(tester), '3');

      // 아흔아홉을 넘어도 읽어 줄 때는 진짜 수를 말한다.
      user
        ..unread = 120
        ..notifyListeners();
      await tester.pump();
      expect(find.byTooltip('알림, 읽지 않은 알림 120개'), findsOneWidget);
      expect(badgeText(tester), '99+');

      user
        ..unread = 0
        ..notifyListeners();
      await tester.pump();
      expect(find.byTooltip('알림'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('알림을 누르면 알림 화면으로, 메뉴를 누르면 커뮤니티 메뉴로 간다', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('알림'));
      await tester.pumpAndSettle();
      expect(find.text('알림 화면'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('커뮤니티 메뉴'));
      await tester.pumpAndSettle();
      expect(find.text('커뮤니티 메뉴 화면'), findsOneWidget);
    });
  });

  // 전에는 다른 아래 탭에 갔다 오면 늘 게시판 '전체'로 돌아가 있었다. 질문이나
  // 투표를 보던 사람이 올 때마다 탭과 칩을 다시 눌러야 했다(에뮬레이터, 12-28).
  group('다른 아래 탭에 갔다 와도', () {
    final shown = ValueNotifier(true);

    /// 커뮤니티를 띄운다. [shown]을 끄면 아래 탭을 바꾼 것처럼 화면이 버려지고,
    /// 켜면 새로 만들어진다.
    Future<void> openHere(WidgetTester tester) async {
      shown.value = true;
      tester.view.physicalSize = const Size(440, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<UserProvider>.value(value: user),
          ChangeNotifierProvider<CommunityProvider>.value(value: community),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (_, on, __) =>
                on ? const CommunityShellScreen() : const SizedBox(),
          ),
        ),
      ));
      await ready(tester);
    }

    Future<void> leaveAndComeBack(WidgetTester tester) async {
      shown.value = false;
      await ready(tester);
      expect(find.byType(CommunityShellScreen), findsNothing);
      shown.value = true;
      await ready(tester);
    }

    testWidgets('보던 탭이 남는다', (tester) async {
      await openHere(tester);
      await goTab(tester, '투표');
      expect(fabLabel(tester), '투표 만들기');

      await leaveAndComeBack(tester);
      expect(fabLabel(tester), '투표 만들기');
      expect(find.byType(VoteCard), findsWidgets);
    });

    testWidgets('게시판에서 고른 갈래가 남는다', (tester) async {
      await openHere(tester);
      await tester.tap(inFilters('꿀팁'));
      await tester.pump();

      await leaveAndComeBack(tester);
      expect(
          tester.widget<BoardScreen>(find.byType(BoardScreen)).selectedFilter,
          '꿀팁');
    });

    testWidgets('다른 화면이 열어 달라고 한 탭이 보던 탭보다 먼저다', (tester) async {
      await openHere(tester);
      await goTab(tester, '투표');
      shown.value = false;
      await ready(tester);

      CommunityShellScreen.openTab(CommunityShellScreen.questionTab);
      shown.value = true;
      await ready(tester);
      expect(fabLabel(tester), '질문하기');
    });

    testWidgets('잊으라고 하면 게시판 전체부터다', (tester) async {
      await openHere(tester);
      await tester.tap(inFilters('꿀팁'));
      await tester.pump();
      await goTab(tester, '투표');
      shown.value = false;
      await ready(tester);

      CommunityShellScreen.forgetChoices();
      shown.value = true;
      await ready(tester);
      expect(fabLabel(tester), '글쓰기');
      expect(
          tester.widget<BoardScreen>(find.byType(BoardScreen)).selectedFilter,
          '전체');
    });
  });

  // 보관함·홈의 '전체 보기'가 이 길로 커뮤니티의 특정 탭을 연다.
  testWidgets('다른 화면이 탭을 열어 달라고 하면 그 탭으로 간다', (tester) async {
    await open(tester);
    CommunityShellScreen.openTab(CommunityShellScreen.voteTab);
    await ready(tester);

    expect(fabLabel(tester), '투표 만들기');
    expect(find.byType(VoteCard), findsOneWidget);

    // 같은 탭을 또 부탁해도 된다(값이 같아도 알린다).
    await goTab(tester, '게시판');
    CommunityShellScreen.openTab(CommunityShellScreen.voteTab);
    await ready(tester);
    expect(fabLabel(tester), '투표 만들기');
  });

  // 탭 넷은 살려 두는데(5차 466) 글 목록은 Provider의 한 목록을 탭들이 같이
  // 쓴다. 전에는 다른 탭에 다녀오면 그 목록이 갈려 비어 보이고 다시 읽지
  // 않았다(반복 371에서 찾음, 2026-12-03 고침). 이제 돌아온 탭이 제 글을 읽는다.
  testWidgets('다른 탭에 다녀오면 그 탭의 글을 다시 읽어 보인다', (tester) async {
    await open(tester);
    expect(find.text('b1 제목'), findsOneWidget);

    await goTab(tester, '질문');
    expect(find.text('q1 제목'), findsOneWidget);

    await goTab(tester, '게시판');
    await ready(tester);
    expect(find.text('b1 제목'), findsOneWidget);
    expect(find.text('아직 올라온 글이 없어요.'), findsNothing);
    // 처음 여는 탭은 제 화면이 읽고, 다시 연 탭만 셸이 다시 읽는다.
    expect(repo.reads, ['board', 'question', 'board']);

    await goTab(tester, '투표');
    await goTab(tester, '질문');
    await ready(tester);
    expect(find.text('q1 제목'), findsOneWidget);
    expect(repo.reads, ['board', 'question', 'board', 'vote', 'question']);
  });

  testWidgets('문장 탭에 다녀와도 목록이 그대로면 다시 읽지 않는다', (tester) async {
    await open(tester);
    await goTab(tester, '문장');
    await goTab(tester, '게시판');
    await ready(tester);

    expect(find.text('b1 제목'), findsOneWidget);
    expect(repo.reads, ['board']);
  });
}
