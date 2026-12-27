// 챗봇 말풍선의 동작 단추: 음성 만들기 · 영상 만들기 · 한 쌍 추가하기
// (정리 잡 반복 393).
//
// 챗봇이 '이 글로 음성을 만들까요?'라고 답하면 말풍선에 단추가 붙는다. 누르면
// **어느 탭에 무엇을** 넣을지 알리고 챗봇 창을 닫는다. 답에 실려 오는 모양이
// 여러 가지라(쌍의 목록, 스크립트·장면 목록 둘, 그냥 그대로) 갈래가 많은데
// 한 줄도 안 돌고 있었다.
//
// 실행: flutter test test/features/content_studio/chat_bubble_action_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_text.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bubble.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';

typedef _Action = (int tab, Map<String, dynamic>? data);

void main() {
  const voiceLabel = '음성 만들기';
  const videoLabel = '영상 만들기';
  const pairLabel = '한 쌍 추가하기';

  /// 허브 위에 챗봇 창을 올리고 그 안에 말풍선을 둔다.
  Future<({List<_Action> actions, List<String> notices})> open(
    WidgetTester tester,
    AiChatMessage message, {
    bool withRoute = true,
    bool videoEnabled = true,
    VoidCallback? onRetry,
  }) async {
    final actions = <_Action>[];
    final notices = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Builder(
        builder: (context) => Scaffold(
          body: Column(children: [
            const Text('허브'),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  body: Column(children: [
                    const Text('챗봇 창'),
                    ChatBubble(
                      message: message,
                      onTriggerAction: withRoute
                          ? (tab, data) => actions.add((tab, data))
                          : null,
                      onNotice: notices.add,
                      onRetry: onRetry,
                      videoEnabled: videoEnabled,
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
    return (actions: actions, notices: notices);
  }

  AiChatMessage bot(String? actionType, [Map<String, dynamic>? data]) =>
      AiChatMessage(
        text: '이렇게 해 볼까요?',
        isUser: false,
        actionType: actionType,
        actionData: data,
      );

  Future<void> tapLabel(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('할 일이 없는 답에는 단추가 없다', (tester) async {
    await open(tester, bot(null));

    for (final label in [voiceLabel, videoLabel, pairLabel]) {
      expect(find.text(label), findsNothing);
    }
  });

  testWidgets('음성을 만들자는 답은 음성 탭에 그 내용을 넣으라고 알리고 챗봇 창을 닫는다', (tester) async {
    final data = {'text': 'Good morning.'};
    final result = await open(tester, bot(chatActionTtsTrigger, data));
    expect(find.text(voiceLabel), findsOneWidget);
    expect(find.byIcon(Icons.audiotrack_rounded), findsOneWidget);

    await tapLabel(tester, voiceLabel);

    expect(result.actions, hasLength(1));
    expect(result.actions.single.$1, ContentStudioHubScreen.voiceTab);
    expect(result.actions.single.$2, same(data));
    expect(find.text('챗봇 창'), findsNothing);
    expect(find.text('허브'), findsOneWidget);
    expect(result.notices, isEmpty);
  });

  testWidgets('영상 만들기를 숨긴 동안에는 영상으로 가는 단추가 없다', (tester) async {
    for (final action in [
      chatActionVideoTrigger,
      chatActionVideoPromptRecommendation,
    ]) {
      await open(tester, bot(action, {'prompt': 'a cat'}), videoEnabled: false);
      expect(find.text(videoLabel), findsNothing);
      expect(find.text(pairLabel), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // 전에는 답이 오자마자 고르는 창이 답을 덮었고, 닫으면 다시 열 길이 없었다.
  testWidgets('써 준 글이 하나면 단추 한 번으로 음성 만들기에 들어간다', (tester) async {
    final result = await open(
        tester,
        bot(chatActionScriptRecommendation, {
          'scripts': [' Good morning. ']
        }));
    await tapLabel(tester, chatBotUseScriptLabel);
    expect(result.actions.single.$1, ContentStudioHubScreen.voiceTab);
    expect(result.actions.single.$2, {'text': 'Good morning.'});
    expect(find.text('챗봇 창'), findsNothing);
  });

  testWidgets('여럿이면 골라 넣고, 그만두면 답으로 돌아와 다시 고를 수 있다', (tester) async {
    final result = await open(
        tester,
        bot(chatActionScriptRecommendation, {
          'scripts': ['Hi, what can I get you?', 'A latte, please.', 'Sure.']
        }));
    await tapLabel(tester, chatBotUseScriptLabel);
    await tapLabel(tester, '취소');
    expect(result.actions, isEmpty);
    expect(find.text('챗봇 창'), findsOneWidget);

    await tapLabel(tester, chatBotUseScriptLabel);
    await tapLabel(tester, 'A latte, please.');
    await tapLabel(tester, '넣기');
    expect(result.actions.single.$2,
        {'text': 'Hi, what can I get you?\nA latte, please.'});
    expect(find.text('챗봇 창'), findsNothing);
  });

  testWidgets('답을 못 받은 말에는 다시 보내기가 있다', (tester) async {
    var retried = 0;
    await open(tester, bot(null), onRetry: () => retried++);
    await tapLabel(tester, chatBotRetryLabel);
    expect(retried, 1);
  });

  testWidgets('영상을 만들자는 답은 영상 탭에 그 내용을 넣으라고 알린다', (tester) async {
    final data = {'prompt': 'a cat on a sofa'};
    final result = await open(tester, bot(chatActionVideoTrigger, data));
    expect(find.byIcon(Icons.videocam_rounded), findsOneWidget);

    await tapLabel(tester, videoLabel);

    expect(result.actions.single.$1, ContentStudioHubScreen.videoTab);
    expect(result.actions.single.$2, same(data));
    expect(find.text('챗봇 창'), findsNothing);
  });

  group('스크립트와 장면을 한 쌍으로 추천한 답', () {
    Future<_Action> tapPair(
        WidgetTester tester, Map<String, dynamic>? data) async {
      final result =
          await open(tester, bot(chatActionVideoPromptRecommendation, data));
      await tapLabel(tester, pairLabel);
      expect(find.text('챗봇 창'), findsNothing);
      return result.actions.single;
    }

    testWidgets('쌍의 목록이 오면 첫 쌍을 영상 탭에 넣는다', (tester) async {
      final action = await tapPair(tester, {
        'recommendations': [
          {'script': 'A cat sleeps.', 'prompt': 'a cat on a sofa'},
          {'script': 'Rain falls.', 'prompt': 'rainy street'},
        ],
      });

      expect(action.$1, ContentStudioHubScreen.videoTab);
      expect(
          action.$2, {'script': 'A cat sleeps.', 'prompt': 'a cat on a sofa'});
    });

    testWidgets('첫 쌍에 한쪽이 빠졌으면 빈 글로 넣는다', (tester) async {
      final action = await tapPair(tester, {
        'recommendations': [
          {'script': 'Only words.'},
        ],
      });

      expect(action.$2, {'script': 'Only words.', 'prompt': ''});
    });

    // 대본 쪽이 빠진 첫 쌍(정리 잡 반복 864). 위 테스트는 장면만 빠뜨려서, 대본의
    // `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 영상 탭 대본 칸에 'x'가 찬다.
    testWidgets('첫 쌍에 대본이 빠졌으면 대본을 빈 글로 넣는다', (tester) async {
      final action = await tapPair(tester, {
        'recommendations': [
          {'prompt': 'only a scene'},
        ],
      });

      expect(action.$2, {'script': '', 'prompt': 'only a scene'});
    });

    testWidgets('목록의 첫 것이 쌍 모양이 아니면 받은 그대로 넘긴다', (tester) async {
      final data = {
        'recommendations': ['그냥 글'],
      };
      final action = await tapPair(tester, data);

      expect(action.$2, same(data));
    });

    testWidgets('스크립트 목록과 장면 목록이 따로 오면 첫 것끼리 짝짓는다', (tester) async {
      final action = await tapPair(tester, {
        'scripts': ['A cat sleeps.', 'Rain falls.'],
        'prompts': ['a cat on a sofa', 'rainy street'],
      });

      expect(
          action.$2, {'script': 'A cat sleeps.', 'prompt': 'a cat on a sofa'});
    });

    testWidgets('쌍의 목록이 비었으면 따로 온 목록을 본다', (tester) async {
      final action = await tapPair(tester, {
        'recommendations': <dynamic>[],
        'scripts': ['One.'],
        'prompts': ['one scene'],
      });

      expect(action.$2, {'script': 'One.', 'prompt': 'one scene'});
    });

    testWidgets('한쪽 목록이 비었으면 받은 그대로 넘긴다', (tester) async {
      final data = {
        'scripts': ['One.'],
        'prompts': <dynamic>[],
      };
      final action = await tapPair(tester, data);

      expect(action.$2, same(data));
    });

    testWidgets('실려 온 것이 없어도 영상 탭으로는 간다', (tester) async {
      final action = await tapPair(tester, null);

      expect(action.$1, ContentStudioHubScreen.videoTab);
      expect(action.$2, isNull);
    });
  });

  testWidgets('갈 길이 없는 자리에서는 단추를 두지 않는다', (tester) async {
    await open(tester, bot(chatActionTtsTrigger, {'text': 'x'}),
        withRoute: false);

    expect(find.text(voiceLabel), findsNothing);
    expect(find.text('챗봇 창'), findsOneWidget);
  });

  testWidgets('내가 한 말에는 단추가 붙지 않는다', (tester) async {
    await open(
        tester,
        const AiChatMessage(
          text: '음성으로 만들어 줘',
          isUser: true,
          actionType: chatActionTtsTrigger,
        ));

    expect(find.text('음성으로 만들어 줘'), findsOneWidget);
    expect(find.text(voiceLabel), findsNothing);
  });
}
