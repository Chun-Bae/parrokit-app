// 비밀번호 재설정 화면에서 '메일 전송'을 누르면(정리 잡 반복 354).
//
// 글귀만 다른 테스트에 묶여 있었고 이 화면은 한 번도 그려지지 않았다(84줄 중 1줄).
// 비밀번호를 잊은 사람이 마지막으로 기대는 자리라, 틀리면 계정에 못 들어온다:
// - 못 보냈는데 '보냈어요'라 하고 로그인 화면으로 돌려보낸다
// - 없는 이메일인데 아무 말이 없다(먹통으로 보인다)
// - 앞뒤 빈칸이 붙은 채 보내 '형식이 올바르지 않다'고만 한다
//
// 실행: flutter test test/features/auth/find_pw_screen_test.dart
import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/auth/auth_input_text.dart';
import 'package:parrokit/features/auth/auth_result_text.dart';
import 'package:parrokit/features/auth/find-pw/find_pw_screen.dart';

/// 메일을 보내 달라는 부탁을 적어만 두는 가짜.
class _User extends ChangeNotifier implements UserProvider {
  final sent = <String>[];

  /// 다음 부탁이 던질 것. null이면 보낸다.
  Object? failure;

  /// 채워 두면 이것이 끝날 때까지 보내는 중이다.
  Completer<void>? gate;

  bool _loading = false;

  @override
  bool get isLoading => _loading;

  set loading(bool value) {
    _loading = value;
    notifyListeners();
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    sent.add(email);
    await gate?.future;
    final error = failure;
    if (error != null) throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  late GoRouter router;
  String? cameBackWith;

  setUp(() => user = _User());

  /// 로그인 화면에서 '비밀번호 찾기'로 들어온 꼴. 닫히면 로그인 화면이 보인다.
  Future<void> open(WidgetTester tester) async {
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async =>
                  cameBackWith = await context.push<String>('/find-pw'),
              child: const Text('로그인 화면'),
            ),
          ),
        ),
      ),
      GoRoute(
          path: '/find-pw', builder: (context, state) => const FindPwScreen()),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.tap(find.text('로그인 화면'));
    await tester.pumpAndSettle();
    expect(find.byType(FindPwScreen), findsOneWidget);
  }

  Future<void> submit(WidgetTester tester, String email) async {
    await tester.enterText(find.byType(TextFormField), email);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  bool enabled(WidgetTester tester) =>
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed !=
      null;

  testWidgets('무엇을 하는 화면인지 적혀 있다', (tester) async {
    await open(tester);
    // 제목에 한 번만 있다. 전에는 바로 아래에 같은 말이 또 있었다(군더더기
    // 덜기, 12-28).
    expect(find.text('비밀번호 재설정'), findsOneWidget);
    expect(find.text(findPasswordGuide), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, '메일 전송'), findsOneWidget);
  });

  group('보내기 전에 거른다', () {
    testWidgets('비워 두고 누르면 보내지 않고 칸 아래에 알린다', (tester) async {
      await open(tester);
      await submit(tester, '   ');

      expect(user.sent, isEmpty);
      expect(find.text(emailNeededMessage), findsOneWidget);
      expect(find.byType(FindPwScreen), findsOneWidget);
    });

    testWidgets('이메일 꼴이 아니면 보내지 않는다', (tester) async {
      await open(tester);
      await submit(tester, 'parrot');

      expect(user.sent, isEmpty);
      expect(find.text(emailInvalidMessage), findsOneWidget);
    });
  });

  group('보냈을 때', () {
    testWidgets('앞뒤 빈칸을 걷어 내고 한 번 보낸다', (tester) async {
      await open(tester);
      await submit(tester, '  parrot@example.com ');

      expect(user.sent, ['parrot@example.com']);
    });

    // 전에는 잠깐 뜨는 알림만 남기고 로그인 화면으로 돌아갔다. 서버는 가입하지
    // 않은 이메일에도 '보냈다'고 답해서, 오지 않는 메일을 기다렸다(12-26).
    testWidgets('화면에 남아 안 올 수 있는 까닭을 적고, 로그인하러 갈 수 있다', (tester) async {
      await open(tester);
      await submit(tester, 'parrot@example.com');
      await tester.pumpAndSettle();

      expect(find.text(resetMailSentMessage), findsOneWidget);
      expect(find.text(resetMailMissingHint), findsOneWidget);
      expect(find.text('메일 전송'), findsNothing);

      await tester.tap(find.text('로그인하러 가기'));
      await tester.pumpAndSettle();
      expect(find.byType(FindPwScreen), findsNothing);
      expect(cameBackWith, 'parrot@example.com');
    });

    testWidgets('다시 보낼 수 있고, 이메일을 고치면 새로 보내는 화면이 된다', (tester) async {
      await open(tester);
      await submit(tester, 'parrot@example.com');
      await tester.pumpAndSettle();

      await tester.tap(find.text('메일 다시 보내기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(user.sent, ['parrot@example.com', 'parrot@example.com']);
      expect(find.text(resetMailSentAgainMessage), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'other@example.com');
      await tester.pump();
      expect(find.text(resetMailMissingHint), findsNothing);
      expect(find.widgetWithText(ElevatedButton, '메일 전송'), findsOneWidget);
    });

    testWidgets('로그인 화면에서 적던 이메일이 들어 있다', (tester) async {
      await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
        value: user,
        child: MaterialApp(
            theme: AppTheme.light,
            home: const FindPwScreen(initialEmail: 'me@x.com')),
      ));
      expect(find.text('me@x.com'), findsOneWidget);
    });
  });

  group('못 보냈을 때', () {
    /// 어느 실패든 보냈다고 하지 않고, 이 화면에 남아 다시 할 수 있다.
    Future<void> failWith(WidgetTester tester, Object error) async {
      user.failure = error;
      await open(tester);
      await submit(tester, 'parrot@example.com');

      expect(user.sent, hasLength(1));
      expect(find.text(resetMailSentMessage), findsNothing);
      expect(find.byType(FindPwScreen), findsOneWidget);
      expect(enabled(tester), isTrue);
    }

    testWidgets('가입한 적 없는 이메일이면 그렇게 알린다', (tester) async {
      await failWith(
          tester,
          FirebaseAuthException(
              code: 'user-not-found', message: 'There is no user record.'));
      expect(find.text(emailNotFoundMessage), findsOneWidget);
      expect(find.textContaining('no user record'), findsNothing);
    });

    testWidgets('서버가 이메일 꼴이 아니라고 하면 그렇게 알린다', (tester) async {
      await failWith(
          tester,
          FirebaseAuthException(
              code: 'invalid-email', message: 'The email is badly formatted.'));
      // 칸 아래 글(검사)이 아니라 알림으로 뜬다 - 칸 검사는 통과한 글이다.
      expect(find.text(emailInvalidMessage), findsOneWidget);
      expect(find.textContaining('badly formatted'), findsNothing);
    });

    testWidgets('너무 자주 눌렀으면 잠시 뒤에 하라고 한다', (tester) async {
      await failWith(
          tester,
          FirebaseAuthException(
              code: 'too-many-requests', message: 'Blocked all requests.'));
      expect(find.text('요청이 너무 많아요. 잠시 뒤 다시 시도해 주세요.'), findsOneWidget);
      expect(find.text(resetMailFailedMessage), findsNothing);
    });

    testWidgets('모르는 서버 오류는 원문 없이 못 보냈다고 한다', (tester) async {
      await failWith(
          tester,
          FirebaseAuthException(
              code: 'internal-error', message: 'An internal error occurred.'));
      expect(find.text(resetMailFailedMessage), findsOneWidget);
      expect(find.textContaining('internal error'), findsNothing);
    });

    // 전에는 FirebaseAuthException만 잡아, 그 밖의 예외는 알림조차 없었다.
    testWidgets('서버 오류가 아닌 예외도 먹통이 아니라 못 보냈다고 한다', (tester) async {
      await failWith(tester, const SocketException('Failed host lookup'));
      expect(find.text(resetMailFailedMessage), findsOneWidget);
      expect(find.textContaining('host lookup'), findsNothing);
    });
  });

  group('보내는 중', () {
    testWidgets('단추가 꺼지고 도는 표시가 뜬다', (tester) async {
      await open(tester);
      expect(enabled(tester), isTrue);

      user.loading = true;
      await tester.pump();

      expect(enabled(tester), isFalse);
      expect(find.widgetWithText(ElevatedButton, '메일 전송'), findsNothing);
      expect(
          find.descendant(
              of: find.byType(ElevatedButton),
              matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'parrot@example.com');
      await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
      await tester.pump();
      expect(user.sent, isEmpty);

      user.loading = false;
      await tester.pump();
      expect(enabled(tester), isTrue);
      expect(find.widgetWithText(ElevatedButton, '메일 전송'), findsOneWidget);
    });
  });

  testWidgets('뒤로를 누르면 보내지 않고 로그인 화면으로 돌아간다', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField), 'parrot@example.com');
    await tester.tap(find.byTooltip('뒤로'));
    await tester.pumpAndSettle();

    expect(find.byType(FindPwScreen), findsNothing);
    expect(find.text('로그인 화면'), findsOneWidget);
    expect(user.sent, isEmpty);
  });

  // 보내는 사이에 뒤로 나간 사람에게 뒤늦게 알림을 띄우거나, 닫힌 화면에서
  // 한 번 더 뒤로 가(로그인 화면까지 닫아) 버리면 안 된다.
  group('보내는 사이에 화면을 나가면 조용하다(지금 동작)', () {
    Future<void> leaveWhileSending(WidgetTester tester) async {
      user.gate = Completer<void>();
      await open(tester);
      await tester.enterText(find.byType(TextFormField), 'parrot@example.com');
      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      expect(user.sent, hasLength(1));

      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(FindPwScreen), findsNothing);
    }

    Future<void> settle(WidgetTester tester) async {
      user.gate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.text('로그인 화면'), findsOneWidget);
    }

    testWidgets('보냈을 때', (tester) async {
      await leaveWhileSending(tester);
      await settle(tester);
      expect(find.text(resetMailSentMessage), findsNothing);
    });

    testWidgets('없는 이메일일 때', (tester) async {
      user.failure = FirebaseAuthException(code: 'user-not-found');
      await leaveWhileSending(tester);
      await settle(tester);
      expect(find.text(emailNotFoundMessage), findsNothing);
    });

    testWidgets('그 밖의 실패일 때', (tester) async {
      user.failure = Exception('boom');
      await leaveWhileSending(tester);
      await settle(tester);
      expect(find.text(resetMailFailedMessage), findsNothing);
    });
  });
}
