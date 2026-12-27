// 클립 썸네일 만들기·되찾기(정리 잡 반복 214, `clip_thumbnail_datasource` 커버리지 5 / 75줄).
//
// 이 파일이 썸네일의 **유일한 진입점**이다(머리말: 화면이 직접 VideoThumbnail을 부르면
// '드라이브 클립 썸네일 안 뜸'이 재발한다). 순서: 저장된 썸네일 → 기기 영상에서 뽑기 →
// 서버·드라이브에서 내려받기. 뽑거나 받으면 클립 줄에 경로를 적어 다음엔 바로 읽는다.
// 실패는 조용히 null(목록이 넘어지면 안 된다).
//
// 실행: flutter test test/core/domain/collection_clip/clip_thumbnail_datasource_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/infrastructure/services/cloud/user_file_storage.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

class _Storage implements UserFileStorage {
  final downloads = <String>[];

  /// 받기는 끝났는데 빈 파일만 남는 흉내.
  bool emptyBody = false;
  @override
  Future<void> downloadToFile(
      {String? path,
      String? url,
      required File destination,
      void Function(int received, int total)? onProgress}) async {
    downloads.add('${path ?? '-'} ${url ?? '-'}');
    await destination.parent.create(recursive: true);
    await destination.writeAsBytes(emptyBody ? const [] : [7, 7]);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Drive extends GoogleDriveStorageService {
  final downloads = <String>[];
  @override
  Future<String?> currentAccountKey() async => 'me@x';
  @override
  Future<File> downloadClipFile(
      {required String fileId,
      required File destination,
      GoogleDriveProgressCallback? onProgress}) async {
    downloads.add(fileId);
    await destination.writeAsBytes([8]);
    return destination;
  }
}

const _thumbChannel = MethodChannel('plugins.justsoft.xyz/video_thumbnail');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late AppDatabase db;
  late _Storage storage;
  late _Drive drive;
  late ClipThumbnailDatasource thumbs;
  late List<String> videoCalls;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('thumbs');
    PathProviderPlatform.instance = _PathProvider(docs.path);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    storage = _Storage();
    UserFileStorage.instance = storage;
    drive = _Drive();
    final refs = ClipSourceRefDatasource(db, drive, currentUid: () => 'u1');
    thumbs = ClipThumbnailDatasource(db, refs, drive);
    videoCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_thumbChannel, (call) async {
      videoCalls.add((call.arguments as Map)['video'] as String);
      return Uint8List.fromList([9, 9, 9]);
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_thumbChannel, null);
    await db.close();
    await docs.delete(recursive: true);
  });

  Future<void> put(String rel, List<int> bytes) async {
    final f = File('${docs.path}/$rel');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes);
  }

  Future<Clip> clip(
      {String storageMode = 'local',
      String ownerScope = 'device',
      String? ownerKey,
      String filePath = '',
      String? thumbnailFilePath}) async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'c',
          filePath: filePath,
          durationMs: 1,
          storageMode: Value(storageMode),
          ownerScope: Value(ownerScope),
          ownerKey: Value(ownerKey),
          thumbnailFilePath: Value(thumbnailFilePath),
        ));
    return (db.select(db.clips)..where((c) => c.id.equals(id))).getSingle();
  }

  Future<String?> storedPath(int id) async =>
      (await (db.select(db.clips)..where((c) => c.id.equals(id))).getSingle())
          .thumbnailFilePath;

  test('저장된 썸네일이 있으면 그것(뽑지도 받지도 않는다)', () async {
    await put('media/thumbnails/a.jpg', [1]);
    final c = await clip(thumbnailFilePath: 'media/thumbnails/a.jpg');
    expect(await thumbs.loadThumbnailBytes(c), [1]);
    expect(videoCalls, isEmpty);
  });

  test('기기 클립: 영상에서 뽑아 clip_<id>.jpg로 두고 클립 줄에 적는다', () async {
    await put('media/v.mp4', [0]);
    final c = await clip(filePath: 'media/v.mp4');
    expect(await thumbs.loadThumbnailBytes(c), [9, 9, 9]);
    expect(videoCalls.single, '${docs.path}/media/v.mp4');
    expect(await storedPath(c.id), 'media/thumbnails/clip_${c.id}.jpg');
  });

  test('기기 클립인데 영상이 없으면 null, 클립 줄은 그대로', () async {
    final c = await clip(filePath: 'media/none.mp4');
    expect(await thumbs.loadThumbnailBytes(c), isNull);
    expect(await storedPath(c.id), isNull);
  });

  test('서버 클립: 지금 계정 원본의 썸네일을 내려받아 <원격 id>.jpg로 두고 적는다', () async {
    final c = await clip(
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: c.id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        remoteDocId: 'r1',
        thumbnailStoragePath: const Value('users/u1/clips/r1/thumbnail.jpg')));
    expect(await thumbs.loadThumbnailBytes(c), [7, 7]);
    expect(storage.downloads.single, 'users/u1/clips/r1/thumbnail.jpg -');
    expect(await storedPath(c.id), 'media/thumbnails/r1.jpg');
  });

  test('드라이브 클립: 썸네일 파일 id로 받는다', () async {
    final c = await clip(
        storageMode: 'gdrive', ownerScope: 'cloud_account', ownerKey: 'me@x');
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: c.id,
        provider: 'gdrive',
        ownerScope: 'cloud_account',
        ownerKey: 'me@x',
        remoteDocId: 'd1',
        thumbnailRemoteFileId: const Value('thumb-file')));
    expect(await thumbs.loadThumbnailBytes(c), [8]);
    expect(drive.downloads.single, 'thumb-file');
    expect(await storedPath(c.id), 'media/thumbnails/d1.jpg');
  });

  test('원격 썸네일 정보가 없거나 지금 계정 원본이 없으면 조용히 null', () async {
    final noThumb = await clip(
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: noThumb.id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        remoteDocId: 'r2'));
    expect(await thumbs.loadThumbnailBytes(noThumb), isNull);
    expect(await storedPath(noThumb.id), isNull);

    final noRef = await clip(
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    expect(await thumbs.loadThumbnailBytes(noRef), isNull);
    expect(storage.downloads, isEmpty);
  });

  // 원격 썸네일을 되살리는 길의 가장자리(정리 잡 반복 458).
  group('원격 썸네일 받기의 가장자리', () {
    Future<Clip> serverWith({String? path, String? url}) async {
      final c = await clip(
          storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          remoteDocId: 'r1',
          thumbnailStoragePath: Value(path),
          thumbnailDownloadUrl: Value(url)));
      return c;
    }

    test('서버 경로 없이 주소만 있으면 주소로 받는다', () async {
      final c = await serverWith(url: 'https://r2/thumb.jpg');
      expect(await thumbs.loadThumbnailBytes(c), [7, 7]);
      expect(storage.downloads.single, '- https://r2/thumb.jpg');
      expect(await storedPath(c.id), 'media/thumbnails/r1.jpg');
    });

    test('경로와 주소가 다 있으면 둘 다 넘긴다(저장소가 고른다)', () async {
      final c = await serverWith(
          path: 'users/u1/clips/r1/thumbnail.jpg', url: 'https://r2/thumb.jpg');
      await thumbs.loadThumbnailBytes(c);
      expect(storage.downloads.single,
          'users/u1/clips/r1/thumbnail.jpg https://r2/thumb.jpg');
    });

    // 빈 파일을 썸네일로 적으면 다음부터 '있다'고 여겨 다시 받지 않는다.
    test('받았는데 빈 파일이면 null이고 클립 줄에 안 적는다', () async {
      storage.emptyBody = true;
      final c = await serverWith(path: 'users/u1/clips/r1/thumbnail.jpg');
      expect(await thumbs.loadThumbnailBytes(c), isNull);
      expect(storage.downloads, hasLength(1));
      expect(await storedPath(c.id), isNull);
    });

    test('드라이브 원본에 썸네일 파일 id가 없으면 받지 않고 조용히 null', () async {
      final c = await clip(
          storageMode: 'gdrive', ownerScope: 'cloud_account', ownerKey: 'me@x');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: c.id,
          provider: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          remoteDocId: 'd1'));
      expect(await thumbs.loadThumbnailBytes(c), isNull);
      expect(drive.downloads, isEmpty);
      expect(await storedPath(c.id), isNull);
    });
  });

  // 소리만 있는 클립은 뽑을 그림이 없다. 전에는 목록을 읽을 때마다 다시 뽑으려
  // 들었다(손님 눈 목록 31 '드2', 12-26).
  test('뽑을 그림이 없는 영상은 한 번만 해 보고, 영상이 바뀌면 다시 해 본다', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_thumbChannel, (call) async {
      videoCalls.add((call.arguments as Map)['video'] as String);
      return null;
    });
    await put('media/song.mp4', [1, 2]);
    final c = await clip(filePath: 'media/song.mp4');
    expect(await thumbs.loadThumbnailBytes(c), isNull);
    expect(await thumbs.loadThumbnailBytes(c), isNull);
    expect(videoCalls, hasLength(1));
    await put('media/song.mp4', [1, 2, 3]);
    expect(await thumbs.loadThumbnailBytes(c), isNull);
    expect(videoCalls, hasLength(2));
  });

  test('표지를 뽑는 사이에 제목을 바꿔도 옛 제목으로 돌아가지 않는다', () async {
    await put('media/a.mp4', [1]);
    final c = await clip(filePath: 'media/a.mp4');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_thumbChannel, (call) async {
      await (db.update(db.clips)..where((row) => row.id.equals(c.id)))
          .write(const ClipsCompanion(title: Value('새 제목')));
      return Uint8List.fromList([9]);
    });
    expect(await thumbs.loadThumbnailBytes(c), [9]);
    final row = await (db.select(db.clips)..where((r) => r.id.equals(c.id)))
        .getSingle();
    expect(row.title, '새 제목');
    expect(row.thumbnailFilePath, isNotNull);
  });

  test('만들기: 원격 id가 있으면 그 이름, 뽑기가 비면 null', () async {
    await put('media/v.mp4', [0]);
    expect(
        await thumbs.ensureThumbnailFile(
            clipId: 5, videoPath: 'media/v.mp4', remoteDocId: 'rx'),
        'media/thumbnails/rx.jpg');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_thumbChannel, (_) async => Uint8List(0));
    expect(
        await thumbs.ensureThumbnailFile(clipId: 6, videoPath: 'media/v.mp4'),
        isNull);
  });
}
