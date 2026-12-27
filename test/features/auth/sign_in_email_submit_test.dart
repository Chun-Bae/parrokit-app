// 로그인 화면의 이메일 로그인(정리 잡 반복 480).
//
// 소셜 로그인 단추와 알림은 묶여 있었지만 '로그인' 단추의 길(`_onSubmit`)은
// 한 줄도 안 돌았다. 반복 474(회원가입)의 짝이다. 깨지면 틀린 비밀번호에
// 엉뚱한 말을 하거나, 인증 밖의 실패(문서 읽기·시간 초과)에 아무 말이 없다.
//
// 실행: flutter test test/features/auth/sign_in_email_submit_test.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/sign-in/sign_in_screen.dart';

/// 로그인 화면이 쓰는 것만 흉내 낸다. 로그인 요청을 적는다.
class _User extends ChangeNotifier implements UserProvider {
  final signIns = <String>[];
  Object? failWith;

  @override
  bool get isLoading => false;

  @override
  Future<void> signInWithEmail(
      {required String email, required String password}) async {
    signIns.add('$email $password');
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
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          home: const SignInScreen()),
    ));
    await tester.pump();
  }

  Finder fieldLabeled(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField));

  Future<void> submit(WidgetTester tester,
      {String email = ' me@x.com ', String password = 'secret1'}) async {
    await tester.enterText(fieldLabeled('이메일'), email);
    await tester.enterText(fieldLabeled('비밀번호'), password);
    await tester.tap(find.widgetWithText(ElevatedButton, '로그인'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('맞으면 앞뒤 공백을 뗀 메일로 로그인하고 알린다', (tester) async {
    await open(tester);
    await submit(tester);
    expect(user.signIns, ['me@x.com secret1'], reason: '비밀번호는 그대로');
    expect(find.text(signedInMessage()), findsOneWidget);
  });

  testWidgets('칸이 맞지 않으면 로그인하지 않는다', (tester) async {
    await open(tester);
    await submit(tester, email: 'not-an-email');
    expect(user.signIns, isEmpty);
    expect(find.text(emailInvalidMessage), findsOneWidget);
  });

  for (final (code, message) in [
    ('invalid-credential', '이메일 또는 비밀번호가 올바르지 않아요.'),
    ('wrong-password', '이메일 또는 비밀번호가 올바르지 않아요.'),
    ('user-not-found', emailNotFoundMessage),
  ]) {
    testWidgets('$code면 그 까닭을 알린다', (tester) async {
      user.failWith = FirebaseAuthException(code: code);
      await open(tester);
      await submit(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.text(signedInMessage()), findsNothing);
    });
  }

  // 구글로 가입한 사람이 비밀번호를 거듭 치다 막혔다. 잠깐 뜨는 알림 대신 칸
  // 아래에 남기고, 다른 길로 가입했을 수 있다고 적는다(12-26).
  testWidgets('틀렸다는 말은 고쳐 칠 때까지 남고 다른 길을 알려 준다', (tester) async {
    user.failWith = FirebaseAuthException(code: 'invalid-credential');
    await open(tester);
    await submit(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(wrongAccountMessage), findsOneWidget);
    expect(find.text(otherWayHint), findsOneWidget);

    await tester.enterText(fieldLabeled('비밀번호'), 'secret2');
    await tester.pump();
    expect(find.text(wrongAccountMessage), findsNothing);
    expect(find.text(otherWayHint), findsNothing);
  });

  testWidgets("키보드의 '완료'로도 로그인한다", (tester) async {
    await open(tester);
    await tester.enterText(fieldLabeled('이메일'), 'me@x.com');
    await tester.enterText(fieldLabeled('비밀번호'), 'secret1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(user.signIns, ['me@x.com secret1']);
  });

  testWidgets('인증 밖의 실패(시간 초과 등)도 로그인하지 못했다고 알린다', (tester) async {
    user.failWith = StateError('timeout');
    await open(tester);
    await submit(tester);
    expect(find.text(signInFailedMessage()), findsOneWidget);
  });
}
