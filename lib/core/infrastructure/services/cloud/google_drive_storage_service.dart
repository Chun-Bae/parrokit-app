import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:parrokit/core/shared/utils/write_whole_file.dart';
import 'package:parrokit/core/shared/utils/app_logger.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';

typedef GoogleDriveProgressCallback = void Function(
  int current,
  int total,
  String message,
);

class GoogleDriveUploadResult {
  GoogleDriveUploadResult({
    required this.fileId,
    required this.fileName,
    required this.folderId,
    required this.accountKey,
    this.webViewLink,
    this.webContentLink,
  });

  final String fileId;
  final String fileName;
  final String folderId;
  final String accountKey;
  final String? webViewLink;
  final String? webContentLink;
}

class GoogleDriveJsonUploadResult {
  GoogleDriveJsonUploadResult({
    required this.fileId,
    required this.fileName,
    required this.folderId,
    required this.accountKey,
  });

  final String fileId;
  final String fileName;
  final String folderId;
  final String accountKey;
}

class GoogleDriveStorageQuota {
  GoogleDriveStorageQuota({
    required this.usedBytes,
    this.limitBytes,
  });

  final int usedBytes;
  final int? limitBytes;
}

class GoogleDriveStorageService {
  static const String _driveScope =
      'https://www.googleapis.com/auth/drive.file';
  static const String _folderName = 'Parrokit';
  static const String _folderCacheKeyPrefix = 'google_drive_folder_id';
  static const String _folderMimeType = 'application/vnd.google-apps.folder';

  GoogleDriveStorageService({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              scopes: const [_driveScope],
            );

  final GoogleSignIn _googleSignIn;

  Future<GoogleSignInAccount?> connect() async {
    final current = await _googleSignIn.signInSilently(suppressErrors: true);
    if (current != null) return current;
    return _googleSignIn.signIn();
  }

  Future<bool> hasConnectedAccount() async {
    final current = await _googleSignIn.signInSilently(suppressErrors: true);
    return current != null;
  }

  Future<void> disconnect() async {
    await _googleSignIn.signOut();
  }

  Future<String?> currentAccountKey() async {
    final account = await _googleSignIn.signInSilently(suppressErrors: true);
    return account == null ? null : _accountKey(account);
  }

  Future<GoogleDriveStorageQuota?> fetchStorageQuota() async {
    final account = await _googleSignIn.signInSilently(suppressErrors: true);
    if (account == null) {
      return null;
    }

    final headers = await _authorizationHeaders(account);
    final client = HttpClient();
    try {
      final uri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/about',
        const {'fields': 'storageQuota'},
      );
      final request = await client.getUrl(uri);
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });

      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await utf8.decodeStream(response);
        throw StateError(
          'Google Drive 저장 용량 조회 실패: ${response.statusCode} $body',
        );
      }

      final body = await utf8.decodeStream(response);
      final data = _asMap(body);
      final quota = data['storageQuota'];
      if (quota is! Map<String, dynamic>) return null;

      final usedBytes = int.tryParse('${quota['usageInDrive'] ?? 0}') ?? 0;
      final limitRaw = quota['limit'];
      final limitBytes = limitRaw == null ? null : int.tryParse('$limitRaw');
      return GoogleDriveStorageQuota(
        usedBytes: usedBytes,
        limitBytes: limitBytes,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<GoogleDriveUploadResult> uploadClipFile({
    required File file,
    required String fileName,
    required String clipId,
    required String storagePath,
    required String title,
    required int storageBytes,
    required int durationMs,
    required String remoteDocId,
    required String ownerScope,
    GoogleDriveProgressCallback? onProgress,
  }) async {
    final account = await _requireConnectedAccount();

    final headers = await _authorizationHeaders(account);
    final accountKey = _accountKey(account);
    final folderSegments = _folderSegmentsForStoragePath(storagePath);
    final folderId =
        (await _ensureFolderPath(account, headers, folderSegments)).first;
    onProgress?.call(0, 0, 'Google Drive 연결 확인 중');

    final uploadUri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files',
      const {
        'uploadType': 'multipart',
        'fields': 'id,name,webViewLink,webContentLink,parents',
      },
    );
    final boundary =
        'parrokit-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';
    final mimeType = lookupMimeType(file.path) ?? 'application/octet-stream';
    final totalBytes = await file.length();

    final metadata = <String, dynamic>{
      'name': fileName,
      'parents': [folderId],
      'appProperties': <String, String>{
        'clipId': clipId,
        'remoteDocId': remoteDocId,
        'title': title,
        'storageMode': ClipStorageConstants.storageModeGoogleDrive,
        'provider': ClipStorageConstants.providerGoogleDrive,
        'ownerScope': ownerScope,
        'ownerKey': accountKey,
        'storageBytes': storageBytes.toString(),
        'durationMs': durationMs.toString(),
        'storagePath': storagePath,
      },
    };

    final client = HttpClient();
    try {
      AppLogger.i(
        '[GoogleDrive][Upload] start file=${_maskFileName(fileName)} bytes=$totalBytes',
      );
      onProgress?.call(0, totalBytes, 'Google Drive에 저장하는 중');
      final request = await client.postUrl(uploadUri);
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/related; boundary="$boundary"',
      );
      request.add(_utf8Bytes('--$boundary\r\n'));
      request.add(
        _utf8Bytes('Content-Type: application/json; charset=UTF-8\r\n\r\n'),
      );
      request.add(_utf8Bytes('${jsonEncode(metadata)}\r\n'));
      request.add(_utf8Bytes('--$boundary\r\n'));
      request.add(_utf8Bytes('Content-Type: $mimeType\r\n\r\n'));
      var sentBytes = 0;
      await for (final chunk in file.openRead()) {
        request.add(chunk);
        sentBytes += chunk.length;
        onProgress?.call(sentBytes, totalBytes, 'Google Drive에 올리는 중');
      }
      request.add(_utf8Bytes('\r\n--$boundary--'));
      final response = await request.close();
      final responseBody = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive 업로드 실패: ${response.statusCode} $responseBody',
        );
      }

      final data = _asMap(responseBody);
      final result = GoogleDriveUploadResult(
        fileId: data['id'] as String? ?? '',
        fileName: data['name'] as String? ?? fileName,
        folderId: folderId,
        accountKey: accountKey,
        webViewLink: data['webViewLink'] as String?,
        webContentLink: data['webContentLink'] as String?,
      );

      if (result.fileId.isEmpty) {
        throw StateError('Google Drive 파일 ID를 받지 못했습니다.');
      }

      onProgress?.call(1, 1, 'Google Drive 저장 완료');
      AppLogger.i(
        '[GoogleDrive][Upload] success file=${_maskFileName(fileName)} fileId=${result.fileId} bytes=$sentBytes',
      );
      return result;
    } finally {
      client.close(force: true);
    }
  }

  Future<File> downloadClipFile({
    required String fileId,
    required File destination,
    GoogleDriveProgressCallback? onProgress,
  }) async {
    final account = await _requireConnectedAccount();

    final headers = await _authorizationHeaders(account);
    final client = http.Client();
    try {
      AppLogger.i('[GoogleDrive][Download] start fileId=$fileId');
      final downloadUri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/$fileId',
        const {'alt': 'media'},
      );
      final request = http.Request('GET', downloadUri);
      request.headers.addAll(headers);

      onProgress?.call(0, 0, 'Google Drive에서 내려받는 중');
      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString();
        throw StateError(
          'Google Drive 다운로드 실패: ${response.statusCode} $body',
        );
      }

      await destination.parent.create(recursive: true);
      await writeWholeFile(destination, (part) async {
        final sink = part.openWrite();
        try {
          await response.stream.pipe(sink);
        } finally {
          await sink.close();
        }
      });
      onProgress?.call(1, 1, 'Google Drive 다운로드 완료');
      AppLogger.i(
        '[GoogleDrive][Download] success fileId=$fileId path=${destination.path}',
      );
      return destination;
    } finally {
      client.close();
    }
  }

  Future<GoogleDriveJsonUploadResult> upsertJsonFile({
    required String storagePath,
    required Map<String, dynamic> content,
    Map<String, String>? appProperties,
  }) async {
    AppLogger.i('[GoogleDrive][Json] upsert-start path=$storagePath');
    final account = await _requireConnectedAccount();

    final headers = await _authorizationHeaders(account);
    final accountKey = _accountKey(account);
    final folderSegments = _folderSegmentsForStoragePath(storagePath);
    final folderIds = await _ensureFolderPath(account, headers, folderSegments);
    final folderId = folderIds.first;
    final fileName = _fileNameForStoragePath(storagePath);
    // 같은 이름이 둘이면 목록이 읽는 것(나중에 고친 것)을 고친다.
    final existingFileId = (await _findFilesByName(
      parentIds: folderIds,
      fileName: fileName,
      headers: headers,
    ))
        .lastOrNull;

    final metadata = <String, dynamic>{
      'name': fileName,
      'mimeType': 'application/json',
      if (existingFileId == null) 'parents': [folderId],
      if (appProperties != null) 'appProperties': appProperties,
    };
    final bodyBytes = _utf8Bytes(
      const JsonEncoder.withIndent('  ').convert(content),
    );

    final data = await _uploadMultipartBytes(
      method: existingFileId == null ? 'POST' : 'PATCH',
      fileId: existingFileId,
      metadata: metadata,
      bodyBytes: bodyBytes,
      mimeType: 'application/json; charset=UTF-8',
      headers: headers,
    );
    final fileId = data['id'] as String? ?? existingFileId ?? '';
    if (fileId.isEmpty) {
      throw StateError('Google Drive JSON 파일 ID를 받지 못했습니다.');
    }

    AppLogger.i(
      '[GoogleDrive][Json] upsert-success path=$storagePath fileId=$fileId',
    );
    return GoogleDriveJsonUploadResult(
      fileId: fileId,
      fileName: data['name'] as String? ?? fileName,
      folderId: folderId,
      accountKey: accountKey,
    );
  }

  Future<void> deleteFile(String fileId) async {
    final account = await _requireConnectedAccount();

    final headers = await _authorizationHeaders(account);
    final client = http.Client();
    try {
      final deleteUri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/$fileId',
      );
      final request = http.Request('DELETE', deleteUri);
      request.headers.addAll(headers);

      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = await response.stream.bytesToString();
        if (response.statusCode == 404) {
          AppLogger.w(
            '[GoogleDrive][Delete] not-found fileId=$fileId body=$body',
          );
          return;
        }
        throw StateError(
          'Google Drive 삭제 실패: ${response.statusCode} $body',
        );
      }
      AppLogger.i('[GoogleDrive][Delete] success fileId=$fileId');
    } finally {
      client.close();
    }
  }

  /// [storagePath]에 있는 JSON 파일을 지운다. 같은 이름의 폴더가 둘이라 파일도
  /// 둘이면 모두 지운다 - 하나라도 남으면 다음에 받을 때 되살아난다.
  Future<void> deleteJsonFile(String storagePath) async {
    final account = await connect();
    if (account == null) return;

    final headers = await _authorizationHeaders(account);
    final fileIds = await _findFilesByName(
      parentIds: await _ensureFolderPath(
        account,
        headers,
        _folderSegmentsForStoragePath(storagePath),
      ),
      fileName: _fileNameForStoragePath(storagePath),
      headers: headers,
    );
    for (final fileId in fileIds) {
      await deleteFile(fileId);
    }
  }

  /// Parrokit/clips/ 아래의 클립 폴더 목록을 (remoteDocId, folderId) 쌍으로
  /// 반환합니다. 각 폴더 이름이 곧 그 클립의 remoteDocId입니다.
  Future<List<(String, String)>> listClipFolders() async {
    final account = await connect();
    if (account == null) {
      AppLogger.w('[GoogleDrive][List] clip-folders no-account');
      return const [];
    }

    final headers = await _authorizationHeaders(account);
    final clipsFolderIds =
        await _ensureFolderPath(account, headers, const ['clips']);
    final result = await _listAll(
      query: [
        "mimeType = '$_folderMimeType'",
        "trashed = false",
        _inParents(clipsFolderIds),
      ].join(' and '),
      headers: headers,
    );
    AppLogger.i(
      '[GoogleDrive][List] clip-folders account=${_maskAccount(account)} '
      'clipsFolderIds=$clipsFolderIds count=${result.length}',
    );
    return result;
  }

  /// Parrokit/[folderSegments] 경로 바로 아래 파일들을 이름→fileId 맵으로
  /// 반환합니다. `listClipFolders`가 클립 하위 "폴더" 목록을 보는 것과 달리,
  /// 이건 groups/collections처럼 flat하게 저장된 "파일" 목록을 볼 때 씁니다.
  Future<Map<String, String>> listFilesInFolderPath(
    List<String> folderSegments,
  ) async {
    final account = await connect();
    if (account == null) return const {};

    final headers = await _authorizationHeaders(account);
    return _filesIn(
      await _ensureFolderPath(account, headers, folderSegments),
      headers,
    );
  }

  /// [folderId] 폴더 바로 아래 파일들을 이름→fileId 맵으로 반환합니다.
  Future<Map<String, String>> listFilesInFolder(String folderId) async {
    final account = await connect();
    if (account == null) return const {};

    return _filesIn([folderId], await _authorizationHeaders(account));
  }

  Future<Map<String, String>> _filesIn(
    List<String> folderIds,
    Map<String, String> headers,
  ) async {
    final files = await _listAll(
      query: 'trashed = false and ${_inParents(folderIds)}',
      headers: headers,
      // 이름이 같으면 나중에 고친 것이 남는다.
      sortBy: 'modifiedTime',
    );
    final map = {for (final (name, id) in files) name: id};
    AppLogger.d(
      '[GoogleDrive][List] files-in-folder folderIds=$folderIds names=${map.keys.toList()}',
    );
    return map;
  }

  /// 파일 ID의 내용을 텍스트로 내려받습니다 (metadata.json 같은 작은 파일용).
  /// 그 사이 지워졌으면(404) null, 못 읽었으면 던집니다.
  Future<String?> downloadFileContent(String fileId) async {
    final account = await connect();
    if (account == null) return null;

    final headers = await _authorizationHeaders(account);
    final client = http.Client();
    try {
      final uri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/$fileId',
        const {'alt': 'media'},
      );
      final response = await client.get(uri, headers: headers);
      if (response.statusCode == 404) return null;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive 파일 읽기 실패: ${response.statusCode} ${response.body}',
        );
      }
      return response.body;
    } finally {
      client.close();
    }
  }

  /// [query]에 맞는 것을 **끝까지** 읽어 (이름, id)로 돌려준다. 이름이나 id가
  /// 없는 것은 뺀다. [sortBy](시각 칸 이름)를 주면 오래된 것부터.
  ///
  /// 못 읽으면 **던진다.** 전에는 빈 목록을 돌려줬는데, 받는 쪽은 그것을
  /// 'Drive에서 지워졌다'로 읽고 기기의 클립을 지웠고, 폴더를 찾는 쪽은 '없다'로
  /// 읽고 같은 이름의 빈 폴더를 하나 더 만들었다(안드로이드 점검 210번).
  Future<List<(String, String)>> _listAll({
    required String query,
    required Map<String, String> headers,
    String? sortBy,
  }) async {
    final found = <({String name, String id, String time})>[];
    final client = http.Client();
    try {
      String? pageToken;
      do {
        final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
          'q': query,
          'fields':
              'nextPageToken,files(id,name${sortBy == null ? '' : ',$sortBy'})',
          'pageSize': '1000',
          if (pageToken != null) 'pageToken': pageToken,
        });
        final response = await client.get(uri, headers: headers);
        final ok = response.statusCode >= 200 && response.statusCode < 300;
        final page = ok ? _asMap(response.body) : const <String, dynamic>{};
        final files = page['files'];
        if (files is! List) {
          throw StateError(
            'Google Drive 목록 조회 실패: ${response.statusCode} ${response.body}',
          );
        }
        for (final f in files.whereType<Map<String, dynamic>>()) {
          if (f case {'name': final String name, 'id': final String id}) {
            found.add((name: name, id: id, time: '${f[sortBy]}'));
          }
        }
        pageToken = page['nextPageToken'] as String?;
      } while (pageToken != null && pageToken.isNotEmpty);
      // Drive에 시키면(orderBy) 목록이 클 때 시간 초과가 날 수 있다고 한다. 시각은
      // 늘 같은 꼴(RFC 3339 UTC)이라 글로 견준다.
      if (sortBy != null) found.sort((a, b) => a.time.compareTo(b.time));
      return [for (final f in found) (f.name, f.id)];
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>?> fetchFileMetadata(String fileId) async {
    final account = await _requireConnectedAccount();

    final headers = await _authorizationHeaders(account);
    final client = http.Client();
    try {
      final uri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files/$fileId',
        const {
          'fields': 'id,name,mimeType,trashed,parents',
        },
      );
      final response = await client.get(uri, headers: headers);
      if (response.statusCode == 404) return null;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive 메타데이터 조회 실패: ${response.statusCode} ${response.body}',
        );
      }
      return _asMap(response.body);
    } finally {
      client.close();
    }
  }

  /// `Parrokit/[folderSegments]` 자리의 폴더를 **모두** 돌려준다. 없으면 하나
  /// 만든다. 읽을 때는 다 읽고, 올릴 때는 첫째(먼저 만든 것)에 올린다.
  ///
  /// Drive는 이름이 같은 폴더를 여럿 둘 수 있다. 전에는 그중 하나만 봐서, 폴더가
  /// 둘로 갈라진 사람은 다른 쪽에 든 클립이 사라졌다(안드로이드 점검 212번).
  /// 하나로 옮겨 합치지는 않는다 - 옛 판을 쓰는 다른 기기가 제가 아는 폴더가
  /// 비었다고 보고 클립을 지운다.
  Future<List<String>> _ensureFolderPath(
    GoogleSignInAccount account,
    Map<String, String> headers,
    List<String> folderSegments,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final keyPrefix = '${_folderCacheKeyPrefix}_${_accountKey(account)}';
    var folderIds = await _ensureFolders(
      headers: headers,
      prefs: prefs,
      parentIds: const ['root'],
      folderName: _folderName,
      cacheKey: '${keyPrefix}_root',
    );
    var path = _folderName;
    for (final segment in folderSegments) {
      path = '${path}__$segment';
      folderIds = await _ensureFolders(
        headers: headers,
        prefs: prefs,
        parentIds: folderIds,
        folderName: segment,
        cacheKey: '${keyPrefix}_$path',
      );
    }
    return folderIds;
  }

  List<String> _folderSegmentsForStoragePath(String storagePath) {
    final segments =
        storagePath.split('/').where((segment) => segment.isNotEmpty).toList();
    if (segments.length <= 1) {
      return const [];
    }
    return segments.sublist(0, segments.length - 1);
  }

  /// [parentIds] 아래에서 이름이 [folderName]인 폴더를 모두, 먼저 만든 것부터.
  /// 없으면 하나 만든다.
  Future<List<String>> _ensureFolders({
    required Map<String, String> headers,
    required SharedPreferences prefs,
    required List<String> parentIds,
    required String folderName,
    required String cacheKey,
  }) async {
    final folderIds = await _findByName(
      parentIds: parentIds,
      name: folderName,
      headers: headers,
      onlyFolders: true,
      sortBy: 'createdTime',
    );
    // 이름으로 못 찾아도 적어 둔 폴더가 살아 있으면 그것도 본다. 방금 만들어
    // 목록에 아직 없거나, 사용자가 Drive에서 다른 자리로 옮긴 것이다.
    final cachedId = prefs.getString(cacheKey) ?? '';
    final cachedIsListed = folderIds.contains(cachedId);
    if (cachedIsListed || await _isLiveFolder(cachedId)) {
      return [...folderIds, if (!cachedIsListed) cachedId];
    }

    if (folderIds.isEmpty) {
      folderIds.add(await _createFolder(
        headers: headers,
        parentId: parentIds.first,
        folderName: folderName,
      ));
    }
    await prefs.setString(cacheKey, folderIds.first);
    return folderIds;
  }

  Future<bool> _isLiveFolder(String folderId) async {
    if (folderId.isEmpty) return false;
    final metadata = await fetchFileMetadata(folderId);
    return metadata != null &&
        metadata['mimeType'] == _folderMimeType &&
        metadata['trashed'] != true;
  }

  Future<String> _createFolder({
    required Map<String, String> headers,
    required String parentId,
    required String folderName,
  }) async {
    final client = http.Client();
    try {
      final createUri = Uri.https(
        'www.googleapis.com',
        '/drive/v3/files',
        const {'fields': 'id,name'},
      );
      final request = http.Request('POST', createUri);
      request.headers.addAll(headers);
      request.headers['Content-Type'] = 'application/json; charset=UTF-8';
      request.body = jsonEncode({
        'name': folderName,
        'mimeType': _folderMimeType,
        'parents': [parentId],
      });

      final response = await client.send(request);
      final body = await response.stream.bytesToString();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive 폴더 생성 실패: ${response.statusCode} $body',
        );
      }

      final data = _asMap(body);
      final folderId = data['id'] as String? ?? '';
      if (folderId.isEmpty) {
        throw StateError('Google Drive 폴더 ID를 받지 못했습니다.');
      }

      AppLogger.i(
        '[GoogleDrive][Folder] created name=$folderName folderId=$folderId',
      );
      return folderId;
    } finally {
      client.close();
    }
  }

  /// 이름이 [fileName]인 것을 모두, 나중에 고친 것이 끝에 오게.
  Future<List<String>> _findFilesByName({
    required List<String> parentIds,
    required String fileName,
    required Map<String, String> headers,
  }) =>
      _findByName(
        parentIds: parentIds,
        name: fileName,
        headers: headers,
        sortBy: 'modifiedTime',
      );

  /// 없으면 빈 목록. 못 찾아봤으면 [_listAll]이 던진다 - 부르는 쪽이 하나 더
  /// 만들면 안 된다.
  Future<List<String>> _findByName({
    required List<String> parentIds,
    required String name,
    required Map<String, String> headers,
    required String sortBy,
    bool onlyFolders = false,
  }) async {
    final found = await _listAll(
      query: [
        if (onlyFolders) "mimeType = '$_folderMimeType'",
        "trashed = false",
        "name = '${_escapeDriveQuery(name)}'",
        _inParents(parentIds),
      ].join(' and '),
      headers: headers,
      sortBy: sortBy,
    );
    return [for (final (_, id) in found) id];
  }

  /// '[folderIds] 가운데 하나에 들어 있는 것'이라는 검색 글.
  static String _inParents(List<String> folderIds) =>
      '(${folderIds.map((id) => "'$id' in parents").join(' or ')})';

  Future<Map<String, dynamic>> _uploadMultipartBytes({
    required String method,
    required String? fileId,
    required Map<String, dynamic> metadata,
    required List<int> bodyBytes,
    required String mimeType,
    required Map<String, String> headers,
  }) async {
    final path = method == 'PATCH' && fileId != null
        ? '/upload/drive/v3/files/$fileId'
        : '/upload/drive/v3/files';
    final uploadUri = Uri.https(
      'www.googleapis.com',
      path,
      const {
        'uploadType': 'multipart',
        'fields': 'id,name,parents',
      },
    );
    final boundary =
        'parrokit-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 32)}';
    final client = HttpClient();
    try {
      final request = method == 'PATCH'
          ? await client.patchUrl(uploadUri)
          : await client.postUrl(uploadUri);
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'multipart/related; boundary="$boundary"',
      );
      request.add(_utf8Bytes('--$boundary\r\n'));
      request.add(
        _utf8Bytes('Content-Type: application/json; charset=UTF-8\r\n\r\n'),
      );
      request.add(_utf8Bytes('${jsonEncode(metadata)}\r\n'));
      request.add(_utf8Bytes('--$boundary\r\n'));
      request.add(_utf8Bytes('Content-Type: $mimeType\r\n\r\n'));
      request.add(bodyBytes);
      request.add(_utf8Bytes('\r\n--$boundary--'));

      final response = await request.close();
      final responseBody = await utf8.decodeStream(response);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Google Drive JSON 업로드 실패: ${response.statusCode} $responseBody',
        );
      }
      return _asMap(responseBody);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, String>> _authorizationHeaders(
    GoogleSignInAccount account,
  ) async {
    final auth = await account.authentication;
    final accessToken = auth.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw StateError('Google Drive access token을 받을 수 없습니다.');
    }

    return {
      'Authorization': 'Bearer $accessToken',
    };
  }

  Map<String, dynamic> _asMap(String responseBody) {
    final decoded = jsonDecode(responseBody);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  }

  Uint8List _utf8Bytes(String value) => Uint8List.fromList(utf8.encode(value));

  String _accountKey(GoogleSignInAccount account) {
    if (account.email.isNotEmpty) return account.email;
    return 'unknown';
  }

  String _escapeDriveQuery(String value) {
    return value.replaceAll('\\', r'\\').replaceAll("'", r"\'");
  }

  String _fileNameForStoragePath(String storagePath) {
    final segments =
        storagePath.split('/').where((segment) => segment.isNotEmpty).toList();
    if (segments.isEmpty) {
      throw StateError('Google Drive 파일 경로가 올바르지 않습니다.');
    }
    return segments.last;
  }

  String _maskAccount(GoogleSignInAccount account) {
    final email = account.email;
    if (email.isEmpty) return 'unknown';
    final atIndex = email.indexOf('@');
    if (atIndex <= 1) return email;
    return '${email.substring(0, 2)}***${email.substring(atIndex)}';
  }

  String _maskFileName(String fileName) {
    if (fileName.length <= 12) return fileName;
    return '${fileName.substring(0, 8)}...${fileName.substring(fileName.length - 4)}';
  }

  /// 연결된 구글 계정을 집는다. **연결이 없으면 터진다**(정리 잡 반복 121).
  ///
  /// 전에는 이 네 줄이 **파일을 쓰거나 지우는 길 다섯에 같게** 있었다
  /// (올리기·내리기·JSON 올리기·지우기·메타데이터 읽기). 터뜨리는 말이
  /// 사람에게 간다 — `userErrorMessage`는 한글이고 짧은 글을 '앱이 적어 둔
  /// 까닭'으로 보고 그대로 보여 준다. 다섯이 저마다 적으면 **한 곳만 다른
  /// 말로 알린다.**
  ///
  /// **목록을 읽는 길 넷은 일부러 다르다** — 연결이 없으면 터뜨리지 않고 빈
  /// 목록이나 null을 돌려준다(`listClipFolders`·`listFilesInFolderPath`·
  /// `listFilesInFolder`·`downloadFileContent`). 보여 줄 것이 없을 뿐이고,
  /// 그 때문에 화면이 멈추면 안 된다. 그래서 묶지 않았다.
  Future<GoogleSignInAccount> _requireConnectedAccount() async {
    final account = await connect();
    if (account == null) {
      throw StateError('Google Drive 연결이 필요합니다.');
    }
    return account;
  }
}
