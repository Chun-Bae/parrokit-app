// 글·댓글 옵션의 '차단' 줄(정리 잡 반복 340).
//
// `buildCommunityBlockAction`은 글 옵션과 댓글 옵션이 같이 쓰는 한 곳인데,
// 테스트는 글만 봤고(`block_text_test`) 이 함수는 한 줄도 돌지 않았다(28줄).
// 차단하면 그 사람의 글과 댓글이 모두 안 보인다. 깨지면 조용하다 - 취소했는데
// 차단되거나, 못 했는데 '차단했어요'라고 하거나, 차단한 사람의 글 화면에
// 그대로 남는다.
//
// 실행: flutter test test/features/community/community_block_action_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/block/presentation/providers/block_provider.dart';
import 'package:parrokit/features/community/shared/presentation/community_block_text.dart';
import 'package:parrokit/features/community/shared/presentation/community_error_text.dart';
import 'package:parrokit/features/community/shared/presentation/widgets/community_block_actions.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'me');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Blocks extends ChangeNotifier implements BlockProvider {
  final blocked = <String>[];
  bool succeed = true;
  String? error;

  /// 차단이 끝나는 때를 테스트가 정하고 싶을 때.
  Completer<bool>? hold;

  @override
  String? get errorMessage => error;

  @override
  Future<bool> blockUserByUid(String blockedUserId) {
    blocked.add(blockedUserId);
    return hold?.future ?? Future.value(succeed);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  late _Blocks blocks;
  late GoRouter router;

  setUp(() {
    user = _User();
    blocks = _Blocks();
  });

  /// 글 화면에서 '차단' 줄을 누른 데까지.
  Future<void> tapBlock(WidgetTester tester, {String? name = '앵무'}) async {
    router = GoRouter(
      initialLocation: '/post',
      routes: [
        GoRoute(
          path: '/post',
          builder: (context, state) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => buildCommunityBlockAction(
                  context: context,
                  targetUid: 'them',
                  targetDisplayName: name,
                ).onTap(),
                child: const Text('글 화면'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.communityPath,
          builder: (context, state) => const Scaffold(body: Text('커뮤니티 첫 화면')),
        ),
        GoRoute(
          path: '/elsewhere',
          builder: (context, state) => const Scaffold(body: Text('다른 화면')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<BlockProvider>.value(value: blocks),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.tap(find.text('글 화면'));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(TextButton, label));
    await tester.pumpAndSettle();
  }

  testWidgets('줄은 "차단"이고 조심할 일로 표시한다', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    final action = buildCommunityBlockAction(
        context: context, targetUid: 'them', targetDisplayName: '앵무');
    expect(action.label, '차단');
    expect(action.isDestructive, isTrue);
  });

  group('묻는 창', () {
    testWidgets('이름을 불러 묻고, 차단하면 어떻게 되는지 적는다', (tester) async {
      await tapBlock(tester);
      expect(find.text('사용자 차단'), findsOneWidget);
      expect(
          find.text(
              '앵무 님을 차단할까요?\n글·댓글·공유 문장이 보이지 않아요.\n커뮤니티 메뉴에서 다시 풀 수 있어요.'),
          findsOneWidget);
      expect(blocks.blocked, isEmpty, reason: '묻기만 했다');
    });

    for (final name in <String?>[null, '', '  ']) {
      testWidgets('이름을 모르면("$name") "이 사람"이라고 묻는다', (tester) async {
        await tapBlock(tester, name: name);
        expect(find.textContaining('이 사람을 차단할까요?\n'), findsOneWidget);
      });
    }

    testWidgets('취소하면 차단하지 않고 글 화면에 그대로 있다', (tester) async {
      await tapBlock(tester);
      await answer(tester, '취소');

      expect(blocks.blocked, isEmpty);
      expect(find.text('글 화면'), findsOneWidget);
      expect(find.text(blockedMessage), findsNothing);
    });

    testWidgets('창 밖을 눌러 닫아도 차단하지 않는다', (tester) async {
      await tapBlock(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(find.text('사용자 차단'), findsNothing);
      expect(blocks.blocked, isEmpty);
    });
  });

  group('차단을 누르면', () {
    // 차단한 사람의 글 화면에 남아 있으면 방금 차단한 글을 계속 보게 된다.
    testWidgets('그 사람을 한 번 차단하고, 알리고, 커뮤니티 첫 화면으로 간다', (tester) async {
      await tapBlock(tester);
      await answer(tester, '차단');

      expect(blocks.blocked, ['them']);
      expect(find.text(blockedMessage), findsOneWidget);
      expect(find.text('커뮤니티 첫 화면'), findsOneWidget);
      expect(find.text('글 화면'), findsNothing);
    });

    testWidgets('못 했으면 까닭을 알리고 글 화면에 그대로 둔다', (tester) async {
      blocks
        ..succeed = false
        ..error = '이미 차단한 사람이에요.';
      await tapBlock(tester);
      await answer(tester, '차단');

      expect(find.text('이미 차단한 사람이에요.'), findsOneWidget);
      expect(find.text(blockedMessage), findsNothing);
      expect(find.text('글 화면'), findsOneWidget);
    });

    testWidgets('까닭을 모르면 차단하지 못했다고 알린다', (tester) async {
      blocks.succeed = false;
      await tapBlock(tester);
      await answer(tester, '차단');

      expect(find.text(blockFailedMessage), findsOneWidget);
      expect(find.text('글 화면'), findsOneWidget);
    });

    // 묻는 창이 떠 있는 동안 로그아웃된 경우다.
    testWidgets('로그인이 풀렸으면 차단을 청하지 않는다', (tester) async {
      await tapBlock(tester);
      user.user = null;
      await answer(tester, '차단');

      expect(blocks.blocked, isEmpty);
      expect(find.text(communityLoginRequiredText), findsOneWidget);
      expect(find.text(blockedMessage), findsNothing);
      expect(find.text('글 화면'), findsOneWidget);
    });

    // 차단이 끝나기 전에 다른 화면으로 갔으면, 끝난 뒤에 사용자를 커뮤니티
    // 첫 화면으로 끌고 가지 않는다.
    testWidgets('끝나기 전에 화면을 떠났으면 알리지도 옮기지도 않는다', (tester) async {
      blocks.hold = Completer<bool>();
      await tapBlock(tester);
      await answer(tester, '차단');
      expect(blocks.blocked, ['them']);

      router.go('/elsewhere');
      await tester.pumpAndSettle();
      blocks.hold!.complete(true);
      await tester.pumpAndSettle();

      expect(find.text('다른 화면'), findsOneWidget);
      expect(find.text(blockedMessage), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
