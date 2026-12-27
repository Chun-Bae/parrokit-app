// 만들기 도우미(챗봇) 시트에서 말 보내기(정리 잡 반복 470).
//
// 시트를 여는 것·모델 고르기는 묶여 있었지만(`chat_bot_model_sheet_test`),
// **적어서 보내는 길**(`_handleSend`·글이 있는지 보기)과 열 때 실어 온 첫
// 말을 보내는 길이 한 줄도 안 돌았다. 깨지면 빈칸이 보내지거나, 보낸 뒤에도
// 글이 칸에 남아 두 번 보내거나, 다른 화면에서 실어 온 첫 말이 안 간다.
//
// 실행: flutter test test/features/content_studio/chat_bot_sheet_send_test.dart
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:parrokit/core/shared/theme/app_theme.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_text.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/widgets/chat_bot_sheet.dart';
import 'package:parrokit/features/content-studio/video/domain/models/video_generation_models.dart'
    show kVideoStudioEnabled;

/// 보낸 말만 적고 답은 끝내 주지 않는 서버. [reply]가 있으면 그것으로 답한다.
class _Repo implements AiChatRepository {
  final sent = <String>[];
  AiChatMessage? reply;
  Object? failure;

  /// 오늘 남은 횟수와, 횟수를 못 읽는 경우.
  int left = 30;
  Object? usageFailure;

  @override
  Future<AiChatMessage> sendMessage(
      String text, List<AiChatMessage> history, String m, String mode) {
    sent.add(text);
    if (failure != null) return Future.error(failure!);
    if (reply != null) return Future.value(reply);
    return Completer<AiChatMessage>().future;
  }

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async {
    if (usageFailure != null) throw usageFailure!;
    return (usedToday: 30 - left, dailyLimit: 30, remainingToday: left);
  }
}

void main() {
  late _Repo repo;

  setUp(() => repo = _Repo());

  Future<ChatBotProvider> open(WidgetTester tester,
      {String? initialMessage,
      bool videoEnabled = false,
      ChatBotProvider? kept}) async {
    final provider = kept ??
        ChatBotProvider(
            useCase: SendChatMessageUseCase(repo), videoEnabled: videoEnabled);
    // 메뉴가 입력칸 위로 펼쳐진다. 기본 높이(600)면 아래 항목이 밖으로 나간다.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: ChangeNotifierProvider.value(
        value: provider,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    showChatBotSheet(context, initialMessage: initialMessage),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    // 첫 말을 보내면 '답 만드는 중' 줄이 끝없이 움직여 pumpAndSettle이 안
    // 끝난다. 시트가 다 올라올 만큼만 흘린다.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return provider;
  }

  Finder field() => find.byType(TextField);
  String typed(WidgetTester tester) =>
      tester.widget<TextField>(field()).controller!.text;

  testWidgets('적고 보내기를 누르면 그 말을 보내고 칸을 비운다', (tester) async {
    await open(tester);
    await tester.enterText(field(), '자기소개 대본 만들어 줘');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(repo.sent, ['자기소개 대본 만들어 줘']);
    expect(typed(tester), isEmpty, reason: '두 번 보내지 않게 비운다');
  });

  testWidgets('자판의 보내기(제출)로도 같은 길로 보낸다', (tester) async {
    await open(tester);
    await tester.enterText(field(), '영어 인사말');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();

    expect(repo.sent, ['영어 인사말']);
    expect(typed(tester), isEmpty);
  });

  testWidgets('빈칸·공백뿐이면 보내지 않고 칸도 그대로 둔다', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.enterText(field(), '   ');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(repo.sent, isEmpty);
    expect(typed(tester), '   ');
  });

  group('오늘 횟수를 다 썼으면(너3, 12-27)', () {
    testWidgets('맨 위에 그렇게 적고, 적은 물음은 보내지 않고 남겨 둔다', (tester) async {
      repo.left = 0;
      await open(tester);
      expect(find.text(chatBotUsedUpText(30)), findsOneWidget);

      await tester.enterText(field(), '길게 적은 물음');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(repo.sent, isEmpty);
      expect(typed(tester), '길게 적은 물음');
    });

    testWidgets('날이 바뀌어 횟수가 돌아왔으면 그대로 보내진다', (tester) async {
      repo.left = 0;
      await open(tester);
      await tester.enterText(field(), '새날의 물음');
      repo.left = 30;
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(repo.sent, ['새날의 물음']);
      expect(typed(tester), isEmpty);
    });

    testWidgets('횟수를 다시 못 읽으면 막지 않고 서버의 말을 따른다', (tester) async {
      repo.left = 0;
      await open(tester);
      repo.usageFailure = Exception('끊김');
      await tester.enterText(field(), '물음');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(repo.sent, ['물음']);
    });

    testWidgets('보기로 적어 둔 물음도 보내지 않는다', (tester) async {
      repo.left = 0;
      await open(tester);
      await tester.tap(find.text('자동 자막은 얼마예요?'));
      await tester.pump();
      expect(repo.sent, isEmpty);
    });

    testWidgets('보내고서야 알았으면 다시 보내기가 없다가, 횟수가 돌아오면 생긴다', (tester) async {
      final provider = await open(tester);
      repo.failure = FirebaseFunctionsException(
          code: 'resource-exhausted', message: '오늘은 다 썼어요.');
      await tester.enterText(field(), '물음');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('오늘은 다 썼어요.'), findsOneWidget);
      expect(find.text(chatBotRetryLabel), findsNothing);
      expect(find.text(chatBotUsedUpText(30)), findsOneWidget);

      await provider.fetchDailyUsage();
      await tester.pumpAndSettle();
      expect(find.text(chatBotRetryLabel), findsOneWidget);
    });
  });

  testWidgets('열 때 실어 온 첫 말은 앞뒤 공백을 떼고 한 번 보낸다', (tester) async {
    await open(tester, initialMessage: '  이 영상 자막 만들어 줘 ');
    expect(repo.sent, ['이 영상 자막 만들어 줘']);
  });

  testWidgets('실어 온 첫 말이 공백뿐이면 보내지 않는다', (tester) async {
    await open(tester, initialMessage: '  ');
    expect(repo.sent, isEmpty);
  });

  // 입력칸 왼쪽 메뉴: 대화 초기화와 모드 바꾸기(정리 잡 반복 471).
  group('메뉴', () {
    Future<void> pick(WidgetTester tester, String label) async {
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('모드를 고르면 그 모드로 바뀌고, 메뉴에서 그 줄에 체크가 붙는다', (tester) async {
      final provider = await open(tester);
      expect(provider.chatbotMode, chatBotGeneralMode);

      await pick(tester, '음성 전문가 모드');
      expect(provider.chatbotMode, chatBotTtsMode);

      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      Finder checkIn(String label) => find.descendant(
          of: find
              .ancestor(of: find.text(label), matching: find.byType(Row))
              .first,
          matching: find.byIcon(Icons.check_rounded));
      expect(checkIn('음성 전문가 모드'), findsOneWidget);
      expect(checkIn('일반 안내 모드'), findsNothing);

      await tester.tap(find.text('일반 안내 모드'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(provider.chatbotMode, chatBotGeneralMode);
    });

    // 영상 만들기를 숨긴 동안(kVideoStudioEnabled가 꺼짐) 영상 모드도 숨긴다.
    // 골라도 영상 화면으로 갈 수 없다(5차).
    testWidgets('지금 동작: 영상 만들기가 꺼져 있으면 영상 모드 줄이 없다', (tester) async {
      expect(kVideoStudioEnabled, isFalse);
      await open(tester);
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('대화 초기화'), findsOneWidget);
      expect(find.text('일반 안내 모드'), findsOneWidget);
      expect(find.text('음성 전문가 모드'), findsOneWidget);
      expect(find.text('영상 만들기 도우미'), findsNothing);
    });

    testWidgets('대화 초기화는 인사만 남기고 일반 모드로 돌린다', (tester) async {
      final provider = await open(tester);
      await pick(tester, '음성 전문가 모드');
      await tester.enterText(field(), '첫 질문');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump();
      expect(provider.messages.length, greaterThan(1));

      await pick(tester, '대화 초기화');
      expect(provider.chatbotMode, chatBotGeneralMode);
      expect(provider.messages.map((m) => m.text),
          [chatBotGreeting(chatBotGeneralMode)]);
    });
  });

  // 답에 '대본 추천'·'어디로 갈지 묻기'가 실려 오면 시트가 그 창을 한 번
  // 띄우고 기다리던 표시를 치운다(정리 잡 반복 472). 창 자체는
  // chat_recommendation_sheets_test·chat_routing_sheet_test가 본다.
  group('답에 실려 온 일', () {
    Future<ChatBotProvider> ask(
        WidgetTester tester, AiChatMessage reply) async {
      repo.reply = reply;
      final provider = await open(tester, videoEnabled: true);
      await tester.enterText(field(), '도와줘');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pump(); // 답을 받는다
      await tester.pump(); // 그린 뒤 창을 띄운다
      await tester.pump(const Duration(seconds: 1));
      return provider;
    }

    // 창이 바로 뜨면 방금 온 답을 덮는다. 말풍선 단추로 연다(12-26).
    testWidgets('써 준 글이 있어도 창이 답을 덮지 않는다', (tester) async {
      await ask(
          tester,
          const AiChatMessage(
            text: '이렇게 써 보세요',
            isUser: false,
            actionType: chatActionScriptRecommendation,
            actionData: {
              'scripts': ['Hello there!', 'Nice to meet you.']
            },
          ));
      expect(find.text('이렇게 써 보세요'), findsOneWidget);
      expect(find.text('어떤 글을 넣을까요?'), findsNothing);
    });

    testWidgets('어디로 갈지 묻기면 갈 곳 고르기 창을 띄우고 기다림을 치운다', (tester) async {
      final provider = await ask(
          tester,
          const AiChatMessage(
            text: '무엇을 만들까요?',
            isUser: false,
            actionType: chatActionAskRouting,
          ));
      expect(find.text('🎙️ 음성 만들기 요청'), findsOneWidget);
      expect(provider.hasPendingRouting, isFalse);
    });

    testWidgets('실려 온 일이 없으면 아무 창도 띄우지 않는다', (tester) async {
      await ask(tester, const AiChatMessage(text: '안녕하세요', isUser: false));
      expect(find.text('어떤 글을 넣을까요?'), findsNothing);
      expect(find.text('🎙️ 음성 만들기 요청'), findsNothing);
      expect(find.text('안녕하세요'), findsOneWidget);
    });
  });

  // 반복 727: 글이 있는지 바뀔 때만 다시 그린다(`hasText != _hasText`).
  // `==`로 바꿔도 통과했다. 그러면 적어도 보내기 단추가 켜진 모양(흰 그림·
  // 색 동그라미)으로 바뀌지 않는다.
  testWidgets('적으면 보내기 단추가 켜진 모양이 되고, 보내서 비우면 돌아온다', (tester) async {
    await open(tester);
    Color? sendColor() =>
        tester.widget<Icon>(find.byIcon(Icons.send_rounded)).color;
    expect(sendColor(), isNot(Colors.white));

    await tester.enterText(field(), '안녕');
    await tester.pump();
    expect(sendColor(), Colors.white);

    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    expect(sendColor(), isNot(Colors.white));
  });

  // 반복 727: 서버가 영상 추천을 실어 보내면 다음 프레임에 추천 시트를 띄우고
  // 비운다(`mounted && pendingVideoRecommendations != null`). `==`로 바꿔도
  // 통과했다. 그러면 추천이 와도 시트가 안 뜨고 계속 남아 있다.
  testWidgets('영상 추천이 오면 추천 시트를 띄우고 받은 추천은 비운다', (tester) async {
    repo.reply = const AiChatMessage(
      text: '이렇게 찍어 보세요',
      isUser: false,
      actionType: chatActionVideoPromptRecommendation,
      actionData: {
        'recommendations': [
          {'script': '대본 하나', 'prompt': '장면 하나'},
        ],
      },
    );
    final provider = await open(tester, videoEnabled: true);
    await tester.enterText(field(), '영상 추천해 줘');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(provider.pendingVideoRecommendations, isNull);
    expect(find.textContaining('대본 하나'), findsWidgets);
  });

  // '무엇이든 물어보세요'만 세 번 적혀 있어 무엇을 물을 수 있는지 몰랐다(12-26).
  testWidgets('처음에는 물어볼 만한 말이 단추로 있고, 물으면 사라진다', (tester) async {
    await open(tester);
    expect(find.text('카페에서 쓰는 영어 대화 써 줘'), findsOneWidget);
    await tester.tap(find.text('자동 자막은 얼마예요?'));
    await tester.pump();
    expect(repo.sent, ['자동 자막은 얼마예요?']);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('패롯이 안 든다고 적는다', (tester) async {
    await open(tester);
    expect(find.text('무료 · 오늘 0/30회 사용'), findsOneWidget);
  });

  testWidgets('답을 기다리는 동안 적은 말은 보내지 않고 칸에 남긴다', (tester) async {
    await open(tester);
    await tester.enterText(field(), '첫 질문');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.enterText(field(), '둘째 질문');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    expect(repo.sent, ['첫 질문']);
    expect(typed(tester), '둘째 질문');
  });

  testWidgets('적다 만 말은 시트를 닫았다 열어도 남는다', (tester) async {
    final provider = await open(tester);
    await tester.enterText(field(), '적다 만 말');
    await tester.tapAt(const Offset(400, 20));
    await tester.pumpAndSettle();
    expect(field(), findsNothing);
    await open(tester, kept: provider);
    expect(typed(tester), '적다 만 말');
  });

  testWidgets('답을 못 받으면 다시 보내기로 같은 말을 보낸다', (tester) async {
    repo.failure = StateError('x');
    await open(tester);
    await tester.enterText(field(), '첫 질문');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.text(chatBotAnswerFailedMessage), findsOneWidget);

    repo
      ..failure = null
      ..reply = const AiChatMessage(text: '답이에요', isUser: false);
    await tester.tap(find.text(chatBotRetryLabel));
    await tester.pump();
    await tester.pump();
    expect(repo.sent, ['첫 질문', '첫 질문']);
    expect(find.text('답이에요'), findsOneWidget);
    expect(find.text('첫 질문'), findsOneWidget);
    expect(find.text(chatBotRetryLabel), findsNothing);
  });
}
