// 로그인 화면의 남은 갈래(정리 잡 반복 541).
//
// 이메일 로그인의 큰 길과 아는 오류 셋은 `sign_in_email_submit_test`가 본다.
// 남은 것:
// - 화면이 따로 고르지 않는 인증 오류(너무 많은 시도·정지된 계정·모르는 코드)도
//   사람 말로 알린다. 영어 원문이나 아무 말 없이 끝나지 않는다
// - '비밀번호를 잊으셨나요?'는 비밀번호 찾기로, '회원가입'은 가입 화면으로 간다
//
// 실행: flutter test test/features/auth/sign_in_links_test.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/sign-in/sign_in_screen.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  Object? failWith;

  @override
  bool get isLoading => false;

  @override
  Future<void> signInWithEmail(
      {required String email, required String password}) async {
    if (failWith != null) throw failWith!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  setUp(() => user = _User());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const SignInScreen(),
        routes: [
          GoRoute(
              path: AppRoutes.findPwPath,
              name: AppRoutes.findPw,
              builder: (context, state) => Scaffold(
                      body: Column(children: [
                    const Text('비밀번호 찾기 화면'),
                    Text('받은 이메일: ${state.extra}'),
                    TextButton(
                        onPressed: () => context.pop('fixed@x.com'),
                        child: const Text('로그인하러 가기')),
                  ]))),
          GoRoute(
              path: AppRoutes.signUpPath,
              name: AppRoutes.signUp,
              builder: (_, __) => const Scaffold(body: Text('가입 화면'))),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey, routerConfig: router),
    ));
    await tester.pump();
  }

  Finder fieldLabeled(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField));

  Future<void> submit(WidgetTester tester) async {
    await tester.enterText(fieldLabeled('이메일'), 'me@x.com');
    await tester.enterText(fieldLabeled('비밀번호'), 'secret1');
    await tester.tap(find.widgetWithText(ElevatedButton, '로그인'));
    await tester.pump();
    await tester.pump();
  }

  for (final (code, message) in [
    ('too-many-requests', '요청이 너무 많아요. 잠시 뒤 다시 시도해 주세요.'),
    ('user-disabled', '이용이 정지된 계정이에요. 문의해 주세요.'),
    ('some-new-code', signInFailedMessage()),
  ]) {
    testWidgets('화면이 따로 고르지 않는 $code도 사람 말로 알린다', (tester) async {
      user.failWith = FirebaseAuthException(code: code, message: 'English');
      await open(tester);
      await submit(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.textContaining('English'), findsNothing);
      expect(find.text(signedInMessage()), findsNothing);
    });
  }

  testWidgets('비밀번호를 잊으셨나요?는 비밀번호 찾기로 간다', (tester) async {
    await open(tester);
    await tester.tap(find.text('비밀번호를 잊으셨나요?'));
    await tester.pumpAndSettle();
    expect(find.text('비밀번호 찾기 화면'), findsOneWidget);
  });

  // 두 화면에서 같은 이메일을 다시 쳐야 했다(12-26).
  testWidgets('적던 이메일을 들고 가고, 거기서 고친 것을 들고 온다', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).first, ' me@x.com ');
    await tester.tap(find.text('비밀번호를 잊으셨나요?'));
    await tester.pumpAndSettle();
    expect(find.text('받은 이메일: me@x.com'), findsOneWidget);
    await tester.tap(find.text('로그인하러 가기'));
    await tester.pumpAndSettle();
    expect(find.text('fixed@x.com'), findsOneWidget);
  });

  testWidgets('회원가입은 가입 화면으로 간다', (tester) async {
    await open(tester);
    await tester.tap(find.text('회원가입'));
    await tester.pumpAndSettle();
    expect(find.text('가입 화면'), findsOneWidget);
  });
}
