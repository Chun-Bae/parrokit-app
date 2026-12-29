// 음성을 만드는 중에 화면을 나가도 소리를 잃지 않는다(12-29).
//
// 전에는 '나가기'를 누르면 패롯은 쓰고 소리는 들을 길이 없었다. 이제 묻지 않고
// 나가고, 다 만들면 알림의 '듣기'로 그 자리에 돌아온다.
//
// 실행: flutter test test/features/content_studio/tts_left_making_test.dart
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/router/app_router.dart';
import 'package:parrokit/core/shared/utils/show_toast.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:parrokit/features/content-studio/tts/domain/usecases/generate_tts_usecase.dart';
import 'package:parrokit/features/content-studio/tts/presentation/providers/tts_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends ChangeNotifier implements UserProvider {
  @override
  AppUser? get currentUser => const AppUser(id: 'me', parrots: 10);
  @override
  int get coins => 10;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server implements TtsGenerationRepository {
  final made = Completer<String>();

  @override
  Future<List<Map<String, dynamic>>> listVoices(String languageCode) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName != #generateTts) return super.noSuchMethod(i);
    return made.future.then((path) {
      (i.namedArguments[#onCharged] as void Function(int)?)?.call(3);
      return path;
    });
  }
}

void main() {
  late AppDatabase db;
  late ClipProvider clips;
  late _Server server;
  late _User user;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db);
    user = _User();
  });

  tearDown(() async {
    clips.dispose();
    ChatBotProvider.forgetKept();
    TtsProvider.forgetLeft();
    await db.close();
  });

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  bool inStudio() => find.byType(ContentStudioHubScreen).evaluate().isNotEmpty;

  /// 음성을 만들기 시작하고 뒤로 나온 데까지.
  Future<void> leaveWhileMaking(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // 테스트의 가짜 시계 안에서 만들어야 [frames]가 답을 흘려 준다.
    server = _Server();
    TtsProvider.leave(
        TtsProvider(userProvider: user, useCase: GenerateTtsUseCase(server)));
    final router = GoRouter(navigatorKey: rootNavigatorKey, routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => context
                          .push('${AppRoutes.contentStudioHubPath}?tab=1'),
                      child: const Text('홈'))))),
      GoRoute(
          path: AppRoutes.contentStudioHubPath,
          builder: (_, state) => ContentStudioHubScreen(
              initialIndex: int.parse(state.uri.queryParameters['tab']!))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: user),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        Provider<AppDatabase>.value(value: db),
      ],
      child: MaterialApp.router(
          scaffoldMessengerKey: scaffoldMessengerKey, routerConfig: router),
    ));
    await tester.tap(find.text('홈'));
    await frames(tester);
    await tester.enterText(find.byType(TextField).first, '안녕하세요');
    await tester.pump();
    await tester.ensureVisible(find.byIcon(Icons.auto_awesome_rounded).last);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.auto_awesome_rounded).last);
    await tester.pump();
    expect(find.text('음성을 생성하는 중...'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await frames(tester);
  }

  testWidgets('묻지 않고 나가고, 다 되면 알려서 듣기로 돌아온다', (tester) async {
    await leaveWhileMaking(tester);
    expect(find.text('만들던 것을 버리고 나갈까요?'), findsNothing);
    expect(inStudio(), isFalse);
    expect(find.text(ttsKeepsGoingMessage), findsOneWidget);

    server.made.complete('/tmp/made.mp3');
    await frames(tester);
    expect(find.text('음성 생성 완료! (3패롯 소모)'), findsOneWidget);
    await tester.tap(find.text('듣기'));
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(inStudio(), isTrue);
    expect(find.text('안녕하세요'), findsOneWidget);
    expect(find.text('만든 음성으로 할 일'), findsOneWidget);

    // 다 만든 소리를 두고 나갈 때는 전처럼 묻는다.
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.text('만들던 것을 버리고 나갈까요?'), findsOneWidget);
    await tester.tap(find.text('나가기'));
    await frames(tester);
    expect(inStudio(), isFalse);
    await tester.tap(find.text('홈'));
    await frames(tester);
    expect(find.text('안녕하세요'), findsNothing);
  });

  testWidgets('다 되기 전에 다시 열면 만드는 중인 그대로이고, 되면 들을 수 있다', (tester) async {
    await leaveWhileMaking(tester);
    await tester.tap(find.text('홈'));
    await frames(tester);
    expect(find.text('안녕하세요'), findsOneWidget);
    expect(find.text('음성을 생성하는 중...'), findsOneWidget);

    server.made.complete('/tmp/made.mp3');
    await frames(tester);
    expect(find.text('만든 음성으로 할 일'), findsOneWidget);
    expect(find.text('듣기'), findsNothing, reason: '이미 그 화면이다');
  });

  testWidgets('나간 뒤에 못 만들었으면 까닭을 알리고, 열기로 글이 그대로인 화면에 온다', (tester) async {
    await leaveWhileMaking(tester);
    server.made.completeError(StateError('x'));
    await frames(tester);
    await tester.tap(find.text('열기'));
    await frames(tester);
    expect(inStudio(), isTrue);
    expect(find.text('안녕하세요'), findsOneWidget);
    expect(find.text('음성을 만들지 못했어요. 잠시 뒤 다시 해 주세요.'), findsWidgets);
  });
}
