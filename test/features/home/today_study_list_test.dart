// 학습하기 화면 맨 위의 '오늘 할 것'(손님 눈 목록 48 '므3', 12-27).
//
// 홈의 '학습하기'는 '오늘 목표 · 따라 말하기 0 / 5번' 바로 옆에 있는데, 누르면
// 영상을 고르는 길만 있었다. 이제 목표와 복습을 고르는 것 없이 바로 시작한다.
//
// 실행: flutter test test/features/home/today_study_list_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/practice_calendar.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/sentence_review_sheet.dart';
import 'package:parrokit/features/collection/shell/presentation/widgets/word_collection_preview.dart';
import 'package:parrokit/features/home/dashboard/presentation/learning_hub_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/character_dashboard_screen.dart';
import 'package:parrokit/features/home/dashboard/presentation/stage_preview_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.homeLanguage = '영어';
  });

  const follow = ValueKey('today-follow');
  const sentences = ValueKey('today-sentences');
  const words = ValueKey('today-words');

  Finder inRow(Key row, String text) =>
      find.descendant(of: find.byKey(row), matching: find.text(text));

  Future<void> addSentences(int count, {String language = '영어'}) async {
    for (var i = 0; i < count; i++) {
      await MySentenceStore.add('guest',
          language: language, text: 'Line number $i.', translation: '줄 $i');
    }
  }

  /// 홈 자리에서 학습하기를 열고, 돌아올 때 받은 답을 담는다.
  Future<List<bool?>> open(WidgetTester tester,
      {Size size = const Size(440, 1600), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final answers = <bool?>[];
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                answers.add(await context.push<bool>('/hub')),
            child: const Text('열기'),
          ),
        ),
        routes: [
          GoRoute(path: 'hub', builder: (_, __) => const LearningHubScreen()),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return answers;
  }

  // 손님 눈 목록 49 '츠3'(12-27): 이제 막 일본어로 바꾼 사람에게 전에는 '오늘 할
  // 것'이 통째로 안 나와 영상 고르기만 보였다.
  group('이 언어에 담은 문장이 없으면', () {
    const first = ValueKey('today-first');

    testWidgets('첫 문장 고르기가 먼저 나오고, 담으면 따라 말하기로 바뀐다', (tester) async {
      await addSentences(2);
      AppConfig.homeLanguage = '일본어';
      await open(tester);
      expect(find.text('오늘 할 것'), findsOneWidget);
      expect(inRow(first, '첫 문장 고르기'), findsOneWidget);
      expect(inRow(first, '일본어'), findsOneWidget);
      expect(find.byKey(follow), findsNothing);
      expect(find.byKey(sentences), findsNothing, reason: '영어 문장은 세지 않는다');

      await tester.tap(find.byKey(first));
      await tester.pumpAndSettle();
      expect(find.text('今日はどうでしたか？'), findsOneWidget);
      await tester.tap(find.text('3개 담고 시작'));
      await tester.pumpAndSettle();
      expect(find.byKey(first), findsNothing);
      expect(inRow(follow, '0 / 5번'), findsOneWidget);
      expect(inRow(sentences, '3개'), findsOneWidget);
    });

    testWidgets('건너뛰면 그대로 있다', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(first));
      await tester.pumpAndSettle();
      await tester.tap(find.text('건너뛰기'));
      await tester.pumpAndSettle();
      expect(find.byKey(first), findsOneWidget);
      expect(AppConfig.homeLanguage, '영어');
    });

    testWidgets('창에서 다른 언어를 골라 담으면 그 언어로 바뀐다', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(first));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('starter-language-zh')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('starter-save')));
      await tester.pumpAndSettle();
      expect(AppConfig.homeLanguage, '중국어');
      expect(inRow(follow, '0 / 5번'), findsOneWidget);
      expect(find.byKey(first), findsNothing);
    });

    testWidgets('복습할 단어가 있으면 그 위에 나온다', (tester) async {
      await MyWordStore.add('guest',
          language: '영어', word: 'line', meaning: '줄');
      await open(tester);
      expect(tester.getTopLeft(find.byKey(first)).dy,
          lessThan(tester.getTopLeft(find.byKey(words)).dy));
    });
  });

  testWidgets('목표와 복습이 맨 위에 있고, 따라 말하기는 홈에 답을 준다', (tester) async {
    await addSentences(3);
    await MyWordStore.add('guest', language: '영어', word: 'line', meaning: '줄');
    final answers = await open(tester);

    expect(inRow(follow, '0 / 5번'), findsOneWidget);
    expect(inRow(sentences, '3개'), findsOneWidget);
    expect(inRow(words, '1개'), findsOneWidget);
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(find.byKey(follow)), lessThan(top(find.byKey(sentences))));
    expect(top(find.byKey(words)), lessThan(top(find.text('영상으로 학습'))));

    await tester.tap(find.byKey(follow));
    await tester.pumpAndSettle();
    expect(answers, [true]);
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets('뒤로 나오면 따라 말하기를 켜지 않는다', (tester) async {
    await addSentences(1);
    final answers = await open(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(answers, [null]);
  });

  testWidgets('복습은 그 자리에서 열린다', (tester) async {
    await addSentences(1);
    await MyWordStore.add('guest', language: '영어', word: 'line', meaning: '줄');
    await open(tester);
    await tester.tap(find.byKey(sentences));
    await tester.pumpAndSettle();
    expect(find.byType(SentenceReviewSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(SentenceReviewSheet))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(words));
    await tester.pumpAndSettle();
    expect(find.byType(WordReviewSheet), findsOneWidget);
  });

  testWidgets('많이 밀렸으면 한 번에 몇 개인지 적는다', (tester) async {
    await addSentences(30);
    await open(tester);
    expect(inRow(sentences, '30개 · 20개씩'), findsOneWidget);
  });

  testWidgets('목표를 채우면 채웠다고 보이고, 다른 언어는 세지 않는다', (tester) async {
    await addSentences(1);
    await addSentences(2, language: '일본어');
    await PracticeCalendar.setDailyGoal('guest', 1);
    await open(tester);
    expect(inRow(follow, '0 / 1번'), findsOneWidget);
    expect(inRow(sentences, '1개'), findsOneWidget);

    await PracticeCalendar.recordOne('guest');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(inRow(follow, '1 / 1번'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(follow),
            matching: find.byIcon(Icons.check_circle_rounded)),
        findsOneWidget);
  });

  testWidgets('작은 폰에 큰 글씨여도 넘치지 않는다', (tester) async {
    await addSentences(30);
    await open(tester, size: const Size(320, 640), textScale: 1.6);
    expect(tester.takeException(), isNull);
  });

  testWidgets('눕힌 폰은 셋을 나란히 두고, 첫 화면에 다 보인다', (tester) async {
    await addSentences(30);
    await MyWordStore.add('guest', language: '영어', word: 'line', meaning: '줄');
    await open(tester, size: const Size(914, 411));
    final tops = {
      for (final row in [follow, sentences, words])
        tester.getTopLeft(find.byKey(row)).dy
    };
    expect(tops, hasLength(1));
    // 아래 탭 줄(110)에 가리지 않는다.
    expect(tester.getBottomLeft(find.byKey(words)).dy, lessThan(411 - 110));
  });

  testWidgets('눕힌 폰에서도 따라 말하기를 켜면 완료 단추가 탭 줄 위에 보인다', (tester) async {
    StageMemory.forgetAll();
    await addSentences(1);
    tester.view.physicalSize = const Size(914, 411);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final requests = ValueNotifier<int>(0);
    addTearDown(requests.dispose);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      // 앱에서는 탭 줄 높이가 아래 여백으로 들어온다(AppShell의 extendBody).
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(padding: const EdgeInsets.only(bottom: 110)),
          child: child!),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 402,
            child: SingleChildScrollView(
              controller: scroll,
              padding: const EdgeInsets.only(bottom: 120),
              child: Column(children: [
                StagePreviewScreen(embedded: true, followRequests: requests),
                const SizedBox(height: 600),
              ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final done = find.byTooltip('따라 말하기 완료');
    requests.value++;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(scroll.offset, greaterThan(0));
    expect(tester.getBottomLeft(done).dy, lessThan(411 - 110));

    // 더 내려가 있었어도 그 자리로 돌아온다.
    scroll.jumpTo(scroll.position.maxScrollExtent);
    requests.value++;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.getTopLeft(done).dy, greaterThan(0));
    expect(tester.getBottomLeft(done).dy, lessThan(411 - 110));

    // 세우면 앵무새부터 다 보이고, 다시 눕히면 완료가 또 보인다.
    tester.view.physicalSize = const Size(411, 914);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(scroll.offset, 0);
    tester.view.physicalSize = const Size(914, 411);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.getBottomLeft(done).dy, lessThan(411 - 110));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('따라 말하는 도중 폰을 눕혀도 꺼지지 않고, 완료 단추가 보인다', (tester) async {
    StageMemory.forgetAll();
    // 처음 온 사람에게 뜨는 이용 안내 창은 이미 봤다.
    SharedPreferences.setMockInitialValues({'tip_dialog_auto_shown_v1': true});
    await addSentences(1);
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(padding: const EdgeInsets.only(bottom: 110)),
          child: child!),
      home: const CharacterDashboardScreen(),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await tester.tap(find.byTooltip('따라 말하기 모드 켜기'));
    await settle();
    tester.view.physicalSize = const Size(914, 411);
    await settle();
    expect(find.byKey(const ValueKey('dashboard-stage-pane')), findsOneWidget);
    expect(find.byTooltip('따라 말하기 모드 끄기'), findsOneWidget);
    final done = find.byTooltip('따라 말하기 완료');
    expect(tester.getTopLeft(done).dy, greaterThan(0));
    expect(tester.getBottomLeft(done).dy, lessThan(411 - 110));

    // 다시 세워도 그대로 이어진다.
    tester.view.physicalSize = const Size(411, 914);
    await settle();
    expect(find.byTooltip('따라 말하기 모드 끄기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('무대는 부르면 따라 말하기를 켜고, 멈춰 있었어도 다시 시작한다', (tester) async {
    StageMemory.forgetAll();
    await addSentences(1);
    final requests = ValueNotifier<int>(0);
    addTearDown(requests.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StagePreviewScreen(embedded: true, followRequests: requests),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.byTooltip('말하기 일시 정지'));
    await tester.tap(find.byTooltip('말하기 일시 정지'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byTooltip('말하기 재개'), findsOneWidget);

    requests.value++;
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byTooltip('따라 말하기 모드 끄기'), findsOneWidget);
    expect(find.byTooltip('말하기 일시 정지'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
