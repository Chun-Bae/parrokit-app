// 클립 목록 항목 모으기(정리 잡 반복 212, `clip_item_query_datasource` 커버리지 1 / 55줄).
//
// 목록 화면이 보는 ClipItem(클립 + 태그 + 구간 + 썸네일)을 만든다. 저장 방식별 목록은
// **지금 계정에 보이는 것만**, '받아 둔 영상'은 **파일이 실제로 남은 원격 클립만** 보인다.
// 틀 경로는 받아 둔 파일(원격)·원본(기기)이 있으면 그것으로 바꿔 준다.
//
// 실행: flutter test test/core/domain/collection_clip/clip_item_query_datasource_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_item_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _PathProvider(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => 'me@x';
}

/// 썸네일: 클립 id가 [withThumb]에 있으면 바이트, 아니면 없음.
class _Thumbs implements ClipThumbnailDatasource {
  final withThumb = <int>{};
  int asked = 0;
  @override
  Future<Uint8List?> loadThumbnailBytes(Clip clip) async {
    asked++;
    return withThumb.contains(clip.id) ? Uint8List.fromList([clip.id]) : null;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory docs;
  late AppDatabase db;
  late _Thumbs thumbs;
  late ClipSourceRefDatasource refs;
  late ClipItemQueryDatasource query;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('item_query');
    PathProviderPlatform.instance = _PathProvider(docs.path);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    thumbs = _Thumbs();
    refs = ClipSourceRefDatasource(db, _Drive(), currentUid: () => 'u1');
    query = ClipItemQueryDatasource(db, refs, thumbs);
  });

  tearDown(() async {
    await db.close();
    await docs.delete(recursive: true);
  });

  Future<void> put(String relative) async {
    final f = File('${docs.path}/$relative');
    await f.parent.create(recursive: true);
    await f.writeAsString('x');
  }

  Future<int> clip(String title,
          {String storageMode = 'local',
          String ownerScope = 'device',
          String? ownerKey,
          String filePath = '',
          String? sourceFilePath}) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
            title: title,
            filePath: filePath,
            durationMs: 1,
            storageMode: Value(storageMode),
            ownerScope: Value(ownerScope),
            ownerKey: Value(ownerKey),
            sourceFilePath: Value(sourceFilePath),
          ));

  /// 원격 연결 줄과 받아 둔 파일 줄. 받아 둔 파일은 **연결 줄을 거쳐** 찾는다
  /// (지금 계정의 원격 원본 → 그 원본의 캐시).
  Future<void> cache(int id, String filePath, {String owner = 'u1'}) async {
    await refs.upsertClipSourceRef(
        clipId: id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: owner,
        remoteDocId: 'r$id',
        lastSyncedAt: DateTime(2026));
    await refs.upsertClipCacheEntry(
        clipId: id,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: owner,
        filePath: filePath,
        storageBytes: 1);
  }

  /// 자막·표지·틀 경로까지 채운 항목.
  Future<List<ClipItem>> full(String mode) async =>
      query.buildClipItems(await refs.visibleClipsByStorageMode(mode));

  // 보관함을 열 때 읽는 것(손님 눈 목록 31 '드2'). 클립이 수백 개여도 표지와
  // 자막을 읽느라 목록이 늦으면 안 된다.
  test('보관함 목록은 표지와 자막을 읽지 않고, 태그는 클립이 천 개여도 다 붙는다', () async {
    final tag = await db.into(db.tags).insert(TagsCompanion.insert(name: '노래'));
    for (var i = 0; i < 1100; i++) {
      final id = await clip('c$i');
      thumbs.withThumb.add(id);
      await db
          .into(db.clipTags)
          .insert(ClipTagsCompanion.insert(clipId: id, tagId: tag));
    }
    final items = await query.fetchClipItemsByStorageMode('local');
    expect(items, hasLength(1100));
    expect(items.every((i) => i.tags.single.name == '노래'), isTrue);
    expect(
        items.every((i) => i.thumbnail == null && i.segments.isEmpty), isTrue);
    expect(thumbs.asked, 0);
  });

  test('서버 클립은 이 기기에 받아 두었는지도 말한다', () async {
    Future<int> server(String title) => clip(title,
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    final kept = await server('받음');
    await put('media/cache/k.mp4');
    await cache(kept, 'media/cache/k.mp4');
    final gone = await server('받았다가 파일이 사라짐');
    await cache(gone, 'media/cache/gone.mp4');
    await server('안 받음');
    await clip('기기');

    expect({
      for (final i in await query.fetchClipItemsByStorageMode('server'))
        i.clip.title: i.onDevice
    }, {
      '받음': true,
      '받았다가 파일이 사라짐': false,
      '안 받음': false
    });
    expect((await query.fetchClipItemsByStorageMode('local')).single.onDevice,
        isTrue);
  });

  test('저장 방식별: 지금 계정에 보이는 것만, 새것부터, 태그·구간(시작 순)과 함께', () async {
    final a = await clip('a',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await clip('남의 것',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u2');
    final b = await clip('b',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    final tag = await db.into(db.tags).insert(TagsCompanion.insert(name: '노래'));
    await db
        .into(db.clipTags)
        .insert(ClipTagsCompanion.insert(clipId: a, tagId: tag));
    for (final start in [200, 100]) {
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: a,
          startMs: start,
          endMs: start + 1,
          original: 'o',
          pron: '',
          trans: ''));
    }

    final items = await full('server');
    expect([for (final i in items) i.clip.title], ['b', 'a']);
    final itemA = items.firstWhere((i) => i.clip.id == a);
    expect([for (final t in itemA.tags) t.name], ['노래']);
    expect([for (final s in itemA.segments) s.startMs], [100, 200]);
    expect(items.firstWhere((i) => i.clip.id == b).tags, isEmpty);
    // 구간도 제 것만(정리 잡 반복 925). 이 줄이 없을 때는 구간 고르기의
    // `..where(clipId)`를 빼도 통과했다 - 빠지면 b에도 a의 구간이 붙는다.
    expect(items.firstWhere((i) => i.clip.id == b).segments, isEmpty);
  });

  test('틀 경로: 원격은 받아 둔 파일, 기기는 원본, 없으면 그대로', () async {
    final remote = await clip('r',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await put('media/cache/r.mp4');
    await cache(remote, 'media/cache/r.mp4');
    final remoteNoFile = await clip('rn',
        storageMode: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        filePath: '');
    await cache(remoteNoFile, 'media/cache/gone.mp4');
    final local = await clip('l',
        filePath: 'media/play.mp4', sourceFilePath: 'media/src.mp4');
    await put('media/src.mp4');

    String pathOf(List items, int id) =>
        (items.firstWhere((i) => i.clip.id == id)).clip.filePath as String;
    final remoteItems = await full('server');
    expect(pathOf(remoteItems, remote), 'media/cache/r.mp4');
    expect(pathOf(remoteItems, remoteNoFile), '', reason: '파일이 없으면 바꾸지 않는다');
    final localItems = await full('local');
    expect(pathOf(localItems, local), 'media/src.mp4');
  });

  test('받아 둔 영상: 파일이 실제로 남은 지금 계정의 원격 클립만', () async {
    final kept = await clip('kept',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await put('media/cache/kept.mp4');
    await cache(kept, 'media/cache/kept.mp4');
    final gone = await clip('gone',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await cache(gone, 'media/cache/gone.mp4');
    final notCached = await clip('none',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    final theirs = await clip('theirs',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u2');
    await put('media/cache/theirs.mp4');
    await cache(theirs, 'media/cache/theirs.mp4', owner: 'u2');
    await clip('local');

    final items = await query.fetchCachedRemoteClipItems();
    expect([for (final i in items) i.clip.title], ['kept']);
    expect(notCached, isNot(kept));
  });

  test('썸네일은 썸네일 길에서, 없고 틀 파일도 없으면 비운다(영상에서 안 뽑는다)', () async {
    final withThumb = await clip('t');
    final without = await clip('n');
    thumbs.withThumb.add(withThumb);
    final items = await full('local');
    expect(
        items.firstWhere((i) => i.clip.id == withThumb).thumbnail, [withThumb]);
    expect(items.firstWhere((i) => i.clip.id == without).thumbnail, isNull);
  });

  test('틀 파일은 있는데 썸네일이 없으면 영상에서 뽑아 보고, 못 뽑아도 던지지 않는다', () async {
    await put('media/src.mp4');
    await clip('l', sourceFilePath: 'media/src.mp4');
    final items = await full('local');
    expect(items.single.thumbnail, isNull,
        reason: '테스트에는 영상 플러그인이 없다 - 잡아서 null');
  });

  // 뽑을 수 있으면 영상에서 뽑은 그림을 쓴다. 위 테스트는 플러그인이 없어 늘 null만
  // 봐서 `previewPath != null && thumbBytes == null`의 뒤를 `!=`로 바꿔도
  // 통과했다(정리 잡 반복 696) - 그러면 영상에서 뽑기를 아예 안 한다.
  test('틀 파일은 있고 썸네일이 없으면 영상에서 뽑은 그림을 쓴다', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.justsoft.xyz/video_thumbnail');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            channel, (call) async => Uint8List.fromList([7, 7]));
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await put('media/src.mp4');
    await clip('l', sourceFilePath: 'media/src.mp4');
    final items = await full('local');
    expect(items.single.thumbnail, [7, 7]);
  });
}
