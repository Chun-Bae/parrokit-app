// 하루 사용량 응답 칸: 앱이 읽는 이름을 서버가 돌려주는가(정리 잡 반복 180).
//
// 문장 도우미(`suggestSentenceInfo`)와 챗봇(`generateChatbotResponse`·
// `getChatbotUsage`)은 응답에 '오늘 남은 횟수·하루 한도'를 싣는다. 앱은 칸
// 이름을 손으로 적어 읽고, 못 읽으면 **지난 값이나 기본값을 그대로 둔다** - 이름이
// 어긋나면 남은 횟수가 줄지 않는 것처럼 보이는데 아무도 안 깨진다. 서버와
// 맞추는 테스트가 없었다. 챗봇 기본값 30도 서버 상수와 따로 적혀 있었다.
//
// 실행: flutter test test/core/content/usage_response_field_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/chat-bot/data/repositories/ai_chat_repository_impl.dart';

const _assistApp = 'lib/core/content/cloud_sentence_assist.dart';
const _chatSource =
    'lib/features/content-studio/chat-bot/data/data_sources/ai_chat_remote_data_source.dart';
const _chatRepository =
    'lib/features/content-studio/chat-bot/data/repositories/ai_chat_repository_impl.dart';

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

/// 서버 파일에서 [function] 본문(다음 `export` 앞까지).
String _serverFunction(String path, String function) {
  final source = File(path).readAsStringSync();
  final at = source.indexOf('export const $function ');
  if (at < 0) throw StateError('$path에서 $function을 못 찾았다');
  final next = source.indexOf('\nexport ', at + 1);
  return source.substring(at, next < 0 ? source.length : next);
}

/// [body]가 [key] 칸을 돌려주는가(`key: …` 또는 줄인 꼴 `key,`).
bool _returns(String body, String key) =>
    RegExp('\\b$key\\s*[:,]').hasMatch(body);

/// [source]에서 `[receiver]['칸']`으로 읽는 칸 이름.
Set<String> _reads(String source, String receiver) => {
      for (final m
          in RegExp("\\b$receiver\\['([A-Za-z]+)'\\]").allMatches(source))
        m.group(1)!
    };

void main() {
  test('문장 도우미: 앱이 읽는 사용량 칸을 서버가 모두 돌려준다', () {
    // 사용량 칸만 본다(번역·발음 같은 결과 칸은 모델 출력이라 따로 묶여 있다).
    const usageKeys = {
      'remainingToday',
      'dailyLimit',
      'examplesRemainingToday',
      'exampleDailyLimit',
      'maxExamplesPerWord',
      'exampleCredits',
      'assistCredits',
      'maxTextLength',
    };
    final read = _reads(_code(_assistApp), 'map');
    expect(read, containsAll(usageKeys), reason: '앱이 이 칸들을 읽는다');
    final server = _serverFunction(
        'functions/src/sentenceAssist.ts', 'suggestSentenceInfo');
    for (final key in usageKeys) {
      expect(_returns(server, key), isTrue, reason: key);
    }
  });

  test('챗봇: 보낸 뒤 읽는 칸을 서버가 돌려준다', () {
    final read = _reads(_code(_chatSource), 'data');
    expect(read, containsAll(['reply', 'actionType', 'remainingToday']));
    final source = File('functions/src/contentStudioAi.ts').readAsStringSync();
    final server = _serverFunction(
        'functions/src/contentStudioAi.ts', 'generateChatbotResponse');
    // 답·행동 칸은 모델 출력(`...result`)이라 출력 스키마에 있고, 사용량 칸은
    // 함수가 덧붙인다.
    expect(server, contains('...result'));
    final schemaAt = source.indexOf('export const ChatbotOutputSchema');
    expect(schemaAt, greaterThan(-1));
    final schema = source.substring(schemaAt, source.indexOf('});', schemaAt));
    for (final key in read) {
      final inSchema = RegExp('\\b$key:\\s*z\\b').hasMatch(schema);
      expect(inSchema || _returns(server, key), isTrue, reason: key);
    }
    for (final key in ['remainingToday', 'dailyLimit']) {
      expect(_returns(server, key), isTrue, reason: key);
    }
  });

  test('챗봇: 사용량만 물을 때 읽는 칸을 서버가 돌려준다', () {
    final source = _code(_chatRepository);
    final at = source.indexOf('fetchUsage() async');
    expect(at, greaterThan(-1));
    final read = _reads(source.substring(at), 'response');
    expect(read, {'usedToday', 'dailyLimit', 'remainingToday'});
    final server =
        _serverFunction('functions/src/contentStudioAi.ts', 'getChatbotUsage');
    for (final key in read) {
      expect(_returns(server, key), isTrue, reason: key);
    }
  });

  test('챗봇 기본 한도가 서버 상수와 같다', () {
    final server = File('functions/src/contentStudioAi.ts').readAsStringSync();
    final limit = RegExp(r'const CHATBOT_DAILY_LIMIT = (\d+);')
        .firstMatch(server)!
        .group(1)!;
    expect(chatbotDailyLimitFallback, int.parse(limit));
    // 손으로 적은 30이 남지 않았다.
    expect(_code(_chatRepository), isNot(contains('?? 30')));
  });

  // 이 검사의 꼴이 살아 있는지(반복 154·155의 교훈).
  test('위 검사가 칸 이름을 실제로 읽는다', () {
    expect(_returns('return {dailyLimit: 3}', 'dailyLimit'), isTrue);
    expect(_returns('return {...r, dailyLimit, x: 1}', 'dailyLimit'), isTrue);
    expect(_returns('return {dailyLimits: 3}', 'dailyLimit'), isFalse);
    expect(_reads("x = map['a'] + data['b']", 'map'), {'a'});
    final usage =
        _serverFunction('functions/src/contentStudioAi.ts', 'getChatbotUsage');
    expect(usage, isNot(contains('export const generateChatbotResponse')));
  });
}
