// 알림 설정 화면이 **잘 안 됐을 때**(정리 잡 반복 373).
//
// 켜고 끄는 길과 휴대폰 허용 안내는 묶여 있었다(`notification_settings_test`).
// 못 불러왔을 때·저장에 실패했을 때·로그인하지 않았을 때는 한 줄도 돌지
// 않았다. 틀리면
// - 저장에 실패했는데 스위치는 꺼진 채라, 꺼졌다고 믿고 알림을 계속 받는다
// - 못 불러왔는데 도는 표시만 계속 돈다
// - 로그인하지 않은 사람에게 안내만 하고 갈 길이 없다
//
// 실행: flutter test test/features/community/notification/notification_settings_failure_test.dart
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/shared/utils/login_prompt_text.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/community/notification/data/settings/notification_prefs.dart';
import 'package:parrokit/features/community/notification/presentation/notification_settings_screen.dart';

class _User extends ChangeNotifier implements UserProvider {
  AppUser? user = const AppUser(id: 'u1');

  @override
  AppUser? get currentUser => user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 읽고 쓰기를 적어 두고, 시키면 실패한다.
class _Repo extends NotificationPrefsRepository {
  _Repo() : super(firestore: FakeFirebaseFirestore());

  NotificationPrefs stored = const NotificationPrefs();
  final loads = <String>[];
  final saves = <NotificationPrefs>[];

  /// 다음 읽기가 던질 것. 한 번 던지고 비운다.
  Object? loadFailsOnce;

  /// 다음 저장이 던질 것. null이면 저장된다.
  Object? saveFailure;

  /// 채워 두면 읽기·저장이 이것이 끝날 때까지 돈다.
  Completer<void>? gate;

  @override
  Future<NotificationPrefs> load(String uid) async {
    loads.add(uid);
    await gate?.future;
    final error = loadFailsOnce;
    if (error != null) {
      loadFailsOnce = null;
      throw error;
    }
    return stored;
  }

  @override
  Future<void> save(String uid, NotificationPrefs prefs) async {
    saves.add(prefs);
    await gate?.future;
    final error = saveFailure;
    if (error != null) throw error;
    stored = prefs;
  }
}

void main() {
  late _User user;
  late _Repo repo;
  late GoRouter router;

  setUp(() {
    user = _User();
    repo = _Repo();
  });

  Future<void> open(WidgetTester tester,
      {Future<bool?> Function()? osPushAllowed}) async {
    router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => NotificationSettingsScreen(
          repository: repo,
          osPushAllowed: osPushAllowed ?? () async => true,
        ),
      ),
      GoRoute(
        path: '/sign-in-stub',
        name: AppRoutes.signIn,
        builder: (context, state) => const Scaffold(body: Text('로그인 화면')),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: user,
      child: MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  bool switchValue(WidgetTester tester, String key) => tester
      .widget<SwitchListTile>(find.descendant(
          of: find.byKey(ValueKey(key)), matching: find.byType(SwitchListTile)))
      .value;

  Future<void> toggle(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  // 끊긴 채 둘을 잇달아 누르면 앞의 실패가 뒤에 누른 것까지 되돌리고, 뒤의
  // 실패가 앞에 누른 것을 켜진 채로 남겼다(손님 눈 목록 31 '후2').
  testWidgets('잇달아 누른 둘이 다 실패하면 둘 다 저장된 값으로 돌아온다', (tester) async {
    await open(tester);
    final gate = repo.gate = Completer<void>();
    repo.saveFailure = Exception('network');
    await toggle(tester, 'pref-post-comment');
    await toggle(tester, 'pref-vote-end');
    expect(switchValue(tester, 'pref-post-comment'), isFalse);
    expect(switchValue(tester, 'pref-vote-end'), isFalse);
    gate.complete();
    await settle(tester);
    expect(switchValue(tester, 'pref-post-comment'), isTrue);
    expect(switchValue(tester, 'pref-vote-end'), isTrue);
    await tester.pump(const Duration(seconds: 5));
  });

  group('못 불러왔을 때', () {
    testWidgets('도는 표시 대신 그렇게 알리고, 다시 시도하면 설정이 나온다', (tester) async {
      repo
        ..loadFailsOnce = Exception('unavailable users/u1')
        ..stored = const NotificationPrefs(voteEnd: false);
      await open(tester);

      expect(find.text('설정을 불러오지 못했어요.'), findsOneWidget);
      expect(find.textContaining('unavailable'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, '다시 시도'));
      await settle(tester);

      expect(repo.loads, ['u1', 'u1']);
      expect(find.text('설정을 불러오지 못했어요.'), findsNothing);
      expect(switchValue(tester, 'pref-vote-end'), isFalse);
      expect(switchValue(tester, 'pref-post-comment'), isTrue);
    });

    testWidgets('읽는 동안에는 도는 표시만 있다', (tester) async {
      repo.gate = Completer<void>();
      await open(tester);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);

      repo.gate!.complete();
      await settle(tester);
      expect(find.byType(SwitchListTile), findsNWidgets(3));
    });
  });

  group('저장', () {
    testWidgets('누르면 기다리지 않고 바로 바뀌어 보인다', (tester) async {
      await open(tester);
      repo.gate = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('pref-comment-reply')));
      await tester.pump();

      expect(switchValue(tester, 'pref-comment-reply'), isFalse);
      expect(repo.saves.single, const NotificationPrefs(commentReply: false));

      repo.gate!.complete();
      await settle(tester);
      expect(repo.stored, const NotificationPrefs(commentReply: false));
      expect(find.byType(SnackBar), findsNothing);
    });

    // 꺼진 채로 두면, 꺼졌다고 믿는데 알림은 계속 온다.
    testWidgets('저장에 실패하면 스위치를 되돌리고 알린다(원문 감춤)', (tester) async {
      repo.saveFailure = Exception('permission-denied users/u1');
      await open(tester);
      await toggle(tester, 'pref-post-comment');

      expect(repo.saves, hasLength(1));
      expect(switchValue(tester, 'pref-post-comment'), isTrue);
      expect(find.text(settingsSaveFailedMessage), findsOneWidget);
      expect(find.textContaining('permission-denied'), findsNothing);
      expect(repo.stored, const NotificationPrefs());
    });

    testWidgets('실패한 뒤에 다시 누르면 다시 저장한다', (tester) async {
      repo.saveFailure = Exception('boom');
      await open(tester);
      await toggle(tester, 'pref-vote-end');
      expect(switchValue(tester, 'pref-vote-end'), isTrue);

      repo.saveFailure = null;
      await toggle(tester, 'pref-vote-end');
      expect(switchValue(tester, 'pref-vote-end'), isFalse);
      expect(repo.stored, const NotificationPrefs(voteEnd: false));
    });

    testWidgets('하나를 꺼도 다른 둘은 그대로 저장된다', (tester) async {
      repo.stored = const NotificationPrefs(postComment: false);
      await open(tester);
      await toggle(tester, 'pref-vote-end');

      expect(repo.stored,
          const NotificationPrefs(postComment: false, voteEnd: false));
    });
  });

  group('로그인하지 않았을 때', () {
    testWidgets('읽지 않고, 로그인하면 쓸 수 있다고 알리며 로그인으로 보낸다', (tester) async {
      user.user = null;
      await open(tester);

      expect(repo.loads, isEmpty);
      expect(find.text(loginToUse('알림을 설정할')), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.widgetWithText(OutlinedButton, goToSignInLabel));
      await tester.pumpAndSettle();
      expect(find.text('로그인 화면'), findsOneWidget);
    });
  });

  group('휴대폰 허용 여부', () {
    testWidgets('알아보다 터져도 안내 없이 설정은 그대로 쓸 수 있다', (tester) async {
      await open(tester, osPushAllowed: () async => throw StateError('no fcm'));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('os-push-off')), findsNothing);
      expect(find.byType(SwitchListTile), findsNWidgets(3));
    });

    // 테스트에는 설정을 열어 줄 플랫폼이 없다 - 못 여는 길이다.
    testWidgets('휴대폰 설정을 못 열면 어디서 켜는지 알린다', (tester) async {
      await open(tester, osPushAllowed: () async => false);
      await tester.tap(find.byKey(const ValueKey('open-os-settings')));
      // 플랫폼 부름은 진짜 비동기로 끝난다.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (find.byType(SnackBar).evaluate().isNotEmpty) break;
      }
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('휴대폰 설정 > 패로킷 > 알림에서 켜 주세요.'), findsOneWidget);
    });
  });

  group('끝나기 전에 화면이 사라져도 넘어지지 않는다', () {
    Future<void> vanish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      repo.gate!.complete();
      await settle(tester);
      expect(tester.takeException(), isNull);
    }

    testWidgets('읽는 중', (tester) async {
      repo.gate = Completer<void>();
      await open(tester);
      await vanish(tester);
    });

    testWidgets('읽기가 실패할 때', (tester) async {
      repo
        ..gate = Completer<void>()
        ..loadFailsOnce = Exception('boom');
      await open(tester);
      await vanish(tester);
    });

    testWidgets('저장이 실패할 때', (tester) async {
      await open(tester);
      repo
        ..gate = Completer<void>()
        ..saveFailure = Exception('boom');
      await tester.tap(find.byKey(const ValueKey('pref-post-comment')));
      await tester.pump();
      await vanish(tester);
      expect(find.text(settingsSaveFailedMessage), findsNothing);
    });
  });
}
