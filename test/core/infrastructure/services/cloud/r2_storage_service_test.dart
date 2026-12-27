// R2 저장소 길(정리 잡 반복 200, 커버리지 0 / 80줄이던 파일).
//
// 앱이 올리는 파일(프로필 사진, 글 사진, 클립 영상·썸네일, 자막 원본)은 모두 여기를
// 지난다. 서버 함수가 서명한 주소로 PUT/GET만 한다. 테스트가 **하나도 없었다.**
// 가짜 Functions와 가짜 HTTP(Dio 어댑터)로 묶는다:
// - 올리기: 서명 → PUT(서버가 준 Content-Type) → 마무리 → 마무리가 준 주소·경로·크기
// - 받기: 경로면 서명 주소로, 옛 공개 주소가 403/404면 **서명 주소로 한 번 더**
// - 지우기는 **조용히**(실패해도 던지지 않는다 - 되돌리기가 원래 오류를 덮지 않게)
// - 서버 오류 코드를 사람이 읽는 말로
//
// 실행: flutter test test/core/infrastructure/services/cloud/r2_storage_service_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/infrastructure/services/cloud/r2_storage_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/core/shared/utils/user_error_message.dart';

/// 서버 함수. 이름마다 답(또는 던질 것)을 정해 두고 부른 것을 적는다.
class _Functions extends Fake implements FirebaseFunctions {
  final answers = <String, Object Function(Map data)>{};
  final calls = <String>[];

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
    final data = Map<String, dynamic>.from(parameters as Map);
    functions.calls.add('$name ${jsonEncode(data)}');
    final answer = functions.answers[name];
    if (answer == null) throw StateError('$name 답을 안 정했다');
    final result = answer(data);
    if (result is Exception) throw result;
    return _Result<T>(result as T);
  }
}

class _Result<T> extends Fake implements HttpsCallableResult<T> {
  _Result(this.data);
  @override
  final T data;
}

/// HTTP. 주소마다 상태 코드와 몸을 정해 두고 받은 요청을 적는다.
class _Http implements HttpClientAdapter {
  final routes = <String, (int, String)>{};
  final requests = <String>[];

  /// 받다가 던질 것.
  Object? error;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (requestStream != null) await requestStream.drain<void>();
    requests.add(
        '${options.method} ${options.uri} ${options.headers[Headers.contentTypeHeader] ?? ''}');
    if (error != null) throw error!;
    final (status, body) = routes[options.uri.toString()] ?? (404, 'missing');
    return ResponseBody.fromString(body, status);
  }

  @override
  void close({bool force = false}) {}
}

FirebaseFunctionsException _fnError(String code, String message) =>
    // ignore: invalid_use_of_protected_member
    FirebaseFunctionsException(code: code, message: message);

void main() {
  late _Functions functions;
  late _Http http;
  late R2StorageService r2;
  late Directory dir;

  setUp(() async {
    functions = _Functions();
    http = _Http();
    final dio = Dio()..httpClientAdapter = http;
    r2 = R2StorageService(functions: functions, dio: dio);
    dir = await Directory.systemTemp.createTemp('r2_test');
  });

  tearDown(() => dir.delete(recursive: true));

  group('올리기', () {
    setUp(() {
      functions.answers['r2SignUpload'] = (_) => {
            'uploadUrl': 'https://r2/put',
            'contentType': 'video/mp4; signed',
          };
      functions.answers['r2FinishUpload'] = (d) => {
            'path': d['path'],
            'publicUrl': 'https://cdn/${d['path']}',
            'size': 99,
          };
      http.routes['https://r2/put'] = (200, '');
    });

    test('서명 → 서버가 준 Content-Type으로 PUT → 마무리가 준 주소', () async {
      final result = await r2.uploadBytes(Uint8List.fromList([1, 2, 3]),
          path: 'users/u1/a.mp4', contentType: 'video/mp4');
      expect(functions.calls, [
        'r2SignUpload {"path":"users/u1/a.mp4","contentType":"video/mp4","size":3}',
        'r2FinishUpload {"path":"users/u1/a.mp4"}',
      ]);
      expect(http.requests, ['PUT https://r2/put video/mp4; signed']);
      expect(result.url, 'https://cdn/users/u1/a.mp4');
      expect(result.path, 'users/u1/a.mp4');
      expect(result.size, 99, reason: '크기는 마무리(서버)가 센 값');
    });

    test('파일 올리기도 같은 길, Content-Type이 없으면 octet-stream으로 서명받는다', () async {
      final file = File('${dir.path}/a.bin')..writeAsBytesSync([1, 2]);
      await r2.uploadFile(file, path: 'users/u1/a.bin');
      expect(functions.calls.first,
          'r2SignUpload {"path":"users/u1/a.bin","contentType":"application/octet-stream","size":2}');
    });

    test('서명 주소가 없으면 PUT도 마무리도 안 한다', () async {
      functions.answers['r2SignUpload'] = (_) => {'uploadUrl': ''};
      await expectLater(
          r2.uploadBytes(Uint8List(1), path: 'p'),
          throwsA(isA<UserFileStorageException>()
              .having((e) => e.message, 'message', '업로드 주소를 받지 못했어요.')));
      expect(http.requests, isEmpty);
      expect(functions.calls.where((c) => c.startsWith('r2Finish')), isEmpty);
    });

    test('PUT이 실패하면 마무리를 부르지 않는다(용량에 안 더해진다)', () async {
      http.routes['https://r2/put'] = (500, 'boom');
      await expectLater(r2.uploadBytes(Uint8List(1), path: 'p'),
          throwsA(isA<UserFileStorageException>()));
      expect(functions.calls.where((c) => c.startsWith('r2Finish')), isEmpty);
    });

    test('마무리가 주소를 안 주면 던진다', () async {
      functions.answers['r2FinishUpload'] = (_) => {'path': 'p'};
      await expectLater(
          r2.uploadBytes(Uint8List(1), path: 'p'),
          throwsA(isA<UserFileStorageException>()
              .having((e) => e.message, 'message', '올린 파일 주소를 받지 못했어요.')));
    });
  });

  group('서버 오류를 말로', () {
    Future<String> messageFor(String code, String message) async {
      functions.answers['r2SignUpload'] = (_) => _fnError(code, message);
      try {
        await r2.uploadBytes(Uint8List(1), path: 'p');
      } on UserFileStorageException catch (e) {
        expect(e.code, code);
        return e.message;
      }
      fail('던지지 않았다');
    }

    test('서버 말이 있으면 그대로, INTERNAL·빈 말이면 코드로 고른다', () async {
      expect(await messageFor('resource-exhausted', '구독 용량이 꽉 찼어요.'),
          '구독 용량이 꽉 찼어요.');
      expect(await messageFor('unauthenticated', 'INTERNAL'), '로그인이 필요해요.');
      expect(await messageFor('resource-exhausted', ' '), '서버 저장 공간이 모자라요.');
      expect(await messageFor('permission-denied', ''), '내 파일만 다룰 수 있어요.');
      expect(await messageFor('unavailable', 'INTERNAL'), '서버 저장소 요청에 실패했어요.');
    });
  });

  group('받기', () {
    test('경로면 서명 주소로 받아 제자리에 둔다(.part는 남지 않는다)', () async {
      functions.answers['r2SignDownload'] = (_) => {'url': 'https://r2/get'};
      http.routes['https://r2/get'] = (200, 'video');
      final dest = File('${dir.path}/sub/v.mp4');
      await r2.downloadToFile(path: 'users/u1/v.mp4', destination: dest);
      expect(await dest.readAsString(), 'video');
      expect(File('${dest.path}.part').existsSync(), isFalse);
    });

    test('옛 공개 주소가 404면 서명 주소로 한 번 더', () async {
      http.routes['https://old/v'] = (404, 'gone');
      functions.answers['r2SignDownload'] = (_) => {'url': 'https://r2/get'};
      http.routes['https://r2/get'] = (200, 'fresh');
      final dest = File('${dir.path}/v.mp4');
      await r2.downloadToFile(
          url: 'https://old/v', path: 'users/u1/v.mp4', destination: dest);
      expect(await dest.readAsString(), 'fresh');
      expect(http.requests.map((r) => r.split(' ')[1]),
          ['https://old/v', 'https://r2/get']);
    });

    test('경로 없이 주소만 404면 다시 묻지 않고 던진다', () async {
      http.routes['https://old/v'] = (404, 'gone');
      await expectLater(
          r2.downloadToFile(
              url: 'https://old/v', destination: File('${dir.path}/v')),
          throwsA(isA<UserFileStorageException>()));
      expect(functions.calls, isEmpty);
    });

    // 전에는 '파일을 받지 못했어요.'라 몇 번이고 다시 받았다('마3', 12-26).
    test('받다가 폰이 꽉 차면 그렇게 말하고 받던 것을 치운다', () async {
      http.error = const FileSystemException('writeFrom failed', '/data/v.part',
          OSError('No space left on device', 28));
      final dest = File('${dir.path}/v.mp4');
      File('${dest.path}.part').writeAsStringSync('half');
      await expectLater(
          r2.downloadToFile(url: 'https://cdn/v', destination: dest),
          throwsA(isA<UserFileStorageException>()
              .having((e) => e.message, '말', diskFullMessage)));
      expect(dir.listSync(), isEmpty);
    });

    test('경로도 주소도 없으면 던진다', () async {
      await expectLater(r2.downloadToFile(destination: File('${dir.path}/v')),
          throwsA(isA<UserFileStorageException>()));
    });
  });

  group('지우기(조용히)', () {
    test('아무것도 안 주면 부르지 않고 false', () async {
      expect(await r2.deleteQuietly(), isFalse);
      expect(await r2.deleteQuietly(path: '', url: ''), isFalse);
      expect(functions.calls, isEmpty);
    });

    test('준 것만 싣고 서버 답을 돌려준다', () async {
      functions.answers['r2DeleteObject'] = (_) => {'deleted': true};
      expect(await r2.deleteQuietly(path: 'users/u1/a'), isTrue);
      expect(functions.calls.single, 'r2DeleteObject {"path":"users/u1/a"}');
    });

    test('서버가 실패해도 던지지 않고 false', () async {
      functions.answers['r2DeleteObject'] =
          (_) => _fnError('permission-denied', 'no');
      expect(await r2.deleteQuietly(url: 'https://cdn/x'), isFalse);
    });
  });
}
