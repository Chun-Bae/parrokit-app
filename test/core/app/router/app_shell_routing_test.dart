import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/app/router/app_shell.dart';
import 'package:parrokit/core/shared/theme/components/navigation/app_appbar_theme.dart';
import 'package:parrokit/core/shared/theme/system_bars_style.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';

class _User extends Fake implements UserProvider {
  @override
  final ChangeNotifier routerRefreshNotifier = ChangeNotifier();
}

void main() {
  _listeningBarRules();
  group('탭 칸 고르기', () {
    test('탭마다 제 칸이 켜진다', () {
      expect(appShellTabIndex(AppRoutes.explorePath), 0);
      expect(appShellTabIndex(AppRoutes.communityPath), 1);
      expect(appShellTabIndex(AppRoutes.dashboardPath), 2);
      expect(appShellTabIndex(AppRoutes.collectionPath), 3);
      expect(appShellTabIndex(AppRoutes.morePath), 4);
    });

    test('탭 안쪽 화면도 그 탭 칸을 켜 둔다', () {
      expect(appShellTabIndex('/community/board/abc'), 1);
      expect(appShellTabIndex('/community/notification'), 1);
      expect(appShellTabIndex('/collection/clip'), 3);
      expect(appShellTabIndex('/more/profile_edit'), 4);
      // 학습 허브는 홈 아래에 있다.
      expect(appShellTabIndex(AppRoutes.learningHubPath), 2);
    });

    test('모르는 경로는 홈으로 둔다', () {
      expect(appShellTabIndex('/'), 2);
      expect(appShellTabIndex('/no-such-place'), 2);
    });
  });

  group('탭 바를 숨기는 곳', () {
    test('전체 화면으로 쓰는 화면에서는 숨긴다', () {
      expect(appShellHidesNavBar('/clips/play'), isTrue);
      expect(appShellHidesNavBar('/clips/create'), isTrue);
      expect(appShellHidesNavBar('${AppRoutes.contentStudioBridgePath}/tts'),
          isTrue);
    });

    test('탭 화면에서는 보인다', () {
      expect(appShellHidesNavBar(AppRoutes.dashboardPath), isFalse);
      expect(appShellHidesNavBar(AppRoutes.communityPath), isFalse);
      expect(appShellHidesNavBar(AppRoutes.collectionPath), isFalse);
      expect(appShellHidesNavBar(AppRoutes.morePath), isFalse);
    });

    test("'/clips'로 시작만 해서는 숨기지 않는다", () {
      // '/clipsomething' 같은 경로가 생겨도 숨기면 안 된다.
      expect(appShellHidesNavBar('/clipsomething'), isFalse);
    });
  });

  // 반복 322: 클립 아래 화면을 상수 길로 가른다. 지은 길로 본다.
  group('클립 아래 화면(반복 322)', () {
    test('재생·고치기 주소에서는 탭 바도 듣는 중 줄도 숨긴다', () {
      for (final path in [
        AppRoutes.clipsPlayPathOf(7),
        AppRoutes.clipsEditPathOf(7, collectionName: '여행'),
      ]) {
        expect(appShellHidesNavBar(path), isTrue, reason: path);
        expect(appShellHidesListeningBar(path), isTrue, reason: path);
      }
      expect(appShellHidesListeningBar(AppRoutes.dashboardPath), isFalse);
    });

    // 지금 동작(결함 후보): 듣는 중 줄은 길 어디든 'play'가 들면 숨는다.
    // 편집은 '/edit'로 보는데 재생만 '/'가 없다. 글 id에 'play'가 들면 그 글
    // 화면에서 줄이 사라진다. 고치면 동작이 바뀌어 사용자 몫이다.
    test("지금 동작: 길에 'play'가 들면 듣는 중 줄을 숨긴다", () {
      expect(
          appShellHidesListeningBar(
              AppRoutes.communityBoardViewPathOf('displayX1')),
          isTrue);
    });

    test("'/clips/'를 글로 적지 않는다", () {
      final code = File('lib/core/app/router/app_shell.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains("'/clips/'")));
      expect(code, contains(r"location.startsWith('${AppRoutes.clipsPath}/')"));
    });
  });

  group('글쓰기 화면은 셸 밖에 둔다', () {
    /// 셸 안에 있으면 아래 탭 바가 같이 보이고, 탭을 누르면 쓰던 글이
    /// 확인 없이 사라진다(DraftPopScope는 '뒤로'만 막는다). 지금은 셸 밖
    /// 단독 라우트라 괜찮은데, 옮기면 이 테스트가 깨진다(5차).
    test('게시판·질문·투표 글쓰기가 ShellRoute 바깥에 있다', () {
      final router = buildAppRouter(seenIntro: true, userProvider: _User());
      final topPaths = <String>{
        for (final r in router.configuration.routes)
          if (r is GoRoute) r.path,
      };

      expect(topPaths, contains(AppRoutes.communityBoardWritePath));
      expect(topPaths, contains(AppRoutes.communityQuestionWritePath));
      expect(topPaths, contains(AppRoutes.communityVoteWritePath));
    });
  });

  group('탭을 눌렀을 때', () {
    test('이미 그 탭 첫 화면이면 다시 그리지 않고 맨 위로만 올린다', () {
      expect(
          tabTapAction(
              index: 1, currentIndex: 1, currentPath: AppRoutes.communityPath),
          TabTapAction.reselect);
    });

    test('같은 탭이라도 하위 화면이면 첫 화면으로 간다', () {
      expect(
          tabTapAction(
              index: 1,
              currentIndex: 1,
              currentPath: '/community/notification'),
          TabTapAction.goToRoot);
      expect(
          tabTapAction(
              index: 2,
              currentIndex: 2,
              currentPath: AppRoutes.learningHubPath),
          TabTapAction.goToRoot);
    });

    test('다른 탭이면 그 탭 첫 화면으로 간다', () {
      expect(
          tabTapAction(
              index: 3, currentIndex: 2, currentPath: AppRoutes.dashboardPath),
          TabTapAction.goToRoot);
    });

    test('탭 번호마다 첫 화면이 정해져 있고 모르는 번호는 홈이다', () {
      expect(tabRootPath(0), AppRoutes.explorePath);
      expect(tabRootPath(1), AppRoutes.communityPath);
      expect(tabRootPath(2), AppRoutes.dashboardPath);
      expect(tabRootPath(3), AppRoutes.collectionPath);
      expect(tabRootPath(4), AppRoutes.morePath);
      // 탭 수와 같은 번호는 마지막 탭 다음이다. 끝 경계를 '이하'로 두면 목록
      // 밖을 읽어 넘어진다(정리 잡 반복 760).
      expect(tabRootPath(tabRootPaths.length), AppRoutes.dashboardPath);
      expect(tabRootPath(9), AppRoutes.dashboardPath);
      expect(tabRootPath(-1), AppRoutes.dashboardPath);
    });

    test('탭 첫 화면과 탭 칸 고르기가 서로 맞는다', () {
      for (var i = 0; i < tabRootPaths.length; i++) {
        expect(appShellTabIndex(tabRootPaths[i]), i, reason: tabRootPaths[i]);
      }
    });
  });
}

void _listeningBarRules() {
  group("'듣는 중' 줄을 숨기는 경로", () {
    test('플레이어와 편집 화면에서는 숨긴다', () {
      // 새 플레이어는 화면을 나가도 살아 있어 거기서도 줄이 떴다(5차 4단계).
      expect(appShellHidesListeningBar('/clips/play?clipId=3'), isTrue);
      expect(appShellHidesListeningBar('/clips/play/edit?clipId=3'), isTrue);
    });

    test('다른 곳에서는 보여 준다', () {
      expect(appShellHidesListeningBar('/collection'), isFalse);
      expect(appShellHidesListeningBar('/clips'), isFalse);
      expect(appShellHidesListeningBar('/community'), isFalse);
      expect(appShellHidesListeningBar('/more'), isFalse);
    });
  });

  // 안드로이드 뒤로(점검 2번, 12-20): 홈이 아닌 탭 첫 화면에서 누르면 앱이 바로 꺼졌다.
  group('뒤로를 누르면', () {
    test('홈 첫 화면에서만 앱을 끈다', () {
      expect(appShellBackExits(AppRoutes.dashboardPath), isTrue);
      expect(appShellBackExits('${AppRoutes.dashboardPath}?tab=1'), isTrue);
    });
    test('다른 탭 첫 화면·홈 아래 화면에선 끄지 않고 홈으로 간다', () {
      for (final path in [
        AppRoutes.explorePath,
        AppRoutes.communityPath,
        AppRoutes.collectionPath,
        AppRoutes.morePath,
        AppRoutes.learningHubPath,
      ]) {
        expect(appShellBackExits(path), isFalse, reason: path);
      }
    });

    // 안드로이드 16(targetSdk 36)은 뒤로를 시스템이 먼저 받고, 앱이 '내가 받는다'고
    // 알렸을 때만 넘긴다. 탭 안쪽 내비게이터가 '못 받는다'고 올리면 바깥 내비게이터는
    // PopScope를 보지 않고 그대로 올려서, 홈 아닌 탭에서 뒤로가 앱을 껐다(12-20 에뮬레이터).
    testWidgets('홈 아닌 탭에선 안드로이드에 뒤로를 받는다고 알리고, 누르면 홈으로 간다', (tester) async {
      final handlesBack = <bool>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          handlesBack.add(call.arguments as bool);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      final router = GoRouter(initialLocation: '/home', routes: [
        ShellRoute(
          builder: (context, state, child) => AppShellBackGuard(
            backExits: state.uri.path == '/home',
            onBack: () => context.go('/home'),
            child: child,
          ),
          routes: [
            GoRoute(path: '/home', builder: (_, __) => const Text('홈')),
            GoRoute(path: '/library', builder: (_, __) => const Text('보관함')),
          ],
        ),
      ]);
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(handlesBack.last, isFalse, reason: '홈에선 시스템이 앱을 끈다');

      router.go('/library');
      await tester.pumpAndSettle();
      expect(handlesBack.last, isTrue, reason: '보관함에선 앱이 뒤로를 받아야 한다');

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('홈'), findsOneWidget);
      expect(handlesBack.last, isFalse);
    });
  });

  // 쇼츠에서 흰 아이콘으로 바꾼 상태 줄이 보관함(앱 바 없음)에 그대로 남아 흰
  // 바탕에 흰 아이콘이 됐다(안드로이드 점검 45번). 셸이 테마에 맞는 기본값을 깐다.
  // 아래 내비게이션 줄도 정한다 — 비우면 앞 화면 값이 남아 세 단추 줄이 탭마다
  // 희거나 검었다(81번).
  group('셸 상태 줄 기본값', () {
    test('밝은 테마면 어두운 아이콘', () {
      final style = appSystemBarsStyle(Brightness.light);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
    });

    test('어두운 테마면 밝은 아이콘', () {
      final style = appSystemBarsStyle(Brightness.dark);
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
    });

    test('셸이 아래 내비게이션 줄을 비워 두지 않는다', () {
      final src = File('lib/core/app/router/app_shell.dart').readAsStringSync();
      expect(src, contains('value: appSystemBarsStyle('));
    });

    // 앱 바 테마가 `SystemUiOverlayStyle.dark` 상수를 쓰면 밝은 화면에서도 아래
    // 줄이 '검은 바탕·흰 단추'가 됐다.
    test('밝은 앱 바 테마는 아래 줄 단추도 어둡다', () {
      final light = appAppBarTheme(const ColorScheme.light(), isDark: false)
          .systemOverlayStyle!;
      expect(light.systemNavigationBarIconBrightness, Brightness.dark);
      expect(light.statusBarIconBrightness, Brightness.dark);
      expect(light.statusBarColor, Colors.transparent);
      final dark = appAppBarTheme(const ColorScheme.dark(), isDark: true)
          .systemOverlayStyle!;
      expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    });
  });
}
