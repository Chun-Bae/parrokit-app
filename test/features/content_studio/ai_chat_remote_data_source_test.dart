// 챗봇 요청 길(정리 잡 반복 209, `ai_chat_remote_data_source` 커버리지 0 / 38줄).
//
// 하루 횟수가 깎이는 길이다. 대화 기록을 시간순으로 뒤집고 **첫 사용자 말 앞의 모델 말
// (첫 인사)을 뺀다** - Gemini는 대화가 사용자로 시작해야 한다. 답의 행동 종류마다 추천 글을
// 꺼낸다(영상 추천은 recommendations의 첫 prompt, 없으면 prompts의 첫 것).
// 반복 209에서 서버 함수를 받게 했다(기본값은 그대로).
//
// 실행: flutter test test/features/content_studio/ai_chat_remote_data_source_test.dart
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/chat-bot/data/data_sources/ai_chat_remote_data_source.dart';
import 'package:parrokit/features/content-studio/chat-bot/domain/entities/ai_chat_message.dart';

class _Functions extends Fake implements FirebaseFunctions {
  final sent = <String, Map<String, dynamic>>{};
  Map<String, dynamic> reply = {};

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) =>
      _Callable(this, name);
}

class _Callable extends Fake implements HttpsCallable {
  _Callable(this.functions, this.name);
  final _Functions functions;
  final String name;

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    functions.sent[name] =
        parameters == null ? {} : Map<String, dynamic>.from(parameters as Map);
    final Object data = name == 'getChatbotUsage'
        ? {'usedToday': 2, 'dailyLimit': 30, 'remainingToday': 28}
        : functions.reply;
    return _Result<T>(data as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

AiChatMessage _msg(String text, {required bool user}) =>
    AiChatMessage(text: text, isUser: user);

void main() {
  late _Functions functions;
  late AiChatRemoteDataSource source;

  setUp(() {
    functions = _Functions();
    source = AiChatRemoteDataSource(functions: functions);
  });

  Future<Map<String, dynamic>> send(
          {List<AiChatMessage> history = const [],
          Map<String, dynamic>? reply}) =>
      (() {
        functions.reply = reply ?? {'reply': 'ok'};
        return source.sendMessage('지금 말', history, 'gemini', 'video');
      })();

  test('기록은 시간순으로, 첫 사용자 말 앞의 모델 말(첫 인사)은 뺀다', () async {
    // 화면 목록은 새것이 앞이다.
    await send(history: [
      _msg('답2', user: false),
      _msg('질문2', user: true),
      _msg('답1', user: false),
      _msg('질문1', user: true),
      _msg('어서 오세요', user: false),
    ]);
    final sent = functions.sent['generateChatbotResponse']!;
    expect(sent['message'], '지금 말');
    expect(sent['model'], 'gemini');
    expect(sent['chatbotMode'], 'video');
    // 없으면 서버가 옛 앱으로 보고 창을 여는 답을 안 보낸다(12-26).
    expect(sent['opensSheets'], true);
    expect(sent['history'], [
      {'role': 'user', 'text': '질문1'},
      {'role': 'model', 'text': '답1'},
      {'role': 'user', 'text': '질문2'},
      {'role': 'model', 'text': '답2'},
    ]);
  });

  test('사용자 말이 없으면 기록을 하나도 안 보낸다', () async {
    await send(history: [_msg('어서 오세요', user: false)]);
    expect(functions.sent['generateChatbotResponse']!['history'], isEmpty);
  });

  group('추천 글 꺼내기', () {
    Future<String?> pick(String type, Map<String, dynamic> data) async =>
        (await send(reply: {
          'reply': 'r',
          'actionType': type,
          'actionData': data
        }))['recommendedPrompt'] as String?;

    test('행동 종류마다 제 칸에서', () async {
      expect(await pick(chatActionVideoTrigger, {'prompt': 'p'}), 'p');
      expect(await pick(chatActionTtsTrigger, {'text': 't'}), 't');
      expect(await pick(chatActionScriptRecommendation, {'text': 's'}), 's');
      expect(await pick(chatActionChangeMode, {'text': 'x'}), isNull);
    });

    test('영상 추천은 recommendations의 첫 prompt, 없으면 prompts의 첫 것', () async {
      expect(
          await pick(chatActionVideoPromptRecommendation, {
            'recommendations': [
              {'prompt': 'a'},
              {'prompt': 'b'},
            ],
            'prompts': ['c'],
          }),
          'a');
      expect(
          await pick(chatActionVideoPromptRecommendation, {
            'recommendations': [],
            'prompts': ['c', 'd']
          }),
          'c');
      expect(
          await pick(chatActionVideoPromptRecommendation, {
            'recommendations': ['not a map'],
            'prompts': ['c']
          }),
          'c');
      expect(await pick(chatActionVideoPromptRecommendation, {}), isNull);
    });
  });

  test('답을 화면 꼴로 옮기고 행동 자료가 없으면 null', () async {
    final out = await send(reply: {
      'reply': '안녕',
      'actionType': chatActionNone,
      'remainingToday': 9,
      'dailyLimit': 30,
    });
    expect(out['text'], '안녕');
    expect(out['actionType'], chatActionNone);
    expect(out['actionData'], isNull);
    expect(out['remainingToday'], 9);
    expect(out['dailyLimit'], 30);
    expect((await send(reply: {}))['text'], '', reason: '답이 없으면 빈 글');
  });

  test('사용량만 묻기', () async {
    expect(await source.fetchUsage(),
        {'usedToday': 2, 'dailyLimit': 30, 'remainingToday': 28});
    expect(functions.sent['getChatbotUsage'], isEmpty);
  });
}
