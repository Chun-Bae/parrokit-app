// 폰과 태블릿에서 같은 백업 클립을 따로 고치거나 지운 사람(손님 눈 목록 40 '아3').
//
// 백업한(서버) 클립을 고치면 기기 DB에만 적혔다. 다른 기기에는 끝내 안 가고, 새 폰
// 에서는 고치기 전 것이 나왔다. 기기 둘(DB 둘)을 서버 하나에 붙여 진짜 고치기와
// 진짜 받기로 돈다.
//
// 실행: flutter test test/core/domain/collection_clip/two_devices_clip_edit_test.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_file_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_item_query_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_remote_library_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_source_ref_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_thumbnail_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_remote_sync_datasource.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/library_entity_sync_coordinator.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/remote_doc_id_resolver.dart';
import 'package:parrokit/core/domain/collection_clip/data/repositories/clip_repository_impl.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_content.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/data/local/app_database.dart';

class _Drive extends GoogleDriveStorageService {
  @override
  Future<String?> currentAccountKey() async => null;
}

class _Thumbs implements ClipThumbnailDatasource {
  @override
  Future<String?> ensureThumbnailFile(
          {required int clipId,
          required String videoPath,
          String? existingThumbnailPath,
          String? remoteDocId}) async =>
      existingThumbnailPath;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Unused implements ClipFileSyncDatasource, ClipItemQueryDatasource {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}은 이 길에서 부르면 안 된다');
}

/// 서버에 적기를 막을 수 있는 자리(인터넷이 끊긴 채 앱이 꺼졌거나, 고친 것을
/// 보내지 않던 옛 앱).
class _Meta extends ClipFirestoreMetadataDatasource {
  _Meta(super.db, {super.firestore});
  bool sends = true;
  var sent = 0;

  @override
  Future<void> updateLibraryClipDoc(DocumentReference<Map<String, dynamic>> doc,
      Map<String, Object> changes) async {
    if (!sends) throw StateError('못 보냈다');
    sent++;
    await super.updateLibraryClipDoc(doc, changes);
  }
}

class _Device {
  _Device(FakeFirebaseFirestore fs)
      : db = AppDatabase.withExecutor(NativeDatabase.memory()) {
    final drive = _Drive();
    meta = _Meta(db, firestore: fs);
    final refs = ClipSourceRefDatasource(db, drive, currentUid: () => 'u1');
    folders = LibraryEntitySyncCoordinator(
      db,
      LibraryEntityRemoteSyncDatasource(meta, drive),
      RemoteDocIdResolver(),
      currentUid: () => 'u1',
    );
    sync = ClipRemoteLibrarySyncDatasource(db, meta, refs, drive, folders);
    final unused = _Unused();
    repo = ClipRepositoryImpl(
      db: db,
      sourceRefDatasource: refs,
      thumbnailDatasource: _Thumbs(),
      fileSyncDatasource: unused,
      itemQueryDatasource: unused,
      firestoreMetadataDatasource: meta,
      libraryEntitySyncCoordinator: folders,
    );
  }

  final AppDatabase db;
  late final _Meta meta;
  late final ClipRemoteLibrarySyncDatasource sync;
  late final ClipRepositoryImpl repo;
  late final LibraryEntitySyncCoordinator folders;

  Future<int> pull() async {
    await folders.pullServer('u1');
    return sync.pullServerClips('u1');
  }

  Future<Clip> clip() => db.select(db.clips).getSingle();

  Future<ClipContent> content() async =>
      (await ClipContent.onDevice(db, (await clip()).id))!;

  /// 고치기 화면에서 저장한 것과 같다. 안 준 칸은 지금 것 그대로다.
  Future<void> edit({
    String? title,
    String? folder,
    List<String>? lines,
    List<String>? tags,
  }) async {
    final now = await content();
    final clip = await this.clip();
    await repo.updateMedia(
      clipId: clip.id,
      collectionName: folder ?? now.folder,
      clipTitle: title ?? now.title,
      filePath: clip.filePath,
      durationMs: clip.durationMs,
      segments: [
        for (final (i, line) in (lines ?? now.lines).indexed)
          Segment(
              id: 0,
              clipId: 0,
              startMs: i * 1000,
              endMs: i * 1000 + 900,
              original: line,
              pron: '',
              trans: ''),
      ],
      tags: tags ?? now.tags.toList(),
    );
  }

  /// 마지막으로 받은 때를 어제로 돌린다. DB는 초까지만 적어서, 테스트처럼 1초
  /// 안에 오가면 앞뒤를 못 가린다.
  Future<void> longAgo() =>
      db.update(db.clipSourceRefs).write(ClipSourceRefsCompanion(
          lastSyncedAt:
              Value(DateTime.now().subtract(const Duration(days: 1)))));
}

extension on ClipContent {
  List<String> get lines => [for (final s in segments) '${s['original']}'];
}

void main() {
  late FakeFirebaseFirestore fs;
  late _Device phone;
  late _Device tablet;

  DocumentReference<Map<String, dynamic>> doc() =>
      fs.collection('users/u1/namespaces/library/clips').doc('d1');

  setUp(() async {
    fs = FakeFirebaseFirestore();
    // 옛 앱이 올린 문서. 고친 때가 없다.
    await doc().set({
      'title': '여행 영상',
      'durationMs': 5000,
      'remoteDocId': 'd1',
      'storagePath': 'users/u1/clips/d1/video.mp4',
      'collectionName': '여행',
      'segments': [
        {
          'startMs': 0,
          'endMs': 900,
          'original': 'one',
          'pron': '',
          'trans': ''
        },
        {
          'startMs': 1000,
          'endMs': 1900,
          'original': 'two',
          'pron': '',
          'trans': ''
        },
      ],
      'tags': ['여름'],
      'updatedAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    });
    phone = _Device(fs);
    tablet = _Device(fs);
    await phone.pull();
    await tablet.pull();
  });

  tearDown(() async {
    await phone.db.close();
    await tablet.db.close();
  });

  test('폰에서 고친 제목·자막·태그·폴더가 태블릿에 온다', () async {
    final before = await tablet.clip();
    await phone.edit(
        title: '제주',
        folder: '제주도',
        lines: ['one', 'two!', 'three'],
        tags: ['바다', '겨울']);
    expect(phone.meta.sent, 1);

    expect(await tablet.pull(), 1, reason: '바뀌었으니 목록을 다시 읽어야 한다');
    final got = await tablet.content();
    expect(got.title, '제주');
    expect(got.folder, '제주도');
    expect(got.lines, ['one', 'two!', 'three']);
    expect(got.tags, {'바다', '겨울'});
    final after = await tablet.clip();
    expect([
      after.id,
      after.storageMode,
      after.filePath
    ], [
      before.id,
      before.storageMode,
      before.filePath
    ], reason: '같은 클립이고 영상은 그대로다');

    expect(await tablet.pull(), 0, reason: '같은 것을 두 번 받지 않는다');
    expect(tablet.meta.sent, 0, reason: '받은 것을 도로 보내지 않는다');
    expect(await phone.pull(), 0);
    expect(phone.meta.sent, 1);
  });

  test('여러 개 옮기기로 바꾼 폴더도 태블릿에 온다', () async {
    final id = (await phone.clip()).id;
    await phone.repo.moveToFolders({id: '여행/제주'});
    expect(phone.meta.sent, 1);
    expect(await tablet.pull(), 1);
    final got = await tablet.content();
    expect(got.folder, '여행/제주');
    expect(got.title, '여행 영상');
    expect(got.lines, ['one', 'two']);
    expect(got.tags, {'여름'});

    await phone.repo.moveToFolders({id: '여행/제주'});
    expect(phone.meta.sent, 1, reason: '같은 폴더면 보낼 것이 없다');
  });

  test('새 폰에도 고친 것이 온다', () async {
    await phone.edit(title: '제주', lines: ['only']);
    final fresh = _Device(fs);
    addTearDown(fresh.db.close);
    await fresh.pull();
    expect((await fresh.content()).title, '제주');
    expect((await fresh.content()).lines, ['only']);
  });

  test('두 기기에서 서로 다른 칸을 고치면 둘 다 남는다', () async {
    await phone.edit(title: '제주');
    await tablet.edit(tags: ['겨울']);
    await phone.longAgo();
    await tablet.longAgo();
    await phone.pull();
    await tablet.pull();
    for (final device in [phone, tablet]) {
      final got = await device.content();
      expect(got.title, '제주');
      expect(got.tags, {'겨울'});
      expect(got.lines, ['one', 'two']);
    }
  });

  test('같은 칸을 고치면 나중에 고친 것으로 둘이 같아진다', () async {
    await phone.edit(title: '폰');
    await tablet.edit(title: '태블릿');
    await phone.longAgo();
    await tablet.longAgo();
    await phone.pull();
    await tablet.pull();
    expect((await phone.content()).title, '태블릿');
    expect((await tablet.content()).title, '태블릿');
  });

  // 고친 것을 보내지 않던 앱에서 자막을 고쳐 둔 사람이 가장 많다. 앱을 올린 첫 실행에
  // 서버의 옛 내용을 받으면 고쳐 둔 자막이 사라진다.
  test('옛 앱에서 고쳐 둔 것은 서버의 옛 내용에 덮이지 않고 올라간다', () async {
    phone.meta.sends = false;
    await phone.edit(title: '제주', lines: ['one', 'fixed']);
    expect((await doc().get()).data()!['title'], '여행 영상');

    phone.meta.sends = true;
    expect(await phone.pull(), 0);
    expect((await phone.content()).lines, ['one', 'fixed']);
    await tablet.pull();
    expect((await tablet.content()).title, '제주');
    expect((await tablet.content()).lines, ['one', 'fixed']);
  });

  test('폰 시계가 앞서 있어도 태블릿에서 고친 것을 받는다', () async {
    // 올릴 때 폰 시계로 적어 둔 때가 내일이다.
    await phone.db.update(phone.db.clipSourceRefs).write(
        ClipSourceRefsCompanion(
            lastSyncedAt: Value(DateTime.now().add(const Duration(days: 1)))));
    await phone.pull();
    await tablet.edit(title: '태블릿');
    await phone.pull();
    expect((await phone.content()).title, '태블릿');
    expect(phone.meta.sent, 0);
  });

  test('자막과 태그를 비운 옛 기기가 서버 것을 지우지 않는다', () async {
    phone.meta.sends = false;
    await phone.edit(title: '제주', lines: [], tags: []);
    phone.meta.sends = true;
    await phone.pull();
    final server = (await doc().get()).data()!;
    expect(server['title'], '제주');
    expect(server['segments'], hasLength(2));
    expect(server['tags'], ['여름']);
  });

  test('태그를 모두 떼면 다른 기기에서도 떨어진다', () async {
    await phone.edit(tags: []);
    await tablet.pull();
    expect((await tablet.content()).tags, isEmpty);
  });

  test('폴더에서 빼면 다른 기기에서는 미분류로 간다', () async {
    await phone.edit(folder: '');
    await tablet.pull();
    expect((await doc().get()).data()!.containsKey('collectionName'), isFalse);
    final folder = await tablet.db.collectionsDao
        .findById((await tablet.clip()).collectionId!);
    expect(folder!.name, ClipContent.uncategorized);
  });

  test('태블릿에서 지운 클립은 폰에서 고쳐도 되살아나지 않는다', () async {
    await doc().delete();
    await phone.edit(title: '제주');
    expect((await doc().get()).exists, isFalse);
    await phone.pull();
    expect(await phone.db.select(phone.db.clips).get(), isEmpty);
    await tablet.pull();
    expect(await tablet.db.select(tablet.db.clips).get(), isEmpty);
  });

  // 폴더 이름을 바꾸면 폴더 문서만 바뀌고 클립 문서에는 옛 이름이 남는다. 새 폰은
  // 옛 이름의 폴더를 새로 만들어 그 안에 클립을 넣었다.
  test('폴더 이름을 바꾸면 새 폰에도 그 폴더 하나만 있다', () async {
    final folder = await phone.folders.createCollection('유럽', 'server');
    await phone.edit(folder: '유럽');
    await phone.folders.renameCollection(folder.id, '유럽 여행');
    await phone.pull();

    final fresh = _Device(fs);
    addTearDown(fresh.db.close);
    await fresh.pull();
    expect((await fresh.content()).folder, '유럽 여행');
    expect([
      for (final c in await fresh.db.select(fresh.db.collections).get()) c.name
    ], [
      '유럽 여행'
    ]);
  });

  test('이 기기에만 있는 클립을 고치면 서버에 적지 않는다', () async {
    await (phone.db.update(phone.db.clips))
        .write(const ClipsCompanion(storageMode: Value('local')));
    await phone.edit(title: '제주');
    expect(phone.meta.sent, 0);
    expect((await doc().get()).data()!['title'], '여행 영상');
  });

  test('바꾸지 않고 저장하면 서버에 적지 않는다', () async {
    await phone.edit();
    expect(phone.meta.sent, 0);
  });
}
