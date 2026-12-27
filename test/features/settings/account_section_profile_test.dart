// 더보기 맨 위 계정 칸의 프로필 한 줄(정리 잡 반복 502).
//
// 인증 안내는 `account_section_email_test`가 본다. 남은 곳은 줄을 눌러 프로필
// 고치기로 가는 길, 사진이 있을 때의 그림과 이름이 없을 때 대신 적는 글이다.
// 틀리면 프로필 줄을 눌러도 아무 데도 안 가거나, 이름 없는 계정이 빈 줄로 보인다.
//
// 실행: flutter test test/features/settings/account_section_profile_test.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/settings/more/presentation/sections/account_section.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

class _User extends ChangeNotifier implements UserProvider {
  _User(this.currentUser);

  @override
  final AppUser? currentUser;

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<void> pump(WidgetTester tester, AppUser? user) async {
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Scaffold(
            body: AccountSection(
                emailVerified: () => true, socialName: () => null)),
        routes: [
          GoRoute(
            path: AppRoutes.profileEditPath,
            name: AppRoutes.profileEdit,
            builder: (_, __) => const Scaffold(body: Text('프로필 고치기 화면')),
          ),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<UserProvider>.value(
      value: _User(user),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ));
    await tester.pump();
  }

  testWidgets('줄을 누르면 프로필 고치기로 간다', (tester) async {
    await pump(tester, const AppUser(id: 'u1', displayName: '앵무'));
    await tester.tap(find.text('앵무'));
    await tester.pumpAndSettle();
    expect(find.text('프로필 고치기 화면'), findsOneWidget);
  });

  testWidgets('사진이 없으면 사람 아이콘', (tester) async {
    await pump(tester, const AppUser(id: 'u1', displayName: '앵무'));
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(Icons.person), findsOneWidget);
  });

  testWidgets('사진이 있으면 그 주소를 그리고, 받을 동안 반짝이 자리, 못 받으면 사람 아이콘', (tester) async {
    await pump(
        tester,
        const AppUser(
            id: 'u1', displayName: '앵무', photoUrl: 'https://x/p.png'));
    final image =
        tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, 'https://x/p.png');
    final ctx = tester.element(find.byType(CachedNetworkImage));
    final placeholder = image.placeholder!(ctx, image.imageUrl);
    expect(placeholder, isA<Shimmer>());
    final error = image.errorWidget!(ctx, image.imageUrl, Exception('404'));
    expect(error, isA<Icon>().having((i) => i.icon, 'icon', Icons.person));
  });

  testWidgets('이름이 없으면 이메일, 둘 다 없으면 줄표', (tester) async {
    await pump(tester, const AppUser(id: 'u1', email: 'a@b.c'));
    expect(find.text('a@b.c'), findsOneWidget);
    await pump(tester, const AppUser(id: 'u2'));
    expect(find.text('-'), findsOneWidget);
  });
}
