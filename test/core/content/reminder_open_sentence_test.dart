// 연습 알림을 눌렀을 때 **진짜로** 그 문장 시트를 여는 길(정리 잡 반복 410).
//
// `reminder_tap_test`는 여는 길(`openSentence`)을 가짜로 바꿔 끼워 '불렀다'만
// 본다. 기본 길(`_openSentenceSheet`)은 테스트에서 한 번도 안 돌았다. 이 길은
// 누가 보고 있는지(로그인했으면 그 계정, 아니면 손님 `guest`)로 문장을 찾는다.
// 계정을 잘못 고르면 시트가 **말없이 안 뜬다** - 못 찾으면 아무것도 안 한다.
//
// 실행: flutter test test/core/content/reminder_open_sentence_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/infrastructure/services/local_notification_service.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter_tts'), (_) async => 1);
  });

  Future<String> seed(String accountId, String text) async {
    await MySentenceStore.add(accountId, language: '영어', text: text);
    return (await MySentenceStore.load(accountId))
        .firstWhere((s) => s.text == text)
        .id;
  }

  Future<void> pumpApp(WidgetTester tester, {bool signedIn = false}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      navigatorKey: rootNavigatorKey,
      home: const Scaffold(body: Text('홈')),
    );
    await tester.pumpWidget(signedIn
        ? ChangeNotifierProvider<UserProvider>.value(value: _User(), child: app)
        : app);
  }

  Future<void> tapOpen(WidgetTester tester, String id) async {
    await tester.runAsync(() => LocalNotificationService.openSentence(id));
    await tester.pumpAndSettle();
  }

  testWidgets('로그인 안 했으면 손님 문장에서 찾아 시트를 연다', (tester) async {
    final id = await tester.runAsync(() => seed('guest', 'Guest hello'));
    await pumpApp(tester);

    await tapOpen(tester, id!);

    expect(find.text('Guest hello'), findsWidgets);
  });

  testWidgets('로그인했으면 그 계정 문장에서 찾는다', (tester) async {
    final mine = await tester.runAsync(() => seed('me', 'My hello'));
    final guests = await tester.runAsync(() => seed('guest', 'Guest only'));
    await pumpApp(tester, signedIn: true);

    await tapOpen(tester, mine!);
    expect(find.text('My hello'), findsWidgets);
    Navigator.of(tester.element(find.text('My hello').first)).pop();
    await tester.pumpAndSettle();

    // 손님 몫은 이 계정의 것이 아니다.
    await tapOpen(tester, guests!);
    expect(find.text('Guest only'), findsNothing);
  });

  // 멈춘 화면에서는 다음 프레임이 저절로 오지 않는다. 문장 시트가 열린 채 다른
  // 알림을 누르면 화면을 건드릴 때까지 새 문장이 안 떴다(12-24 에뮬레이터).
  testWidgets('화면이 멈춰 있어도 바로 열리게 다음 프레임을 부른다', (tester) async {
    final id = await tester.runAsync(() => seed('guest', 'Still hello'));
    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.runAsync(() => LocalNotificationService.openSentence(id!));

    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Still hello'), findsWidgets);
  });

  testWidgets('못 찾으면(지운 문장) 아무것도 안 연다', (tester) async {
    // 다른 문장은 있다. 엉뚱한 것을 열면 안 된다.
    await tester.runAsync(() => seed('guest', 'Another one'));
    await pumpApp(tester);
    await tapOpen(tester, 'no-such-sentence');
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Another one'), findsNothing);
    expect(find.text('홈'), findsOneWidget);
  });

  // 클립을 고치다 알림을 누르면 편집 화면이 묻지도 않고 닫히고 홈이 나왔다
  // (손님 눈 목록 3 '너', 12-24 에뮬레이터).
  group('누를 때 보던 화면', () {
    late GoRouter router;

    Future<void> pumpRouter(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      router = GoRouter(
        navigatorKey: rootNavigatorKey,
        initialLocation: '/library',
        routes: [
          ShellRoute(
            builder: (_, __, child) => child,
            routes: [
              GoRoute(
                path: AppRoutes.dashboardPath,
                builder: (_, __) => const Scaffold(body: Text('홈')),
              ),
              GoRoute(
                path: '/library',
                builder: (_, __) => const Scaffold(body: Text('보관함')),
              ),
              GoRoute(
                path: '/edit',
                builder: (_, __) => const Scaffold(body: TextField()),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
    }

    Future<void> tapReminder(WidgetTester tester, String payload) async {
      await tester.runAsync(() async {
        LocalNotificationService.handleTap(payload);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
    }

    testWidgets('탭을 보고 있었으면 홈으로 옮기고 문장을 연다', (tester) async {
      final id = await tester.runAsync(() => seed('guest', 'Tab hello'));
      await pumpRouter(tester);

      await tapReminder(tester, practiceReminderPayloadFor(id!));

      expect(find.text('Tab hello'), findsWidgets);
      Navigator.of(tester.element(find.text('Tab hello').first)).pop();
      await tester.pumpAndSettle();
      expect(find.text('홈'), findsOneWidget);
    });

    testWidgets('적던 화면은 닫지 않고 그 위에 문장을 연다', (tester) async {
      final id = await tester.runAsync(() => seed('guest', 'Over hello'));
      await pumpRouter(tester);
      router.push('/edit');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '적던 자막');

      await tapReminder(tester, practiceReminderPayloadFor(id!));

      expect(find.text('Over hello'), findsWidgets);
      Navigator.of(tester.element(find.text('Over hello').first)).pop();
      await tester.pumpAndSettle();
      expect(find.text('적던 자막'), findsOneWidget);
    });
  });
}
