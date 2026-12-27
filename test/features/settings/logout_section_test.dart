// 더보기의 로그아웃(정리 잡 반복 427).
//
// 계정이 바뀌는 자리인데 테스트가 닿지 않았다(30줄 중 1줄). 차례가 중요하다:
// 이 계정의 받아 둔 클립 파일은 **로그아웃 전에** 치운다(누구 것인지 알려면
// uid가 있어야 한다). 차례가 바뀌면 다음 사람이 앞 사람의 파일을 본다.
//
// 실행: flutter test test/features/settings/logout_section_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/features/community/shell/presentation/providers/community_provider.dart';
import 'package:parrokit/features/settings/more/presentation/sections/logout_section.dart';
import 'package:parrokit/features/auth/sign_in_way.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 부른 차례를 한 줄에 적는다.
final _calls = <String>[];

class _Migration extends Fake implements ClipMigrationRepository {
  @override
  Future<void> clearCachedFilesForCurrentAccount() async =>
      _calls.add('clear-cache');
}

class _Clips extends ChangeNotifier implements ClipProvider {
  final _migration = _Migration();

  @override
  ClipMigrationRepository get migrationService => _migration;

  @override
  Future<void> refreshStorageUsage() async => _calls.add('refresh-usage');

  @override
  void resetTransientUiState() => _calls.add('reset-ui');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Community extends ChangeNotifier implements CommunityProvider {
  @override
  void clear() => _calls.add('community-clear');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _User extends ChangeNotifier implements UserProvider {
  Object? failWith;

  @override
  Future<void> signOut() async {
    _calls.add('sign-out');
    if (failWith != null) throw failWith!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _User user;
  String? way;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _calls.clear();
    user = _User();
  });

  Future<void> pump(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/more',
      routes: [
        GoRoute(
          path: '/more',
          builder: (_, __) => Scaffold(
              body: Center(child: LogoutSection(socialName: () => way))),
        ),
        GoRoute(
          path: AppRoutes.signInFullPath,
          builder: (_, __) => const Scaffold(body: Text('로그인 화면')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<ClipProvider>.value(value: _Clips()),
        ChangeNotifierProvider<CommunityProvider>.value(value: _Community()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapLogout(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(TextButton, '로그아웃'));
    await tester.pumpAndSettle();
  }

  testWidgets('먼저 묻고, 취소하면 아무것도 하지 않는다', (tester) async {
    await pump(tester);
    await tapLogout(tester);

    expect(find.text('로그아웃할까요?'), findsOneWidget);
    expect(_calls, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, '취소'));
    await tester.pumpAndSettle();
    expect(_calls, isEmpty);
    expect(find.text('로그인 화면'), findsNothing);
  });

  testWidgets('확인하면 이 계정 파일을 로그아웃 전에 치우고, 다 한 뒤 로그인 화면으로', (tester) async {
    await pump(tester);
    await tapLogout(tester);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '로그아웃')));
    await tester.pumpAndSettle();

    expect(_calls, [
      'community-clear',
      'clear-cache',
      'sign-out',
      'refresh-usage',
      'reset-ui'
    ]);
    expect(find.text('로그아웃했어요.'), findsOneWidget);
    expect(find.text('로그인 화면'), findsOneWidget);
    expect(await loadLastSignInWay(), '이메일');
  });

  testWidgets('카카오로 들어온 사람이면 그 이름을 남긴다', (tester) async {
    way = '카카오';
    await pump(tester);
    await tapLogout(tester);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '로그아웃')));
    await tester.pumpAndSettle();
    expect(await loadLastSignInWay(), '카카오');
  });

  testWidgets('로그아웃이 안 되면 그 자리에 두고 다시 하라고 알린다', (tester) async {
    user.failWith = Exception('network');
    await pump(tester);
    await tapLogout(tester);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextButton, '로그아웃')));
    await tester.pumpAndSettle();

    expect(_calls, ['community-clear', 'clear-cache', 'sign-out']);
    expect(find.text('로그아웃했어요.'), findsNothing);
    expect(find.text('로그인 화면'), findsNothing);
    expect(find.textContaining('로그아웃하지 못했어요'), findsOneWidget);
  });
}
