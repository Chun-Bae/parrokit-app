// 보관함·홈의 '전체 보기'가 커뮤니티 문장 탭으로 가는지 실제로 돌린다
// (정리 잡 반복 533).
//
// `community_sentence_tab_test`는 소스 글자만 본다(문장 탭·커뮤니티 길이
// 적혀 있는지). 여기서는 불러서: 커뮤니티 화면에 문장 탭을 열어 달라고
// 하고, 커뮤니티로 **간다**(push가 아니라 go - 아래 탭 바의 다른 탭 위에
// 쌓이지 않는다).
//
// 실행: flutter test test/features/collection/open_shared_sentences_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/features/collection/shell/presentation/open_shared_sentences.dart';
import 'package:parrokit/features/community/shell/presentation/community_shell_screen.dart';

void main() {
  setUp(CommunityShellScreen.forgetChoices);
  tearDown(CommunityShellScreen.forgetChoices);

  testWidgets('문장 탭을 열어 달라고 하고 커뮤니티로 간다(쌓지 않는다)', (tester) async {
    final heard = <int?>[];
    void listener() => heard.add(CommunityShellScreen.requestedTab.value);
    CommunityShellScreen.requestedTab.addListener(listener);
    addTearDown(
        () => CommunityShellScreen.requestedTab.removeListener(listener));

    final router = GoRouter(initialLocation: '/home', routes: [
      GoRoute(
        path: '/home',
        builder: (_, __) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openSharedSentences(context),
              child: const Text('전체 보기'),
            ),
          ),
        ),
      ),
      GoRoute(
          path: AppRoutes.communityPath,
          builder: (_, __) => const Scaffold(body: Text('커뮤니티 화면'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.text('전체 보기'));
    await tester.pumpAndSettle();

    expect(heard.last, CommunityShellScreen.sentenceTab);
    expect(find.text('커뮤니티 화면'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path,
        AppRoutes.communityPath);
    expect(router.canPop(), isFalse, reason: 'go라서 뒤에 쌓인 화면이 없다');
  });
}
