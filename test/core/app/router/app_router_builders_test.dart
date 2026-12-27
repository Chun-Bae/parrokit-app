// 길마다 무엇을 띄우는지와 `/auth` 넘기기(반복 744).
//
// 커버리지(반복 743)에서 `app_router`의 길 만들기 71줄이 안 돌았다. 화면을
// 띄우지 않고, 길의 `builder`·`redirect`를 직접 불러 무엇을 돌려주는지 본다.
// - 클립 재생은 id가 숫자가 아니면 '깨진 링크', 숫자면 그 클립
// - 클립 고치기는 id와 폴더 이름을 넘기고, 활동은 빠진 값을 'unknown'으로
// - 글·질문·투표 보기는 받은 id를 그대로 넘긴다
// - `/auth` 바로 가면 로그인으로 넘기고, 그 아래 길은 그대로 둔다
//   (반복 698에서 미룬 `#7`: `state.uri == authPath`)
//
// 실행: flutter test test/core/app/router/app_router_builders_test.dart
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/app/router/broken_link_screen.dart';
import 'package:parrokit/core/shared/widgets/second_tap_guard.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/collection/clip/player/presentation/clip_player_screen.dart';
import 'package:parrokit/features/community/activity/presentation/activity_screen.dart';
import 'package:parrokit/features/community/board/presentation/board_view_screen.dart';
import 'package:parrokit/features/community/question/presentation/question_view_screen.dart';
import 'package:parrokit/features/community/vote/presentation/vote_view_screen.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/screens/captioning_screen.dart';

class _User extends Fake implements UserProvider {
  @override
  final ChangeNotifier routerRefreshNotifier = ChangeNotifier();
}

void main() {
  // 길 묶음을 만들면 바인딩을 세운다. 테스트 바인딩을 먼저 세워 둔다.
  TestWidgetsFlutterBinding.ensureInitialized();
  final router = buildAppRouter(seenIntro: true, userProvider: _User());

  GoRoute route(String name) {
    GoRoute? found;
    void walk(List<RouteBase> routes) {
      for (final r in routes) {
        if (r is GoRoute && r.name == name) found = r;
        walk(r.routes);
      }
    }

    walk(router.configuration.routes);
    return found!;
  }

  GoRouterState state(String location,
          {Map<String, String> pathParameters = const {}}) =>
      GoRouterState(
        router.configuration,
        uri: Uri.parse(location),
        matchedLocation: Uri.parse(location).path,
        fullPath: Uri.parse(location).path,
        pathParameters: pathParameters,
        pageKey: ValueKey(location),
      );

  Widget build(BuildContext context, String name, String location,
          {Map<String, String> pathParameters = const {}}) =>
      route(name).builder!(
          context, state(location, pathParameters: pathParameters));

  testWidgets('클립 재생: 숫자가 아니면 깨진 링크, 숫자면 그 클립', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));

    expect(build(context, AppRoutes.clipsPlay, '/clips/play'),
        isA<BrokenLinkScreen>());
    expect(build(context, AppRoutes.clipsPlay, '/clips/play?clipId=abc'),
        isA<BrokenLinkScreen>());
    final player = build(context, AppRoutes.clipsPlay, '/clips/play?clipId=7')
        as ClipPlayerScreen;
    expect(player.clipId, 7);
    expect(player.initialIndex, isNull, reason: '보던 자리에서 잇는다');
    // 쇼츠에서 '연습'을 누르면 보던 줄에서 연다(12-26).
    final line =
        build(context, AppRoutes.clipsPlay, '/clips/play?clipId=7&segment=23')
            as ClipPlayerScreen;
    expect(line.initialIndex, 23);
  });

  testWidgets('클립 고치기는 id와 폴더 이름을 넘긴다', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));

    final edit = build(context, AppRoutes.clipsEdit,
            '/clips/edit?clipId=12&collectionName=%EC%97%AC%ED%96%89')
        as CaptioningScreen;
    expect(edit.clipId, 12);
    expect(edit.initialCollectionName, '여행');

    final create = build(context, AppRoutes.clipsCreate, '/clips/create')
        as CaptioningScreen;
    expect(create.clipId, isNull);
    expect(create.initialCollectionName, isNull);
  });

  testWidgets('활동은 빠진 값을 unknown으로, 글 보기는 받은 id로', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));

    final activity =
        build(context, AppRoutes.communityActivity, '/community/activity')
            as CommunityActivityScreen;
    expect(activity.boardType, 'unknown');
    expect(activity.activityType, 'unknown');

    expect(
        (build(context, AppRoutes.communityBoardView, '/x',
                    pathParameters: {AppRoutes.postIdParam: 'p1'})
                as BoardViewScreen)
            .postId,
        'p1');
    expect(
        (build(context, AppRoutes.communityQuestionView, '/x',
                    pathParameters: {AppRoutes.questionIdParam: 'q1'})
                as QuestionViewScreen)
            .questionId,
        'q1');
    expect(
        (build(context, AppRoutes.communityVoteView, '/x',
                    pathParameters: {AppRoutes.voteIdParam: 'v1'})
                as VoteViewScreen)
            .voteId,
        'v1');
    // 빈 id는 깨진 링크다(보통 주소로는 못 오지만 받은 대로 막는다).
    expect(
        build(context, AppRoutes.communityBoardView, '/x',
            pathParameters: {AppRoutes.postIdParam: ''}),
        isA<BrokenLinkScreen>());
  });

  testWidgets('/auth로 바로 가면 로그인으로, 그 아래 길은 그대로', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    final auth = route(AppRoutes.auth);

    expect(auth.redirect!(context, state(AppRoutes.authPath)),
        AppRoutes.signInFullPath);
    expect(auth.redirect!(context, state(AppRoutes.signInFullPath)), isNull);
  });

  // 하나라도 빠지면 그 내비게이터에 뜨는 창은 단추를 두 번 누를 때 바로 닫힌다
  // (손님 눈 목록 24 '버2', 12-25).
  test('내비게이터마다 두 번 누르기를 막는 눈이 붙어 있다', () {
    expect(router.routerDelegate.builder.observers,
        contains(isA<SecondTapObserver>()));
    final shells = router.configuration.routes.whereType<ShellRoute>();
    expect(shells, isNotEmpty);
    for (final shell in shells) {
      expect(shell.observers, contains(isA<SecondTapObserver>()));
    }
  });
}
