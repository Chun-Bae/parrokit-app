// 더보기 맨 위 계정 칸의 이메일 인증 안내(정리 잡 반복 414).
//
// 전에는 build가 `FirebaseAuth.instance`를 바로 읽어 이 칸을 테스트로 띄울
// 수 없었다. 인증을 읽는 길만 바꿔 끼울 수 있게 했다(`emailVerified`, 비우면
// 그대로 Firebase에서 읽는다).
//
// 이 칸이 깨지면 조용하다: 인증한 사람에게 '미인증'이 남거나, 미인증인데
// 다시 보내기 단추가 안 보여 막힌다.
//
// 실행: flutter test test/features/settings/account_section_email_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:parrokit/features/settings/more/presentation/sections/account_section.dart';
import 'package:parrokit/features/settings/more/presentation/sections/email_verification_section.dart';
import 'package:provider/provider.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.currentUser);

  @override
  final AppUser? currentUser;

  @override
  bool isLoading = false;

  /// 서버에서 다시 읽었을 때의 인증 여부.
  bool verifiedOnServer = false;
  Object? failWith;
  final calls = <String>[];

  /// 화면이 스스로 살핀 횟수. 단추로 부른 것과 섞이지 않게 따로 센다.
  int looks = 0;

  /// 이 폰이 알고 있는 인증 여부. 새로 읽어야 서버를 따라간다.
  bool verifiedHere = false;

  @override
  Future<void> refreshEmailVerified() async {
    looks++;
    if (!verifiedOnServer) return;
    verifiedHere = true;
    notifyListeners();
  }

  @override
  Future<void> sendEmailVerification() async {
    calls.add('send');
    if (failWith != null) throw failWith!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _emailUser = AppUser(id: 'u1', displayName: '앵무', email: 'a@b.c');

void main() {
  Future<_User> pump(WidgetTester tester,
      {AppUser? user = _emailUser,
      required bool verified,
      String? social}) async {
    final provider = _User(user);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        home: Scaffold(
            body: AccountSection(
                emailVerified: () => verified || provider.verifiedHere,
                socialName: () => social)),
      ),
    ));
    return provider;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('인증 전이면 미인증 표시와 다시 보내기 단추를 보인다', (tester) async {
    await pump(tester, verified: false);
    expect(find.text('앵무'), findsOneWidget);
    expect(find.text('이메일 미인증'), findsOneWidget);
    expect(find.byType(EmailVerificationSection), findsOneWidget);
    // 인증했는지는 저절로 살핀다. 따로 누를 단추가 없다(12-29).
    expect(find.text('인증 여부 확인'), findsNothing);
    expect(find.text('인증 메일 재전송'), findsOneWidget);
  });

  testWidgets('인증했으면 인증됨만 보이고 단추는 없다', (tester) async {
    await pump(tester, verified: true);
    expect(find.text('이메일 인증됨'), findsOneWidget);
    expect(find.text('이메일 미인증'), findsNothing);
    expect(find.byType(EmailVerificationSection), findsNothing);
  });

  testWidgets('이메일이 없는 계정(소셜 로그인)은 인증 얘기를 안 한다', (tester) async {
    await pump(tester,
        user: const AppUser(id: 'u2', displayName: '카카오'), verified: false);
    expect(find.text('이메일 미인증'), findsNothing);
    expect(find.text('이메일 인증됨'), findsNothing);
    expect(find.byType(EmailVerificationSection), findsNothing);
  });

  // 잘못 적고 가입한 사람은 메일이 왜 안 오는지 알 길이 없었다(12-26).
  testWidgets('어느 이메일로 보냈는지 적는다', (tester) async {
    await pump(tester, verified: false);
    expect(find.text('a@b.c'), findsOneWidget);
  });

  group('메일에서 인증하고 돌아오면', () {
    testWidgets('단추를 누르지 않아도 바뀐다', (tester) async {
      final user = await pump(tester, verified: false);
      await tester.pump();
      expect(user.looks, 1, reason: '들어왔을 때 한 번');
      expect(find.text('이메일 미인증'), findsOneWidget);

      user.verifiedOnServer = true;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(user.looks, 2);
      expect(find.text('이메일 인증됨'), findsOneWidget);
      expect(find.byType(EmailVerificationSection), findsNothing);
      expect(user.calls, isEmpty);
    });

    // 탭 화면은 떠나도 살아 있다. 컴퓨터에서 인증한 사람은 앱을 떠난 적이 없다.
    testWidgets('다른 탭에 갔다 오기만 해도 바뀐다', (tester) async {
      final user = _User(_emailUser);
      Future<void> show(bool visible) async {
        await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
          value: user,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
                body: TickerMode(
              enabled: visible,
              child: AccountSection(
                  emailVerified: () => user.verifiedHere,
                  socialName: () => null),
            )),
          ),
        ));
        await tester.pump();
      }

      await show(true);
      expect(user.looks, 1);
      await show(false);
      user.verifiedOnServer = true;
      expect(user.looks, 1);
      await show(true);
      expect(user.looks, 2);
      expect(find.text('이메일 인증됨'), findsOneWidget);
    });

    testWidgets('인증한 사람과 소셜로 가입한 사람은 살피지 않는다', (tester) async {
      expect((await pump(tester, verified: true)).looks, 0);
      await tester.pumpWidget(const SizedBox());
      expect((await pump(tester, verified: false, social: '카카오')).looks, 0);
    });
  });

  // 카카오·네이버는 이메일을 인증했다고 알려 주지 않아, 그 길로 가입한 사람에게
  // 인증하라는 빨간 표시가 떴다(12-26).
  group('소셜로 가입한 사람', () {
    testWidgets('인증 대신 어느 계정인지 보인다', (tester) async {
      await pump(tester, verified: false, social: '카카오');
      expect(find.text('카카오 계정'), findsOneWidget);
      expect(find.text('이메일 미인증'), findsNothing);
      expect(find.byType(EmailVerificationSection), findsNothing);
    });

    test('가입한 길을 uid와 Firebase 길 이름에서 안다', () {
      expect(socialAccountName('naver:12', const []), '네이버');
      expect(socialAccountName('naver:12', const ['password']), '네이버');
      expect(socialAccountName('u', const ['oidc.kakao']), '카카오');
      expect(socialAccountName('u', const ['password', 'google.com']), '구글');
      expect(socialAccountName('u', const ['apple.com']), '애플');
      expect(socialAccountName('u', const ['password']), isNull);
      expect(socialAccountName('u', const []), isNull);
    });
  });

  group('인증 메일 재전송', () {
    testWidgets('보내면 스팸함도 보라고', (tester) async {
      final user = await pump(tester, verified: false);
      await tapText(tester, '인증 메일 재전송');
      expect(user.calls, ['send']);
      expect(find.text('인증 메일을 보냈어요. 안 보이면 스팸함도 봐 주세요.'), findsOneWidget);
    });

    testWidgets('그 사이 인증했으면 보내지 않고 마쳤다고 한다', (tester) async {
      final user = await pump(tester, verified: false);
      user.verifiedOnServer = true;
      await tapText(tester, '인증 메일 재전송');
      expect(user.calls, isEmpty);
      expect(find.text('이메일 인증을 마쳤어요.'), findsOneWidget);
      expect(find.text('이메일 인증됨'), findsOneWidget);
    });

    testWidgets('못 보내면 다시 하라고', (tester) async {
      final user = await pump(tester, verified: false);
      user.failWith = Exception('network');
      await tapText(tester, '인증 메일 재전송');
      expect(find.text('인증 메일을 보내지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    });
  });

  testWidgets('처리 중이면 단추를 막는다', (tester) async {
    final provider = _User(_emailUser)..isLoading = true;
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
            body: AccountSection(
                emailVerified: () => false, socialName: () => null)),
      ),
    ));
    final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, '인증 메일 재전송'));
    expect(button.onPressed, isNull);
  });
}
