// 회원가입 화면의 '가입하기'(정리 잡 반복 474).
//
// 닉네임 확인(`sign_up_nickname_test`)만 묶여 있었고 가입 단추를 누른 뒤의
// 길(`_onSubmit`)은 한 줄도 안 돌았다. 깨지면 닉네임 중복 확인 없이 가입되거나,
// 가입이 실패했는데 아무 말이 없거나, 성공했는데 화면에 남는다.
//
// 실행: flutter test test/features/auth/sign_up_submit_test.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/utils/nickname_rule.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/features/auth/sign-up/sign_up_screen.dart';

/// 가입 화면이 쓰는 것만 흉내 낸다. 가입 요청을 적는다.
class _User extends ChangeNotifier implements UserProvider {
  final signUps = <String>[];
  Object? failWith;
  bool available = true;

  @override
  bool get isLoading => false;

  /// 쓸 수 있는지 물어본 이름들.
  final asked = <String>[];

  @override
  Future<bool> isNicknameAvailable(String nickname) async {
    asked.add(nickname);
    return available;
  }

  @override
  Future<void> signUpWithEmail({
    required String email,
    required String password,
    String? nickname,
    bool sendEmailVerification = true,
  }) async {
    signUps.add('$email $password $nickname');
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
        builder: (context, _) => Scaffold(
          body: TextButton(
              onPressed: () => context.push('/sign-up'),
              child: const Text('로그인 화면')),
        ),
      ),
      GoRoute(path: '/sign-up', builder: (_, __) => const SignUpScreen()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
          routerConfig: router, scaffoldMessengerKey: scaffoldMessengerKey),
    ));
    await tester.tap(find.text('로그인 화면'));
    await tester.pumpAndSettle();
  }

  Finder fieldLabeled(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(TextFormField));

  Future<void> fill(WidgetTester tester, {bool checkNickname = true}) async {
    await tester.enterText(fieldLabeled('이메일'), '  me@x.com ');
    await tester.enterText(fieldLabeled('닉네임'), ' 앵무 ');
    await tester.enterText(fieldLabeled('비밀번호'), 'secret1');
    await tester.enterText(fieldLabeled('비밀번호 확인'), 'secret1');
    await tester.pump();
    if (checkNickname) {
      await tester.tap(find.text('중복 확인'));
      await tester.pump();
      await tester.pump();
    }
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(ElevatedButton, '회원가입'));
    await tester.pump();
    await tester.pump();
  }

  // 전에는 "'중복 확인'을 먼저 눌러 주세요."라고만 하고 멈춰, 단추 둘을 차례로
  // 눌러야 했다(군더더기 덜기, 12-28). 이제 가입 단추가 확인까지 한다.
  testWidgets('중복 확인을 안 눌렀어도 가입 단추가 확인하고 가입한다', (tester) async {
    await open(tester);
    await fill(tester, checkNickname: false);
    await submit(tester);
    await tester.pump();
    expect(user.asked, ['앵무']);
    expect(user.signUps, ['me@x.com secret1 앵무']);
    expect(find.text(nicknameCheckNeededMessage), findsNothing);
  });

  testWidgets('가입 단추가 확인해 보니 누가 쓰는 이름이면 가입하지 않고 까닭을 적는다', (tester) async {
    user.available = false;
    await open(tester);
    await fill(tester, checkNickname: false);
    await submit(tester);
    await tester.pump();
    expect(user.asked, ['앵무']);
    expect(user.signUps, isEmpty);
    // 닉네임 칸 아래와 알림, 두 곳에 적힌다.
    expect(find.text(nicknameTakenMessage), findsNWidgets(2));
  });

  // 확인은 했는데 이미 쓰는 이름이면 가입하지 않는다. `!checked || !available`의
  // `||`를 `&&`로 바꿔도 통과했다(정리 잡 반복 675) - 위 테스트는 확인을 아예
  // 안 한 때만 봤다. 그러면 남이 쓰는 닉네임으로 가입이 지나간다.
  testWidgets('확인한 닉네임을 누가 이미 쓰면 가입하지 않는다', (tester) async {
    user.available = false;
    await open(tester);
    await fill(tester);
    await submit(tester);
    await tester.pump();
    expect(user.signUps, isEmpty);
    expect(find.text(nicknameTakenMessage), findsNWidgets(2));
  });

  testWidgets('다 맞으면 앞뒤 공백을 뗀 메일·닉네임으로 가입하고 알린 뒤 닫는다', (tester) async {
    await open(tester);
    await fill(tester);
    await submit(tester);
    expect(user.signUps, ['me@x.com secret1 앵무'],
        reason: '비밀번호는 그대로(공백도 비밀번호다)');
    await tester.pumpAndSettle();
    expect(find.text('가입했어요. 보낸 인증 메일을 확인해 주세요.'), findsOneWidget);
    expect(find.byType(SignUpScreen), findsNothing, reason: '로그인 화면으로 돌아간다');
    expect(find.text('로그인 화면'), findsOneWidget);
  });

  // 빈 채로 누른 뒤 칸을 채워도 '적어 주세요'가 그대로 남아, 적었는데 안 적었다고
  // 하는 것처럼 보였다(안드로이드 점검 12-23).
  testWidgets('빈 채로 누르기 전에는 조용하고, 누른 뒤 채운 칸은 안내가 바로 사라진다', (tester) async {
    await open(tester);
    await tester.enterText(fieldLabeled('이메일'), 'm');
    await tester.pump();
    expect(find.text(emailInvalidMessage), findsNothing,
        reason: '적는 중에 나무라지 않는다');
    await tester.enterText(fieldLabeled('이메일'), '');

    await submit(tester);
    expect(find.text(emailNeededMessage), findsOneWidget);
    expect(find.text(passwordNeededMessage), findsOneWidget);

    await tester.enterText(fieldLabeled('이메일'), 'me@x.com');
    await tester.pumpAndSettle();
    expect(find.text(emailNeededMessage), findsNothing);
    expect(find.text(passwordNeededMessage), findsOneWidget,
        reason: '아직 빈 칸은 남는다');
    expect(user.signUps, isEmpty);
  });

  testWidgets('비밀번호 확인이 다르면 가입하지 않는다', (tester) async {
    await open(tester);
    await fill(tester);
    await tester.enterText(fieldLabeled('비밀번호 확인'), 'other12');
    await submit(tester);
    expect(user.signUps, isEmpty);
    expect(find.text('비밀번호가 서로 달라요.'), findsOneWidget);
  });

  for (final (code, message) in [
    ('email-already-in-use', '이미 가입한 이메일이에요. 로그인하거나 비밀번호를 재설정해 주세요.'),
    ('weak-password', passwordShortMessage),
    ('invalid-email', emailInvalidMessage),
  ]) {
    testWidgets('가입이 $code로 막히면 그 까닭을 알리고 화면에 남는다', (tester) async {
      user.failWith = FirebaseAuthException(code: code);
      await open(tester);
      await fill(tester);
      await submit(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.byType(SignUpScreen), findsOneWidget);
    });
  }

  testWidgets('인증 밖의 실패(문서 쓰기 등)도 알린다', (tester) async {
    user.failWith = StateError('firestore down');
    await open(tester);
    await fill(tester);
    await submit(tester);
    expect(find.text('가입하지 못했어요. 잠시 뒤 다시 시도해 주세요.'), findsOneWidget);
    expect(find.byType(SignUpScreen), findsOneWidget);
  });

  // 닉네임 칸이 비면 중복 확인 단추를 끈다(`checking || 빈 칸`). 그 `||`를
  // `&&`로 바꿔도 통과했다(정리 잡 반복 675).
  testWidgets('닉네임 칸이 비면 중복 확인 단추가 꺼져 있다', (tester) async {
    await open(tester);
    ElevatedButton check() => tester
        .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, '중복 확인'));
    expect(check().onPressed, isNull);
    await tester.enterText(fieldLabeled('닉네임'), '앵무');
    await tester.pump();
    expect(check().onPressed, isNotNull);
  });
}
