// 챗봇이 추천한 스크립트·장면을 골라 제작 화면에 넣는 창 둘
// (정리 잡 반복 386).
//
// 고른 것을 **어느 탭에 무엇으로** 넣을지 여기서 정한다. 화면 테스트가 없었고,
// 스크립트 창은 음성 탭을 숫자 `1`로 적고 있었다(옆의 장면 창과 말풍선은
// `ContentStudioHubScreen.voiceTab`·`videoTab`으로 적는다). 탭 순서가 바뀌면
// 고른 스크립트가 엉뚱한 탭으로 간다. 지키는 테스트는 파일 둘만 이름으로
// 보고 있어서 이 창을 놓쳤다.
//
// 실행: flutter test test/features/content_studio/chat_recommendation_sheets_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/script_recommendation_sheet.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/video_prompt_recommendation_sheet.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';

typedef _Action = (int tab, Map<String, dynamic>? data);

void main() {
  /// 허브 위에 챗봇 패널을 올리고, 패널에서 추천 창을 띄운다.
  Future<List<_Action>> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context,
            void Function(int, Map<String, dynamic>?) onAction)
        show,
  ) async {
    tester.view.physicalSize = const Size(440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final actions = <_Action>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(children: [
            const Text('허브'),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: Column(children: [
                    const Text('챗봇 패널'),
                    TextButton(
                      onPressed: () => show(
                          context, (tab, data) => actions.add((tab, data))),
                      child: const Text('추천 보기'),
                    ),
                  ]),
                ),
              )),
              child: const Text('챗봇 열기'),
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.text('챗봇 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('추천 보기'));
    await tester.pumpAndSettle();
    return actions;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  /// 고른 표시(●)가 붙은 줄이 위에서 몇째인가.
  int chosenRow(WidgetTester tester) {
    final ys = [
      for (final icon in [
        ...find.byIcon(Icons.radio_button_checked).evaluate(),
        ...find.byIcon(Icons.radio_button_unchecked).evaluate(),
      ])
        tester.getCenter(find.byWidget(icon.widget)).dy
    ]..sort();
    expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    return ys
        .indexOf(tester.getCenter(find.byIcon(Icons.radio_button_checked)).dy);
  }

  group('글 고르기', () {
    const scripts = ['Good morning.', 'How are you?', 'See you later.'];
    const title = '어떤 글을 넣을까요?';

    Future<List<String?>> openScripts(WidgetTester tester,
        {List<String> list = scripts}) async {
      final picked = <String?>[];
      await open(tester, (context, _) async {
        picked.add(await showScriptRecommendationSheet(context, list));
      });
      return picked;
    }

    int checked(WidgetTester tester) =>
        find.byIcon(Icons.check_box_rounded).evaluate().length;

    testWidgets('추천이 하나도 없으면 창을 띄우지 않는다', (tester) async {
      expect(await openScripts(tester, list: const []), [null]);
      expect(find.text(title), findsNothing);
    });

    testWidgets('다 보이고 첫 줄이 골라져 있다', (tester) async {
      await openScripts(tester);
      expect(find.text(title), findsOneWidget);
      for (final script in scripts) {
        expect(find.text(script), findsOneWidget);
      }
      expect(checked(tester), 1);
      expect(find.text('13 / 240자'), findsOneWidget);
    });

    // 여러 사람의 대화는 한 사람의 말이 한 줄로 나뉘어 온다(12-26).
    testWidgets('여러 줄을 고르면 누른 순서와 상관없이 차례대로 잇는다', (tester) async {
      final picked = await openScripts(tester);
      await tapText(tester, scripts[2]);
      await tapText(tester, scripts[0]);
      await tapText(tester, scripts[1]);
      expect(checked(tester), 2);
      await tapText(tester, '넣기');
      expect(picked, ['How are you?\nSee you later.']);
      expect(find.text('챗봇 패널'), findsOneWidget);
    });

    testWidgets('하나도 안 고르거나 240자를 넘으면 넣을 수 없다', (tester) async {
      final picked = await openScripts(tester, list: ['a' * 200, 'b' * 60]);
      await tapText(tester, 'b' * 60);
      expect(find.text('261 / 240자'), findsOneWidget);
      await tapText(tester, '넣기');
      await tapText(tester, 'b' * 60);
      await tapText(tester, 'a' * 200);
      await tapText(tester, '넣기');
      expect(picked, isEmpty);
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('취소하면 아무것도 안 돌려준다', (tester) async {
      final picked = await openScripts(tester);
      await tapText(tester, '취소');
      expect(picked, [null]);
      expect(find.text(title), findsNothing);
    });
  });

  group('스크립트와 장면 한 쌍 고르기', () {
    const pairs = [
      {'script': 'A cat sleeps.', 'prompt': 'a cat on a sofa'},
      {'script': 'Rain falls.', 'prompt': 'rainy street at night'},
    ];
    const title = '추천 스크립트와 장면이 한 쌍으로 나왔어요';

    Future<List<_Action>> openPairs(WidgetTester tester,
            {List<Map<String, String>> list = pairs}) =>
        open(
            tester,
            (context, onAction) => showVideoPromptRecommendationSheet(context,
                recommendations: list, onTriggerAction: onAction));

    testWidgets('추천이 하나도 없으면 창을 띄우지 않는다', (tester) async {
      await openPairs(tester, list: const []);

      expect(find.text(title), findsNothing);
      expect(find.text('챗봇 패널'), findsOneWidget);
    });

    testWidgets('세트마다 번호·스크립트·장면이 보이고 첫 세트가 골라져 있다', (tester) async {
      await openPairs(tester);

      expect(find.text(title), findsOneWidget);
      expect(find.text('추천 세트 1'), findsOneWidget);
      expect(find.text('추천 세트 2'), findsOneWidget);
      for (final pair in pairs) {
        expect(find.text(pair['script']!), findsOneWidget);
        expect(find.text(pair['prompt']!), findsOneWidget);
      }
      expect(chosenRow(tester), 0);
    });

    testWidgets('한 쌍 넣기를 누르면 고른 세트를 영상 탭에 넣으라고 알리고, 창과 챗봇 패널을 닫는다',
        (tester) async {
      final actions = await openPairs(tester);
      await tapText(tester, '추천 세트 2');
      expect(chosenRow(tester), 1);
      await tapText(tester, '한 쌍 넣기');

      expect(actions, hasLength(1));
      expect(actions.single.$1, ContentStudioHubScreen.videoTab);
      expect(actions.single.$2,
          {'script': 'Rain falls.', 'prompt': 'rainy street at night'});
      expect(find.text(title), findsNothing);
      expect(find.text('챗봇 패널'), findsNothing);
      expect(find.text('허브'), findsOneWidget);
    });

    testWidgets('고르지 않고 넣으면 첫 세트가 들어간다', (tester) async {
      final actions = await openPairs(tester);
      await tapText(tester, '한 쌍 넣기');

      expect(actions.single.$2,
          {'script': 'A cat sleeps.', 'prompt': 'a cat on a sofa'});
    });

    testWidgets('닫기를 누르면 아무것도 넣지 않고 창만 닫힌다', (tester) async {
      final actions = await openPairs(tester);
      await tapText(tester, '닫기');

      expect(actions, isEmpty);
      expect(find.text(title), findsNothing);
      expect(find.text('챗봇 패널'), findsOneWidget);
    });

    testWidgets('한쪽이 빠진 세트는 빈 글로 넣는다', (tester) async {
      final actions = await openPairs(tester, list: const [
        {'script': 'Only words.'}
      ]);
      await tapText(tester, '한 쌍 넣기');

      expect(actions.single.$2, {'script': 'Only words.', 'prompt': ''});
    });
  });

  // 음성 탭은 1, 영상 탭은 2다. 숫자로 적으면 탭 순서가 바뀔 때 조용히 틀린다.
  test('넣을 탭을 숫자로 적은 곳이 lib에 없다', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final code = entity
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      if (RegExp(r'onTriggerAction(\?\.call|!)?\(\s*\d').hasMatch(code)) {
        offenders.add(entity.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
