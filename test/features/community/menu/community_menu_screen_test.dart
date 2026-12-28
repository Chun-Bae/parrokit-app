// 커뮤니티 메뉴 화면: 줄마다 어디로 가는지(정리 잡 반복 374).
//
// 줄 이름·색 열쇠는 묶여 있었지만 화면과 누르기는 돌지 않았다. 줄이 넘기는
// 게시판·활동 종류는 활동 목록의 **조회**에 그대로 들어간다 - 틀리면 제목은
// 멀쩡한데 목록이 조용히 빈다.
//
// 실행: flutter test test/features/community/menu/community_menu_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/data/models/post.dart';
import 'package:parrokit/features/community/activity/domain/entities/activity_item.dart';
import 'package:parrokit/features/community/menu/data/factories/community_menu_section_factory.dart';
import 'package:parrokit/features/community/menu/domain/entities/community_menu_entry.dart';
import 'package:parrokit/features/community/menu/presentation/community_menu_screen.dart';
import 'package:parrokit/features/community/menu/presentation/widgets/community_menu_labels.dart';
import 'package:parrokit/features/community/menu/presentation/widgets/community_menu_tile.dart';

/// 메뉴를 만드는 쪽이 내놓는 줄 모두(화면에 뜨는 차례).
List<CommunityMenuEntry> _entries() => [
      for (final section in const CommunityMenuSectionFactory().build())
        ...section.items,
    ];

void main() {
  late GoRouter router;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => context.push('/menu'),
              child: const Text('커뮤니티'),
            ),
          ),
        ),
      ),
      GoRoute(
          path: '/menu',
          builder: (context, state) => const CommunityMenuScreen()),
      GoRoute(
        path: AppRoutes.communityActivityPath,
        builder: (context, state) => Scaffold(
          body: Text('활동 '
              '${state.uri.queryParameters[AppRoutes.boardTypeQuery]} '
              '${state.uri.queryParameters[AppRoutes.activityTypeQuery]}'),
        ),
      ),
      GoRoute(
        path: AppRoutes.communityNotificationSettingsPath,
        builder: (context, state) => const Scaffold(body: Text('알림 설정 화면')),
      ),
      GoRoute(
        path: AppRoutes.communityBlockedUsersPath,
        builder: (context, state) => const Scaffold(body: Text('차단 화면')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(
        MaterialApp.router(theme: AppTheme.light, routerConfig: router));
    await tester.tap(find.text('커뮤니티'));
    await tester.pumpAndSettle();
    expect(find.byType(CommunityMenuScreen), findsOneWidget);
  }

  testWidgets('묶음 이름과 만든 줄이 모두 보인다', (tester) async {
    await open(tester);

    expect(find.text('커뮤니티 메뉴'), findsOneWidget);
    for (final title in ['나의 활동', '커뮤니티 설정']) {
      expect(find.widgetWithText(CommunityMenuSectionTitle, title),
          findsOneWidget);
    }
    final entries = _entries();
    final tiles =
        tester.widgetList<CommunityMenuTile>(find.byType(CommunityMenuTile));
    expect([for (final tile in tiles) tile.item.title],
        [for (final entry in entries) entry.title]);
  });

  // 모르는 그림 열쇠는 동그라미로 떨어진다. 그런 줄이 있으면 안 된다.
  testWidgets('줄마다 제 그림이 붙는다', (tester) async {
    await open(tester);
    expect(
        find.descendant(
            of: find.byType(CommunityMenuTile),
            matching: find.byIcon(Icons.circle)),
        findsNothing);
  });

  testWidgets('활동 줄은 저마다 제 게시판·활동 종류를 실어 활동 화면으로 간다', (tester) async {
    await open(tester);
    final entries = _entries();
    var checked = 0;

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry.boardType == null) continue;
      await tester.tap(find.byType(CommunityMenuTile).at(i));
      await tester.pumpAndSettle();

      expect(find.text('활동 ${entry.boardType} ${entry.activityType}'),
          findsOneWidget,
          reason: '${entry.title}($i)');
      router.pop();
      await tester.pumpAndSettle();
      checked++;
    }
    // 설정 두 줄을 뺀 나머지가 다 활동 줄이다.
    expect(checked, entries.length - 2);
    expect(checked, 6);
  });

  testWidgets('설정 줄은 알림 설정과 차단한 사용자로 간다', (tester) async {
    await open(tester);

    await tester.tap(find.widgetWithText(CommunityMenuTile, '알림 설정'));
    await tester.pumpAndSettle();
    expect(find.text('알림 설정 화면'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(CommunityMenuTile, '차단한 사용자'));
    await tester.pumpAndSettle();
    expect(find.text('차단 화면'), findsOneWidget);
  });

  testWidgets('닫기를 누르면 커뮤니티로 돌아간다', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();

    expect(find.byType(CommunityMenuScreen), findsNothing);
    expect(find.text('커뮤니티'), findsOneWidget);
  });

  // 갈 곳이 없는 줄은 눌러도 아무 일이 없다(전에 알림 설정이 그랬다).
  test('만든 줄은 모두 갈 곳이 있다', () {
    for (final entry in _entries()) {
      final hasRoute = entry.routePath != null;
      final hasActivity = entry.boardType != null && entry.activityType != null;
      expect(hasRoute || hasActivity, isTrue, reason: entry.title);
      // 둘 다 적으면 어느 쪽으로 갈지 헷갈린다(지금은 경로가 이긴다).
      expect(hasRoute && hasActivity, isFalse, reason: entry.title);
    }
  });

  // 위의 누르기 테스트는 줄이 **적어 둔 값대로** 가는지 본다. 그 값이 저장소가
  // 아는 것인지는 여기서 본다.
  test('활동 줄은 아는 활동을 저마다 하나씩 싣는다', () {
    final rows = [
      for (final entry in _entries())
        if (entry.activityType != null) (entry.boardType, entry.activityType)
    ];
    expect(rows.toSet().length, rows.length);
    for (final (board, activity) in rows) {
      expect(activityTypes, contains(activity));
      // 투표에서 시작하는 줄은 '참여한 투표'뿐이다.
      expect(board, activity == writtenActivity ? anything : boardPostType);
    }
    expect(rows, contains((votePostType, writtenActivity)));
  });

  // 줄을 따로 쓸 때(다른 화면이 제 동작을 넘길 때)는 그 동작만 한다.
  testWidgets('누를 때 할 일을 넘겨받은 줄은 그것만 한다', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: CommunityMenuTile(
          item: const CommunityMenuEntry(
              title: '줄', iconKey: 'article', colorKey: 'x', routePath: '/x'),
          onTap: () => taps++,
        ),
      ),
    ));
    await tester.tap(find.text('줄'));
    await tester.pump();

    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });
}
