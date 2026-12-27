// 창 위에 창을 하나 더 띄워도 앱이 멈추지 않는다(12-26 에뮬레이터).
//
// 탭 바가 없는 화면(클립 보기·만들기, 콘텐츠 제작)의 창은 셸 안쪽 내비게이터에
// 뜬다. 그 창에서 또 창을 띄우면 '탭 바가 있나'를 묻던 `GoRouterState.of`가
// go_router 16.3에서 끝없이 돌아, 화면이 굳고 앱을 끄는 수밖에 없었다. 만들기
// 도우미가 대본을 추천할 때도 이 길이었다.
//
// 고치기 전 코드로 돌리면 실패하는 게 아니라 **끝나지 않는다**.
//
// 실행: flutter test test/core/shared/widgets/app_sheet_over_sheet_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';

Widget _opener(String label, Widget next) => Builder(
      builder: (context) => TextButton(
        onPressed: () => showAppSheet<void>(
          context: context,
          builder: (_) => next,
        ),
        child: Text(label),
      ),
    );

void main() {
  for (final (name, path, size) in [
    ('탭 바가 있는 화면', AppRoutes.collectionPath, const Size(400, 800)),
    (
      '클립 보기',
      '${AppRoutes.clipsPath}/${AppRoutes.clipsPlayPath}',
      const Size(400, 800)
    ),
    ('콘텐츠 제작', AppRoutes.contentStudioHubPath, const Size(400, 800)),
    ('아이패드의 콘텐츠 제작', AppRoutes.contentStudioHubPath, const Size(820, 1180)),
  ]) {
    testWidgets('$name: 창에서 창을 띄우고 차례로 닫는다', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: path,
        routes: [
          ShellRoute(
            builder: (_, __, child) => Scaffold(body: child),
            routes: [
              GoRoute(
                path: path,
                builder: (_, __) => _opener(
                  '첫 창 열기',
                  _opener('둘째 창 열기', _opener('셋째 창 열기', const Text('끝'))),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('첫 창 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('둘째 창 열기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('셋째 창 열기'));
      await tester.pumpAndSettle();
      expect(find.text('끝'), findsOneWidget);
      expect(openAppSheetCount.value, 3);

      for (final left in ['셋째 창 열기', '둘째 창 열기', '첫 창 열기']) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(left).hitTestable(), findsOneWidget);
      }
      expect(openAppSheetCount.value, 0);
    });
  }
}
