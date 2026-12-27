// 구글 드라이브 저장소의 폴더·파일 길(정리 잡 반복 221, 커버리지 27/378이던 파일 묶기).
//
// 드라이브에 둔 클립은 사용자 데이터다. 이 파일은 `Parrokit/` 아래 폴더를 찾거나 만들고,
// 찾은 폴더 id를 **계정마다** 기기에 적어 두고(SharedPreferences), 다음에는 그 id가 아직
// 살아 있는 폴더인지 물어 다시 쓴다. 여기가 틀리면 폴더가 둘로 갈라져 파일이 흩어진다.
//
// `http.Client()`로 부르는 길은 `http.runWithClient`로 가짜 드라이브에 붙인다. `dart:io`
// HttpClient로 부르는 길(파일 올리기·JSON 올리기·용량 조회)은 반복 222에서 `HttpOverrides`로
// 같은 가짜 드라이브에 붙였다.
//
// 실행: flutter test test/core/infrastructure/google_drive_storage_service_test.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _folderMime = 'application/vnd.google-apps.folder';

class _Auth implements GoogleSignInAuthentication {
  _Auth(this.accessToken);
  @override
  final String? accessToken;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Account implements GoogleSignInAccount {
  _Account(this.email, {this.token = 'tok'});
  @override
  final String email;
  final String? token;
  @override
  Future<GoogleSignInAuthentication> get authentication async => _Auth(token);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SignIn implements GoogleSignIn {
  _Account? silent;
  _Account? interactive;
  final calls = <String>[];

  @override
  Future<GoogleSignInAccount?> signInSilently({
    bool suppressErrors = true,
    bool reAuthenticate = false,
  }) async {
    calls.add('silent');
    return silent;
  }

  @override
  Future<GoogleSignInAccount?> signIn() async {
    calls.add('signIn');
    return interactive;
  }

  @override
  Future<GoogleSignInAccount?> signOut() async {
    calls.add('signOut');
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 기억 속 드라이브. 받은 요청을 `METHOD 경로` 꼴로 적는다.
class _Drive {
  final items = <String, Map<String, dynamic>>{};
  final log = <String>[];
  final authHeaders = <String?>[];
  int _next = 0;

  /// 이 꼴로 시작하는 요청에 이 상태 코드를 돌려준다.
  final failWith = <String, int>{};

  // dart:io 길에서 쓴다(반복 222).
  Map<String, dynamic> about = const {};
  final uploads = <({Map<String, dynamic> meta, String mime, String content})>[];
  bool answerWithoutId = false;

  /// 목록 조회(`GET /drive/v3/files`)에만 이 상태 코드를 돌려준다. 파일 하나
  /// 읽기(`GET /drive/v3/files/{id}`)는 그대로 둔다(반복 464).
  int? failListWith;

  /// 목록 한 쪽에 주는 가장 큰 수. Drive는 달라고 한 수보다 적게 줄 수 있다.
  int pageLimit = 1000;

  /// 폴더를 만들 때 답에 id를 빼고 돌려준다(반복 464).
  bool createWithoutId = false;

  /// 이 id는 목록에 아직 안 나온다. 방금 만든 것은 목록에 늦게 나올 수 있다.
  final unlisted = <String>{};

  /// Drive가 주는 꼴의 시각. 부를 때마다 늦어진다.
  String _now() => DateTime.utc(2026)
      .add(Duration(minutes: _clock++))
      .toIso8601String();
  int _clock = 0;

  String add(String name,
      {String parent = 'root',
      String mime = _folderMime,
      bool trashed = false,
      String content = ''}) {
    final id = 'id${_next++}';
    items[id] = {
      'id': id,
      'name': name,
      'parents': [parent],
      'mimeType': mime,
      'trashed': trashed,
      'content': content,
      'createdTime': _now(),
      'modifiedTime': _now(),
    };
    return id;
  }

  List<Map<String, dynamic>> foldersNamed(String name) => items.values
      .where((f) => f['name'] == name && f['mimeType'] == _folderMime)
      .toList();

  Future<http.Response> handle(http.Request req) async {
    final path = req.url.path;
    final key = '${req.method} $path';
    log.add(key);
    authHeaders.add(req.headers['Authorization']);
    for (final e in failWith.entries) {
      if (key.startsWith(e.key)) return http.Response('boom', e.value);
    }
    const base = '/drive/v3/files';
    if (path == base && req.method == 'GET') {
      if (failListWith != null) return http.Response('boom', failListWith!);
      final params = req.url.queryParameters;
      final all = _query(params['q'] ?? '', params['fields']!);
      final from = int.parse(params['pageToken'] ?? '0');
      final int to = from + min<int>(int.parse(params['pageSize']!), pageLimit);
      return _json({
        'files': all.sublist(from, min<int>(to, all.length)),
        // 진짜처럼, 달라고 적은 칸만 준다.
        if (to < all.length && params['fields']!.contains('nextPageToken'))
          'nextPageToken': '$to',
      });
    }
    if (path == base && req.method == 'POST') {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final id = add(body['name'] as String,
          parent: (body['parents'] as List).first as String,
          mime: body['mimeType'] as String);
      if (createWithoutId) return _json({'name': body['name']});
      return _json({'id': id, 'name': body['name']});
    }
    final id = path.substring(base.length + 1);
    final item = items[id];
    if (item == null) return http.Response('not found', 404);
    if (req.method == 'DELETE') {
      items.remove(id);
      return http.Response('', 204);
    }
    if (req.url.queryParameters['alt'] == 'media') {
      return http.Response.bytes(utf8.encode(item['content'] as String), 200);
    }
    return _json(Map.of(item)..remove('content'));
  }

  List<Map<String, dynamic>> _query(String q, String fields) {
    final parents = {
      for (final m in RegExp(r"'([^']*)' in parents").allMatches(q)) m[1],
    };
    final wanted =
        RegExp(r'files\((.*)\)').firstMatch(fields)!.group(1)!.split(',');
    final nameMatch =
        RegExp(r"name = '((?:[^'\\]|\\.)*)'").firstMatch(q)?.group(1);
    final name = nameMatch?.replaceAllMapped(
        RegExp(r'\\(.)'), (m) => m.group(1)!);
    final onlyFolders = q.contains("mimeType = '$_folderMime'");
    return items.values
        .where((f) =>
            (f['parents'] as List).any(parents.contains) &&
            !unlisted.contains(f['id']) &&
            f['trashed'] != true &&
            (name == null || f['name'] == name) &&
            (!onlyFolders || f['mimeType'] == _folderMime))
        .map((f) => {for (final field in wanted) field: f[field]})
        .toList();
  }

  http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
      headers: {'content-type': 'application/json; charset=utf-8'});
}

// ---- dart:io HttpClient 길(올리기·JSON 덮어쓰기·용량 조회, 반복 222) ----

class _IoHeaders implements HttpHeaders {
  final map = <String, String>{};
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      map[name.toLowerCase()] = '$value';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _IoResponse extends Stream<List<int>> implements HttpClientResponse {
  _IoResponse(this.statusCode, String body) : _body = utf8.encode(body);
  @override
  final int statusCode;
  final List<int> _body;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream.value(_body).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _IoRequest implements HttpClientRequest {
  _IoRequest(this.method, this.uri, this.drive);
  @override
  final String method;
  @override
  final Uri uri;
  final _Drive drive;
  @override
  final _IoHeaders headers = _IoHeaders();
  final _bytes = BytesBuilder();
  @override
  void add(List<int> data) => _bytes.add(data);
  @override
  Future<HttpClientResponse> close() async =>
      drive.handleIo(method, uri, headers.map, _bytes.takeBytes());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _IoClient implements HttpClient {
  _IoClient(this.drive);
  final _Drive drive;
  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _IoRequest('GET', url, drive);
  @override
  Future<HttpClientRequest> postUrl(Uri url) async =>
      _IoRequest('POST', url, drive);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) async =>
      _IoRequest('PATCH', url, drive);
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// multipart/related 몸통을 (머리 Content-Type, 내용) 조각으로 나눈다.
List<(String, String)> _parts(String contentType, List<int> body) {
  final boundary =
      RegExp(r'boundary="([^"]+)"').firstMatch(contentType)!.group(1)!;
  final text = utf8.decode(body);
  expect(text.startsWith('--$boundary\r\n'), isTrue);
  expect(text.endsWith('\r\n--$boundary--'), isTrue);
  return text
      .split('--$boundary')
      .where((p) => p.startsWith('\r\n'))
      .map((p) {
    final cut = p.indexOf('\r\n\r\n');
    final head = p.substring(2, cut);
    var content = p.substring(cut + 4);
    if (content.endsWith('\r\n')) {
      content = content.substring(0, content.length - 2);
    }
    return (head.replaceFirst('Content-Type: ', ''), content);
  }).toList();
}

extension on _Drive {
  _IoResponse handleIo(
      String method, Uri uri, Map<String, String> headers, List<int> body) {
    final key = '$method ${uri.path}';
    log.add(key);
    authHeaders.add(headers['authorization']);
    for (final e in failWith.entries) {
      if (key.startsWith(e.key)) return _IoResponse(e.value, 'boom');
    }
    if (uri.path == '/drive/v3/about') {
      return _IoResponse(200, jsonEncode(about));
    }
    const base = '/upload/drive/v3/files';
    final parts = _parts(headers['content-type']!, body);
    final meta = jsonDecode(parts[0].$2) as Map<String, dynamic>;
    uploads.add((meta: meta, mime: parts[1].$1, content: parts[1].$2));
    if (method == 'POST' && uri.path == base) {
      final id = add(meta['name'] as String,
          parent: (meta['parents'] as List).first as String,
          mime: parts[1].$1,
          content: parts[1].$2);
      items[id]!['appProperties'] = meta['appProperties'];
      return _IoResponse(
          200,
          jsonEncode(answerWithoutId
              ? {}
              : {'id': id, 'name': meta['name'], 'webViewLink': 'https://v/$id'}));
    }
    final id = uri.path.substring(base.length + 1);
    items[id]!
      ..['content'] = parts[1].$2
      ..['modifiedTime'] = _now()
      ..['appProperties'] = meta['appProperties'];
    return _IoResponse(200, jsonEncode(answerWithoutId ? {} : {'id': id}));
  }
}

void main() {
  late _SignIn signIn;
  late _Drive drive;
  late GoogleDriveStorageService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    signIn = _SignIn()..silent = _Account('me@x.com');
    drive = _Drive();
    service = GoogleDriveStorageService(googleSignIn: signIn);
  });

  /// 가짜 드라이브에 붙여 돈다.
  Future<T> onDrive<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(drive.handle));

  Future<Map<String, Object>> cachedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final k in prefs.getKeys()) k: prefs.get(k)!,
    };
  }

  group('계정', () {
    test('계정 키는 메일, 메일이 비면 unknown, 연결 없으면 null', () async {
      expect(await service.currentAccountKey(), 'me@x.com');
      signIn.silent = _Account('');
      expect(await service.currentAccountKey(), 'unknown');
      signIn.silent = null;
      expect(await service.currentAccountKey(), isNull);
      expect(await service.hasConnectedAccount(), isFalse);
    });

    test('연결은 조용히 먼저, 없을 때만 창을 띄운다. 끊기는 로그아웃', () async {
      await service.connect();
      expect(signIn.calls, ['silent']);
      signIn.calls.clear();
      signIn.silent = null;
      signIn.interactive = _Account('b@x.com');
      final account = await service.connect();
      expect(account?.email, 'b@x.com');
      expect(signIn.calls, ['silent', 'signIn']);
      await service.disconnect();
      expect(signIn.calls.last, 'signOut');
    });

    test('쓰는 길은 연결이 없으면 던지고 드라이브를 안 부른다', () async {
      signIn.silent = null;
      await onDrive(() async {
        await expectLater(service.deleteFile('f'),
            throwsA(isA<StateError>().having(
                (e) => e.message, 'message', contains('연결이 필요'))));
        await expectLater(service.fetchFileMetadata('f'), throwsStateError);
        await expectLater(
            service.downloadClipFile(
                fileId: 'f', destination: File('${Directory.systemTemp.path}/x')),
            throwsStateError);
      });
      expect(drive.log, isEmpty);
    });

    test('읽는 길은 연결이 없으면 빈 것을 돌려주고 드라이브를 안 부른다', () async {
      signIn.silent = null;
      await onDrive(() async {
        expect(await service.listClipFolders(), isEmpty);
        expect(await service.listFilesInFolderPath(['groups']), isEmpty);
        expect(await service.listFilesInFolder('f'), isEmpty);
        expect(await service.downloadFileContent('f'), isNull);
      });
      expect(drive.log, isEmpty);
    });

    test('접근 토큰이 비면 던진다', () async {
      signIn.silent = _Account('me@x.com', token: '');
      await onDrive(() async {
        await expectLater(service.deleteFile('f'), throwsStateError);
      });
      expect(drive.log, isEmpty);
    });
  });

  group('파일 하나', () {
    test('지우기: 있으면 지우고, 이미 없으면(404) 조용히 끝, 다른 실패는 던진다', () async {
      final id = drive.add('a.mp4', mime: 'video/mp4');
      await onDrive(() async {
        await service.deleteFile(id);
        expect(drive.items, isEmpty);
        await service.deleteFile(id); // 404
        drive.failWith['DELETE'] = 500;
        await expectLater(service.deleteFile('zz'), throwsStateError);
      });
      expect(drive.authHeaders.toSet(), {'Bearer tok'});
    });

    test('메타데이터: 있으면 맵, 없으면 null, 다른 실패는 던진다', () async {
      final id = drive.add('a.mp4', mime: 'video/mp4');
      await onDrive(() async {
        expect((await service.fetchFileMetadata(id))?['name'], 'a.mp4');
        expect(await service.fetchFileMetadata('nope'), isNull);
        drive.failWith['GET /drive/v3/files/'] = 500;
        await expectLater(service.fetchFileMetadata(id), throwsStateError);
      });
    });

    test('글 내려받기: 있으면 내용, 없으면 null, 다른 실패는 던진다', () async {
      final id = drive.add('m.json', mime: 'application/json', content: '{"a":1}');
      await onDrive(() async {
        expect(await service.downloadFileContent(id), '{"a":1}');
        expect(await service.downloadFileContent('nope'), isNull);
        drive.failWith['GET /drive/v3/files/'] = 500;
        await expectLater(service.downloadFileContent(id), throwsStateError);
      });
    });

    test('파일 내려받기: 폴더를 만들어 쓰고 진행을 알린다, 실패면 던지고 파일을 안 만든다', () async {
      final dir = await Directory.systemTemp.createTemp('drive_test');
      addTearDown(() => dir.delete(recursive: true));
      final id = drive.add('a.mp4', mime: 'video/mp4', content: 'VIDEO');
      final progress = <String>[];
      await onDrive(() async {
        final out = await service.downloadClipFile(
          fileId: id,
          destination: File('${dir.path}/sub/a.mp4'),
          onProgress: (c, t, m) => progress.add('$c/$t'),
        );
        expect(await out.readAsString(), 'VIDEO');
        expect(progress, ['0/0', '1/1']);

        final missing = File('${dir.path}/sub/b.mp4');
        await expectLater(
            service.downloadClipFile(fileId: 'nope', destination: missing),
            throwsStateError);
        expect(missing.existsSync(), isFalse);
      });
    });
  });

  group('폴더 목록', () {
    // 전에는 실패하면 빈 맵을 돌려줬다. 받는 쪽은 그것을 '지워졌다'로 읽고
    // 기기의 폴더를 지웠다(안드로이드 점검 210번).
    test('파일 목록은 이름→id, 이름이나 id가 없는 것은 뺀다, 실패면 던진다', () async {
      final folder = drive.add('groups');
      final a = drive.add('a.json', parent: folder, mime: 'application/json');
      drive.add('gone.json',
          parent: folder, mime: 'application/json', trashed: true);
      await onDrive(() async {
        expect(await service.listFilesInFolder(folder), {'a.json': a});
        drive.failWith['GET /drive/v3/files'] = 500;
        await expectLater(service.listFilesInFolder(folder), throwsStateError);
      });
    });

    // 전에는 첫 쪽만 읽어, 100개 넘는 폴더는 나머지가 '지워졌다'가 됐다.
    test('여러 쪽이면 끝까지 읽는다', () async {
      final root = drive.add('Parrokit');
      final clips = drive.add('clips', parent: root);
      final folders = drive.add('collections', parent: root);
      for (var i = 0; i < 7; i++) {
        drive.add('doc$i', parent: clips);
        drive.add('c$i.json', parent: folders, mime: 'application/json');
      }
      drive.pageLimit = 3;
      await onDrive(() async {
        expect((await service.listClipFolders()).map((f) => f.$1),
            [for (var i = 0; i < 7; i++) 'doc$i']);
        expect((await service.listFilesInFolder(folders)).keys,
            [for (var i = 0; i < 7; i++) 'c$i.json']);
      });
    });

    // 위 테스트 이름은 '이름이나 id가 없는 것은 뺀다'인데 가짜 드라이브가 늘
    // 둘 다 채워서 그 갈래를 아무도 안 봤다. `&&`를 `||`로 바꾸면 한쪽만 있는
    // 항목에서 형 오류로 던져 목록 전체를 못 읽는다(정리 잡 반복 632).
    test('이름이나 id 하나만 빠진 항목은 빼고 나머지를 돌려준다', () async {
      final root = drive.add('Parrokit');
      final clips = drive.add('clips', parent: root);
      final doc = drive.add('doc1', parent: clips);
      final file = drive.add('a.json', parent: clips, mime: 'application/json');
      Map<String, dynamic> broken(String? id, String? name) => {
            'id': id,
            'name': name,
            'parents': [clips],
            'mimeType': _folderMime,
            'trashed': false,
            'content': '',
          };
      drive.items['noName'] = broken('noName', null);
      drive.items['noId'] = broken(null, 'ghost');
      await onDrive(() async {
        expect(await service.listClipFolders(), [('doc1', doc)]);
        expect(await service.listFilesInFolder(clips),
            {'doc1': doc, 'a.json': file});
      });
    });
  });

  group('Parrokit 폴더 찾기·만들기', () {
    test('처음이면 Parrokit/clips를 만들고 계정별로 id를 적어 둔다', () async {
      await onDrive(() async {
        expect(await service.listClipFolders(), isEmpty);
      });
      final root = drive.foldersNamed('Parrokit').single;
      final clips = drive.foldersNamed('clips').single;
      expect(root['parents'], ['root']);
      expect(clips['parents'], [root['id']]);
      final ids = await cachedIds();
      expect(ids['google_drive_folder_id_me@x.com_root'], root['id']);
      expect(ids['google_drive_folder_id_me@x.com_Parrokit__clips'], clips['id']);
    });

    test('클립 폴더 목록은 clips 아래 폴더의 (이름, id)', () async {
      final root = drive.add('Parrokit');
      final clips = drive.add('clips', parent: root);
      final c1 = drive.add('doc1', parent: clips);
      drive.add('note.txt', parent: clips, mime: 'text/plain');
      await onDrive(() async {
        expect(await service.listClipFolders(), [('doc1', c1)]);
      });
      expect(drive.log.where((l) => l.startsWith('POST')), isEmpty,
          reason: '있는 폴더는 다시 만들지 않는다');
    });

    test('두 번째는 이름으로 찾기만 하고 만들지 않는다', () async {
      await onDrive(() => service.listClipFolders());
      drive.log.clear();
      await onDrive(() => service.listClipFolders());
      expect(drive.log, List.filled(3, 'GET /drive/v3/files'),
          reason: 'Parrokit, clips, 그 아래 목록. 적어 둔 id는 따로 안 묻는다');
    });

    test('적어 둔 폴더가 휴지통에 있으면 새로 찾거나 만들고 id를 바꿔 적는다', () async {
      await onDrive(() => service.listClipFolders());
      final oldRoot = drive.foldersNamed('Parrokit').single['id'] as String;
      drive.items[oldRoot]!['trashed'] = true;
      await onDrive(() => service.listClipFolders());
      final live = drive
          .foldersNamed('Parrokit')
          .where((f) => f['trashed'] != true)
          .single['id'];
      expect(live, isNot(oldRoot));
      expect((await cachedIds())['google_drive_folder_id_me@x.com_root'], live);
    });

    test('적어 둔 id가 폴더가 아니면 다시 찾는다', () async {
      final file = drive.add('Parrokit', mime: 'text/plain');
      SharedPreferences.setMockInitialValues(
          {'google_drive_folder_id_me@x.com_root': file});
      await onDrive(() => service.listFilesInFolderPath(const []));
      expect(drive.foldersNamed('Parrokit'), hasLength(1));
      expect((await cachedIds())['google_drive_folder_id_me@x.com_root'],
          drive.foldersNamed('Parrokit').single['id']);
    });

    // 위 둘은 맨 위(Parrokit) 폴더만 본다. 그 아래 폴더(clips)도 같은 검사를 따로
    // 하는데(`mimeType == 폴더 && trashed != true`) 아무도 안 봐서 하나를 뒤집어도
    // 통과했다(정리 잡 반복 695). 그러면 휴지통에 든 clips나 폴더가 아닌 것에 클립을 올린다.
    test('적어 둔 clips 폴더가 휴지통에 있거나 폴더가 아니면 다시 찾는다', () async {
      await onDrive(() => service.listClipFolders());
      const key = 'google_drive_folder_id_me@x.com_Parrokit__clips';
      final oldClips = drive.foldersNamed('clips').single['id'] as String;
      drive.items[oldClips]!['trashed'] = true;
      await onDrive(() => service.listClipFolders());
      final live = (await cachedIds())[key];
      expect(live, isNot(oldClips));
      expect(drive.items[live]!['trashed'], isNot(true));

      drive.items[live]!['mimeType'] = 'text/plain';
      await onDrive(() => service.listClipFolders());
      final again = (await cachedIds())[key];
      expect(again, isNot(live));
      expect(drive.items[again]!['mimeType'], _folderMime);
    });

    test('계정이 다르면 적어 둔 것도 따로다', () async {
      await onDrive(() => service.listClipFolders());
      signIn.silent = _Account('other@x.com');
      await onDrive(() => service.listClipFolders());
      final keys = (await cachedIds()).keys.toSet();
      expect(keys, containsAll([
        'google_drive_folder_id_me@x.com_root',
        'google_drive_folder_id_other@x.com_root',
      ]));
    });

    test('이름의 작은따옴표는 검색 글에서 풀어 쓴다', () async {
      final root = drive.add('Parrokit');
      final odd = drive.add("it's", parent: root);
      final f = drive.add('a.json', parent: odd, mime: 'application/json');
      await onDrive(() async {
        expect(await service.listFilesInFolderPath(["it's"]), {'a.json': f});
      });
      expect(drive.foldersNamed("it's"), hasLength(1));
    });

    // 전에는 하나 더 만들고 그 빈 폴더의 id를 적어 두었다. 그 뒤로 이 기기는
    // 늘 빈 폴더를 봐서 Drive 클립이 모두 사라졌다(안드로이드 점검 210번).
    test('이름 찾기가 실패하면 던진다 - 폴더를 하나 더 만들지 않는다', () async {
      final root = drive.add('Parrokit');
      drive.failWith['GET /drive/v3/files'] = 503;
      await expectLater(
          onDrive(() => service.listFilesInFolderPath(const [])),
          throwsStateError);
      expect(drive.foldersNamed('Parrokit').single['id'], root);
      expect(await cachedIds(), isEmpty);
    });
  });
  /// 가짜 드라이브에 http·dart:io 둘 다 붙여 돈다.
  Future<T> onDriveIo<T>(Future<T> Function() body) => HttpOverrides.runZoned(
        () => onDrive(body),
        createHttpClient: (_) => _IoClient(drive),
      );

  // 210번의 옛 버그로 'Parrokit'이나 'clips'가 이미 둘이 된 사람이 있다. 기기에는
  // 빈 쪽의 id가 적혀 있어, 버그를 고친 뒤에도 클립이 안 보였다(안드로이드 점검 212번).
  group('같은 이름의 폴더가 둘일 때', () {
    const rootKey = 'google_drive_folder_id_me@x.com_root';
    const clipsKey = 'google_drive_folder_id_me@x.com_Parrokit__clips';
    String json(String name, String parent, String content) => drive.add(name,
        parent: parent, mime: 'application/json', content: content);
    Future<void> remember(Map<String, String> ids) async =>
        SharedPreferences.setMockInitialValues(ids);

    test('빈 Parrokit의 id를 적어 둔 기기도 먼저 것의 클립을 본다', () async {
      final clips = drive.add('clips', parent: drive.add('Parrokit'));
      final doc1 = drive.add('doc1', parent: clips);
      final empty = drive.add('Parrokit');
      final emptyClips = drive.add('clips', parent: empty);
      final doc2 = drive.add('doc2', parent: emptyClips);
      await remember({rootKey: empty, clipsKey: emptyClips});
      final before = drive.items.length;
      await onDrive(() async {
        expect(await service.listClipFolders(),
            unorderedEquals([('doc1', doc1), ('doc2', doc2)]),
            reason: '갈라진 뒤에 올린 것도 함께 본다');
      });
      expect(drive.items, hasLength(before), reason: '폴더를 더 만들지 않는다');
    });

    test('clips만 둘이어도 다 본다', () async {
      final root = drive.add('Parrokit');
      final doc1 =
          drive.add('doc1', parent: drive.add('clips', parent: root));
      final empty = drive.add('clips', parent: root);
      await remember({rootKey: root, clipsKey: empty});
      await onDrive(() async =>
          expect(await service.listClipFolders(), [('doc1', doc1)]));
    });

    test('올릴 때는 어느 기기든 먼저 만든 폴더에 올린다', () async {
      final late = drive.add('Parrokit');
      final early = drive.add('Parrokit');
      drive.items[early]!['createdTime'] = '2025-01-01T00:00:00.000Z';
      for (final cached in [<String, String>{}, {rootKey: late}]) {
        await remember(cached);
        final r = await onDriveIo(() => service.upsertJsonFile(
            storagePath: 'meta${cached.length}.json', content: const {}));
        expect(r.folderId, early);
      }
    });

    test('폴더 기록이 양쪽에 있으면 나중에 고친 것을 읽고, 고칠 때도 그것을 고친다',
        () async {
      final a = drive.add('collections', parent: drive.add('Parrokit'));
      final b = drive.add('collections', parent: drive.add('Parrokit'));
      final newer = json('c1.json', b, '새 이름');
      final older = json('c1.json', a, '옛 이름');
      drive.items[older]!['modifiedTime'] = '2025-01-01T00:00:00.000Z';
      final onlyA = json('c2.json', a, '한쪽에만');
      await onDriveIo(() async {
        expect(await service.listFilesInFolderPath(['collections']),
            {'c1.json': newer, 'c2.json': onlyA});
        for (final (name, id) in [('c1.json', newer), ('c2.json', onlyA)]) {
          final r = await service.upsertJsonFile(
              storagePath: 'collections/$name', content: const {'n': 1});
          expect(r.fileId, id);
        }
      });
      expect(drive.log.where((l) => l.startsWith('POST')), isEmpty);
    });

    test('폴더 기록을 지우면 양쪽 것을 다 지운다 - 남으면 되살아난다', () async {
      final a = drive.add('collections', parent: drive.add('Parrokit'));
      final b = drive.add('collections', parent: drive.add('Parrokit'));
      json('c1.json', a, '');
      json('c1.json', b, '');
      final keep = json('c2.json', b, '');
      await onDrive(() async {
        await service.deleteJsonFile('collections/c1.json');
        expect(await service.listFilesInFolderPath(['collections']),
            {'c2.json': keep});
      });
      signIn.silent = null;
      await service.deleteJsonFile('collections/c2.json');
      expect(drive.items, contains(keep), reason: '연결이 없으면 아무것도 안 한다');
    });

    // 사용자가 Drive에서 Parrokit을 다른 폴더로 옮기면 이름으로는 못 찾고, 적어 둔
    // id로만 안다. 그 id를 잊으면 안의 클립이 '지워졌다'가 된다.
    test('옮겨 둔 폴더의 id는 새 폴더가 생겨도 잊지 않는다', () async {
      final moved = drive.add('Parrokit', parent: 'my-folder');
      final doc1 =
          drive.add('doc1', parent: drive.add('clips', parent: moved));
      drive.add('Parrokit');
      await remember({rootKey: moved});
      for (var i = 0; i < 3; i++) {
        await onDrive(() async => expect(
            await service.listClipFolders(), [('doc1', doc1)],
            reason: '$i번째'));
      }
    });

    test('방금 만든 폴더가 목록에 아직 없어도 하나 더 만들지 않는다', () async {
      await onDrive(() => service.listClipFolders());
      drive.unlisted.addAll(drive.items.keys);
      await onDrive(() => service.listClipFolders());
      expect(drive.foldersNamed('Parrokit'), hasLength(1));
      expect(drive.foldersNamed('clips'), hasLength(1));
    });
  });

  // 폴더 만들기·하위 폴더 목록이 실패할 때(정리 잡 반복 464).
  group('폴더 만들기·목록이 실패할 때', () {
    test('만들기를 드라이브가 거절하면 던지고 id를 적지 않는다', () async {
      drive.failWith['POST /drive/v3/files'] = 500;
      await expectLater(onDrive(() => service.listClipFolders()),
          throwsA(isA<StateError>().having(
              (e) => e.message, 'message', contains('폴더 생성 실패: 500'))));
      expect(await cachedIds(), isEmpty);
      expect(drive.foldersNamed('Parrokit'), isEmpty);
    });

    test('만든 답에 id가 없으면 던지고 id를 적지 않는다', () async {
      drive.createWithoutId = true;
      await expectLater(onDrive(() => service.listClipFolders()),
          throwsA(isA<StateError>().having(
              (e) => e.message, 'message', contains('폴더 ID를 받지 못했습니다'))));
      expect(await cachedIds(), isEmpty);
    });

    // 빈 목록을 주면 받는 쪽이 'Drive에서 다 지워졌다'로 읽고 기기의 Drive 클립을
    // 지우고, 빈 폴더가 됐다며 Drive의 폴더까지 지운다(안드로이드 점검 210번).
    test('하위 폴더 목록을 못 읽으면 던진다', () async {
      await onDrive(() => service.listClipFolders()); // 폴더를 만들고 id를 적어 둔다
      final clips = drive.foldersNamed('clips').single['id'] as String;
      drive.add('doc1', parent: clips);
      drive.failListWith = 503;
      await expectLater(
          onDrive(() => service.listClipFolders()), throwsStateError);
      drive.failListWith = null;
      expect(await onDrive(() => service.listClipFolders()), hasLength(1));
    });
  });

  group('클립 영상 올리기(uploadClipFile)', () {
    late Directory dir;
    late File video;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('drive_upload');
      video = File('${dir.path}/a.mp4')..writeAsStringSync('VIDEO-BYTES');
    });
    tearDown(() => dir.delete(recursive: true));

    Future<GoogleDriveUploadResult> upload({
      GoogleDriveProgressCallback? onProgress,
    }) =>
        onDriveIo(() => service.uploadClipFile(
              file: video,
              fileName: 'clip_1.mp4',
              clipId: '7',
              storagePath: 'clips/doc1/clip_1.mp4',
              title: '첫 클립',
              storageBytes: 11,
              durationMs: 3000,
              remoteDocId: 'doc1',
              ownerScope: 'app_account',
              onProgress: onProgress,
            ));

    test('경로의 폴더(Parrokit/clips/doc1)에 내용과 꼬리표를 붙여 올린다', () async {
      final result = await upload();
      final doc1 = drive.foldersNamed('doc1').single;
      expect(doc1['parents'], [drive.foldersNamed('clips').single['id']]);
      final file = drive.items[result.fileId]!;
      expect(file['name'], 'clip_1.mp4');
      expect(file['parents'], [doc1['id']]);
      expect(file['content'], 'VIDEO-BYTES');
      expect(file['mimeType'], 'video/mp4');
      expect(file['appProperties'], {
        'clipId': '7',
        'remoteDocId': 'doc1',
        'title': '첫 클립',
        'storageMode': ClipStorageConstants.storageModeGoogleDrive,
        'provider': ClipStorageConstants.providerGoogleDrive,
        'ownerScope': 'app_account',
        'ownerKey': 'me@x.com',
        'storageBytes': '11',
        'durationMs': '3000',
        'storagePath': 'clips/doc1/clip_1.mp4',
      });
      expect(result.folderId, doc1['id']);
      expect(result.accountKey, 'me@x.com');
      expect(result.webViewLink, 'https://v/${result.fileId}');
      expect(drive.authHeaders.toSet(), {'Bearer tok'});
    });

    test('진행은 연결 확인 → 0/전체 → 보낸 만큼 → 1/1', () async {
      final progress = <String>[];
      await upload(onProgress: (c, t, _) => progress.add('$c/$t'));
      expect(progress.first, '0/0');
      expect(progress[1], '0/11');
      expect(progress[progress.length - 2], '11/11');
      expect(progress.last, '1/1');
    });

    test('드라이브가 거절하면 던진다', () async {
      drive.failWith['POST /upload'] = 403;
      await expectLater(
          upload(),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', contains('업로드 실패'))));
    });

    test('파일 id를 못 받으면 던진다', () async {
      drive.answerWithoutId = true;
      await expectLater(
          upload(),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', contains('파일 ID'))));
    });

    test('연결이 없으면 던지고 아무 요청도 안 한다', () async {
      signIn.silent = null;
      await expectLater(upload(), throwsStateError);
      expect(drive.log, isEmpty);
    });
  });

  group('JSON 덮어쓰기(upsertJsonFile)', () {
    Future<GoogleDriveJsonUploadResult> upsert(Map<String, dynamic> content,
            {String path = 'collections/c1.json'}) =>
        onDriveIo(() => service.upsertJsonFile(
              storagePath: path,
              content: content,
              appProperties: {'kind': 'collection'},
            ));

    test('처음이면 폴더에 새로 만들고, 두 번째는 같은 파일을 고친다(하나만 남는다)', () async {
      final first = await upsert({'name': '하나'});
      expect(drive.uploads.single.meta['parents'],
          [drive.foldersNamed('collections').single['id']]);
      expect(drive.uploads.single.mime, 'application/json; charset=UTF-8');
      expect(drive.items[first.fileId]!['content'],
          const JsonEncoder.withIndent('  ').convert({'name': '하나'}));

      final second = await upsert({'name': '둘'});
      expect(second.fileId, first.fileId);
      expect(drive.uploads.last.meta.containsKey('parents'), isFalse,
          reason: '고칠 때는 부모를 다시 보내지 않는다');
      expect(drive.log.where((l) => l.startsWith('PATCH')), hasLength(1));
      expect(
          drive.items.values.where((f) => f['name'] == 'c1.json'), hasLength(1));
      expect(drive.items[first.fileId]!['content'], contains('둘'));
      expect(drive.items[first.fileId]!['appProperties'], {'kind': 'collection'});
    });

    // 전에는 '없다'로 보고 같은 이름의 파일을 하나 더 올렸다. 그러면 폴더 이름을
    // 바꿔도 옛 파일의 이름이 다시 내려온다(안드로이드 점검 210번).
    test('있던 파일을 찾다 실패하면 던진다 - 하나 더 만들지 않는다', () async {
      final first = await upsert({'name': '하나'});
      drive.failListWith = 503;
      await expectLater(upsert({'name': '둘'}), throwsStateError);
      expect(drive.items.values.where((f) => f['name'] == 'c1.json').single['id'],
          first.fileId);
    });

    test('고칠 때 답에 id가 없어도 있던 id를 돌려준다', () async {
      final first = await upsert({'a': 1});
      drive.answerWithoutId = true;
      expect((await upsert({'a': 2})).fileId, first.fileId);
    });

    test('새로 만들 때 답에 id가 없으면 던진다', () async {
      drive.answerWithoutId = true;
      await expectLater(upsert({'a': 1}), throwsStateError);
    });

    test('폴더 없는 경로면 Parrokit 바로 아래', () async {
      final r = await upsert({'a': 1}, path: 'meta.json');
      expect(r.folderId, drive.foldersNamed('Parrokit').single['id']);
      expect(r.fileName, 'meta.json');
    });

    test('드라이브가 거절하면 던진다', () async {
      drive.failWith['POST /upload'] = 500;
      await expectLater(
          upsert({'a': 1}),
          throwsA(isA<StateError>()
              .having((e) => e.message, 'message', contains('JSON 업로드 실패'))));
    });
  });

  group('저장 용량(fetchStorageQuota)', () {
    test('연결이 없으면 null이고 묻지 않는다', () async {
      signIn.silent = null;
      expect(await onDriveIo(() => service.fetchStorageQuota()), isNull);
      expect(drive.log, isEmpty);
    });

    test('쓴 양과 한도를 숫자로 읽는다(한도가 없으면 null)', () async {
      drive.about = {
        'storageQuota': {'usageInDrive': '1024', 'limit': '2048'}
      };
      var q = await onDriveIo(() => service.fetchStorageQuota());
      expect(q?.usedBytes, 1024);
      expect(q?.limitBytes, 2048);

      drive.about = {
        'storageQuota': {'usageInDrive': '5'}
      };
      q = await onDriveIo(() => service.fetchStorageQuota());
      expect(q?.usedBytes, 5);
      expect(q?.limitBytes, isNull);
    });

    test('용량 칸이 없으면 null, 거절하면 던진다', () async {
      expect(await onDriveIo(() => service.fetchStorageQuota()), isNull);
      drive.failWith['GET /drive/v3/about'] = 401;
      await expectLater(
          onDriveIo(() => service.fetchStorageQuota()), throwsStateError);
    });
  });
}
