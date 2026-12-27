// 음성 만들기 요청 길(정리 잡 반복 207, `tts_remote_data_source` 커버리지 0 / 47줄).
//
// 패롯이 깎이는 길이다. 같은 청(글·언어·목소리·설정)이면 받아 둔 파일을 쓰고, 없으면
// 서버에 부른다. 서버가 깎게 할 때는(serverCharge) 같은 청에 **같은 요청 id**를 다시
// 보내 두 번 깎이지 않게 한다(6차 반복 56). 반복 207에서 서버 함수를 받게 했다(기본값은
// 그대로) - 전에는 `FirebaseFunctions.instance`를 직접 불러 테스트를 못 했다.
//
// 실행: flutter test test/features/content_studio/tts_remote_data_source_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/features/content-studio/tts/data/data_sources/tts_remote_data_source.dart';
import 'package:parrokit/features/content-studio/tts/domain/repositories/tts_generation_repository.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.tmp);
  final String tmp;
  @override
  Future<String?> getTemporaryPath() async => tmp;
}

class _Functions extends Fake implements FirebaseFunctions {
  final sent = <String, List<Map<String, dynamic>>>{};
  Object? error;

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
    (functions.sent[name] ??= []).add(
        parameters == null ? {} : Map<String, dynamic>.from(parameters as Map));
    if (functions.error != null) throw functions.error!;
    final Object data = switch (name) {
      'generateTts' => {
          'audioBase64': base64Encode(utf8.encode('voice')),
          'chargedParrots': 2,
        },
      _ => {
          'voices': [
            {'name': 'v1'},
          ],
        },
    };
    return _Result<T>(data as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

void main() {
  late Directory tmp;
  late _Functions functions;
  late TtsRemoteDataSource source;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('tts_remote');
    PathProviderPlatform.instance = _PathProvider(tmp.path);
    functions = _Functions();
    source = TtsRemoteDataSource(functions: functions);
  });

  tearDown(() => tmp.delete(recursive: true));

  List<Map<String, dynamic>> calls() => functions.sent['generateTts'] ?? [];

  test('받아 둔 것이 없으면 부르고 파일로 남긴다, 깎인 패롯을 알린다', () async {
    int? charged;
    final path = await source.generateTts(
      text: 'hello',
      language: 'en-US',
      voiceId: 'v',
      speakingRate: 1.2,
      serverCharge: true,
      onCharged: (n) => charged = n,
    );
    expect(await File(path).readAsString(), 'voice');
    expect(path, endsWith('.mp3'), reason: '구글 음성은 mp3');
    expect(charged, 2);
    final sent = calls().single;
    expect(sent['text'], 'hello');
    expect(sent['voiceId'], 'v');
    expect(sent['speakingRate'], 1.2);
    expect(sent.containsKey('modelId'), isFalse, reason: '없는 칸은 안 싣는다');
    // 반복 732: 높낮이도 없으면 안 싣고(`pitch != null`), 있으면 그대로 싣는다.
    expect(sent.containsKey('pitch'), isFalse);
    expect(sent['serverCharge'], isTrue);
    expect(
        RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(sent['requestId'] as String),
        isTrue);
  });

  test('같은 청은 받아 둔 파일을 쓰고 다시 부르지 않는다(안 깎인다)', () async {
    final first = await source.generateTts(text: 'hi', language: 'en');
    final second = await source.generateTts(text: 'hi', language: 'en');
    expect(second, first);
    expect(calls(), hasLength(1));
  });

  // 폰이 꽉 차 반쯤 적힌 음성이 남으면, 다음에 '이미 만든 음성'으로 읽혀 패롯을 낸
  // 소리가 잘린 채 나왔다('마3', 12-26).
  test('적다 실패하면 남기지 않고, 다시 누르면 같은 요청 id로 끝까지 받는다', () async {
    final probe = await source.generateTts(text: 'hi', language: 'en');
    File(probe).deleteSync();
    functions.sent.clear();
    // 적을 자리를 막는다.
    final block = Directory('$probe.part')..createSync();
    await expectLater(
        source.generateTts(text: 'hi', language: 'en', serverCharge: true),
        throwsA(isA<FileSystemException>()));
    expect(File(probe).existsSync(), isFalse);

    block.deleteSync();
    final path = await source.generateTts(
        text: 'hi', language: 'en', serverCharge: true);
    expect(File(path).readAsStringSync(), 'voice');
    expect(calls(), hasLength(2));
    expect(calls()[0]['requestId'], calls()[1]['requestId']);
  });

  test('설정이 하나라도 다르면 다른 파일', () async {
    final a = await source.generateTts(text: 'hi', language: 'en');
    final b = await source.generateTts(text: 'hi', language: 'en', pitch: 1.0);
    final c = await source.generateTts(
        text: 'hi', language: 'en', provider: TtsProviderType.elevenlabs);
    expect({a, b, c}, hasLength(3));
    expect(c, endsWith('.wav'));
    expect(calls(), hasLength(3));
    expect(calls()[1]['pitch'], 1.0);
  });

  test('서버가 안 깎으면 serverCharge·요청 id를 안 싣는다', () async {
    await source.generateTts(text: 'hi', language: 'en');
    expect(calls().single.containsKey('serverCharge'), isFalse);
    expect(calls().single.containsKey('requestId'), isFalse);
  });

  test('실패한 뒤 같은 청을 다시 누르면 같은 요청 id(두 번 안 깎인다)', () async {
    functions.error = Exception('timeout');
    await expectLater(
        source.generateTts(text: 'hi', language: 'en', serverCharge: true),
        throwsException);
    functions.error = null;
    await source.generateTts(text: 'hi', language: 'en', serverCharge: true);
    expect(calls()[0]['requestId'], calls()[1]['requestId']);
  });

  test('끝난 뒤 다시 만들어야 하면 새 요청 id', () async {
    final path = await source.generateTts(
        text: 'hi', language: 'en', serverCharge: true);
    await File(path).delete();
    await source.generateTts(text: 'hi', language: 'en', serverCharge: true);
    expect(calls()[0]['requestId'], isNot(calls()[1]['requestId']));
  });

  test('비어 있는 받아 둔 파일은 없는 것으로 보고 다시 만든다', () async {
    final path = await source.generateTts(text: 'hi', language: 'en');
    await File(path).writeAsBytes([]);
    await source.generateTts(text: 'hi', language: 'en');
    expect(calls(), hasLength(2));
    expect(await File(path).readAsString(), 'voice');
  });

  test('목소리 목록은 그대로 풀어 준다', () async {
    expect(await source.listVoices('ko-KR'), [
      {'name': 'v1'}
    ]);
    expect(functions.sent['listTtsVoices']!.single, {'languageCode': 'ko-KR'});
    expect(await source.listElevenLabsVoices(), [
      {'name': 'v1'}
    ]);
  });
}
