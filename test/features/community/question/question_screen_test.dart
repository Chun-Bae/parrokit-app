// 질문 목록 화면: 무엇을 읽고, 넘겨받은 거르기·정렬대로 무엇을 보여 주는지
// (정리 잡 반복 368).
//
// 거르고 정렬하는 규칙은 `question_filter_test`가 묶고 있지만 **화면(141줄)은
// 한 줄도 돌지 않았다.** 화면이 잘못 이으면
// - 고른 거르기·정렬이 목록에 안 먹는다
// - 채택이 끝난 질문에 '답하면 🍪'가 그대로 붙는다
// - 조건에 맞는 질문이 더 오래된 쪽에 있는데 없다고만 한다
//
// 실행: flutter test test/features/community/question/question_screen_test.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/infrastructure/services/firebase/firebase_user_service.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/question/presentation/question_screen.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/post_list_paging.dart';
import 'package:parrokit/features/community/shell/data/repositories/community_repository.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';

const _all = '전체';
const _waiting = '답변 대기';
const _resolved = '채택 완료';
const _newest = '최신 순';
const _byLikes = '공감 순';
const _oldest = '오래된 순';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me', displayName: '지금 내 이름');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 페이지를 차례로 내준다.
class _Repo extends CommunityRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  /// 질문 페이지들(첫 페이지부터). 마지막 것 뒤에는 더 없다.
  List<List<Post>> pages = [[]];

  final calls = <String>[];
  int _questionReads = 0;

  /// 채워 두면 게시판 읽기가 이것이 끝날 때까지 돈다.
  Completer<void>? boardGate;

  @override
  Future<PostPage> getPosts({
    String postType = 'board',
    int limit = 10,
    DocumentSnapshot? startAfter,
  }) async {
    calls.add('posts $postType');
    if (postType != 'question') {
      await boardGate?.future;
      return const PostPage(posts: [], lastDocument: null, hasMore: false);
    }
    final index = _questionReads++;
    final page = index < pages.length ? pages[index] : const <Post>[];
    return PostPage(
        posts: page, lastDocument: null, hasMore: index < pages.length - 1);
  }
}

Post _q(
  String id, {
  String status = 'waiting',
  int likes = 0,
  int comments = 0,
  int reward = 300,
  int daysAgo = 1,
  String author = 'other',
}) =>
    Post(
      id: id,
      postType: 'question',
      category: 'Q&A',
      title: '질문 $id',
      content: '내용 $id',
      snippet: '내용 $id',
      authorId: author,
      authorNickname: '글에 박힌 이름',
      questionStatus: status,
      rewardCrackers: reward,
      likeCount: likes,
      commentCount: comments,
      createdAt: DateTime(2026, 12, 1).subtract(Duration(days: daysAgo)),
    );

void main() {
  late _User user;
  late _Repo repo;
  late CommunityProvider community;
  late ValueNotifier<(String, String)> picked;
  late GoRouter router;
  late FakeFirebaseFirestore users;

  setUp(() {
    user = _User();
    users = FakeFirebaseFirestore();
    repo = _Repo()
      ..pages = [
        [
          _q('w1', daysAgo: 3, likes: 1),
          _q('r1', status: 'resolved', daysAgo: 1, likes: 9),
          _q('w2', daysAgo: 2, likes: 5, comments: 4),
          _q('e1', status: 'expired', daysAgo: 4),
        ]
      ];
    community = CommunityProvider(
      repository: repo,
      userService: FirebaseUserService(firestore: users),
    );
    picked = ValueNotifier((_all, _newest));
  });

  Future<void> ready(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// 커뮤니티의 질문 탭에 들어온 꼴. 거르기·정렬은 위(셸)가 넘겨 준다.
  Future<void> open(WidgetTester tester,
      {String status = _all, String sort = _newest, bool wait = true}) async {
    picked.value = (status, sort);
    tester.view.physicalSize = const Size(440, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: ValueListenableBuilder<(String, String)>(
            valueListenable: picked,
            builder: (context, value, _) => QuestionScreen(
                selectedStatus: value.$1, selectedSort: value.$2),
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.communityQuestionViewPath,
        builder: (context, state) => Scaffold(
            body: Text(
                '질문 보기 ${state.pathParameters[AppRoutes.questionIdParam]}')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<CommunityProvider>.value(value: community),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    if (wait) await ready(tester);
  }

  /// 지금 보이는 질문의 id들(위에서부터).
  List<String> shown(WidgetTester tester) {
    final found = <(double, String)>[];
    for (final element in find.textContaining(RegExp(r'^질문 \w+$')).evaluate()) {
      final text = (element.widget as Text).data!;
      found.add((
        tester.getTopLeft(find.byWidget(element.widget)).dy,
        text.substring(3)
      ));
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final f in found) f.$2];
  }

  Finder inItem(String id, Finder what) => find.descendant(
      of: find
          .ancestor(of: find.text('질문 $id'), matching: find.byType(Stack))
          .first,
      matching: what);

  group('열면', () {
    testWidgets('질문 글을 읽어 질문을 최신 순으로 보여 준다', (tester) async {
      await open(tester);

      expect(repo.calls, ['posts question']);
      expect(shown(tester), ['r1', 'w2', 'w1', 'e1']);
    });

    // 한 탭이 읽는 동안 다른 읽기는 건너뛴다. 기다리지 않으면 질문 탭이 빈다.
    testWidgets('다른 탭이 읽는 중이면 끝난 뒤에 읽는다', (tester) async {
      repo.boardGate = Completer<void>();
      unawaited(community.fetchPosts(postType: 'board', refresh: true));
      await open(tester, wait: false);
      await tester.pump(const Duration(milliseconds: 200));

      expect(repo.calls, ['posts board']);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      repo.boardGate!.complete();
      await ready(tester);
      expect(repo.calls, ['posts board', 'posts question']);
      expect(shown(tester), ['r1', 'w2', 'w1', 'e1']);
    });
  });

  group('넘겨받은 거르기·정렬', () {
    testWidgets('답변 대기를 고르면 기다리는 질문만 보인다', (tester) async {
      await open(tester, status: _waiting);
      expect(shown(tester), ['w2', 'w1']);
    });

    testWidgets('채택 완료를 고르면 채택한 질문만 보인다', (tester) async {
      await open(tester, status: _resolved);
      expect(shown(tester), ['r1']);
    });

    testWidgets('공감 순을 고르면 공감 많은 것부터 보인다', (tester) async {
      await open(tester, sort: _byLikes);
      expect(shown(tester), ['r1', 'w2', 'w1', 'e1']);
      // 거르기와 함께도 된다.
      picked.value = (_waiting, _byLikes);
      await tester.pump();
      expect(shown(tester), ['w2', 'w1']);
    });

    testWidgets('오래된 순을 고르면 뒤집힌다', (tester) async {
      await open(tester, sort: _oldest);
      expect(shown(tester), ['e1', 'w1', 'w2', 'r1']);
    });

    testWidgets('고른 것을 바꾸면 다시 읽지 않고 그 자리에서 바뀐다', (tester) async {
      await open(tester);
      picked.value = (_resolved, _newest);
      await tester.pump();

      expect(shown(tester), ['r1']);
      expect(repo.calls, ['posts question']);
    });
  });

  group('질문 한 줄', () {
    testWidgets('상태를 딱지로 보여 준다', (tester) async {
      await open(tester);

      expect(inItem('w1', find.text('답변 대기')), findsOneWidget);
      expect(inItem('r1', find.text('채택 완료')), findsOneWidget);
      expect(inItem('e1', find.text('만료됨')), findsOneWidget);
    });

    testWidgets('보상은 기다리는 질문에는 답하면, 채택한 질문에는 채택으로 적는다', (tester) async {
      await open(tester);

      expect(find.byKey(const ValueKey('question-reward-w1')), findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('question-reward-w1')),
              matching: find.text('답하면 ')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('question-reward-w1')),
              matching: find.text('300')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('question-reward-r1')),
              matching: find.text('채택 ')),
          findsOneWidget);
    });

    testWidgets('보상이 없는 질문에는 보상 칩이 없다', (tester) async {
      repo.pages = [
        [_q('free', reward: 0)]
      ];
      await open(tester);

      expect(find.text('질문 free'), findsOneWidget);
      expect(find.byKey(const ValueKey('question-reward-free')), findsNothing);
    });

    testWidgets('공감과 댓글 수를 이름과 함께 읽힌다', (tester) async {
      await open(tester);
      Finder named(String label) => find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == label);
      expect(inItem('w2', named('공감 5')), findsOneWidget);
      expect(inItem('w2', named('댓글 4')), findsOneWidget);
      expect(inItem('w1', named('공감 1')), findsOneWidget);
    });

    // 이름을 바꾸면 옛 글에도 새 이름이 보여야 한다. 남의 이름은 공개
    // 프로필(profiles)에서 읽는다(users/{uid}는 주인만 읽는다).
    testWidgets('글에 박힌 이름이 아니라 지금 이름으로 보인다(나도, 남도)', (tester) async {
      await users.collection('profiles').doc('other').set({
        'id': 'other',
        'displayName': '지금 그 사람 이름',
      });
      repo.pages = [
        [_q('mine', author: 'me'), _q('theirs')]
      ];
      await open(tester);

      expect(inItem('mine', find.text('지금 내 이름')), findsOneWidget);
      expect(inItem('theirs', find.text('지금 그 사람 이름')), findsOneWidget);
      expect(find.text('글에 박힌 이름'), findsNothing);
    });

    // 지금 동작: 사용자 문서가 없으면(떠난 사람) 글에 박힌 옛 이름을 쓰지 않는다.
    testWidgets('떠난 사람의 질문은 알 수 없음으로 보인다(지금 동작)', (tester) async {
      repo.pages = [
        [_q('theirs')]
      ];
      await open(tester);

      expect(inItem('theirs', find.text('알 수 없음')), findsOneWidget);
      expect(find.text('글에 박힌 이름'), findsNothing);
    });

    testWidgets('누르면 그 질문 보기로 간다', (tester) async {
      await open(tester);
      await tester.tap(find.text('질문 w2'));
      await tester.pumpAndSettle();
      expect(find.text('질문 보기 w2'), findsOneWidget);
    });

    // 전에는 `GestureDetector`라 Tab이 질문 줄을 건너뛰어, 자판으로는 질문을 열
    // 수 없었다(손님 눈 목록 14 '미', 12-24 — 게시판 줄은 Tab이 선다).
    testWidgets('Tab이 질문 줄에 차례로 서고, Enter로 그 질문을 연다', (tester) async {
      await open(tester);
      String? focusedQuestion() {
        final context = FocusManager.instance.primaryFocus?.context;
        if (context == null) return null;
        for (final id in shown(tester)) {
          final inside = find.descendant(
              of: find.byElementPredicate((e) => e == context),
              matching: find.text('질문 $id'));
          if (inside.evaluate().isNotEmpty) return id;
        }
        return null;
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedQuestion(), 'r1');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedQuestion(), 'w2');
      expect(find.textContaining('질문 보기'), findsNothing,
          reason: 'Tab만으로는 열리지 않는다');

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('질문 보기 w2'), findsOneWidget);
    });
  });

  group('비었을 때', () {
    testWidgets('질문이 하나도 없으면 없다고만 한다', (tester) async {
      repo.pages = [[]];
      await open(tester);

      expect(find.text('아직 질문이 없어요.'), findsOneWidget);
      expect(find.text('고른 조건에 맞는 질문이 없어요.'), findsNothing);
      // 설명 줄('첫 질문을 올려 보세요.')은 뺐다(12-28). '질문하기' 단추가
      // 바로 옆에 있다.
      expect(find.textContaining('올려 보세요'), findsNothing);
      expect(find.text(loadOlderPostsLabel), findsNothing);
    });

    // '전체'인 사람에게 "다른 조건을 골라 보라"고 하면 할 수 없는 일이다(5차).
    testWidgets('조건을 골랐는데 없으면 조건 이야기를 한다', (tester) async {
      repo.pages = [
        [_q('w1')]
      ];
      await open(tester, status: _resolved);

      expect(find.text('고른 조건에 맞는 질문이 없어요.'), findsOneWidget);
      expect(find.text('아직 질문이 없어요.'), findsNothing);
      expect(find.textContaining('다른 조건을 골라'), findsNothing);
    });

    // 거르기는 읽어 온 페이지 안에서만 한다. 더 오래된 쪽에 있을 수 있다.
    testWidgets('더 오래된 질문이 남았으면 더 볼 수 있고, 읽으면 맞는 질문이 나온다', (tester) async {
      repo.pages = [
        [_q('w1')],
        [_q('old1', status: 'resolved', daysAgo: 30)],
      ];
      await open(tester, status: _resolved);
      expect(find.text('고른 조건에 맞는 질문이 없어요.'), findsOneWidget);

      await tester.tap(find.text(loadOlderPostsLabel));
      await ready(tester);

      expect(repo.calls, ['posts question', 'posts question']);
      expect(shown(tester), ['old1']);
    });
  });

  // 당겨서 새로 읽기와 질문 사진(정리 잡 반복 544).
  group('당기기·사진', () {
    testWidgets('당기면 질문을 처음부터 다시 읽어 바꾼다(붙이지 않는다)', (tester) async {
      repo.pages = [
        [_q('w1')],
      ];
      await open(tester);
      expect(shown(tester), ['w1']);
      repo.pages = [
        [_q('w1')],
        [_q('n1')],
      ];

      // 보기 창이 2400이라 당김이 그 4분의 1(600)을 넘어야 새로 읽는다.
      await tester.fling(find.text('질문 w1'), const Offset(0, 800), 1000);
      await tester.pumpAndSettle();

      expect(repo.calls.last, 'posts question');
      expect(shown(tester), ['n1']);
    });

    testWidgets('사진이 있으면 첫 장을 보이고, 못 받으면 대신 그림', (tester) async {
      repo.pages = [
        [
          Post(
            id: 'img',
            postType: 'question',
            category: 'Q&A',
            title: '질문 img',
            content: '내용',
            snippet: '내용',
            authorId: 'other',
            authorNickname: '이름',
            questionStatus: 'waiting',
            hasImage: true,
            imageUrls: const ['https://x/1.png', 'https://x/2.png'],
            createdAt: DateTime(2026, 11, 30),
          ),
          _q('plain'),
        ],
      ];
      await open(tester);
      final image = tester.widget<Image>(inItem('img', find.byType(Image)));
      // 큰 사진도 칸 크기로만 펼친다(손님 눈 목록 43 '커3').
      expect(((image.image as ResizeImage).imageProvider as NetworkImage).url,
          'https://x/1.png');
      expect(inItem('plain', find.byType(Image)), findsNothing);

      // 테스트에서는 사진 요청이 400으로 온다. 못 받으면 대신 그림을 둔다
      // (errorBuilder가 받아서 오류로 남지 않는다).
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(inItem('img', find.byIcon(Icons.image_not_supported)),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // 사진 칸은 표시(hasImage)와 주소가 둘 다 있을 때만 그린다. 둘이 어긋난
    // 문서(옛 글·고친 글)를 아무도 안 봐서 `&&`를 `||`로 바꿔도 통과했다(정리
    // 잡 반복 672) - 그러면 주소 없이 표시만 있는 질문에서 `imageUrls.first`로
    // 넘어지고, 표시가 꺼진 질문에도 사진이 뜬다.
    testWidgets('표시와 주소가 어긋난 질문은 사진 칸을 그리지 않는다', (tester) async {
      Post post(String id,
              {required bool hasImage, List<String> urls = const []}) =>
          Post(
            id: id,
            postType: 'question',
            category: 'Q&A',
            title: '질문 $id',
            content: '내용',
            snippet: '내용',
            authorId: 'other',
            authorNickname: '이름',
            questionStatus: 'waiting',
            hasImage: hasImage,
            imageUrls: urls,
            createdAt: DateTime(2026, 11, 30),
          );
      repo.pages = [
        [
          post('flagOnly', hasImage: true),
          post('urlsOnly', hasImage: false, urls: const ['https://x/1.png']),
        ],
      ];
      await open(tester);
      expect(tester.takeException(), isNull);
      expect(inItem('flagOnly', find.byType(Image)), findsNothing);
      expect(inItem('urlsOnly', find.byType(Image)), findsNothing);
    });
  });

  // 반복 724: 아래 둘은 `==`↔`!=`를 바꿔도 통과했다. 질문 사이에만 굵은
  // 가름줄을 두고(마지막 질문 뒤 '더 보기' 앞에는 없음), 사진이 없는 글쓴이는
  // 사람 그림으로 채우는 자리다.
  group('목록 꼴', () {
    testWidgets('질문 사이에만 가름줄을 둔다', (tester) async {
      repo.pages = [
        [_q('w1'), _q('w2'), _q('w3')]
      ];
      await open(tester);
      expect(find.byType(Divider), findsNWidgets(2));
    });

    testWidgets('사진이 없는 글쓴이는 사람 그림으로 채운다', (tester) async {
      repo.pages = [
        [_q('w1')]
      ];
      await open(tester);
      expect(find.byIcon(Icons.person), findsOneWidget);
    });
  });
}
