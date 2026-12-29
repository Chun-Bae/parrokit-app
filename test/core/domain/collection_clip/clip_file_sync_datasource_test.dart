// 재생·올리기·옮기기에 쓸 이 기기 파일을 확보하는 길(정리 잡 반복 201, 커버리지 8 / 125줄).
//
// 원격 클립을 틀면 받아 둔 파일을 찾고, 없으면 내려받아 캐시 줄을 적는다. 서버로 옮길
// 때는 올릴 원본 경로를, 기기로 옮길 때는 남길 원본 경로를 정한다. 캐시 비우기는 **그
// 클립·그 계정 것만** 지운다. 여기가 틀리면 같은 영상을 매번 다시 받거나, 남의 계정
// 캐시를 지우거나, 기기 원본을 '캐시'로 지운다.
//
// 실행: flutter test test/core/domain/collection_clip/clip_file_sync_datasource_test.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_downloads.dart';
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

/// R2 대신. 받으라는 것을 적고 'server' 글을 쓴다.
class _Storage implements UserFileStorage {
  final downloads = <String>[];

  /// 걸어 두면 이것이 끝날 때까지 받는 중이다.
  Completer<void>? gate;
  @override
  Future<void> downloadToFile(
      {String? path,
      String? url,
      required File destination,
      void Function(int received, int total)? onProgress}) async {
    downloads.add('${path ?? '-'} ${url ?? '-'}');
    onProgress?.call(38, 100);
    await gate?.future;
    await destination.parent.create(recursive: true);
    await destination.writeAsString('server');
  }

  @override
  Future<UploadedFile> uploadFile(File file,
          {required String path,
          String? contentType,
          void Function(int sent, int total)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<UploadedFile> uploadBytes(Uint8List bytes,
          {required String path,
          String? contentType,
          void Function(int sent, int total)? onProgress}) =>
      throw UnimplementedError();
  @override
  Future<bool> deleteQuietly({String? path, String? url}) =>
      throw UnimplementedError();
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
    await destination.writeAsString('drive');
    return destination;
  }
}

void main() {
  late Directory docs;
  late AppDatabase db;
  late _Storage storage;
  late _Drive drive;
  late ClipSourceRefDatasource refs;
  late ClipFileSyncDatasource sync;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('file_sync');
    PathProviderPlatform.instance = _PathProvider(docs.path);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    storage = _Storage();
    UserFileStorage.instance = storage;
    drive = _Drive();
    refs = ClipSourceRefDatasource(db, drive, currentUid: () => 'u1');
    sync = ClipFileSyncDatasource(db, refs, drive);
  });

  tearDown(() async {
    await db.close();
    await docs.delete(recursive: true);
  });

  /// 문서 폴더 기준 상대 경로에 글을 쓴다.
  Future<void> put(String relative, String text) async {
    final f = File('${docs.path}/$relative');
    await f.parent.create(recursive: true);
    await f.writeAsString(text);
  }

  bool exists(String relative) => File('${docs.path}/$relative').existsSync();

  Future<Clip> clip({
    String storageMode = 'local',
    String filePath = '',
    String? sourceFilePath,
    String ownerScope = 'device',
    String? ownerKey,
    String title = 'c',
    int storageBytes = 0,
  }) async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: title,
          filePath: filePath,
          durationMs: 1,
          sourceFilePath: Value(sourceFilePath),
          storageMode: Value(storageMode),
          ownerScope: Value(ownerScope),
          ownerKey: Value(ownerKey),
          storageBytes: Value(storageBytes),
        ));
    return (db.select(db.clips)..where((c) => c.id.equals(id))).getSingle();
  }

  Future<Clip> serverClip(
      {String? storagePath = 'users/u1/clips/r1/video.mov',
      String? downloadUrl}) async {
    final c = await clip(
        storageMode: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        title: '내 영상 #1',
        storageBytes: 42);
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: c.id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        remoteDocId: 'r1',
        storagePath: Value(storagePath),
        downloadUrl: Value(downloadUrl)));
    return c;
  }

  Future<List<String>> cacheRows() async => [
        for (final e in await db.select(db.clipCacheEntries).get())
          '${e.clipId}/${e.ownerKey}/${e.filePath}/${e.storageBytes}'
      ];

  group('틀 파일 확보', () {
    test('기기 클립: 원본이 있으면 그 절대 경로, 비었거나 없으면 던진다', () async {
      await put('media/a.mp4', 'x');
      final c = await clip(filePath: 'media/a.mp4');
      expect(await sync.ensurePlayableClipFile(c), '${docs.path}/media/a.mp4');

      await put('media/empty.mp4', '');
      final empty = await clip(filePath: 'media/empty.mp4');
      expect(() => sync.ensurePlayableClipFile(empty), throwsStateError);
      final missing = await clip(filePath: 'media/none.mp4');
      expect(() => sync.ensurePlayableClipFile(missing), throwsStateError);
    });

    test('서버 클립: 받아 둔 파일이 있으면 다시 안 받는다', () async {
      final c = await serverClip();
      await put('media/cache/r1/clip_${c.id}.mov', 'cached');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/r1/clip_${c.id}.mov',
          storageBytes: 1);
      expect(await sync.ensurePlayableClipFile(c),
          '${docs.path}/media/cache/r1/clip_${c.id}.mov');
      expect(storage.downloads, isEmpty);
    });

    test('서버 클립: 없으면 확장자 그대로 캐시 자리에 받고 캐시 줄을 적는다', () async {
      final c = await serverClip();
      final path = await sync.ensurePlayableClipFile(c);
      expect(path, '${docs.path}/media/cache/r1/clip_${c.id}.mov');
      expect(storage.downloads, ['users/u1/clips/r1/video.mov -']);
      expect(
          await cacheRows(), ['${c.id}/u1/media/cache/r1/clip_${c.id}.mov/42']);
    });

    // 쇼츠는 첫 영상을 화면과 '미리 받기'가 함께 달라고 한다. 따로 받으면 늦게 끝난
    // 쪽이 받아 둔 파일을 지우고 실패했다(12-29).
    test('같은 영상을 둘이 함께 달라고 하면 한 번만 받는다', () async {
      final c = await serverClip();
      storage.gate = Completer<void>();
      final both = Future.wait(
          [sync.ensurePlayableClipFile(c), sync.ensurePlayableClipFile(c)]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // 얼마나 받았는지는 누가 열었든 화면이 알 수 있다.
      expect(clipDownloads.value, {c.id: (title: '내 영상 #1', progress: 0.38)});

      storage.gate!.complete();
      final path = '${docs.path}/media/cache/r1/clip_${c.id}.mov';
      expect(await both, [path, path]);
      expect(storage.downloads, hasLength(1));
      expect(File(path).existsSync(), isTrue);
      expect(await cacheRows(), hasLength(1));
      expect(clipDownloads.value, isEmpty);
    });

    test('받다 실패하면 받는 중에서 빠지고, 다시 열면 다시 받는다', () async {
      final c = await serverClip();
      storage.gate = Completer<void>();
      final first = sync.ensurePlayableClipFile(c);
      final failed = expectLater(first, throwsA('offline'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      storage.gate!.completeError('offline');
      await failed;
      expect(clipDownloads.value, isEmpty);

      storage.gate = null;
      await sync.ensurePlayableClipFile(c);
      expect(storage.downloads, hasLength(2));
    });

    // 주소만 남은 서버 클립(정리 잡 반복 900). 다른 테스트는 경로가 있거나 둘 다
    // 없는 것만 봐서 `downloadUrl!.isNotEmpty`를 뒤집어도 통과했다 - 그러면 저장
    // 경로 없이 주소만 가진 클립을 '경로를 찾을 수 없다'며 못 받는다.
    test('서버 경로 없이 주소만 있으면 주소로 받는다', () async {
      final c =
          await serverClip(storagePath: null, downloadUrl: 'https://r2/v.mov');
      await sync.ensurePlayableClipFile(c);
      expect(storage.downloads, ['- https://r2/v.mov']);
    });

    test('서버 경로도 주소도 없으면 받지 않고 캐시 줄도 안 적는다', () async {
      final c = await serverClip(storagePath: null);
      expect(() => sync.ensurePlayableClipFile(c), throwsStateError);
      expect(storage.downloads, isEmpty);
      expect(await cacheRows(), isEmpty);
    });

    test('드라이브 클립: 파일 id로 받는다, id가 없으면 던진다', () async {
      final c = await clip(
          storageMode: 'gdrive', ownerScope: 'cloud_account', ownerKey: 'me@x');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: c.id,
          provider: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          remoteDocId: 'd1',
          storagePath: const Value('clips/d1/video.mp4'),
          remoteFileId: const Value('file-9')));
      expect(await sync.ensurePlayableClipFile(c),
          '${docs.path}/media/cache/d1/clip_${c.id}.mp4');
      expect(drive.downloads, ['file-9']);

      final noId = await clip(
          storageMode: 'gdrive', ownerScope: 'cloud_account', ownerKey: 'me@x');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: noId.id,
          provider: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          remoteDocId: 'd2'));
      expect(() => sync.ensurePlayableClipFile(noId), throwsStateError);
    });
  });

  group('올릴 원본 경로', () {
    test('기기 클립은 상대 경로 그대로(원본 우선), 없으면 던진다', () async {
      await put('media/src.mp4', 'x');
      final c = await clip(
          filePath: 'media/play.mp4', sourceFilePath: 'media/src.mp4');
      expect(await sync.resolveUploadSourcePath(c), 'media/src.mp4');
      final missing = await clip(filePath: 'media/none.mp4');
      expect(() => sync.resolveUploadSourcePath(missing), throwsStateError);
    });

    test('원격 클립은 받아 둔 캐시 경로, 없으면 받아서 그 경로', () async {
      final c = await serverClip();
      expect(await sync.resolveUploadSourcePath(c),
          'media/cache/r1/clip_${c.id}.mov');
      expect(storage.downloads, hasLength(1));
    });

    // 서버 클립을 드라이브로 옮길 때 이미 받아 둔 파일이 있으면 그것을 올린다
    // (정리 잡 반복 456). 안 그러면 옮길 때마다 서버에서 한 번 더 받는다.
    test('원격 클립의 받아 둔 파일이 있으면 다시 안 받고 그 경로', () async {
      final c = await serverClip();
      await put('media/cache/r1/kept.mov', 'cached');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/r1/kept.mov',
          storageBytes: 1);
      expect(await sync.resolveUploadSourcePath(c), 'media/cache/r1/kept.mov');
      expect(storage.downloads, isEmpty);
    });

    test('캐시 줄만 있고 파일이 비었으면 다시 받는다', () async {
      final c = await serverClip();
      await put('media/cache/r1/empty.mov', '');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/r1/empty.mov',
          storageBytes: 1);
      expect(await sync.resolveUploadSourcePath(c),
          'media/cache/r1/clip_${c.id}.mov');
      expect(storage.downloads, hasLength(1));
    });
  });

  group('기기로 옮길 원본 자리', () {
    test('원본이 이미 있으면 그것, 없으면 캐시, 둘 다 없으면 제목으로 이름 지어 받는다', () async {
      final c = await serverClip();
      final ref = (await db.select(db.clipSourceRefs).get()).single;

      expect(await sync.ensureLocalSourcePath(target: c, sourceRef: ref),
          'media/local/내_영상_1_r1.mov',
          reason: "제목 '내 영상 #1': 한글은 두고 공백·#는 '_'로");
      expect(exists('media/local/내_영상_1_r1.mov'), isTrue);
    });

    test('클립에 원본 자리가 있고 파일이 있으면 캐시보다 그것', () async {
      final c = await serverClip();
      await put('media/local/mine.mov', 'source');
      await put('media/cache/r1/c.mov', 'cached');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/r1/c.mov',
          storageBytes: 1);
      final ref = (await db.select(db.clipSourceRefs).get()).single;
      final withSource =
          c.copyWith(sourceFilePath: const Value('media/local/mine.mov'));
      expect(
          await sync.ensureLocalSourcePath(target: withSource, sourceRef: ref),
          'media/local/mine.mov');
      // 원본 자리가 비었으면(빈 글) 그다음 캐시로
      final blank = c.copyWith(sourceFilePath: const Value(''));
      expect(await sync.ensureLocalSourcePath(target: blank, sourceRef: ref),
          'media/cache/r1/c.mov');
      expect(storage.downloads, isEmpty);
    });

    // 드라이브 클립을 기기로 옮길 때는 드라이브에서 받는다(정리 잡 반복 457).
    // 확장자는 저장 경로 → 파일 id → 주소 차례로 본다. 드라이브 파일 id에는
    // 보통 확장자가 없어 그때는 '.mp4'다.
    test('드라이브 원본은 드라이브에서 받고, 확장자는 저장 경로에서', () async {
      final c = await clip(
          storageMode: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          title: '여행');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: c.id,
          provider: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          remoteDocId: 'd1',
          storagePath: const Value('clips/d1/video.mov'),
          remoteFileId: const Value('file-9'),
          downloadUrl: const Value('https://drive/x.webm')));
      final ref = (await db.select(db.clipSourceRefs).get()).single;

      expect(await sync.ensureLocalSourcePath(target: c, sourceRef: ref),
          'media/local/여행_d1.mov');
      expect(drive.downloads, ['file-9']);
      expect(storage.downloads, isEmpty, reason: '서버에서 받으면 안 된다');
      expect(File('${docs.path}/media/local/여행_d1.mov').readAsStringSync(),
          'drive');
    });

    test('저장 경로가 없으면 파일 id에서, 그것도 확장자가 없으면 .mp4', () async {
      final c = await clip(
          storageMode: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          title: '여행');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: c.id,
          provider: 'gdrive',
          ownerScope: 'cloud_account',
          ownerKey: 'me@x',
          remoteDocId: 'd1',
          remoteFileId: const Value('file-9'),
          downloadUrl: const Value('https://drive/x.webm')));
      final ref = (await db.select(db.clipSourceRefs).get()).single;
      expect(await sync.ensureLocalSourcePath(target: c, sourceRef: ref),
          'media/local/여행_d1.mp4',
          reason: '파일 id가 있으면 주소(.webm)까지 가지 않는다');
    });

    test('받아 둔 캐시가 있으면 다시 안 받는다', () async {
      final c = await serverClip();
      await put('media/cache/r1/c.mov', 'cached');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/r1/c.mov',
          storageBytes: 1);
      final ref = (await db.select(db.clipSourceRefs).get()).single;
      expect(await sync.ensureLocalSourcePath(target: c, sourceRef: ref),
          'media/cache/r1/c.mov');
      expect(storage.downloads, isEmpty);
    });
  });

  group('캐시 비우기', () {
    test('기기 클립은 캐시로 못 지운다(원본을 지우면 안 된다)', () async {
      await put('media/a.mp4', 'x');
      final c = await clip(filePath: 'media/a.mp4');
      expect(() => sync.clearRemoteClipCache(c.id), throwsStateError);
      expect(exists('media/a.mp4'), isTrue);
    });

    test('그 클립·지금 계정의 파일과 줄만 지운다', () async {
      final c = await serverClip();
      final other = await serverClip();
      for (final (id, key) in [(c.id, 'u1'), (c.id, 'u2'), (other.id, 'u1')]) {
        await put('media/cache/$id-$key', 'x');
        await refs.upsertClipCacheEntry(
            clipId: id,
            provider: 'server',
            ownerScope: 'app_account',
            ownerKey: key,
            filePath: 'media/cache/$id-$key',
            storageBytes: 1);
      }
      expect(await sync.clearRemoteClipCache(c.id), isTrue);
      expect(exists('media/cache/${c.id}-u1'), isFalse);
      expect(exists('media/cache/${c.id}-u2'), isTrue);
      expect(exists('media/cache/${other.id}-u1'), isTrue);
      expect((await cacheRows()).length, 2);
    });

    test('받아 둔 것이 없으면 그냥 true', () async {
      final c = await serverClip();
      expect(await sync.clearRemoteClipCache(c.id), isTrue);
    });

    test('계정별 비우기: 그 계정 것만, 파일이 이미 없어도 줄은 지운다', () async {
      for (final (scope, key) in [
        ('app_account', 'u1'),
        ('app_account', 'u2'),
        ('cloud_account', 'u1'),
      ]) {
        final c = await clip(storageMode: 'server');
        await put('media/cache/$scope-$key', 'x');
        await refs.upsertClipCacheEntry(
            clipId: c.id,
            provider: 'server',
            ownerScope: scope,
            ownerKey: key,
            filePath: 'media/cache/$scope-$key',
            storageBytes: 1);
      }
      await File('${docs.path}/media/cache/app_account-u1').delete();
      await sync.clearCacheForOwner(ownerScope: 'app_account', ownerKey: 'u1');
      expect(exists('media/cache/app_account-u2'), isTrue);
      expect(exists('media/cache/cloud_account-u1'), isTrue);
      expect(
          [
            for (final e in await db.select(db.clipCacheEntries).get())
              '${e.ownerScope}-${e.ownerKey}'
          ]..sort(),
          ['app_account-u2', 'cloud_account-u1']);
    });

    // 반복 748: 커버리지(반복 743)에서 안 돌던 두 갈래.
    test('받아 둔 줄은 있는데 파일이 이미 없어도 그 줄을 지우고 true', () async {
      final c = await serverClip();
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/gone',
          storageBytes: 1);
      expect(await sync.clearRemoteClipCache(c.id), isTrue);
      expect(await cacheRows(), isEmpty);
    });

    test('계정별 비우기: 남아 있는 파일은 지운다', () async {
      final c = await clip(storageMode: 'server');
      await put('media/cache/mine', 'x');
      await refs.upsertClipCacheEntry(
          clipId: c.id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          filePath: 'media/cache/mine',
          storageBytes: 1);
      await sync.clearCacheForOwner(ownerScope: 'app_account', ownerKey: 'u1');
      expect(exists('media/cache/mine'), isFalse);
      expect(await db.select(db.clipCacheEntries).get(), isEmpty);
    });
  });
}
