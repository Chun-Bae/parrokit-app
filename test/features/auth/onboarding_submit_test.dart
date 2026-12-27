// 온보딩 '시작하기'(정리 잡 반복 507).
//
// 중복 확인은 `onboarding_nickname_test`가 본다. 남은 것은 시작하기(60–81줄이
// 통째로 안 돎): 비었으면·확인 안 했으면·이미 쓰는 이름이면 막고 까닭을
// 말한다. 확인한 뒤 글을 고치면 다시 확인해야 한다. 되면 앞뒤 빈칸을 뗀
// 이름을 저장하고 메인('/')으로 간다. 저장이 안 되면 머문다. 처리 중이면
// 단추를 막는다.
//
// 실행: flutter test test/features/auth/onboarding_submit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/onboarding/onboarding_screen.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  bool available = true;
  bool saveFails = false;
  Object saveError = Exception('network');
  bool loading = false;
  final saved = <String>[];
  int signOuts = 0;

  @override
  Future<void> signOut() async => signOuts++;

  @override
  bool get isLoading => loading;

  /// 쓸 수 있는지 물어본 이름들.
  final asked = <String>[];

  @override
  Future<bool> isNicknameAvailable(String nickname) async {
    asked.add(nickname);
    return available;
  }

  @override
  Future<void> updateDisplayName(String? name) async {
    if (saveFails) throw saveError;
    saved.add(name!);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  setUp(() => user = _User());

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: '/onboarding', routes: [
      GoRoute(
          path: '/', builder: (_, __) => const Scaffold(body: Text('메인 화면'))),
      GoRoute(
          path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(
          path: AppRoutes.signInFullPath,
          builder: (_, __) => const Scaffold(body: Text('로그인 화면'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey, routerConfig: router),
    ));
    await tester.pump();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextFormField), text);
    await tester.pump();
  }

  Future<void> check(WidgetTester tester) async {
    await tester.tap(find.text('중복 확인'));
    await tester.pump();
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.text('시작하기'));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('다른 단추를 잘못 누른 사람은 로그인 화면으로 돌아간다', (tester) async {
    await pump(tester);
    await tester.tap(find.text('다른 계정으로 로그인'));
    await tester.pumpAndSettle();
    expect(user.signOuts, 1);
    expect(user.saved, isEmpty);
    expect(find.text('로그인 화면'), findsOneWidget);
  });

  testWidgets('비었으면 닉네임을 적으라고 하고 저장하지 않는다', (tester) async {
    await pump(tester);
    await type(tester, '   ');
    await submit(tester);
    expect(find.text(nicknameNeededMessage), findsOneWidget);
    expect(user.saved, isEmpty);
  });

  // 전에는 "'중복 확인'을 먼저 눌러 주세요."라고만 하고 멈췄다(군더더기 덜기,
  // 12-28). 이제 '시작하기'가 확인까지 한다.
  testWidgets('중복 확인을 안 눌렀어도 시작하기가 확인하고 저장한다', (tester) async {
    await pump(tester);
    await type(tester, '춘배');
    await submit(tester);
    expect(user.asked, ['춘배']);
    expect(user.saved, ['춘배']);
    expect(find.text(nicknameCheckNeededMessage), findsNothing);
  });

  testWidgets('시작하기가 확인해 보니 누가 쓰는 이름이면 저장하지 않고 까닭을 적는다', (tester) async {
    user.available = false;
    await pump(tester);
    await type(tester, '춘배');
    await tester.tap(find.text('시작하기'));
    await tester.pump();
    await tester.pump();
    expect(user.asked, ['춘배']);
    expect(user.saved, isEmpty);
    // 닉네임 칸 아래와 알림, 두 곳에 적힌다.
    expect(find.text(nicknameTakenMessage), findsNWidgets(2));
  });

  testWidgets('이미 쓰는 이름이면 막는다', (tester) async {
    user.available = false;
    await pump(tester);
    await type(tester, '춘배');
    await check(tester);
    await tester.tap(find.text('시작하기'));
    await tester.pump();
    await tester.pump();
    expect(find.text(nicknameTakenMessage), findsNWidgets(2));
    expect(user.saved, isEmpty);
  });

  // 고친 이름은 확인한 적이 없다. 먼저 확인한 이름의 결과로 넘어가면 안 된다.
  testWidgets('확인한 뒤 글을 고치면 고친 이름을 다시 확인하고 저장한다', (tester) async {
    await pump(tester);
    await type(tester, '춘배');
    await check(tester);
    await type(tester, '춘배2');
    await submit(tester);
    expect(user.asked, ['춘배', '춘배2']);
    expect(user.saved, ['춘배2']);
  });

  testWidgets('고친 이름을 누가 쓰면 저장하지 않는다', (tester) async {
    await pump(tester);
    await type(tester, '춘배');
    await check(tester);
    user.available = false;
    await type(tester, '춘배2');
    await tester.tap(find.text('시작하기'));
    await tester.pump();
    await tester.pump();
    expect(user.asked, ['춘배', '춘배2']);
    expect(user.saved, isEmpty);
  });

  testWidgets('되면 빈칸을 뗀 이름을 저장하고 메인으로 간다', (tester) async {
    await pump(tester);
    await type(tester, '  춘배 ');
    await check(tester);
    await submit(tester);
    expect(user.saved, ['춘배']);
    expect(find.text('이름을 정했어요!'), findsOneWidget);
    expect(find.text('메인 화면'), findsOneWidget);
  });

  testWidgets('저장이 안 되면 까닭을 말하고 머문다', (tester) async {
    user.saveFails = true;
    await pump(tester);
    await type(tester, '춘배');
    await check(tester);
    await submit(tester);
    expect(find.text(nicknameSaveFailedMessage), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('메인 화면'), findsNothing);
  });

  testWidgets('그 사이 남이 가져간 이름이면 그렇게 말한다', (tester) async {
    user.saveFails = true;
    user.saveError = Exception('이미 사용 중인 닉네임이에요.');
    await pump(tester);
    await type(tester, '춘배');
    await check(tester);
    await submit(tester);
    expect(find.text('이미 사용 중인 닉네임이에요.'), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets('처리 중이면 시작하기를 막고 도는 표시를 보인다', (tester) async {
    user.loading = true;
    await pump(tester);
    final button = tester.widget<ElevatedButton>(find.ancestor(
        of: find.byType(CircularProgressIndicator),
        matching: find.byType(ElevatedButton)));
    expect(button.onPressed, isNull);
    expect(find.text('시작하기'), findsNothing);
  });
}
