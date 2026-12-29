// 콘텐츠 제작에서 쓰던 것이 있으면 나가기 전에 묻는다(반복 739).
//
// `_handleBack`의 `shouldExit != true`면 그만(머무름)을 `==`로 바꿔도
// 통과했다 - 허브 화면을 띄우는 테스트가 없었다(잃을 작업 셈은
// `studio_hub_work_test`가 provider만 본다). 뒤집으면 **'머무르기'를 눌러도
// 쓰던 것을 버리고 나가고, '나가기'를 누르면 남는다.**
//
// 실행: flutter test test/features/content_studio/studio_hub_leave_test.dart
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_fab.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_tab_names.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_app_bar.dart';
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

void main() {
  late AppDatabase db;
  late ClipProvider clips;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    clips = ClipProvider(db);
  });

  tearDown(() async {
    clips.dispose();
    ChatBotProvider.forgetKept();
    await db.close();
  });

  /// 옵션의 '패롯 충전'이 충전 화면을 띄운 횟수.
  var topups = 0;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (_, __) => Builder(
              builder: (context) => TextButton(
                  onPressed: () => context.push('/studio'),
                  child: const Text('홈')))),
      GoRoute(
          path: '/studio',
          builder: (_, __) => ContentStudioHubScreen(
              initialIndex: ContentStudioHubScreen.voiceTab,
              onTopup: (_) async => topups++)),
    ]);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>.value(value: _User()),
        ChangeNotifierProvider<ClipProvider>.value(value: clips),
        Provider<AppDatabase>.value(value: db),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.tap(find.text('홈'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  // 탭 안에 계속 도는 것이 있어 pumpAndSettle은 끝나지 않는다. 시트가 다
  // 올라오고 내려갈 만큼 장면을 여러 번 흘린다.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  bool inStudio() => find.byType(ContentStudioHubScreen).evaluate().isNotEmpty;

  Future<void> writeAndGoBack(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, '안녕하세요');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.text('만들던 것을 버리고 나갈까요?'), findsOneWidget);
  }

  testWidgets('쓰던 것이 있으면 묻고, 계속 만들기를 누르면 남는다', (tester) async {
    await open(tester);
    await writeAndGoBack(tester);

    await tester.tap(find.text('계속 만들기'));
    await frames(tester);
    expect(find.text('만들던 것을 버리고 나갈까요?'), findsNothing);
    expect(inStudio(), isTrue);
  });

  testWidgets('나가기를 누르면 들어온 화면으로 돌아간다', (tester) async {
    await open(tester);
    await writeAndGoBack(tester);

    await tester.tap(find.text('나가기'));
    await frames(tester);
    expect(inStudio(), isFalse);
    expect(find.text('홈'), findsOneWidget);

    // 버렸으니 다시 열어도 비어 있다(안드로이드 점검 221번).
    await tester.tap(find.text('홈'));
    await frames(tester);
    expect(find.text('안녕하세요'), findsNothing);
  });

  testWidgets('앱이 뒤에서 닫혔으면 쓰던 글이 돌아온다', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '안녕하세요');
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await frames(tester);

    await open(tester);
    expect(find.text('안녕하세요'), findsOneWidget);
  });

  // 자판을 따라 올라와 적는 칸을 덮었다(손님 눈 목록 34 '디2', 12-26).
  testWidgets('글을 치는 동안에는 탭 바꾸개와 챗봇 단추가 없다', (tester) async {
    await open(tester);
    expect(find.byType(ChatBotFab), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ChatBotFab), findsNothing);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    await tester.pump();
    expect(find.byType(ChatBotFab), findsOneWidget);
  });

  // 챗봇이 써 준 글이 적던 글을 말없이 지웠다(12-26).
  testWidgets('챗봇 글이 적던 글을 덮으면 되돌릴 수 있다', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '적던 글');
    await tester.pump();
    tester.widget<ChatBotFab>(find.byType(ChatBotFab)).onTriggerAction!(
        ContentStudioHubScreen.voiceTab, {'text': 'Hello.'});
    await frames(tester);
    expect(find.text('Hello.'), findsOneWidget);
    expect(find.text('적던 글'), findsNothing);

    await tester.tap(find.text('되돌리기'));
    await frames(tester);
    expect(find.text('적던 글'), findsOneWidget);
    expect(find.text('Hello.'), findsNothing);
  });

  // 반복 740: 탭을 바꾸면 제목도 따라 바뀐다. 같은 탭이면 그만두는 두 자리
  // (`_setPage`·`onPageChanged`의 `_selectedIndex == index`)를 `!=`로 바꿔도
  // 통과했다. 그러면 다른 탭을 골라도 그 자리에 머물거나 제목이 안 바뀐다.
  group('탭 바꾸기', () {
    String title(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(
            of: find.byType(ContentStudioAppBar), matching: find.byType(Text)))
        .map((t) => t.data)
        .whereType<String>()
        .firstWhere((t) => t == studioClipTabName || t == studioVoiceTabName);

    testWidgets('아래 전환 단추로 고르면 그 탭으로 가고 제목이 바뀐다', (tester) async {
      await open(tester);
      expect(title(tester), studioVoiceTabName);

      await tester.tap(find.text(studioClipTabName).last);
      await frames(tester);
      expect(title(tester), studioClipTabName);
    });

    // 넘어가는 사이 본문을 누르면 넘김이 멈춰 옛 페이지로 돌아가는데 제목·
    // 단추는 새 쪽에 남아 어긋났다(안드로이드 점검 180, 아이폰 시뮬레이터).
    testWidgets('단추로 넘어가는 동안만 본문 누름을 막는다', (tester) async {
      await open(tester);
      bool ignoring() => tester
          .widget<IgnorePointer>(find
              .ancestor(
                  of: find.byType(PageView),
                  matching: find.byType(IgnorePointer))
              .first)
          .ignoring;
      expect(ignoring(), isFalse);

      await tester.tap(find.text(studioClipTabName).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(ignoring(), isTrue, reason: '넘어가는 중');

      await frames(tester);
      expect(ignoring(), isFalse, reason: '다 넘어간 뒤');
      expect(title(tester), studioClipTabName);
    });

    testWidgets('옆으로 넘겨도 제목이 바뀐다', (tester) async {
      await open(tester);
      await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
      await frames(tester);
      expect(title(tester), studioClipTabName);
    });
  });

  // 앱바의 옵션을 열고 'AI 챗봇 숨기기'를 누르면 챗봇 단추가 사라지고, 다시
  // 누르면 돌아온다(정리 잡 반복 775, 부정 빼기). 열기·숨기기 두 토글이
  // 뒤집히면 옵션이 안 열리거나 챗봇이 안 사라진다. 누르는 테스트가 없었다.
  // 옵션만 닫으려고 폰의 뒤로를 누르면 스튜디오 밖으로 나갔다(손님 눈 목록 34 '리2').
  testWidgets('옵션이 열려 있으면 폰의 뒤로는 옵션부터 닫는다', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    expect(find.byTooltip('옵션 닫기'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.byTooltip('옵션 열기'), findsOneWidget);
    expect(inStudio(), isTrue);

    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(inStudio(), isFalse);
  });

  testWidgets('옵션을 열어 AI 챗봇을 숨기고 다시 켠다', (tester) async {
    await open(tester);
    expect(find.byType(ChatBotFab), findsOneWidget);

    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    await tester.tap(find.text('AI 챗봇 숨기기'));
    await frames(tester);
    expect(find.byType(ChatBotFab), findsNothing);

    await tester.tap(find.text('AI 챗봇 켜기'));
    await frames(tester);
    expect(find.byType(ChatBotFab), findsOneWidget);
  });

  // '새 클립' 탭도 뒤로를 따로 받아서, 그 탭을 한 번이라도 본 뒤 뒤로를 누르면
  // 두 번 나갔다. 보관함에서 들어온 사람이 홈까지 나갔다(에뮬레이터, 12-28).
  group('새 클립 탭을 본 뒤', () {
    Future<void> seeClipTab(WidgetTester tester) async {
      await tester.drag(find.byType(PageView), const Offset(400, 0));
      await frames(tester);
      // 앱바 제목이 '새 클립'으로 바뀐다(아래 바꾸기 줄에도 같은 이름이 있다).
      expect(
          find.descendant(
              of: find.byType(AppBar), matching: find.text(studioClipTabName)),
          findsOneWidget);
    }

    testWidgets('뒤로를 누르면 한 번만 나가 들어온 화면으로 돌아간다', (tester) async {
      await open(tester);
      await seeClipTab(tester);

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(inStudio(), isFalse);
      expect(find.text('홈'), findsOneWidget);
    });

    testWidgets('다른 탭에 적던 것이 있으면 나갈지 묻는 창이 그대로 떠 있다', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).first, '안녕하세요');
      await tester.pump();
      await seeClipTab(tester);

      await tester.binding.handlePopRoute();
      await frames(tester);
      expect(find.text('만들던 것을 버리고 나갈까요?'), findsOneWidget);
      expect(inStudio(), isTrue);

      await tester.tap(find.text('나가기'));
      await frames(tester);
      expect(tester.takeException(), isNull);
      expect(inStudio(), isFalse);
      expect(find.text('홈'), findsOneWidget);
    });
  });

  // 전에는 만들기 화면을 더보기 탭으로 바꿔 끼웠다. 거기서 '충전'을 한 번 더
  // 눌러야 했고 만들던 화면은 사라졌다(12-28).
  testWidgets('옵션의 패롯 충전은 만들기 화면에 있는 채로 충전 화면을 띄운다', (tester) async {
    topups = 0;
    await open(tester);
    await tester.enterText(find.byType(TextField).first, '안녕하세요');
    await tester.pump();

    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    await tester.tap(find.text('패롯 충전'));
    await frames(tester);

    expect(topups, 1);
    expect(tester.takeException(), isNull);
    expect(inStudio(), isTrue);
    expect(find.text('안녕하세요'), findsOneWidget);
  });

  bool swipes(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).physics
          is! NeverScrollableScrollPhysics;

  // 전에는 옵션의 '스튜디오 설정'을 눌러 스위치 하나뿐인 창을 열어야 했다.
  // 옵션 줄에서 바로 켜고 끈다(12-28).
  testWidgets('옵션에서 밀어서 넘기기를 바로 끄고 켠다', (tester) async {
    await open(tester);
    expect(swipes(tester), isTrue);

    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    expect(find.text('스튜디오 설정'), findsNothing);
    await tester.tap(find.text(studioSwipeOffLabel));
    await frames(tester);
    expect(swipes(tester), isFalse);
    expect(find.text(studioSwipeOffLabel), findsNothing);

    await tester.tap(find.text(studioSwipeOnLabel));
    await frames(tester);
    expect(swipes(tester), isTrue);
  });

  // 전에는 화면을 나가면 잊어서 올 때마다 다시 눌러야 했다(12-28).
  testWidgets('숨긴 챗봇과 끈 넘기기는 나갔다 와도 그대로다', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    await tester.tap(find.text('AI 챗봇 숨기기'));
    await frames(tester);
    await tester.tap(find.text(studioSwipeOffLabel));
    await frames(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('studio_chatbot_hidden'), isTrue);
    expect(prefs.getBool('studio_swipe_off'), isTrue);

    // 옵션을 닫고 나갔다가 다시 들어온다.
    await tester.binding.handlePopRoute();
    await frames(tester);
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(inStudio(), isFalse);
    await tester.tap(find.text('홈'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await frames(tester);

    expect(inStudio(), isTrue);
    expect(find.byType(ChatBotFab), findsNothing);
    expect(swipes(tester), isFalse);
  });

  testWidgets('다시 켜 두면 그것도 남는다', (tester) async {
    SharedPreferences.setMockInitialValues(
        {'studio_chatbot_hidden': true, 'studio_swipe_off': true});
    await open(tester);
    await frames(tester);
    expect(find.byType(ChatBotFab), findsNothing);
    expect(swipes(tester), isFalse);

    await tester.tap(find.byTooltip('옵션 열기'));
    await frames(tester);
    await tester.tap(find.text('AI 챗봇 켜기'));
    await frames(tester);
    await tester.tap(find.text(studioSwipeOnLabel));
    await frames(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('studio_chatbot_hidden'), isFalse);
    expect(prefs.getBool('studio_swipe_off'), isFalse);
    expect(find.byType(ChatBotFab), findsOneWidget);
    expect(swipes(tester), isTrue);
  });
}
