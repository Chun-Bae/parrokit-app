// 제작 화면 아래의 탭 전환 단추: 클립 · 음성 (· 영상)
// (정리 잡 반복 388).
//
// 제작 화면의 탭을 바꾸는 유일한 단추다. 선택 표시의 자리 셈
// (`studioSwitchIndicatorX`)은 `studio_switch_indicator_test`가 묶고 있지만
// 단추 자체는 화면 테스트가 없었다 — 누른 칸과 다른 탭이 열리거나, 영상 탭을
// 숨겼는데 칸이 셋으로 그려져도 조용하다.
//
// 이 단추는 탭 자리를 숫자 0·1·2로 적고 있었다(허브가 끌어다 쓰는 위젯이라
// `ContentStudioHubScreen.clipTab`을 쓸 수 없었다). 자리를 `studio_tab_names`로
// 옮겨 허브와 같은 이름을 쓰게 했다.
//
// 실행: flutter test test/features/content_studio/studio_switch_fab_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/core/shared/theme/app_tokens.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';
import 'package:parrokit/features/content-studio/hub/presentation/studio_tab_names.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart';
import 'package:parrokit/features/home/dashboard/presentation/widgets/dashboard_studio_switch_fab.dart';

void main() {
  // 영상 탭은 꺼져 있을 수 있다(2026-11-14). 깃발을 그대로 읽어 견준다.
  final names = [
    studioClipTabName,
    studioVoiceTabName,
    if (kVideoStudioEnabled) studioVideoTabName,
  ];

  /// 칸이 열어야 하는 탭. 허브가 쓰는 이름으로 적는다.
  const tabOf = {
    studioClipTabName: ContentStudioHubScreen.clipTab,
    studioVoiceTabName: ContentStudioHubScreen.voiceTab,
    studioVideoTabName: ContentStudioHubScreen.videoTab,
  };

  Future<List<int>> open(WidgetTester tester, int selected) async {
    final changed = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: DashboardStudioSwitchFab(
            selectedIndex: selected,
            onSelectedIndexChanged: changed.add,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return changed;
  }

  Color? textColor(WidgetTester tester, String name) =>
      tester.widget<Text>(find.text(name)).style?.color;

  Color? iconColor(WidgetTester tester, String name) => tester
      .widget<Icon>(find.descendant(
          of: find.ancestor(
              of: find.text(name), matching: find.byType(InkWell)),
          matching: find.byType(Icon)))
      .color;

  testWidgets('칸은 보이는 탭만큼이고 왼쪽부터 클립 · 음성 순이다', (tester) async {
    await open(tester, 0);

    for (final name in names) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text(studioVideoTabName),
        kVideoStudioEnabled ? findsOneWidget : findsNothing);
    expect(find.byType(InkWell), findsNWidgets(names.length));
    final xs = [for (final name in names) tester.getCenter(find.text(name)).dx];
    expect(xs, orderedEquals([...xs]..sort()));
  });

  for (var i = 0; i < names.length; i++) {
    testWidgets('${names[i]} 칸을 누르면 허브의 그 탭을 열라고 알린다', (tester) async {
      // 다른 칸이 골라진 상태에서 누른다.
      final changed = await open(tester, i == 0 ? 1 : 0);
      await tester.tap(find.text(names[i]));

      expect(changed, [tabOf[names[i]]]);
    });

    testWidgets('${names[i]} 탭이 열려 있으면 그 칸만 주 색이고 선택 표시가 그 아래에 있다',
        (tester) async {
      await open(tester, tabOf[names[i]]!);
      final context = tester.element(find.byType(DashboardStudioSwitchFab));
      final primary = context.tokens.primary;
      final dim = context.tokens.textSecondary;

      for (var j = 0; j < names.length; j++) {
        expect(textColor(tester, names[j]), j == i ? primary : dim,
            reason: names[j]);
        expect(iconColor(tester, names[j]), j == i ? primary : dim,
            reason: names[j]);
      }

      // 선택 표시는 칸 하나 너비이고, 고른 칸의 이름을 품는다.
      final box = find.byType(FractionallySizedBox);
      expect(tester.widget<FractionallySizedBox>(box).widthFactor,
          1 / names.length);
      expect(
          tester.getRect(box).contains(tester.getCenter(find.text(names[i]))),
          isTrue);
      expect(tester.widget<AnimatedAlign>(find.byType(AnimatedAlign)).alignment,
          Alignment(studioSwitchIndicatorX(count: names.length, index: i), 0));
    });
  }

  testWidgets('이미 열려 있는 탭의 칸을 눌러도 알린다(거르는 것은 받는 쪽 몫)', (tester) async {
    final changed = await open(tester, 1);
    await tester.tap(find.text(names[1]));

    expect(changed, [1]);
  });

  test('탭 자리는 허브와 전환 단추가 같은 값을 쓴다', () {
    expect(ContentStudioHubScreen.clipTab, studioClipTab);
    expect(ContentStudioHubScreen.voiceTab, studioVoiceTab);
    expect(ContentStudioHubScreen.videoTab, studioVideoTab);
    expect({studioClipTab, studioVoiceTab, studioVideoTab}, {0, 1, 2});
  });

  // 제작 화면의 탭을 그리는 곳(탭 이름을 쓰는 파일)은 자리를 숫자로 적지 않는다.
  test('제작 탭을 그리는 곳에 숫자로 적은 탭 자리가 없다', () {
    final digit = RegExp(r'(selectedIndex\s*==\s*\d|_handleTap\(\s*\d)');
    final drawsTabs = RegExp(r'studio(Clip|Voice|Video)TabName');
    final offenders = <String>[];
    var checked = 0;
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final code = entity
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      if (!drawsTabs.hasMatch(code)) continue;
      checked++;
      if (digit.hasMatch(code)) offenders.add(entity.path);
    }
    expect(checked, greaterThanOrEqualTo(3));
    expect(offenders, isEmpty);
  });

  // 전에는 늘 312라, 옆에 챗봇 단추가 붙는 음성 만들기 화면에서 너비 360dp 폰이면
  // 한 줄이 화면보다 넓어져 챗봇 단추가 오른쪽 밖으로 잘렸다(손님 눈 목록 13 '기',
  // 12-24 에뮬레이터).
  group('좁은 화면', () {
    const neighbour = ValueKey('neighbour');

    Future<void> at(WidgetTester tester, double width,
        {double scale = 1.0}) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: DashboardStudioSwitchFab(
                    selectedIndex: 1,
                    onSelectedIndexChanged: (_) {},
                  ),
                ),
                const SizedBox(width: 8),
                const SizedBox(key: neighbour, width: 56, height: 56),
              ],
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('옆 단추와 함께 화면 안에 들어가게 줄어든다', (tester) async {
      await at(tester, 360);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(DashboardStudioSwitchFab));
      final next = tester.getRect(find.byKey(neighbour));
      expect(bar.left, greaterThanOrEqualTo(12));
      expect(next.right, lessThanOrEqualTo(360 - 12));
      expect(bar.width, lessThan(studioSwitchMaxWidth));
    });

    testWidgets('아주 좁고 글씨가 커도 넘치지 않고 이름이 칸 안에 있다', (tester) async {
      await at(tester, 320, scale: 1.3);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(DashboardStudioSwitchFab));
      for (final name in names) {
        final text = tester.getRect(find.text(name));
        expect(text.left, greaterThanOrEqualTo(bar.left), reason: name);
        expect(text.right, lessThanOrEqualTo(bar.right), reason: name);
      }
      expect(tester.getRect(find.byKey(neighbour)).right,
          lessThanOrEqualTo(320 - 12));
    });

    testWidgets('넓으면 전처럼 312다', (tester) async {
      await at(tester, 800);
      expect(tester.getSize(find.byType(DashboardStudioSwitchFab)).width,
          studioSwitchMaxWidth);
    });
  });
}
