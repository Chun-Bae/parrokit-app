// 클립 만들기·고치기와 보이는 클립 고르기(정리 잡 반복 215, `clip_repository_impl` 60 / 156줄).
//
// - 새 클립은 **이 기기 것**으로, 고른 콜렉션은 **기기 범위**에 만든다
// - 고치기에서 **영상을 안 바꿨으면 파일 경로·원본·크기를 건드리지 않는다** - 서버·드라이브
//   클립은 경로가 빈 값이라 덮으면 크기가 0이 된다(주석)
// - 구간은 통째로 바꾸고, 태그는 준 때만 바꾼다(겹친 이름은 하나로)
// - 클립이 빠져나간 콜렉션이 비면 치운다(원격도)
//
// 실행: flutter test test/core/domain/collection_clip/clip_repository_media_test.dart
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_item_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/data/repositories/clip_repository_impl.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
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

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => null;
}

class _Thumbs implements ClipThumbnailDatasource {
  final calls = <String>[];
  @override
  Future<String?> ensureThumbnailFile(
      {required int clipId,
      required String videoPath,
      String? existingThumbnailPath,
      String? remoteDocId}) async {
    calls.add(videoPath);
    return existingThumbnailPath ?? 'media/thumbnails/clip_$clipId.jpg';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Coordinator implements LibraryEntitySyncCoordinator {
  final deleted = <int>[];
  @override
  Future<void> deleteCollection(int id) async => deleted.add(id);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// 원격 파일 지우기만 가로챈다. [failRemote]면 던진다.
class _Refs extends ClipSourceRefDatasource {
  _Refs(super.db, super.drive, {super.currentUid});
  final remoteDeleted = <String>[];
  bool failRemote = false;
  @override
  Future<void> deleteRemoteLinkSource(ClipSourceRef sourceRef) async {
    if (failRemote) throw StateError('원격을 못 지웠다');
    remoteDeleted.add('${sourceRef.provider} ${sourceRef.remoteDocId}');
  }
}

class _Meta implements ClipFirestoreMetadataDatasource {
  final deleted = <String>[];
  @override
  Future<void> deleteLibraryClipDoc(String uid, String docId) async =>
      deleted.add('$uid $docId');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FileSync implements ClipFileSyncDatasource {
  @override
  Future<String> ensurePlayableClipFile(Clip clip) async =>
      '/abs/${clip.id}.mp4';
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Unused
    implements
        ClipFileSyncDatasource,
        ClipItemQueryDatasource,
        ClipFirestoreMetadataDatasource {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}은 이 길에서 부르면 안 된다');
}

Segment _seg(int start, String text) => Segment(
    id: 0,
    clipId: 0,
    startMs: start,
    endMs: start + 1,
    original: text,
    pron: '',
    trans: '');

void main() {
  late Directory docs;
  late AppDatabase db;
  late _Thumbs thumbs;
  late _Coordinator coordinator;
  late ClipRepositoryImpl repo;
  late String video;
  late _Refs refs;
  late _Meta meta;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('clip_repo');
    PathProviderPlatform.instance = _PathProvider(docs.path);
    video = '${docs.path}/v.mp4';
    await File(video).writeAsBytes(List.filled(6, 0));
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    thumbs = _Thumbs();
    coordinator = _Coordinator();
    final unused = _Unused();
    refs = _Refs(db, _Drive(), currentUid: () => 'u1');
    meta = _Meta();
    repo = ClipRepositoryImpl(
      db: db,
      sourceRefDatasource: refs,
      thumbnailDatasource: thumbs,
      fileSyncDatasource: _FileSync(),
      itemQueryDatasource: unused,
      firestoreMetadataDatasource: meta,
      libraryEntitySyncCoordinator: coordinator,
    );
  });

  tearDown(() async {
    await db.close();
    await docs.delete(recursive: true);
  });

  Future<Clip> only() async => (await db.select(db.clips).get()).single;
  Future<List<String>> segmentTexts(int id) async => [
        for (final s in await (db.select(db.segments)
              ..where((s) => s.clipId.equals(id)))
            .get())
          s.original
      ];
  Future<Set<String>> tagNames(int id) async {
    final names = <String>{};
    for (final ct in await (db.select(db.clipTags)
          ..where((c) => c.clipId.equals(id)))
        .get()) {
      names.add((await (db.select(db.tags)..where((t) => t.id.equals(ct.tagId)))
              .getSingle())
          .name);
    }
    return names;
  }

  // 만들기·고치기가 구간 넣기를 _insertSegments 하나로 쓴다(정리 잡 반복 314).
  // 전에는 원문만 봐서, 발음·뜻·끝 시각을 빠뜨려도 몰랐다.
  group('구간 다섯 칸(반복 314)', () {
    const full = Segment(
        id: 99,
        clipId: 4242,
        startMs: 1200,
        endMs: 3400,
        original: 'Hello',
        pron: '헬로',
        trans: '안녕');

    Future<List<Segment>> rows(int clipId) =>
        (db.select(db.segments)..where((s) => s.clipId.equals(clipId))).get();

    void expectCopied(List<Segment> got, int clipId) {
      expect(got, hasLength(1));
      final s = got.single;
      expect(s.clipId, clipId, reason: '받은 구간의 clipId가 아니라 이 클립');
      expect(s.id, isNot(99), reason: '받은 id를 쓰지 않는다');
      expect([s.startMs, s.endMs, s.original, s.pron, s.trans],
          [1200, 3400, 'Hello', '헬로', '안녕']);
    }

    test('만들기', () async {
      await repo.addMedia(
          collectionName: '',
          clipTitle: 't',
          filePath: video,
          durationMs: 1,
          segments: const [full],
          tags: const []);
      final id = (await only()).id;
      expectCopied(await rows(id), id);
    });

    test('고치기', () async {
      final id = await db.into(db.clips).insert(
          ClipsCompanion.insert(title: 'l', filePath: video, durationMs: 1));
      await repo.updateMedia(
          clipId: id,
          collectionName: '',
          clipTitle: 't',
          filePath: '',
          durationMs: 1,
          segments: const [full],
          tags: null);
      expectCopied(await rows(id), id);
    });

    test('구간 넣기는 한 곳에서 한다', () {
      final code = File(
              'lib/core/domain/collection_clip/data/repositories/clip_repository_impl.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect('SegmentsCompanion.insert('.allMatches(code).length, 1);
      expect('await _insertSegments(clipId, segments);'.allMatches(code).length,
          2);
    });
  });

  group('만들기', () {
    test('기기 것으로, 콜렉션은 이름을 다듬어 기기 범위에, 크기·썸네일·구간·태그', () async {
      await repo.addMedia(
        collectionName: '  여행 ',
        clipTitle: '첫 클립',
        filePath: video,
        durationMs: 1000,
        segments: [_seg(0, 'a'), _seg(10, 'b')],
        tags: ['노래', '노래', '일본어'],
      );
      final clip = await only();
      expect(clip.ownerScope, 'device');
      expect(clip.storageMode, 'local');
      expect(clip.sourceFilePath, video);
      expect(clip.storageBytes, 6);
      expect(clip.thumbnailFilePath, 'media/thumbnails/clip_${clip.id}.jpg');
      final col = await db.collectionsDao.findById(clip.collectionId!);
      expect([col!.name, col.storageMode], ['여행', 'local']);
      expect(await segmentTexts(clip.id), ['a', 'b']);
      expect(await tagNames(clip.id), {'노래', '일본어'});
    });

    test('콜렉션 이름이 비면 미분류, 같은 이름 태그는 하나만 만든다', () async {
      await db.into(db.tags).insert(TagsCompanion.insert(name: '노래'));
      await repo.addMedia(
          collectionName: '  ',
          clipTitle: 't',
          filePath: video,
          durationMs: 1,
          segments: const [],
          tags: ['노래']);
      expect((await only()).collectionId, isNull);
      expect(await db.select(db.tags).get(), hasLength(1));
    });
  });

  group('고치기', () {
    Future<int> serverClip() async {
      final col = await db.collectionsDao.findOrCreate('옛', 'server');
      final id = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '옛 제목',
            filePath: '',
            durationMs: 1,
            collectionId: Value(col.id),
            storageMode: const Value('server'),
            ownerScope: const Value('app_account'),
            ownerKey: const Value('u1'),
            storageBytes: const Value(999),
          ));
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: id,
          startMs: 0,
          endMs: 1,
          original: '옛 구간',
          pron: '',
          trans: ''));
      final tag =
          await db.into(db.tags).insert(TagsCompanion.insert(name: '옛 태그'));
      await db
          .into(db.clipTags)
          .insert(ClipTagsCompanion.insert(clipId: id, tagId: tag));
      return id;
    }

    test('영상을 안 바꾸면 경로·원본·크기 그대로(서버 클립 크기가 0이 되지 않는다)', () async {
      final id = await serverClip();
      await repo.updateMedia(
          clipId: id,
          collectionName: '새',
          clipTitle: '새 제목',
          filePath: '',
          durationMs: 77,
          segments: [_seg(5, '새 구간')],
          tags: ['새 태그', '새 태그']);
      final clip = await only();
      expect(clip.storageBytes, 999);
      expect(clip.filePath, '');
      expect(clip.title, '새 제목');
      expect(clip.durationMs, 77);
      expect(await segmentTexts(id), ['새 구간'], reason: '구간은 통째로 바꾼다');
      expect(await tagNames(id), {'새 태그'});
      final col = await db.collectionsDao.findById(clip.collectionId!);
      expect([col!.name, col.storageMode], ['새', 'server'],
          reason: '클립 저장 방식 범위로');
    });

    // 영상을 바꿔도 예전 영상의 그림이 표지로 남았다(손님 눈 목록 29 '부2', 12-26).
    test('영상을 바꾸면 표지를 새로 만들고, 안 바꾸면 있던 것을 쓴다', () async {
      final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'l',
          filePath: 'videos/old.mp4',
          durationMs: 1,
          thumbnailFilePath: const Value('media/thumbnails/old.jpg')));
      Future<String?> edit(String path) async {
        await repo.updateMedia(
            clipId: id,
            collectionName: '',
            clipTitle: 'l',
            filePath: path,
            durationMs: 1,
            segments: const [],
            tags: null);
        return (await only()).thumbnailFilePath;
      }

      expect(await edit('videos/old.mp4'), 'media/thumbnails/old.jpg');
      expect(await edit('videos/new.mp4'), 'media/thumbnails/clip_$id.jpg');
    });

    // 고칠 때의 폴더 이름(정리 잡 반복 874). 만들기 쪽만 앞뒤 빈칸을 보았고 고치기는
    // 늘 '새'를 넘겨서, 고치기의 `.trim()`을 빼도 통과했다 - 그러면 '  새  '라는
    // 빈칸 붙은 폴더가 따로 생기고, 빈칸뿐인 이름은 미분류 대신 빈칸 폴더가 된다.
    test('고칠 때도 폴더 이름 앞뒤 빈칸을 떼고, 빈칸뿐이면 미분류', () async {
      final id = await serverClip();
      Future<void> edit(String? name) => repo.updateMedia(
          clipId: id,
          collectionName: name,
          clipTitle: 't',
          filePath: '',
          durationMs: 1,
          segments: const [],
          tags: null);

      await edit('  새  ');
      final col =
          await db.collectionsDao.findById((await only()).collectionId!);
      expect([col!.name, col.storageMode], ['새', 'server']);

      await edit('   ');
      expect((await only()).collectionId, isNull);
    });

    // 전에는 말없이 함께 지워, 폴더를 정리하던 사람의 빈 폴더가 사라졌다
    // (손님 눈 목록 38 '헤2').
    test('마지막 클립을 다른 폴더로 옮겨도 폴더는 남는다(원격도)', () async {
      final id = await serverClip();
      final old = (await only()).collectionId!;
      await repo.updateMedia(
          clipId: id,
          collectionName: '새',
          clipTitle: 't',
          filePath: '',
          durationMs: 1,
          segments: const [],
          tags: null);
      expect((await only()).collectionId, isNot(old));
      expect(coordinator.deleted, isEmpty);
      expect(await db.collectionsDao.findById(old), isNotNull);
      expect(await tagNames(id), {'옛 태그'}, reason: '태그를 안 주면 그대로');
    });

    test('영상을 바꾸면 경로·원본·크기를 새 파일로, 저장 방식도 준 대로', () async {
      final id = await serverClip();
      await repo.updateMedia(
          clipId: id,
          collectionName: null,
          clipTitle: 't',
          filePath: video,
          durationMs: 1,
          segments: const [],
          tags: null,
          storageMode: 'local');
      final clip = await only();
      expect([
        clip.filePath,
        clip.sourceFilePath,
        clip.storageBytes,
        clip.storageMode
      ], [
        video,
        video,
        6,
        'local'
      ]);
      expect(thumbs.calls.last, video);
    });
  });

  group('보이는 클립 고르기', () {
    test('콜렉션별(null이면 미분류)·여럿·개수, id 순, 지금 계정에 보이는 것만', () async {
      final a = (await db.collectionsDao.findOrCreate('A', 'local')).id;
      final b = (await db.collectionsDao.findOrCreate('B', 'local')).id;
      Future<int> add(int? col, {String scope = 'device', String? key}) =>
          db.into(db.clips).insert(ClipsCompanion.insert(
              title: 'c',
              filePath: '',
              durationMs: 1,
              collectionId: Value(col),
              ownerScope: Value(scope),
              ownerKey: Value(key)));
      final inA2 = await add(a);
      final inA1 = await add(a);
      await add(a, scope: 'app_account', key: 'u2');
      final inB = await add(b);
      final loose = await add(null);

      expect([for (final c in await repo.getVisibleClipsForCollection(a)) c.id],
          [inA2, inA1]);
      expect(
          [for (final c in await repo.getVisibleClipsForCollection(null)) c.id],
          [loose]);
      expect([
        for (final c in await repo.getVisibleClipsForCollections([a, b])) c.id
      ], [
        inA2,
        inA1,
        inB
      ]);
      // 고른 콜렉션만 준다(정리 잡 반복 800, `&&`·`||` 바꾸기). 예전엔 있는
      // 콜렉션을 다 골라서 물어 `!= null && 들어 있음`을 `||`로 바꿔도
      // 통과했다 - 그러면 그룹 안 모든 클립 보기에 다른 그룹의 클립이 섞인다.
      expect([
        for (final c in await repo.getVisibleClipsForCollections([b])) c.id
      ], [
        inB
      ]);
      expect(await repo.getVisibleClipsForCollections([]), isEmpty);
      expect(await repo.countVisibleClipsInCollection(a), 2);
    });

    // '전체 클립' 화면이 쓰는 목록. 데이터소스는 큰 id 먼저 돌려주는데 저장소가
    // 작은 id 먼저로 다시 정렬한다. 그 정렬을 뒤집어도 아무 테스트에도 안
    // 걸렸다(정리 잡 반복 562).
    test('저장 방식별 목록은 그 방식만, id 작은 순', () async {
      Future<int> add(String mode) =>
          db.into(db.clips).insert(ClipsCompanion.insert(
              title: 'c',
              filePath: '',
              durationMs: 1,
              storageMode: Value(mode),
              ownerScope: const Value('device')));
      final l1 = await add('local');
      await add('server');
      final l2 = await add('local');
      final l3 = await add('local');

      final ids = [
        for (final c in await repo.getVisibleClipsForStorageMode('local')) c.id
      ];
      expect(ids, [l1, l2, l3]);
    });
  });

  // 반복 216: 클립 하나 읽기와 지우기.
  group('하나 읽기', () {
    test('지금 계정에 안 보이면 null, 보이면 구간(시작 순)과 틀 파일 절대 경로', () async {
      final theirs = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 't',
          filePath: '',
          durationMs: 1,
          ownerScope: const Value('app_account'),
          ownerKey: const Value('u2')));
      expect(await repo.fetchClipById(theirs), isNull);
      expect(await repo.fetchClipById(9999), isNull);

      final mine = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'm', filePath: 'rel.mp4', durationMs: 1));
      for (final start in [20, 10]) {
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: mine,
            startMs: start,
            endMs: start + 1,
            original: 'o',
            pron: '',
            trans: ''));
      }
      final view = (await repo.fetchClipById(mine))!;
      expect(view.clip.filePath, '/abs/$mine.mp4');
      expect([for (final s in view.segments) s.startMs], [10, 20]);
    });
  });

  group('지우기', () {
    Future<void> put(String rel) async {
      final f = File('${docs.path}/$rel');
      await f.parent.create(recursive: true);
      await f.writeAsString('x');
    }

    bool exists(String rel) => File('${docs.path}/$rel').existsSync();

    Future<int> serverClipWithEverything() async {
      final col = await db.collectionsDao.findOrCreate('S', 'server');
      final id = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: 's',
            filePath: '',
            sourceFilePath: const Value('media/src.mp4'),
            thumbnailFilePath: const Value('media/thumbnails/r1.jpg'),
            durationMs: 1,
            collectionId: Value(col.id),
            storageMode: const Value('server'),
            ownerScope: const Value('app_account'),
            ownerKey: const Value('u1'),
          ));
      await put('media/src.mp4');
      await put('media/thumbnails/r1.jpg');
      await put('media/cache/r1.mp4');
      await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
          clipId: id,
          provider: 'server',
          ownerScope: 'app_account',
          ownerKey: 'u1',
          remoteDocId: 'r1'));
      await db.into(db.clipCacheEntries).insert(
          ClipCacheEntriesCompanion.insert(
              clipId: id,
              provider: 'server',
              ownerScope: 'app_account',
              ownerKey: 'u1',
              filePath: 'media/cache/r1.mp4'));
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: id,
          startMs: 0,
          endMs: 1,
          original: 'o',
          pron: '',
          trans: ''));
      return id;
    }

    test('서버 클립: 원격 파일·문서, 줄들, 원본·받아 둔 파일·썸네일, 빈 콜렉션까지', () async {
      final id = await serverClipWithEverything();
      final col = (await only()).collectionId!;
      expect(await repo.deleteClipById(id), isTrue);
      expect(refs.remoteDeleted, ['server r1']);
      expect(meta.deleted, ['u1 r1']);
      expect(await db.select(db.clips).get(), isEmpty);
      expect(await db.select(db.segments).get(), isEmpty);
      expect(await db.select(db.clipSourceRefs).get(), isEmpty);
      expect(await db.select(db.clipCacheEntries).get(), isEmpty);
      expect(exists('media/src.mp4'), isFalse);
      expect(exists('media/cache/r1.mp4'), isFalse);
      expect(exists('media/thumbnails/r1.jpg'), isFalse, reason: '5차 389');
      expect(coordinator.deleted, [col]);
    });

    test('원격을 못 지우면 false, 기기 줄과 파일은 그대로(되돌릴 수 있게)', () async {
      final id = await serverClipWithEverything();
      refs.failRemote = true;
      expect(await repo.deleteClipById(id), isFalse);
      expect(await db.select(db.clips).get(), hasLength(1));
      expect(exists('media/src.mp4'), isTrue);
      expect(meta.deleted, isEmpty);
    });

    test('기기 클립: 원격은 안 부르고 파일만', () async {
      await put('media/local.mp4');
      final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'l', filePath: 'media/local.mp4', durationMs: 1));
      expect(await repo.deleteClipById(id), isTrue);
      expect(refs.remoteDeleted, isEmpty);
      expect(meta.deleted, isEmpty);
      expect(exists('media/local.mp4'), isFalse);
    });

    test('없는 클립이면 false', () async {
      expect(await repo.deleteClipById(424242), isFalse);
    });

    // 파일 하나를 못 지워도 클립 지우기는 끝까지 간다(정리 잡 반복 304).
    // 원본·캐시·썸네일 세 곳이 따로 적던 '못 지우면 경고만' 갈래를
    // _deleteClipFile 하나로 모았다. 그 갈래는 테스트가 없었다.
    test('원본을 못 지우면 경고를 남기고 나머지는 지운다', () async {
      final id = await serverClipWithEverything();
      final media = '${docs.path}/media';
      // media 폴더를 읽기 전용으로 두면 그 바로 아래 원본만 못 지운다.
      // 캐시(media/cache)·썸네일(media/thumbnails)은 제 폴더라 지워진다.
      Process.runSync('chmod', ['555', media]);
      final logs = <String>[];
      try {
        final ok = await runZoned(() => repo.deleteClipById(id),
            zoneSpecification:
                ZoneSpecification(print: (_, __, ___, line) => logs.add(line)));
        expect(ok, isTrue, reason: 'DB 행은 이미 지웠으니 성공으로 본다');
      } finally {
        Process.runSync('chmod', ['755', media]);
      }
      expect(exists('media/src.mp4'), isTrue);
      expect(exists('media/cache/r1.mp4'), isFalse);
      expect(exists('media/thumbnails/r1.jpg'), isFalse);
      expect(await db.select(db.clips).get(), isEmpty);
      expect(
          logs.where((l) => l
              .startsWith('[WARNING] [ClipRepository] 원본 파일 삭제 실패 clipId=$id')),
          hasLength(1),
          reason: logs.join('\n'));
    });

    test('파일 지우기는 한 곳에서 한다', () {
      final code = File(
              'lib/core/domain/collection_clip/data/repositories/clip_repository_impl.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(
          'if (await f.exists()) await f.delete();'.allMatches(code).length, 1);
      for (final label in ['원본 파일', '캐시 파일', '썸네일']) {
        expect(code, contains("label: '$label'"), reason: label);
      }
    });
  });

  // 옆 클립은 그대로(정리 잡 반복 922). 위 테스트들은 클립이 하나뿐이라 아래 거르기
  // (`..where(clipId)`)를 통째로 빼도 통과했다. 빠지면 만들기·고치기가 **모든 클립의
  // 썸네일·제목·태그를 바꾸거나 지우고**, 읽기는 **모든 클립의 구간을** 붙이고,
  // 지우기는 **다른 클립이 받아 둔 영상까지** 지운다.
  group('옆 클립은 그대로', () {
    late int bystander;
    setUp(() async {
      final col = await db.collectionsDao.findOrCreate('옆 폴더', 'local');
      bystander = await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '옆',
            filePath: 'media/side.mp4',
            thumbnailFilePath: const Value('media/thumbnails/side.jpg'),
            durationMs: 5,
            collectionId: Value(col.id),
          ));
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: bystander,
          startMs: 0,
          endMs: 1,
          original: '옆 구간',
          pron: '',
          trans: ''));
      final tag =
          await db.into(db.tags).insert(TagsCompanion.insert(name: '옆 태그'));
      await db
          .into(db.clipTags)
          .insert(ClipTagsCompanion.insert(clipId: bystander, tagId: tag));
    });

    Future<Clip> side() =>
        (db.select(db.clips)..where((c) => c.id.equals(bystander))).getSingle();

    test('다른 클립을 만들고 고쳐도 제목·썸네일·폴더·구간·태그가 그대로', () async {
      final before = await side();
      await repo.addMedia(
          collectionName: '새',
          clipTitle: '새 클립',
          filePath: video,
          durationMs: 1,
          segments: [_seg(0, 'n')],
          tags: ['새 태그']);
      final added = (await db.select(db.clips).get())
          .singleWhere((c) => c.id != bystander);
      await repo.updateMedia(
          clipId: added.id,
          collectionName: '새',
          clipTitle: '고친 클립',
          filePath: '',
          durationMs: 2,
          segments: [_seg(0, 'm')],
          tags: ['고친 태그']);

      final after = await side();
      expect([after.title, after.thumbnailFilePath, after.collectionId],
          [before.title, before.thumbnailFilePath, before.collectionId]);
      expect(await segmentTexts(bystander), ['옆 구간']);
      expect(await tagNames(bystander), {'옆 태그'});
    });

    test('하나 읽기는 그 클립의 구간만', () async {
      final mine = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'm', filePath: 'rel.mp4', durationMs: 1));
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: mine,
          startMs: 7,
          endMs: 8,
          original: '내 구간',
          pron: '',
          trans: ''));
      final view = (await repo.fetchClipById(mine))!;
      expect([for (final s in view.segments) s.original], ['내 구간']);
    });

    test('지우기는 그 클립이 받아 둔 파일만', () async {
      final keep = File('${docs.path}/media/cache/side.mp4');
      await keep.parent.create(recursive: true);
      await keep.writeAsString('x');
      await db.into(db.clipCacheEntries).insert(
          ClipCacheEntriesCompanion.insert(
              clipId: bystander,
              provider: 'server',
              ownerScope: 'app_account',
              ownerKey: 'u1',
              filePath: 'media/cache/side.mp4'));
      final gone = await db.into(db.clips).insert(
          ClipsCompanion.insert(title: 'g', filePath: '', durationMs: 1));

      expect(await repo.deleteClipById(gone), isTrue);
      expect(keep.existsSync(), isTrue);
      expect(await side(), isNotNull);
    });
  });
}
