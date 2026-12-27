// 게시판 목록 화면과, 세 목록이 같이 쓰는 '다음 페이지 읽기'(정리 잡 반복 369).
//
// 게시판 목록(34줄)과 `post_list_paging`(24줄 중 23줄)이 돌지 않았다. 뒤쪽은
// 게시판·질문·투표가 같이 쓰는 한 곳이라, 틀리면 세 목록이 한꺼번에 어긋난다:
// - 최신 한 페이지에서 끝나 그 뒤 글을 볼 길이 없다(전에 실제로 그랬다)
// - 읽는 동안 또 눌려 같은 글이 두 번 쌓인다
// - 갈래를 골랐는데 맞는 글이 더 오래된 쪽에 있어도 없다고만 한다
//
// 실행: flutter test test/features/community/board/board_screen_test.dart
import 'dart:async';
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
import 'package:parrokit/core/shared/utils/new_day_on_resume.dart';
import 'package:parrokit/core/shared/utils/refresh_after_away.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/board/presentation/board_screen.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

const _all = '전체';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', displayName: '앵무');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 페이지를 차례로 내준다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 게시판 페이지들(첫 페이지부터). 마지막 것 뒤에는 더 없다.
  List<List<Post>> pages = [[]];

  int reads = 0;

  /// 읽을 때마다 받은 글 종류(정리 잡 반복 535).
  final types = <String>[];

  /// 채워 두면 둘째 읽기부터 이것을 던진다(망이 없을 때).
  Object? laterError;

  /// 채워 두면 둘째 페이지부터는 이것이 끝날 때까지 돈다.
  Completer<void>? laterGate;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    final index = reads++;
    types.add(postType);
    if (index > 0) await laterGate?.future;
    if (index > 0 && laterError != null) throw laterError!;
    final page = index < pages.length ? pages[index] : const <Post>[];
    return PostPage(
        posts: page, lastDocument: null, hasMore: index < pages.length - 1);
  }
}

Post _post(String id, {String category = '자유'}) => Post(
      id: id,
      postType: 'board',
      category: category,
      title: '글 $id',
      content: '내용 $id',
      snippet: '내용 $id',
      authorId: 'writer',
      authorNickname: '글쓴이',
    );

List<Post> _many(String prefix, int count) =>
    [for (var i = 1; i <= count; i++) _post('$prefix$i')];

void main() {
  late _Repo repo;
  late CommunityProvider community;
  late ValueNotifier<String> filter;
  late GoRouter router;

  setUp(() {
    repo = _Repo()
      ..pages = [
        [
          _post('f1'),
          _post('t1', category: '꿀팁'),
          _post('f2'),
          _post('d1', category: '일상'),
        ]
      ];
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: FakeFirebaseFirestore()),
    );
    filter = ValueNotifier(_all);
  });

  Future<void> ready(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// 커뮤니티의 게시판 탭에 들어온 꼴. 갈래는 위(셸)가 넘겨 준다.
  Future<void> open(WidgetTester tester, {String on = _all}) async {
    filter.value = on;
    tester.view.physicalSize = const Size(440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: filter,
            builder: (context, value, _) => BoardScreen(selectedFilter: value),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.communityBoardViewPath,
        builder: (context, state) =>
            Scaffold(body: Text('글 보기 ${state.pathParameters.values.single}')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await ready(tester);
  }

  /// Provider가 들고 있는 게시판 글의 id들(읽은 차례).
  List<String> loaded() => [for (final p in community.posts) p.id];

  group('게시판 목록', () {
    testWidgets('열면 게시판 글을 읽어 다 보여 준다', (tester) async {
      await open(tester);

      expect(repo.reads, 1);
      for (final id in ['f1', 't1', 'f2', 'd1']) {
        expect(find.text('글 $id'), findsOneWidget);
      }
    });

    testWidgets('갈래를 고르면 그 갈래 글만 보인다', (tester) async {
      await open(tester, on: '자유');
      expect(find.text('글 f1'), findsOneWidget);
      expect(find.text('글 f2'), findsOneWidget);
      expect(find.text('글 t1'), findsNothing);
      expect(find.text('글 d1'), findsNothing);

      // 바꾸면 다시 읽지 않고 그 자리에서 바뀐다.
      filter.value = '꿀팁';
      await tester.pump();
      expect(find.text('글 t1'), findsOneWidget);
      expect(find.text('글 f1'), findsNothing);
      expect(repo.reads, 1);
    });

    // 한 갈래만 볼 때는 줄마다 같은 갈래 이름을 되풀이하지 않는다.
    testWidgets('갈래 이름은 전체로 볼 때만 글마다 적는다', (tester) async {
      await open(tester);
      expect(find.text('꿀팁'), findsOneWidget);
      expect(find.text('일상'), findsOneWidget);

      filter.value = '꿀팁';
      await tester.pump();
      expect(find.text('글 t1'), findsOneWidget);
      expect(find.text('꿀팁'), findsNothing);
    });

    testWidgets('글을 누르면 그 글 보기로 간다', (tester) async {
      await open(tester);
      await tester.tap(find.text('글 f2'));
      await tester.pumpAndSettle();
      expect(find.text('글 보기 f2'), findsOneWidget);
    });
  });

  // 한 번 받은 목록이 당겨서 새로고침할 때까지 그대로였다. 앱을 끄지 않고 몇 시간
  // 뒤에 열면 새 글이 안 보였다(안드로이드 점검 202번).
  group('한참 떠났다 돌아오면', () {
    late DateTime now;
    setUp(() {
      now = DateTime(2026, 12, 23, 9);
      newDayClock = () => now;
    });
    tearDown(() => newDayClock = DateTime.now);

    Future<void> awayFor(WidgetTester tester, Duration time) async {
      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      now = now.add(time);
      for (final state in const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(RefreshAfterAway.settle);
      await tester.pump();
    }

    setUp(() => repo.pages = [
          [_post('f1')],
          [_post('new'), _post('f1')],
        ]);

    testWidgets('새 목록이 올 때까지 보던 글을 두고, 오면 바꾼다', (tester) async {
      await open(tester);
      repo.laterGate = Completer<void>();
      await awayFor(tester, const Duration(hours: 2));
      expect(repo.reads, 2);
      expect(find.text('글 f1'), findsOneWidget);

      repo.laterGate!.complete();
      await tester.pumpAndSettle();
      expect(loaded(), ['new', 'f1']);
      expect(find.text('글 new'), findsOneWidget);
    });

    testWidgets('잠깐 다녀오면 다시 받지 않는다', (tester) async {
      await open(tester);
      await awayFor(tester, const Duration(minutes: 59));
      expect(repo.reads, 1);
    });

    testWidgets('못 받으면 보던 목록을 그대로 둔다', (tester) async {
      await open(tester);
      repo.laterError = Exception('offline');
      await awayFor(tester, const Duration(hours: 2));
      await tester.pumpAndSettle();
      expect(repo.reads, 2);
      expect(loaded(), ['f1']);
      expect(community.errorMessage, isNull);
      expect(find.text('글 f1'), findsOneWidget);
    });

    testWidgets('글을 보고 있으면 닫고 돌아온 뒤에 받는다', (tester) async {
      await open(tester);
      await tester.tap(find.text('글 f1'));
      await tester.pumpAndSettle();
      await awayFor(tester, const Duration(hours: 2));
      expect(repo.reads, 1);

      router.pop();
      await tester.pumpAndSettle();
      await tester.pump(RefreshAfterAway.settle);
      await tester.pumpAndSettle();
      expect(repo.reads, 2);
      expect(loaded(), ['new', 'f1']);
    });

    testWidgets('목록이 다른 탭의 글이면 건드리지 않는다', (tester) async {
      await open(tester);
      await community.fetchPosts(postType: questionPostType, refresh: true);
      await awayFor(tester, const Duration(hours: 2));
      expect(repo.types, [boardPostType, questionPostType]);
    });
  });

  group('비었을 때', () {
    testWidgets('글이 하나도 없으면 첫 글을 남기라고 한다', (tester) async {
      repo.pages = [[]];
      await open(tester);

      expect(find.text('아직 올라온 글이 없어요.'), findsOneWidget);
      expect(find.text(loadOlderPostsLabel), findsNothing);
    });

    // 게시판에는 글이 있는데 그 갈래에만 없는 것이다(5차 493).
    testWidgets('갈래를 골랐는데 없으면 갈래 이야기를 한다', (tester) async {
      await open(tester, on: '분석');

      expect(find.text('고른 갈래에 맞는 글이 없어요.'), findsOneWidget);
      expect(find.text('아직 올라온 글이 없어요.'), findsNothing);
    });

    testWidgets('더 오래된 글이 남았으면 더 볼 수 있고, 읽으면 맞는 글이 나온다', (tester) async {
      repo.pages = [
        [_post('f1')],
        [_post('a1', category: '분석')],
      ];
      await open(tester, on: '분석');
      expect(find.text('고른 갈래에 맞는 글이 없어요.'), findsOneWidget);

      await tester.tap(find.text(loadOlderPostsLabel));
      await ready(tester);

      expect(repo.reads, 2);
      expect(find.text('글 a1'), findsOneWidget);
    });
  });

  // 게시판·질문·투표 목록이 같이 쓰는 한 곳이다.
  group('다음 페이지 읽기', () {
    Future<void> toEnd(WidgetTester tester) async {
      await tester.drag(find.byType(ListView), const Offset(0, -20000));
      await tester.pump();
    }

    testWidgets('목록 끝에 더 보기가 있고, 읽으면 앞 글 뒤에 붙는다', (tester) async {
      repo
        ..pages = [_many('a', 3), _many('b', 2)]
        // 끝에 닿자마자 저절로 읽지 않게 붙들어 둔다.
        ..laterGate = Completer<void>();
      await open(tester);
      expect(loaded(), ['a1', 'a2', 'a3']);
      expect(find.text(loadOlderPostsLabel), findsOneWidget);

      await tester.tap(find.text(loadOlderPostsLabel));
      await tester.pump();
      // 읽는 동안에는 단추 대신 도는 표시다.
      expect(find.text(loadOlderPostsLabel), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(repo.reads, 2);

      repo.laterGate!.complete();
      await ready(tester);
      expect(loaded(), ['a1', 'a2', 'a3', 'b1', 'b2']);
      expect(find.text('글 a1'), findsOneWidget);
      expect(find.text('글 b2'), findsOneWidget);
      // 더 없으니 단추도 없다.
      expect(find.text(loadOlderPostsLabel), findsNothing);
    });

    testWidgets('읽는 동안 끝까지 밀어도 한 번만 읽는다', (tester) async {
      repo
        ..pages = [_many('a', 3), _many('b', 2)]
        ..laterGate = Completer<void>();
      await open(tester);
      await tester.tap(find.text(loadOlderPostsLabel));
      await tester.pump();
      await toEnd(tester);
      await toEnd(tester);

      expect(repo.reads, 2);
      repo.laterGate!.complete();
      await ready(tester);
      expect(loaded(), ['a1', 'a2', 'a3', 'b1', 'b2']);
    });

    testWidgets('끝에 가까워지면 누르지 않아도 저절로 읽는다', (tester) async {
      repo.pages = [_many('a', 40), _many('b', 3)];
      await open(tester);
      expect(repo.reads, 1);

      // 조금만 밀면 아직 멀다.
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pump();
      expect(repo.reads, 1);

      await toEnd(tester);
      await ready(tester);
      expect(repo.reads, 2);
      expect(loaded().last, 'b3');
    });

    // 게시판 갈래·질문 조건·투표 필터가 같이 쓰는 빈 화면이다(반복 370).
    group('빈 화면의 더 보기(PostListEmptyState)', () {
      testWidgets('읽는 동안에는 단추를 숨기고, 다 읽으면 맞는 글이 나온다', (tester) async {
        repo
          ..pages = [
            [_post('f1')],
            [_post('a1', category: '분석')],
          ]
          ..laterGate = Completer<void>();
        await open(tester, on: '분석');
        expect(find.byType(PostListEmptyState), findsOneWidget);

        await tester.tap(find.text(loadOlderPostsLabel));
        await tester.pump();
        // 아직 읽는 중이다 - 빈 화면은 그대로고 단추만 없다.
        expect(find.text('고른 갈래에 맞는 글이 없어요.'), findsOneWidget);
        expect(find.text(loadOlderPostsLabel), findsNothing);
        expect(repo.reads, 2);

        repo.laterGate!.complete();
        await ready(tester);
        expect(find.text('글 a1'), findsOneWidget);
        expect(find.byType(PostListEmptyState), findsNothing);
      });

      testWidgets('읽어도 맞는 글이 없고 더도 없으면 단추가 사라진다', (tester) async {
        repo.pages = [
          [_post('f1')],
          [_post('f2')],
        ];
        await open(tester, on: '분석');
        await tester.tap(find.text(loadOlderPostsLabel));
        await ready(tester);

        expect(find.text('고른 갈래에 맞는 글이 없어요.'), findsOneWidget);
        expect(find.text(loadOlderPostsLabel), findsNothing);
        expect(repo.reads, 2);
      });

      // 목록을 이름으로 적지 않고 lib 전체를 훑는다 - 네 번째 목록이 생겨
      // 손으로 적으면 여기서 걸린다(`guard_scope_test`의 까닭과 같다).
      test('더 보기 단추와 그 판단을 적는 곳은 한 파일이다', () {
        final owners = Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))
            .where((file) {
              final code = file
                  .readAsLinesSync()
                  .where((line) => !line.trimLeft().startsWith('//'))
                  .join('\n');
              return code.contains('loadOlderPostsLabel') ||
                  code.contains('canLoadMore');
            })
            .map((file) => file.path)
            .toList();
        expect(owners, [
          'lib/features/community/shared/presentation/widgets/post_list_paging.dart',
        ]);
      });
    });

    test('더 보기 단추의 글', () {
      expect(loadOlderPostsLabel, '이전 글 더 보기');
    });

    // 투표 목록은 새 글이 붙은 뒤 내 투표 상태를 다시 맞춘다(`after`).
    // 읽지 않았는데 그 일만 돌면, 끝에서 밀 때마다 서버를 읽는다.
    group('읽은 뒤에 할 일(after)', () {
      late BuildContext host;
      var afters = 0;

      Future<void> pumpHost(WidgetTester tester) async {
        afters = 0;
        await tester.pumpWidget(ChangeNotifierProvider<CommunityProvider>.value(
          value: community,
          child: MaterialApp(
            home: Builder(builder: (context) {
              host = context;
              return const SizedBox();
            }),
          ),
        ));
        await community.fetchPosts(postType: 'board', refresh: true);
      }

      Future<void> more() =>
          loadMorePostsFrom(host, after: () async => afters++);

      testWidgets('읽었으면 읽은 뒤에 한 번 한다', (tester) async {
        repo.pages = [_many('a', 2), _many('b', 2)];
        await pumpHost(tester);
        await more();

        expect(repo.reads, 2);
        expect(afters, 1);
        expect(loaded(), ['a1', 'a2', 'b1', 'b2']);
      });

      testWidgets('더 없으면 읽지도, 그 일을 하지도 않는다', (tester) async {
        repo.pages = [_many('a', 2)];
        await pumpHost(tester);
        await more();

        expect(repo.reads, 1);
        expect(afters, 0);
      });

      testWidgets('이미 읽는 중이면 끼어들지 않는다', (tester) async {
        repo
          ..pages = [_many('a', 2), _many('b', 2)]
          ..laterGate = Completer<void>();
        await pumpHost(tester);
        final first = more();
        await tester.pump();
        await more();

        expect(repo.reads, 2);
        expect(afters, 0, reason: '첫 읽기가 아직 안 끝났다');

        repo.laterGate!.complete();
        await first;
        expect(afters, 1);
      });
    });

    testWidgets('더 없으면 끝까지 밀어도 읽지 않는다', (tester) async {
      repo.pages = [_many('a', 40)];
      await open(tester);
      await toEnd(tester);
      await ready(tester);

      expect(repo.reads, 1);
      expect(find.text(loadOlderPostsLabel), findsNothing);
    });
  });

  // 당겨서 새로 읽기(정리 잡 반복 535). 목록을 당기면 처음부터 다시 읽어
  // **바꾼다**(뒤에 붙이지 않는다) - 붙이면 같은 글이 두 번 보이고, 지운 글이
  // 남는다.
  testWidgets('당기면 처음부터 다시 읽어 목록을 바꾼다(붙이지 않는다)', (tester) async {
    repo.pages = [
      [_post('f1'), _post('f2')],
    ];
    await open(tester);
    expect(find.text('글 f1'), findsOneWidget);
    // 그 사이 서버에 새 글이 올라왔다. 다음 읽기는 이것을 준다.
    repo.pages = [
      [_post('f1'), _post('f2')],
      [_post('n1')],
    ];

    await tester.fling(find.text('글 f1'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(repo.reads, 2);
    expect(repo.types.last, 'board', reason: '게시판 글을 다시 읽는다');
    expect(loaded(), ['n1']);
    expect(find.text('글 n1'), findsOneWidget);
    expect(find.text('글 f1'), findsNothing);
  });

  // 반복 737: 글 사이에만 가름줄을 두고 마지막 글과 '더 보기' 사이엔 두지
  // 않는다(`index == filteredPosts.length - 1`). `!=`로 바꿔도 통과했다.
  // 그러면 글 사이 줄이 사라지고 마지막 글 뒤에만 생긴다.
  testWidgets('글 넷이면 가름줄은 셋', (tester) async {
    await open(tester);
    expect(
        find.descendant(
            of: find.byType(ListView), matching: find.byType(Divider)),
        findsNWidgets(3));
  });
}
