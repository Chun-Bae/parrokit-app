// 소셜 로그인 단추 넷의 손잡이가 같은 규칙으로 알리는지(정리 잡 반복 310).
//
// 구글·카카오·네이버·애플 손잡이가 '로그인 → 됐으면 토스트 → Firebase 오류면
// 코드에 맞는 글 → 그 밖이면 실패 글' 열다섯 줄을 이름만 바꿔 적었다. 한
// 길만 어긋나면 그 단추로 실패했을 때 영어 원문이 뜨거나 아무 말도 없다.
// 이 손잡이들은 테스트가 없었다.
//
// 실행: flutter test test/features/auth/sign_in_social_toast_test.dart
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/sso/naver_sso_service.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/sign-in/sign_in_screen.dart';
import 'package:provider/provider.dart';

class _FakeUserProvider extends ChangeNotifier implements UserProvider {
  /// 다음 로그인이 할 일. null이면 사람을 건다, 'cancel'이면 아무것도 안
  /// 한다, 그 밖의 값이면 그것을 던진다.
  Object? next;
  AppUser? _user;
  final calls = <String>[];

  @override
  bool createdAccount = false;

  @override
  bool get isLoading => false;

  @override
  AppUser? get currentUser => _user;

  Future<void> _run(String name) async {
    calls.add(name);
    final todo = next;
    if (todo == null) {
      _user = const AppUser(id: 'u1');
    } else if (todo != 'cancel') {
      throw todo;
    }
  }

  @override
  Future<void> signInWithGoogle() => _run('google');
  @override
  Future<void> signInWithKakao() => _run('kakao');
  @override
  Future<void> signInWithNaver() => _run('naver');
  @override
  Future<void> signInWithApple() => _run('apple');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeUserProvider users;

  Future<void> pump(WidgetTester tester) async {
    users = _FakeUserProvider();
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: users,
      child: MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: const SignInScreen(),
      ),
    ));
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.byTooltip(label));
    await tester.pump();
    await tester.pump();
  }

  const buttons = {
    '구글': ('구글로 로그인', 'google'),
    '카카오': ('카카오로 로그인', 'kakao'),
    '네이버': ('네이버로 로그인', 'naver'),
    '애플': ('애플로 로그인', 'apple'),
  };

  buttons.forEach((name, b) {
    final (label, call) = b;
    // 애플 단추는 아이폰에만 있다(안드로이드 점검 12-23).
    final iPhone = TargetPlatformVariant.only(TargetPlatform.iOS);
    group('$name 단추', () {
      testWidgets('되면 그 이름으로 로그인했다고', (tester) async {
        await pump(tester);
        await tap(tester, label);
        expect(users.calls, [call]);
        expect(find.text(signedInMessage(name)), findsOneWidget);
      }, variant: iPhone);

      testWidgets('계정이 새로 생겼으면 새로 가입했다고', (tester) async {
        await pump(tester);
        users.createdAccount = true;
        await tap(tester, label);
        expect(find.text('$name로 새로 가입했어요.'), findsOneWidget);
        expect(find.text(signedInMessage(name)), findsNothing);
      }, variant: iPhone);

      testWidgets('취소면 아무 말도 없다', (tester) async {
        await pump(tester);
        users.next = 'cancel';
        await tap(tester, label);
        expect(find.byType(SnackBar), findsNothing);
      }, variant: iPhone);

      testWidgets('Firebase 오류면 코드에 맞는 글', (tester) async {
        await pump(tester);
        users.next = FirebaseAuthException(code: 'user-disabled');
        await tap(tester, label);
        expect(find.text('이용이 정지된 계정이에요. 문의해 주세요.'), findsOneWidget);
      }, variant: iPhone);

      testWidgets('그 밖의 오류면 그 이름으로 못 했다고', (tester) async {
        await pump(tester);
        users.next = StateError('boom');
        await tap(tester, label);
        expect(find.text(signInFailedMessage(name)), findsOneWidget);
      }, variant: iPhone);
    });
  });

  testWidgets('네이버가 이미 쓰는 메일이라 하면 그 말을 그대로', (tester) async {
    await pump(tester);
    users.next = const NaverEmailInUseException('이미 다른 방법으로 가입한 메일이에요.');
    await tap(tester, '네이버로 로그인');
    expect(find.text('이미 다른 방법으로 가입한 메일이에요.'), findsOneWidget);
  });

  test('네 단추가 한 손잡이에 맡긴다', () {
    final code = File('lib/features/auth/sign-in/sign_in_screen.dart')
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    expect('_runSocialSignIn('.allMatches(code).length, 5,
        reason: '선언 하나와 구글·카카오·네이버·애플');
    expect('signedInMessage('.allMatches(code).length, 2,
        reason: '이메일 하나와 소셜 손잡이 하나');
  });
}
