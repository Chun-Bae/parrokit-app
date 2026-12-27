// 챗봇 Provider: 답에 실린 할 일(모드 전환·안내·추천)과 실패 말(정리 잡 반복 248).
//
// 기존 `chat_bot_provider_test.dart`는 새 대화·사용량만 봤다. 답의 `actionType`에
// 따라 모드를 바꾸고 추천을 꺼내는 길은 테스트가 없었다. 깨지면 추천 단추가
// 조용히 안 뜬다.
//
// - 빈 말은 보내지 않는다
// - change_mode: 대상 모드로 바꾸고 답 말풍선에도 그 모드를 단다
// - ask_routing: 안내 대기 표시, 한 번 꺼내면 내려간다
// - script_recommendation: 답에 실린 글을 `scripts`로 꺼낸다(말풍선 단추가 쓴다)
// - video_prompt_recommendation: `recommendations`(빈 쌍은 버림), 없으면
//   `scripts`·`prompts`를 짝지음(프롬프트가 없으면 대본을 프롬프트로, 짧은 쪽까지)
// - 실패: 서버가 한국어로 준 말이 있으면 그 말, 없거나 영어 원문이면 정해 둔 말
//
// 실행: flutter test test/features/content_studio/chat_bot_provider_actions_test.dart
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/network_error.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/repositories/ai_chat_repository.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/usecases/send_chat_message_usecase.dart';
import 'package:parrokit/features/content-studio/chat-bot/presentation/chat_bot_provider.dart';

class _Repo implements AiChatRepository {
  _Repo(this.answer);
  final Future<AiChatMessage> Function() answer;
  final sent = <(String, int, String, String)>[];

  @override
  Future<AiChatMessage> sendMessage(String text, List<AiChatMessage> history,
      String model, String chatbotMode) {
    sent.add((text, history.length, model, chatbotMode));
    return answer();
  }

  @override
  Future<({int usedToday, int dailyLimit, int remainingToday})>
      fetchUsage() async => (usedToday: 0, dailyLimit: 30, remainingToday: 30);
}

AiChatMessage _ai(String? action, [Map<String, dynamic>? data]) =>
    AiChatMessage(
        text: '답', isUser: false, actionType: action, actionData: data);

void main() {
  Future<(ChatBotProvider, _Repo)> send(AiChatMessage answer,
      {String text = '안녕', bool videoEnabled = true}) async {
    final repo = _Repo(() async => answer);
    final p = ChatBotProvider(
        useCase: SendChatMessageUseCase(repo), videoEnabled: videoEnabled);
    await p.sendMessage(text);
    return (p, repo);
  }

  test('빈 말은 보내지 않는다', () async {
    final (p, repo) = await send(_ai(null), text: '  ');
    expect(repo.sent, isEmpty);
    expect(p.messages, hasLength(1));
  });

  test('보낼 때 그 전 대화·고른 모델·모드를 싣는다', () async {
    final repo = _Repo(() async => _ai(null));
    final p = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
    p.updateSelectedModel('gemini-x');
    p.updateChatbotMode('tts');
    await p.sendMessage('안녕');
    expect(repo.sent.single, ('안녕', 1, 'gemini-x', 'tts'));
    expect(p.messages.map((m) => m.isUser), [false, true, false]);
  });

  group('모드 전환', () {
    test('대상 모드로 바꾸고 답에도 그 모드를 단다', () async {
      final (p, _) =
          await send(_ai(chatActionChangeMode, {'targetMode': 'video'}));
      expect(p.chatbotMode, 'video');
      expect(p.messages.first.chatbotMode, 'video');
      // 사용자 말은 보낸 때의 모드 그대로.
      expect(p.messages[1].chatbotMode, 'general');
    });

    test('대상이 없으면 그대로', () async {
      final (p, _) = await send(_ai(chatActionChangeMode, {}));
      expect(p.chatbotMode, 'general');
    });

    // 모드는 change_mode일 때만 바꾼다. `actionType == change_mode &&
    // actionData != null`을 `||`로 바꿔도 통과했다(정리 잡 반복 669) - 그러면
    // 다른 할 일에 targetMode가 실려도 모드가 바뀌고, 데이터 없는 change_mode는
    // `actionData!`에서 넘어져 실패 말이 뜬다.
    test('다른 할 일에 대상 모드가 실려도 바꾸지 않는다', () async {
      final (p, _) =
          await send(_ai(chatActionTtsTrigger, {'targetMode': 'video'}));
      expect(p.chatbotMode, 'general');
    });

    test('데이터 없는 모드 전환은 그대로 두고 넘어지지 않는다', () async {
      final (p, _) = await send(_ai(chatActionChangeMode));
      expect(p.chatbotMode, 'general');
      expect(p.messages.first.text, '답');
    });
  });

  test('안내 대기는 한 번 꺼내면 내려간다', () async {
    final (p, _) = await send(_ai(chatActionAskRouting));
    expect(p.hasPendingRouting, isTrue);
    var notified = 0;
    p.addListener(() => notified++);
    p.consumePendingRouting();
    p.consumePendingRouting();
    expect(p.hasPendingRouting, isFalse);
    expect(notified, 1);
  });

  group('써 준 글', () {
    test('scripts 목록을, 없으면 text 하나를 꺼낸다', () async {
      final (p, _) = await send(_ai(chatActionScriptRecommendation, {
        'scripts': ['a', 2, ' ']
      }));
      expect(p.messages.first.scripts, ['a', '2']);
      expect(
          _ai(chatActionScriptRecommendation, {'text': '하나'}).scripts, ['하나']);
    });

    test('글이 없거나 다른 할 일이면 비어 있다', () {
      expect(_ai(chatActionScriptRecommendation, {}).scripts, isEmpty);
      expect(_ai(chatActionScriptRecommendation).scripts, isEmpty);
      expect(
          _ai(chatActionTtsTrigger, {
            'scripts': ['a']
          }).scripts,
          isEmpty);
    });
  });

  group('영상 추천', () {
    test('recommendations 쌍을 다듬고 빈 쌍은 버린다', () async {
      final (p, _) = await send(_ai(chatActionVideoPromptRecommendation, {
        'recommendations': [
          {'script': ' 안녕 ', 'prompt': ' 바다 '},
          {'script': '', 'prompt': ' '},
          {'script': '대본만'},
          // 대본 칸이 없는 쌍(정리 잡 반복 863). 프롬프트만 빠진 쌍은 봤지만 대본만
          // 빠진 쌍은 없어서, `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면
          // 대본 없는 추천에 'x'라는 대본이 붙어 그대로 영상 만들기로 넘어간다.
          {'prompt': '프롬프트만'},
          'not a map',
        ]
      }));
      expect(p.pendingVideoRecommendations, [
        {'script': '안녕', 'prompt': '바다'},
        {'script': '대본만', 'prompt': ''},
        {'script': '', 'prompt': '프롬프트만'},
      ]);
      p.consumeVideoRecommendations();
      expect(p.pendingVideoRecommendations, isNull);
    });

    test('쌍이 없으면 scripts·prompts를 짧은 쪽까지 짝짓는다', () async {
      final (p, _) = await send(_ai(chatActionVideoPromptRecommendation, {
        'scripts': ['a', 'b', 'c'],
        'prompts': ['p1', 'p2'],
      }));
      expect(p.pendingVideoRecommendations, [
        {'script': 'a', 'prompt': 'p1'},
        {'script': 'b', 'prompt': 'p2'},
      ]);
    });

    test('프롬프트가 없으면 대본을 프롬프트로', () async {
      final (p, _) = await send(_ai(chatActionVideoPromptRecommendation, {
        'scripts': ['a'],
        'prompts': [],
      }));
      expect(p.pendingVideoRecommendations, [
        {'script': 'a', 'prompt': 'a'},
      ]);
    });

    // 짝 중 한쪽만 비어도 버리지 않는다(`script.isNotEmpty || prompt.isNotEmpty`).
    // `&&`로 바꿔도 통과했다(정리 잡 반복 669).
    test('짝짓기에서 한쪽만 빈 쌍은 남기고 둘 다 빈 쌍만 버린다', () async {
      final (p, _) = await send(_ai(chatActionVideoPromptRecommendation, {
        'scripts': ['a', '', ''],
        'prompts': ['', 'p', ''],
      }));
      expect(p.pendingVideoRecommendations, [
        {'script': 'a', 'prompt': ''},
        {'script': '', 'prompt': 'p'},
      ]);
    });

    test('쓸 것이 없으면 빈 목록', () async {
      final (p, _) = await send(_ai(chatActionVideoPromptRecommendation, {
        'recommendations': [],
      }));
      expect(p.pendingVideoRecommendations, isEmpty);
    });
  });

  test('다른 할 일은 추천·안내를 남기지 않는다', () async {
    final (p, _) = await send(_ai(chatActionTtsTrigger, {
      'scripts': ['a']
    }));
    expect(p.hasPendingRouting, isFalse);
    expect(p.pendingVideoRecommendations, isNull);
    expect(p.isTyping, isFalse);
  });

  group('실패', () {
    Future<ChatBotProvider> fail(Object error) async {
      final repo = _Repo(() async => throw error);
      final p = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
      await p.sendMessage('안녕');
      return p;
    }

    test('오늘 횟수를 다 썼으면 서버 말을 적고, 답으로 치지 않는다', () async {
      final p = await fail(FirebaseFunctionsException(
          code: 'resource-exhausted', message: '오늘은 다 썼어요.'));
      expect(p.messages.first.text, '오늘은 다 썼어요.');
      expect(p.messages.first.isUser, isFalse);
      expect(p.messages.first.failed, isTrue);
      expect(p.usedUp, isTrue);
      expect(p.usedChatsToday, 30);
      expect(p.isTyping, isFalse);
    });

    // 서버 주소와 프로젝트 이름이 든 영어 오류가 말풍선에 그대로 떴다(12-26).
    test('영어 원문은 보이지 않는다', () async {
      final p = await fail(FirebaseFunctionsException(
          code: 'aborted',
          message: 'UNKNOWN: Error fetching from https://example.com/v1: '
              '[404 Not Found] Publisher model was not found'));
      expect(p.messages.first.text, chatBotAnswerFailedMessage);
      expect(p.messages.first.failed, isTrue);
    });

    test('인터넷이 끊겼으면 그렇게 말한다', () async {
      final p = await fail(FirebaseFunctionsException(
          code: 'unavailable', message: 'UNAVAILABLE'));
      expect(p.messages.first.text, offlineMessage);
    });

    test('다시 보내면 같은 물음이 한 번만 남고 답이 붙는다', () async {
      var broken = true;
      final repo =
          _Repo(() async => broken ? throw StateError('x') : _ai(null));
      final p = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
      await p.sendMessage('안녕');
      broken = false;
      await p.retry(p.messages.first);
      expect(repo.sent.map((s) => s.$1), ['안녕', '안녕']);
      expect(p.messages.map((m) => m.isUser), [false, true, false]);
      expect(p.messages.first.text, '답');
    });

    test('못 받은 답과 그 물음은 다음에 지난 대화로 보내지 않는다', () async {
      var broken = false;
      final repo =
          _Repo(() async => broken ? throw StateError('x') : _ai(null));
      final p = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
      await p.sendMessage('하나'); // 앞선 말: 인사
      broken = true;
      await p.sendMessage('둘'); // 앞선 말: 인사·하나·답
      broken = false;
      await p.sendMessage('셋'); // '둘'과 못 받은 답은 빠진다
      expect(repo.sent.map((s) => s.$2), [1, 3, 3]);
    });

    test('서버 말이 비었거나 다른 오류면 정해 둔 말', () async {
      expect(
          (await fail(
                  FirebaseFunctionsException(code: 'internal', message: ' ')))
              .messages
              .first
              .text,
          chatBotAnswerFailedMessage);
      expect((await fail(StateError('boom'))).messages.first.text,
          chatBotAnswerFailedMessage);
    });
  });

  // 앞 물음을 모르는 답이 뒤섞여 온다.
  test('답을 기다리는 동안에는 또 보내지 않는다', () async {
    final answer = Completer<AiChatMessage>();
    final repo = _Repo(() => answer.future);
    final p = ChatBotProvider(useCase: SendChatMessageUseCase(repo));
    final first = p.sendMessage('하나');
    await p.sendMessage('둘');
    expect(repo.sent, hasLength(1));
    answer.complete(_ai(null));
    await first;
    expect(p.isTyping, isFalse);
  });

  // 답을 받아 두고 제작 화면을 나갔다 오면 대화가 다 사라졌다(12-26).
  test('앱이 켜져 있는 동안 같은 계정이면 대화를 이어 쓴다', () {
    addTearDown(ChatBotProvider.forgetKept);
    final mine = ChatBotProvider.keptFor('a')..draft = '적다 만 말';
    expect(ChatBotProvider.keptFor('a'), same(mine));
    final other = ChatBotProvider.keptFor('b');
    expect(other, isNot(same(mine)));
    expect(other.draft, isEmpty);
    expect(ChatBotProvider.keptFor('a'), isNot(same(mine)));
  });

  group('영상 만들기를 숨긴 동안', () {
    test('영상 모드로 가지 않고 고르는 창·장면 창도 안 띄운다', () async {
      for (final answer in [
        _ai(chatActionChangeMode, {'targetMode': 'video'}),
        _ai(chatActionAskRouting),
        _ai(chatActionVideoPromptRecommendation, {
          'scripts': ['a']
        }),
      ]) {
        final (p, _) = await send(answer, videoEnabled: false);
        expect(p.chatbotMode, 'general');
        expect(p.hasPendingRouting, isFalse);
        expect(p.pendingVideoRecommendations, isNull);
        expect(p.messages.first.text, '답');
      }
    });
  });

  test('모델·모드는 바뀔 때만 알린다', () {
    final p = ChatBotProvider(
        useCase: SendChatMessageUseCase(_Repo(() async => _ai(null))));
    var notified = 0;
    p.addListener(() => notified++);
    p.updateSelectedModel(p.selectedModel);
    p.updateChatbotMode(p.chatbotMode);
    expect(notified, 0);
    p.updateSelectedModel('m');
    p.updateChatbotMode('tts');
    expect(notified, 2);
  });
}
