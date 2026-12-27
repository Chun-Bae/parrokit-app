import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/app/config/app_config.dart';
import 'package:parrokit/features/collection/shell/presentation/collection_shell_screen.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/home/dashboard/presentation/learning_hub_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('따라 말하기는 전체 재생에서 자막 한 줄마다 멈추게 연다', () async {
    await applyStudyMode(0);
    expect(AppConfig.playWholeClip, isTrue, reason: '전체 재생');
    expect(AppConfig.pauseEachLine, isTrue);
    expect(AppConfig.loopSegment, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('pauseEachLine'), isTrue);
  });

  test('반복 듣기는 구간 재생에서 구간을 반복하게 연다', () async {
    await applyStudyMode(1);
    expect(AppConfig.playWholeClip, isFalse, reason: '구간 재생');
    expect(AppConfig.pauseEachLine, isFalse);
    expect(AppConfig.loopSegment, isTrue);
  });

  test('보관함 탭 요청은 마지막에 본 탭과 상관없이 그 탭을 알린다', () {
    AppConfig.libraryTab = 2; // 마지막에 단어 탭을 봤다.
    final heard = <int?>[];
    void listener() => heard.add(CollectionShellScreen.requestedTab.value);
    CollectionShellScreen.requestedTab.addListener(listener);
    addTearDown(
        () => CollectionShellScreen.requestedTab.removeListener(listener));

    CollectionShellScreen.openTab(1);
    expect(AppConfig.libraryTab, 1);
    expect(heard.last, 1);
    // 같은 탭을 다시 요청해도 다시 알린다(그 사이 사용자가 탭을 바꿨을 수 있다).
    CollectionShellScreen.openTab(1);
    expect(heard.where((t) => t == 1), hasLength(2));
  });

  testWidgets('쇼츠 탭·클립 탭으로 가는 줄과 머리말을 두지 않는다', (tester) async {
    tester.view.physicalSize = const Size(440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const LearningHubScreen(),
    ));
    await tester.pump();

    // '동영상'은 앱 다른 곳에서 안 쓰는 말이다(5차).
    expect(find.textContaining('동영상'), findsNothing);
    // 쇼츠와 클립은 아래 탭에 있고, 방식 칸이 클립 탭을 연다. 같은 곳으로 가는
    // 줄 둘과 '오늘은 어떻게 학습해 볼까요?'를 뺐다(군더더기 덜기, 12-28).
    expect(find.text('클립으로 보기'), findsNothing);
    expect(find.text('쇼츠로 발견하기'), findsNothing);
    expect(find.text('학습할 영상 찾기'), findsNothing);
    expect(find.textContaining('학습해 볼까요'), findsNothing);
  });

  test('저장 키는 예전 이름 그대로라 예전 값도 읽는다(5차 353)', () async {
    // 예전 버전이 적어 둔 값.
    SharedPreferences.setMockInitialValues({
      'segmentLoop': true,
      'repeatAll': true,
    });

    await AppConfig.loadFromPrefs();

    expect(AppConfig.playWholeClip, isTrue);
    expect(AppConfig.loopSegment, isTrue);

    // 다시 적을 때도 같은 키를 쓴다.
    AppConfig.playWholeClip = false;
    await AppConfig.saveToPrefs();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('segmentLoop'), isFalse);
    expect(prefs.getBool('repeatAll'), isTrue);
  });

  // 반복 726: 두 칸의 그림과 설명(`index == 0`이면 따라 말하기 것)을 `!=`로
  // 바꿔도 통과했다. 그러면 '따라 말하기' 칸에 헤드폰 그림과 '여러 번 들어요'
  // 설명이, '반복 듣기' 칸에 말하는 그림이 붙는다.
  testWidgets('두 방식 칸은 이름에 맞는 그림과 설명을 단다', (tester) async {
    tester.view.physicalSize = const Size(440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: const LearningHubScreen(),
    ));
    await tester.pump();

    Finder card(String title) => find
        .ancestor(of: find.text(title), matching: find.byType(Column))
        .first;
    Finder inCard(String title, Finder what) =>
        find.descendant(of: card(title), matching: what);

    expect(inCard('따라 말하기', find.byIcon(Icons.record_voice_over_rounded)),
        findsOneWidget);
    expect(
        inCard('따라 말하기', find.text('듣고 내 목소리로\n소리 내어 연습해요')), findsOneWidget);
    expect(
        inCard('반복 듣기', find.byIcon(Icons.headphones_rounded)), findsOneWidget);
    expect(inCard('반복 듣기', find.text('좋아하는 구간을\n여러 번 들어요')), findsOneWidget);
  });
}
