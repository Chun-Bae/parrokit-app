// v2 DB를 v3으로 올리기(정리 잡 반복 257).
//
// `migrateV2ToV3`는 테스트에서 한 줄도 돌지 않았다. 앱을 오래 쓴 사람의 기기 DB가 이 길로
// 올라온다. 틀리면 클립이 서버·드라이브 것으로 읽히거나 용량이 0으로 잡히거나, 최악이면
// 올리다 넘어져 앱이 안 열린다.
//
// v2 모양을 손으로 만든다(v3에서 더해진 표·칸을 뺀 것). `user_version = 2`로 두고 지금
// `AppDatabase`로 열면 drift가 `onUpgrade(from: 2)`를 부른다.
//
// - 클립·폴더·구간·태그는 그대로 남는다
// - 모든 클립은 이 기기 것(local·device·주인 키 없음), 원본 경로는 지금 경로
// - 용량은 파일을 재서 채운다(상대 경로는 앱 문서 폴더 기준, 절대 경로는 그대로, 없으면 0)
// - 폴더는 기기 것, 원격 id 없음 / 새 표(그룹·연결·캐시)를 쓸 수 있다
// - 다 열린 뒤 외래 키 검사가 다시 켜진다
//
// 실행: flutter test test/data/local/migrations/migration_v2_to_v3_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

/// v2 모양. v3에서 더해진 것(groups·group_collections·clip_source_refs·
/// clip_cache_entries 표, collections의 storage_mode·remote_id, clips의
/// source_file_path·thumbnail_file_path·owner_scope·owner_key·storage_mode·
/// storage_bytes)을 뺐다.
const _v2Schema = [
  'CREATE TABLE "collections" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL)',
  'CREATE TABLE "clips" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"collection_id" INTEGER NULL REFERENCES collections (id), '
      '"title" TEXT NOT NULL, "file_path" TEXT NOT NULL, '
      '"duration_ms" INTEGER NOT NULL)',
  'CREATE TABLE "segments" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"clip_id" INTEGER NOT NULL REFERENCES clips (id), '
      '"start_ms" INTEGER NOT NULL, "end_ms" INTEGER NOT NULL, '
      '"original" TEXT NOT NULL, "pron" TEXT NOT NULL, "trans" TEXT NOT NULL)',
  'CREATE TABLE "tags" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
      '"name" TEXT NOT NULL)',
  'CREATE TABLE "clip_tags" ("clip_id" INTEGER NOT NULL REFERENCES clips (id) '
      'ON DELETE CASCADE, "tag_id" INTEGER NOT NULL REFERENCES tags (id) '
      'ON DELETE CASCADE, PRIMARY KEY ("clip_id", "tag_id"))',
  'CREATE TABLE "recent_clip_views" ("clip_id" INTEGER NOT NULL REFERENCES '
      'clips (id) ON DELETE CASCADE, "last_seq" INTEGER NOT NULL, '
      'PRIMARY KEY ("clip_id"))',
];

void main() {
  late Directory docs;
  late String absoluteVideo;
  late AppDatabase db;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('migrate_v2');
    PathProviderPlatform.instance = _Paths(docs.path);
    // 상대 경로 클립(앱 문서 폴더 안)과 절대 경로 클립의 파일.
    await File('${docs.path}/media/rel.mp4').create(recursive: true);
    await File('${docs.path}/media/rel.mp4').writeAsBytes(List.filled(11, 1));
    absoluteVideo = '${docs.path}/abs.mp4';
    await File(absoluteVideo).writeAsBytes(List.filled(5, 1));

    db = AppDatabase.withExecutor(NativeDatabase.memory(setup: (raw) {
      for (final sql in _v2Schema) {
        raw.execute(sql);
      }
      raw.execute("INSERT INTO collections (id, name) VALUES (1, '여행')");
      raw.execute('INSERT INTO clips (id, collection_id, title, file_path, '
          "duration_ms) VALUES (1, 1, '상대', 'media/rel.mp4', 1000)");
      raw.execute('INSERT INTO clips (id, collection_id, title, file_path, '
          "duration_ms) VALUES (2, 1, '절대', '$absoluteVideo', 2000)");
      raw.execute('INSERT INTO clips (id, collection_id, title, file_path, '
          "duration_ms) VALUES (3, NULL, '없음', 'media/gone.mp4', 3000)");
      raw.execute('INSERT INTO segments (clip_id, start_ms, end_ms, original, '
          "pron, trans) VALUES (1, 0, 500, 'hi', '', '안녕')");
      raw.execute("INSERT INTO tags (id, name) VALUES (1, '여름')");
      raw.execute('INSERT INTO clip_tags (clip_id, tag_id) VALUES (1, 1)');
      raw.execute('PRAGMA user_version = 2');
    }));
  });

  tearDown(() async {
    await db.close();
    await docs.delete(recursive: true);
  });

  Future<Map<int, Clip>> clips() async =>
      {for (final c in await db.select(db.clips).get()) c.id: c};

  test('클립·폴더·구간·태그는 그대로 남는다', () async {
    final all = await clips();
    expect(all.keys, unorderedEquals([1, 2, 3]));
    expect(all[1]!.title, '상대');
    expect(all[1]!.collectionId, 1);
    expect(all[3]!.collectionId, isNull);
    expect((await db.select(db.segments).get()).single.trans, '안녕');
    expect((await db.select(db.clipTags).get()).single.tagId, 1);
    expect((await db.select(db.collections).get()).single.name, '여행');
  });

  test('모든 클립은 이 기기 것, 원본 경로는 지금 경로', () async {
    for (final c in (await clips()).values) {
      expect(c.storageMode, 'local', reason: c.title);
      expect(c.ownerScope, 'device', reason: c.title);
      expect(c.ownerKey, isNull, reason: c.title);
      expect(c.sourceFilePath, c.filePath, reason: c.title);
      expect(c.thumbnailFilePath, isNull, reason: c.title);
    }
  });

  test('용량: 상대 경로는 문서 폴더 기준, 절대 경로는 그대로, 없으면 0', () async {
    final all = await clips();
    expect(all[1]!.storageBytes, 11);
    expect(all[2]!.storageBytes, 5);
    expect(all[3]!.storageBytes, 0);
  });

  test('폴더는 기기 것·원격 id 없음, 새 표를 쓸 수 있다', () async {
    final folder = (await db.select(db.collections).get()).single;
    expect(folder.storageMode, 'local');
    expect(folder.remoteId, isNull);

    final groupId =
        await db.into(db.groups).insert(GroupsCompanion.insert(name: '묶음'));
    await db.into(db.groupCollections).insert(
        GroupCollectionsCompanion.insert(groupId: groupId, collectionId: 1));
    await db.into(db.clipSourceRefs).insert(ClipSourceRefsCompanion.insert(
        clipId: 1,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        remoteDocId: 'd'));
    await db.into(db.clipCacheEntries).insert(ClipCacheEntriesCompanion.insert(
        clipId: 1,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        filePath: '/c',
        storageBytes: const Value(3)));
    expect(await db.select(db.groupCollections).get(), hasLength(1));
  });

  test('다 열린 뒤 외래 키 검사가 다시 켜진다', () async {
    await db.select(db.clips).get(); // 열기(올리기)를 끝낸다
    final row = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(row.data.values.single, 1);
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.single, 3);
  });

  // 앱이 꺼지면 판 번호는 2인 채로 칸 몇 개만 늘어 있다. 전에는 다음에 켤 때 같은
  // 칸을 또 넣다가 'duplicate column name'으로 넘어져, 그 뒤로 클립이 영영 안
  // 열렸다(손님 눈 목록 29 '누2', 12-26).
  group('바꾸는 사이 앱이 꺼졌다 다시 켜도 클립이 열린다', () {
    /// v2 파일에 [half]까지 바꿔 놓고(번호는 2 그대로) 지금 앱으로 연다.
    Future<Map<int, Clip>> reopen(List<String> half) async {
      final halfway = AppDatabase.withExecutor(NativeDatabase.memory(
        setup: (raw) {
          for (final sql in _v2Schema) {
            raw.execute(sql);
          }
          raw.execute("INSERT INTO collections (id, name) VALUES (1, '여행')");
          raw.execute('INSERT INTO clips (id, collection_id, title, file_path, '
              "duration_ms) VALUES (1, 1, '상대', 'media/rel.mp4', 1000)");
          for (final sql in half) {
            raw.execute(sql);
          }
          raw.execute('PRAGMA user_version = 2');
        },
      ));
      addTearDown(halfway.close);
      final folder = await halfway.select(halfway.collections).getSingle();
      expect((folder.name, folder.storageMode), ('여행', 'local'));
      return {
        for (final c in await halfway.select(halfway.clips).get()) c.id: c
      };
    }

    const folderColumns = [
      "ALTER TABLE collections ADD COLUMN storage_mode TEXT NOT NULL DEFAULT 'local'",
      'ALTER TABLE collections ADD COLUMN remote_id TEXT NULL',
    ];
    const clipColumns = [
      'ALTER TABLE clips ADD COLUMN source_file_path TEXT NULL',
      'ALTER TABLE clips ADD COLUMN thumbnail_file_path TEXT NULL',
      "ALTER TABLE clips ADD COLUMN storage_mode TEXT NOT NULL DEFAULT 'local'",
      'ALTER TABLE clips ADD COLUMN storage_bytes INTEGER NOT NULL DEFAULT 0',
      "ALTER TABLE clips ADD COLUMN owner_scope TEXT NOT NULL DEFAULT 'device'",
      'ALTER TABLE clips ADD COLUMN owner_key TEXT NULL',
    ];

    for (final (name, half) in [
      ('폴더 칸 하나만 늘었을 때', folderColumns.take(1).toList()),
      ('클립 칸을 늘리던 중일 때', [...folderColumns, ...clipColumns.take(3)]),
      ('칸은 다 늘고 번호만 못 바꿨을 때', [...folderColumns, ...clipColumns]),
    ]) {
      test(name, () async {
        final clip = (await reopen(half))[1]!;
        expect(clip.title, '상대');
        expect(clip.sourceFilePath, 'media/rel.mp4');
        expect(clip.storageBytes, 11);
        expect((clip.storageMode, clip.ownerScope), ('local', 'device'));
      });
    }
  });
}
