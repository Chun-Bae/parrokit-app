// 커뮤니티 알림 화면: 켜고 끄기, 요약, 알림 메뉴(모두 읽음·모두 지우기·새로 고침)
// (정리 잡 반복 346).
//
// `community_notification_screen.dart`는 106줄 중 1줄만 돌았다(Provider와 목록
// 줄은 따로 묶여 있다). '모두 지우기'는 되돌릴 수 없다. 깨지면 조용하다 -
// 취소했는데 다 지워지거나, 못 지웠는데 '지웠어요'라고 하거나, 화면을 나가도
// 알림을 계속 듣는다.
//
// 실행: flutter test test/features/community/notification/notification_screen_menu_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/features/community/notification/domain/entities/community_notification_item.dart';
import 'package:parrokit/features/community/notification/presentation/community_notification_screen.dart';
import 'package:parrokit/features/community/notification/presentation/providers/community_notification_provider.dart';
import 'package:provider/provider.dart';

CommunityNotificationItem _item(String id, {bool read = false}) =>
    CommunityNotificationItem(
      id: id,
      recipientUserId: 'me',
      notificationType: 'comment',
      boardType: 'board',
      postId: 'p1',
      actorId: 'them',
      actorDisplayName: '앵무',
      title: '새 댓글 $id',
      body: '댓글 내용',
      isRead: read,
      createdAt: DateTime(2026, 12, 1),
    );

class _Notifs extends ChangeNotifier implements CommunityNotificationProvider {
  List<CommunityNotificationItem> items = [];
  final calls = <String>[];
  String? error;
  bool deleteSucceeds = true;

  @override
  bool get isLoading => false;
  @override
  String? get errorMessage => error;
  @override
  List<CommunityNotificationItem> get notifications => items;
  @override
  int get unreadCount => items.where((item) => !item.isRead).length;
  @override
  bool get hasNotifications => items.isNotEmpty;
  bool failed = false;
  @override
  bool get loadFailed => failed;
  @override
  bool get failedOffline => false;

  @override
  Future<void> activate() async => calls.add('activate');
  @override
  Future<void> deactivate() async => calls.add('deactivate');
  @override
  Future<void> refresh() async => calls.add('refresh');

  @override
  Future<bool> markAllAsRead() async {
    calls.add('readAll');
    return true;
  }

  @override
  Future<bool> deleteAllNotifications() async {
    calls.add('deleteAll');
    if (deleteSucceeds) {
      items = [];
      notifyListeners();
    }
    return deleteSucceeds;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Notifs notifs;
  late GoRouter router;

  setUp(() => notifs = _Notifs());

  Future<void> open(WidgetTester tester) async {
    router = GoRouter(
      initialLocation: '/notifications',
      routes: [
        GoRoute(
          path: '/notifications',
          builder: (_, __) => const CommunityNotificationScreen(),
        ),
        GoRoute(
          path: AppRoutes.communityNotificationSettingsPath,
          builder: (_, __) => const Scaffold(body: Text('알림 설정 화면')),
        ),
        GoRoute(
          path: '/elsewhere',
          builder: (_, __) => const Scaffold(body: Text('다른 화면')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<CommunityNotificationProvider>.value(
        value: notifs,
        child: MaterialApp.router(
          theme: AppTheme.light,
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('open-notification-actions')));
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  // 화면을 보는 동안만 알림을 듣는다. 안 끄면 나간 뒤에도 서버를 계속 듣는다.
  testWidgets('열면 듣기 시작하고, 나가면 그만 듣는다', (tester) async {
    await open(tester);
    expect(notifs.calls, ['activate']);

    router.go('/elsewhere');
    await tester.pumpAndSettle();
    expect(notifs.calls, ['activate', 'deactivate']);
  });

  testWidgets('읽지 않은 것과 전체 개수를 적는다', (tester) async {
    notifs.items = [_item('a'), _item('b', read: true), _item('c')];
    await open(tester);
    expect(find.text('읽지 않은 알림 2개'), findsOneWidget);
    expect(find.text('전체 3개'), findsOneWidget);
  });

  testWidgets('못 불러온 까닭이 있으면 화면 위에 적는다', (tester) async {
    notifs.error = '알림을 불러오지 못했어요.';
    await open(tester);
    expect(find.text('알림을 불러오지 못했어요.'), findsOneWidget);
  });

  // 손님 눈 목록 28 '포2': 못 불러온 화면이 '읽지 않은 알림 0개 · 전체 0개'라고 했다.
  testWidgets('하나도 못 불러왔으면 0개라고 하지 않고, 까닭은 한 번만 적는다', (tester) async {
    notifs
      ..error = '알림을 불러오지 못했어요.'
      ..failed = true;
    await open(tester);
    expect(find.text('전체 0개'), findsNothing);
    expect(find.text('알림을 불러오지 못했어요.'), findsNothing);
    expect(find.text('불러오지 못했어요.'), findsOneWidget);

    await tester.tap(find.text('다시 불러오기'));
    await tester.pumpAndSettle();
    expect(notifs.calls, contains('refresh'));
  });

  testWidgets('설정 단추는 알림 설정으로 간다', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const ValueKey('open-notification-settings')));
    await tester.pumpAndSettle();
    expect(find.text('알림 설정 화면'), findsOneWidget);
  });

  group('알림 메뉴', () {
    testWidgets('모두 읽음을 누르면 한 번 읽음으로 바꾼다', (tester) async {
      notifs.items = [_item('a'), _item('b')];
      await open(tester);
      await openMenu(tester);
      await tapRow(tester, '모두 읽음');
      expect(notifs.calls.where((c) => c == 'readAll'), hasLength(1));
    });

    // 전에는 눌러도 조용히 닫히기만 했다(5차). 왜 못 누르는지 적는다.
    testWidgets('읽지 않은 알림이 없으면 까닭을 적고 눌러도 부르지 않는다', (tester) async {
      notifs.items = [_item('a', read: true)];
      await open(tester);
      await openMenu(tester);
      expect(find.text('읽지 않은 알림이 없어요.'), findsOneWidget);

      await tester.tap(find.text('모두 읽음'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(notifs.calls, isNot(contains('readAll')));
    });

    testWidgets('모두 지우기는 되돌릴 수 없다고 묻고, 취소하면 지우지 않는다', (tester) async {
      notifs.items = [_item('a'), _item('b')];
      await open(tester);
      await openMenu(tester);
      await tapRow(tester, '모두 지우기');

      expect(find.text('알림 모두 지우기'), findsOneWidget);
      expect(find.text('알림을 모두 지울까요?\n지우면 되돌릴 수 없어요.'), findsOneWidget);
      expect(notifs.calls, isNot(contains('deleteAll')), reason: '묻기만 했다');

      await tapRow(tester, '취소');
      expect(notifs.calls, isNot(contains('deleteAll')));
      expect(find.text('전체 2개'), findsOneWidget);
    });

    testWidgets('모두 지우기를 누르면 한 번 지우고 알린다', (tester) async {
      notifs.items = [_item('a'), _item('b')];
      await open(tester);
      await openMenu(tester);
      await tapRow(tester, '모두 지우기');
      await tester
          .tap(find.byKey(const ValueKey('confirm-delete-all-notifications')));
      await tester.pumpAndSettle();

      expect(notifs.calls.where((c) => c == 'deleteAll'), hasLength(1));
      expect(find.text('알림을 모두 지웠어요.'), findsOneWidget);
      // 하나도 없으면 '0개' 줄은 없고 빈 화면이 말한다(12-28).
      expect(find.text('전체 0개'), findsNothing);
      expect(find.text('읽지 않은 알림 0개'), findsNothing);
      expect(find.text('알림이 없어요.'), findsOneWidget);
    });

    // 지운 결과를 돌려받아 쓴다(5차 397). 못 지웠으면 지웠다고 하지 않는다.
    testWidgets('못 지웠으면 지웠다고 하지 않는다', (tester) async {
      notifs
        ..items = [_item('a')]
        ..deleteSucceeds = false;
      await open(tester);
      await openMenu(tester);
      await tapRow(tester, '모두 지우기');
      await tester
          .tap(find.byKey(const ValueKey('confirm-delete-all-notifications')));
      await tester.pumpAndSettle();

      expect(notifs.calls, contains('deleteAll'));
      expect(find.text('알림을 모두 지웠어요.'), findsNothing);
      expect(find.text('전체 1개'), findsOneWidget);
    });

    testWidgets('지울 알림이 없으면 까닭을 적고 눌러도 묻지 않는다', (tester) async {
      await open(tester);
      await openMenu(tester);
      expect(find.text('지울 알림이 없어요.'), findsOneWidget);

      await tester.tap(find.text('모두 지우기'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('알림 모두 지우기'), findsNothing);
      expect(notifs.calls, isNot(contains('deleteAll')));
    });

    // 알림이 없어도 연다. 못 불러왔을 때 다시 해 볼 길이다(5차).
    testWidgets('새로 고침은 알림이 없어도 누를 수 있다', (tester) async {
      await open(tester);
      await openMenu(tester);
      await tapRow(tester, '새로 고침');
      expect(notifs.calls.where((c) => c == 'refresh'), hasLength(1));
    });
  });
}
