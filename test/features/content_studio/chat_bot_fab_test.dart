// 콘텐츠 스튜디오의 챗봇 단추(정리 잡 반복 497).
//
// 37줄이 한 줄도 안 돌았다. 단추는 1.5초마다 1.0~1.05배로 숨 쉬듯 커졌다
// 작아지고, 누르면 챗봇 창을 연다. 스튜디오가 넘긴 '탭으로 보내기'
// (onTriggerAction)를 창까지 그대로 넘겨야, 대본 추천에서 '추가하기'를
// 눌렀을 때 음성 탭으로 글이 간다. 단추가 사라질 때 움직임도 멈춘다.
//
// 실행: flutter test test/features/content_studio/chat_bot_fab_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_text.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_fab.dart';
import 'package:parrokit/features/content-studio/hub/presentation/content_studio_hub_screen.dart';
import 'package:provider/provider.dart';

/// [reply]가 있으면 그것으로 답하고, 없으면 끝내 답하지 않는 서버.
class _Repo implements AiChatRepository {
  AiChatMessage? reply;

  @override
  Future<AiChatMessage> sendMessage(
      String text, List<AiChatMessage> history, String m, String mode) {
    if (reply != null) return Future.value(reply);
    return Completer<AiChatMessage>().future;
  }

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async => (usedToday: 0, dailyLimit: 30, remainingToday: 30);
}

void main() {
  late _Repo repo;
  late List<(int, Map<String, dynamic>?)> triggered;

  setUp(() {
    repo = _Repo();
    triggered = [];
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: ChangeNotifierProvider.value(
        value: provider,
        child: Scaffold(
          body: Center(
            child: ChatBotFab(
                onTriggerAction: (tab, data) => triggered.add((tab, data))),
          ),
        ),
      ),
    ));
  }

  double scale(WidgetTester tester) => tester
      .widget<Transform>(find
          .descendant(
              of: find.byType(ChatBotFab), matching: find.byType(Transform))
          .first)
      .transform
      .getMaxScaleOnAxis();

  testWidgets('1.5초에 걸쳐 1.0에서 1.05배로 커졌다가 다시 작아진다', (tester) async {
    await pump(tester);
    expect(scale(tester), closeTo(1.0, 1e-9));
    await tester.pump(const Duration(milliseconds: 750));
    final mid = scale(tester);
    expect(mid, greaterThan(1.0));
    expect(mid, lessThan(1.05));
    await tester.pump(const Duration(milliseconds: 750));
    expect(scale(tester), closeTo(1.05, 1e-6));
    // 거꾸로 돌아온다(reverse). 처음으로 되감기지 않는다.
    await tester.pump(const Duration(milliseconds: 750));
    expect(scale(tester), closeTo(mid, 1e-6));
    await tester.pump(const Duration(milliseconds: 750));
    expect(scale(tester), closeTo(1.0, 1e-6));
  });

  // 단추 자리가 화면마다 바뀐 것으로 알려지면, 제작 화면에 있는 내내 화면
  // 읽기에 새 소식이 쉬지 않고 간다(12-26).
  testWidgets('커졌다 작아져도 화면 읽기가 아는 자리는 그대로다', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    SemanticsNode button() =>
        tester.getSemantics(find.bySemanticsLabel('챗봇 열기'));
    final before = button().rect;
    final place = button().transform;
    await tester.pump(const Duration(milliseconds: 1400));
    expect(scale(tester), greaterThan(1.04));
    expect(button().rect, before);
    expect(button().transform, place);
    expect(button().getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('움직임을 줄여 둔 폰에서는 움직이지 않는다', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pump(tester);
    await tester.pumpAndSettle();
    expect(scale(tester), 1.0);
  });

  testWidgets('단추가 사라지면 움직임도 멈춘다', (tester) async {
    await pump(tester);
    await tester.pump(const Duration(milliseconds: 300));
    // 멈추지 않으면 '움직이는 Ticker가 남은 채 버려졌다'로 터진다.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('누르면 챗봇 창(입력칸)이 열리고, 써 준 글을 골라 음성 탭으로 보낸다', (tester) async {
    await pump(tester);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byIcon(Icons.smart_toy_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TextField), findsOneWidget);

    repo.reply = const AiChatMessage(
      text: '이렇게 써 보세요',
      isUser: false,
      actionType: chatActionScriptRecommendation,
      actionData: {
        'scripts': ['Hello there!', 'Nice to meet you.']
      },
    );
    await tester.enterText(find.byType(TextField), '대본 추천해 줘');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(chatBotUseScriptLabel));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Hello there!'));
    await tester.tap(find.text('Nice to meet you.'));
    await tester.pump();
    await tester.tap(find.text('넣기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(triggered, hasLength(1));
    expect(triggered.single.$1, ContentStudioHubScreen.voiceTab);
    expect(triggered.single.$2, {'text': 'Nice to meet you.'});
    expect(find.byType(TextField), findsNothing, reason: '챗봇 창도 닫힌다');
  });
}
