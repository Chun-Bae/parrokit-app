// 홈 카드에서 연 창 뒤에서는 앵무새가 말하지 않는다(안드로이드 점검 12-23).
//
// '오늘 복습' 창은 무대가 아니라 홈의 기록 카드가 연다. 창은 바깥 내비게이터에
// 뜨고 무대는 탭 안쪽 내비게이터에 있어, 무대는 가려진 줄 모르고 복습하는 내내
// 다음 문장을 읽었다. 진짜 껍데기(AppShell)로 그 짜임을 그대로 만들어 본다.
//
// 실행: flutter test test/features/home/stage_covered_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_routes.dart';
import 'package:parrokit/core/app/router/app_shell.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/shared/widgets/app_bottom_sheet.dart';
import 'package:parrokit/core/state/provider/background_playback_provider.dart';
import 'package:parrokit/core/state/provider/clip_playback_holder.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const tts = MethodChannel('flutter_tts');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String> calls;

  setUp(() async {
    StageMemory.forgetAll();
    calls = [];
    SharedPreferences.setMockInitialValues(
        {'parrokit.speaking.auto_listen.v1.guest': false});
    MySentenceStore.cloud = null;
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hello there!', translation: '안녕하세요!');
    messenger.setMockMethodCallHandler(tts, (call) async {
      calls.add(call.method);
      if (call.method == 'isLanguageAvailable') return true;
      return 1;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(tts, null));

  testWidgets('복습 창이 떠 있는 동안 읽지 않고, 닫으면 다시 읽는다', (tester) async {
    late BuildContext page;
    final router = GoRouter(initialLocation: AppRoutes.dashboardPath, routes: [
      ShellRoute(
        builder: (_, __, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.dashboardPath,
            builder: (context, __) {
              page = context;
              return const SingleChildScrollView(
                  child: StagePreviewScreen(embedded: true));
            },
          ),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ClipPlaybackHolder()),
        ChangeNotifierProvider(create: (_) => BackgroundPlaybackProvider()),
      ],
      child: MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
      ),
    ));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.byTooltip('듣기 모드 켜기'));
    await tester.tap(find.byTooltip('듣기 모드 켜기'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(calls, contains('speak'), reason: '창이 없으면 읽는다');

    showAppSheet<void>(
        context: page, builder: (_) => const SizedBox(height: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(calls.last, 'stop', reason: '창이 뜨면 읽던 것도 멈춘다');
    calls.clear();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(calls, isNot(contains('speak')), reason: '창 뒤에서 읽지 않는다');

    Navigator.of(page, rootNavigator: true).pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(calls, contains('speak'), reason: '닫으면 다시 읽는다');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
