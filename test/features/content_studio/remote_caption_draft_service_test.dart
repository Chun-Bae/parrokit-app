// 자동 자막 요청 길(정리 잡 반복 206, `remote_caption_draft_service` 커버리지 0 / 73줄).
//
// 패롯이 깎이는 길이다. 파일을 `caption-inputs/{uid}/{요청 id}/`에 올리고, 서버에 '자막을
// 만든 뒤 깎으라'(serverCharge)와 요청 id를 보낸다. 서버는 같은 요청 id면 다시 깎지
// 않는다 - 그래서 **같은 파일을 다시 누르면 같은 id**, 끝나면 새 id(6차 반복 56).
// `ledger_request_id_reuse_test`는 소스 글자만 봤다. 여기서는 실제로 돌린다.
//
// 실행: flutter test test/features/content_studio/remote_caption_draft_service_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/features/content-studio/captioning/data/adapters/asr_engine.dart';
import 'package:parrokit/features/content-studio/captioning/data/constants/edit_strings.dart';
import 'package:parrokit/features/content-studio/captioning/data/services/remote_caption_draft_service.dart';
import 'package:parrokit/features/content-studio/captioning/domain/validators/clip_validator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'u1';
}

class _OtherUser extends Fake implements User {
  @override
  String get uid => 'u2';
}

class _Auth extends Fake implements FirebaseAuth {
  User? user = _User();
  @override
  User? get currentUser => user;
}

class _Storage implements UserFileStorage {
  final uploaded = <String>[];
  Object? error;
  @override
  Future<UploadedFile> uploadFile(File file,
      {required String path,
      String? contentType,
      void Function(int sent, int total)? onProgress}) async {
    if (error != null) throw error!;
    uploaded.add('$path $contentType');
    return UploadedFile(path: path, url: 'u', size: 1);
  }

  @override
  Future<UploadedFile> uploadBytes(Uint8List bytes,
          {required String path,
          String? contentType,
          void Function(int sent, int total)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<void> downloadToFile(
          {String? path,
          String? url,
          required File destination,
          void Function(int received, int total)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<bool> deleteQuietly({String? path, String? url}) =>
      throw UnimplementedError();
}

class _Functions extends Fake implements FirebaseFunctions {
  final sent = <Map<String, dynamic>>[];
  Object? error;
  Map<String, dynamic> answer = {
    'segments': [
      {
        'start': '00:00:01,000',
        'end': '00:00:02,000',
        'original': 'こんにちは',
        'pron': 'konnichiwa',
        'ko': '안녕'
      },
      'not a map',
    ],
    'chargedParrots': 3,
  };

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    expect(name, 'generateCaptions');
    return _Callable(this);
  }
}

class _Callable extends Fake implements HttpsCallable {
  _Callable(this.functions);
  final _Functions functions;
  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    functions.sent.add(Map<String, dynamic>.from(parameters as Map));
    if (functions.error != null) throw functions.error!;
    return _Result<T>(functions.answer as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

FirebaseFunctionsException _fnError(String code, String message) =>
    // ignore: invalid_use_of_protected_member
    FirebaseFunctionsException(code: code, message: message);

void main() {
  late Directory dir;
  late String wav;
  late _Auth auth;
  late _Storage storage;
  late _Functions functions;
  late RemoteCaptionDraftService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('caption_draft');
    wav = '${dir.path}/a.wav';
    await File(wav).writeAsBytes([1, 2, 3]);
    auth = _Auth();
    storage = _Storage();
    functions = _Functions();
    service = RemoteCaptionDraftService(
        engine: AsrEngine.whisper,
        auth: auth,
        storage: storage,
        functions: functions);
  });

  tearDown(() => dir.delete(recursive: true));

  Future<void> generate({String? path, int durationMs = 5000}) =>
      service.generate(filePath: path ?? wav, durationMs: durationMs);

  String requestIdOf(int call) => functions.sent[call]['requestId'] as String;

  test('올리고 → 서버가 깎게 하고 같은 요청 id를 실어 부른다 → 구간·깎인 패롯', () async {
    final progress = <String>[];
    final result = await service.generate(
        filePath: 'file://$wav',
        durationMs: 5000,
        onProgress: (_, __, m) => progress.add(m));
    final sent = functions.sent.single;
    final id = sent['requestId'] as String;
    expect(storage.uploaded.single,
        startsWith('caption-inputs/u1/$id/source.wav '));
    expect(sent['storagePath'], 'caption-inputs/u1/$id/source.wav');
    expect(sent['serverCharge'], isTrue);
    expect(sent['durationMs'], 5000);
    expect(sent['engine'], 'whisper');
    expect(RegExp(r'^[A-Za-z0-9_-]{8,64}$').hasMatch(id), isTrue,
        reason: '서버 requestIdOf가 받는 꼴');
    expect(progress, ['파일 업로드 중', EditStrings.sttRunningLabel]);
    expect(result.coinCost, 3);
    expect(result.segments.single.original, 'こんにちは', reason: '맵이 아닌 것은 건너뛴다');
    expect(result.segments.single.ko, '안녕');
    expect(File(wav).existsSync(), isTrue, reason: '원래 wav는 지우지 않는다');
  });

  // 칸이 빠진 구간(정리 잡 반복 858). 위 테스트는 다섯 칸을 다 채운 구간만 받아서,
  // 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 서버가 빼먹은 칸마다
  // 'x'가 들어가 자막 편집 화면에 엉뚱한 시각·글이 찬다.
  test('서버가 빼먹은 구간 칸은 빈 글로 받는다', () async {
    functions.answer = {
      'segments': [
        {'original': 'hi'},
        <String, Object>{},
      ],
      'chargedParrots': 1,
    };
    final segs =
        (await service.generate(filePath: wav, durationMs: 5000)).segments;
    expect(segs, hasLength(2));
    expect(segs.first.original, 'hi');
    expect([segs.first.start, segs.first.end, segs.first.pron, segs.first.ko],
        ['', '', '', '']);
    expect(segs.last.original, '');
  });

  test('실패한 뒤 같은 파일을 다시 누르면 같은 요청 id(두 번 안 깎인다)', () async {
    functions.error = _fnError('unavailable', 'INTERNAL');
    await expectLater(generate(), throwsA(isA<RemoteCaptionDraftException>()));
    functions.error = null;
    await generate();
    expect(requestIdOf(0), requestIdOf(1));
  });

  test('끝나면 다음 요청은 새 id, 다른 파일·다른 길이도 새 id', () async {
    await generate();
    await generate();
    expect(requestIdOf(0), isNot(requestIdOf(1)));

    functions.error = _fnError('unavailable', 'INTERNAL');
    await expectLater(generate(durationMs: 6000), throwsA(anything));
    await expectLater(generate(durationMs: 7000), throwsA(anything));
    expect(requestIdOf(2), isNot(requestIdOf(3)));
  });

  // 손님 눈 목록 30 '주2'(12-26): 자막을 만드는 동안 앱을 나갔는데 폰이 앱을 꺼
  // 버리면, 다시 열어 같은 영상에서 눌렀을 때 새 id가 나가 패롯이 또 깎였다.
  // 화면을 닫았다 다시 열어도 서비스를 새로 만들어 똑같았다.
  group('만드는 도중 앱이 꺼졌다 다시 켜졌다', () {
    RemoteCaptionDraftService afterRestart() => RemoteCaptionDraftService(
        engine: AsrEngine.whisper,
        auth: auth,
        storage: storage,
        functions: functions);

    test('같은 영상이면 같은 id로 다시 청하고, 받고 나면 새 id', () async {
      functions.error = _fnError('unavailable', 'INTERNAL');
      await expectLater(generate(), throwsA(anything));
      functions.error = null;

      service = afterRestart();
      await generate();
      expect(requestIdOf(1), requestIdOf(0));

      service = afterRestart();
      await generate();
      expect(requestIdOf(2), isNot(requestIdOf(0)));
    });

    test('다른 영상이나 다른 계정이면 새 id', () async {
      functions.error = _fnError('unavailable', 'INTERNAL');
      await expectLater(generate(), throwsA(anything));
      service = afterRestart();
      await expectLater(generate(durationMs: 6000), throwsA(anything));
      expect(requestIdOf(1), isNot(requestIdOf(0)));

      auth.user = _OtherUser();
      service = afterRestart();
      await expectLater(generate(durationMs: 6000), throwsA(anything));
      expect(requestIdOf(2), isNot(requestIdOf(1)));
    });

    test('서버가 못 한다고 답한 것은 이미 돌려줬으니 새 id', () async {
      functions.error = _fnError('invalid-argument', '30MB 이하만 돼요.');
      await expectLater(generate(), throwsA(anything));
      await expectLater(generate(), throwsA(anything));
      expect(requestIdOf(1), isNot(requestIdOf(0)));
    });

    test('적어 둔 것이 깨져 있어도 자막은 만든다', () async {
      SharedPreferences.setMockInitialValues(
          {'parrokit.caption.pending_request.v1.u1': '{깨짐'});
      await generate();
      expect(functions.sent, hasLength(1));
    });
  });

  test('올리기가 실패해도 같은 파일이면 다음에 같은 id', () async {
    storage.error = const UserFileStorageException('네트워크');
    await expectLater(
        generate(),
        throwsA(isA<RemoteCaptionDraftException>()
            .having((e) => e.message, 'message', '네트워크')));
    storage.error = null;
    await generate();
    expect(functions.sent, hasLength(1));
    expect(storage.uploaded.single, contains(requestIdOf(0)));
  });

  test('길이가 0이거나 한도를 넘으면 올리지도 부르지도 않는다', () async {
    await expectLater(generate(durationMs: 0), throwsArgumentError);
    await expectLater(generate(durationMs: ClipValidator.maxDurationMs + 1),
        throwsArgumentError);
    expect(storage.uploaded, isEmpty);
    expect(functions.sent, isEmpty);
  });

  // 한도와 꼭 같은 길이는 받는다(정리 잡 반복 939). 안내가 '3분 이하'인데 위 테스트는
  // 한도+1만 봐서 `>`를 `>=`로 바꿔도 통과했다 - 바뀌면 **꼭 3분짜리 영상이 '3분 이하만'
  // 안내와 함께 거절된다.**
  test('한도와 꼭 같은 길이는 올리고 부른다', () async {
    await generate(durationMs: ClipValidator.maxDurationMs);
    expect(functions.sent.single['durationMs'], ClipValidator.maxDurationMs);
  });

  // 정리 잡 반복 495: 고른 wav가 그새 없어졌으면 올리기 전에 멈춘다.
  test('wav 파일이 없으면 올리지도 부르지도 않고 까닭을 말한다', () async {
    await File(wav).delete();
    await expectLater(
        generate(),
        throwsA(isA<ArgumentError>()
            .having((e) => e.message, 'message', '자동 자막 파일을 찾을 수 없습니다.')));
    expect(storage.uploaded, isEmpty);
    expect(functions.sent, isEmpty);
  });

  // 화면은 .message를 쓰지만, 로그·문자열 사이에 넣으면 toString이 불린다.
  // 그때도 말 그대로여야 한다('RemoteCaptionDraftException: …'가 아니게).
  test('자동 자막 실패 예외는 글로 바꾸면 그 말 그대로다', () {
    const e = RemoteCaptionDraftException('서버가 바빠요');
    expect('$e', '서버가 바빠요');
    expect(e.toString(), e.message);
  });

  test('로그인 안 했으면 올리지도 부르지도 않는다', () async {
    auth.user = null;
    await expectLater(generate(), throwsArgumentError);
    expect(storage.uploaded, isEmpty);
  });

  test('서버 오류: 서버 말이 있으면 그대로, INTERNAL·빈 말이면 코드로', () async {
    Future<String> messageFor(String code, String message) async {
      functions.error = _fnError(code, message);
      try {
        await generate();
      } on RemoteCaptionDraftException catch (e) {
        return e.message;
      }
      fail('던지지 않았다');
    }

    expect(await messageFor('resource-exhausted', '패롯이 모자라요.'), '패롯이 모자라요.');
    expect(await messageFor('resource-exhausted', 'internal'),
        EditStrings.sttServerProblemMessage);
    // 만들다 실패한 것은 서버가 패롯을 돌려준 뒤에 답한다.
    expect(await messageFor('internal', '자동 자막을 만들지 못했어요. 잠시 뒤 다시 해 주세요.'),
        EditStrings.sttRefundedMessage);
    expect(
        await messageFor('internal', 'INTERNAL'), EditStrings.sttFailedMessage);
    expect(await messageFor('unauthenticated', ''), '로그인이 필요해요.');
    expect(await messageFor('invalid-argument', 'INTERNAL'),
        EditStrings.sttBadInputMessage);
    expect(await messageFor('deadline-exceeded', 'INTERNAL'),
        EditStrings.sttFailedMessage);
  });

  // 대문자 확장자(정리 잡 반복 584). `.toLowerCase()` 둘을 빼도 다 통과했다.
  // 빠지면 'A.WAV'를 wav가 아닌 것으로 보고 FFmpeg로 다시 바꾸거나(시간이
  // 들고 바꾸기가 실패하면 자막을 못 만든다), 서버 경로가 'source.WAV'가 된다.
  test('확장자가 대문자인 wav도 바꾸지 않고 그대로 올리고 경로는 소문자로', () async {
    final upper = '${dir.path}/A.WAV';
    await File(upper).writeAsBytes([1, 2, 3]);
    await generate(path: upper);

    final id = requestIdOf(0);
    expect(functions.sent.single['storagePath'],
        'caption-inputs/u1/$id/source.wav');
    expect(File(upper).existsSync(), isTrue, reason: '원래 wav는 지우지 않는다');
  });
}
