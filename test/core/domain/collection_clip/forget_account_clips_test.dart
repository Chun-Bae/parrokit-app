// 탈퇴한 계정이 서버에 두었던 클립을 이 폰에서 치우기(손님 눈 목록 34 '비2', 12-26).
//
// 전에는 제목·자막과 받아 둔 영상이 폰에 남아 자리만 차지했다. 이 기기에만 있는
// 클립과 다른 계정의 클립은 하나도 건드리면 안 된다.
//
// 실행: flutter test test/core/domain/collection_clip/forget_account_clips_test.dart
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.docs);
  final String docs;
  @override
  Future<String?> getApplicationDocumentsPath() async => docs;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const server = ClipStorageConstants.storageModeServer;
  const account = ClipStorageConstants.ownerScopeAppAccount;

  late Directory docs;
  late AppDatabase db;
  late ClipProvider clips;
  String? uid;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('forget_clips');
    PathProviderPlatform.instance = _Paths(docs.path);
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    // 탈퇴가 끝난 뒤라 로그인한 사람이 없다.
    uid = null;
    clips = ClipProvider(db, currentUid: () => uid);
  });

  tearDown(() async {
    clips.dispose();
    await db.close();
    await docs.delete(recursive: true);
  });

  String file(String name) {
    File('${docs.path}/$name').writeAsBytesSync([1, 2, 3]);
    return name;
  }

  bool exists(String name) => File('${docs.path}/$name').existsSync();

  Future<int> folder(String name, String mode) =>
      db.into(db.collections).insert(
          CollectionsCompanion.insert(name: name, storageMode: Value(mode)));

  Future<int> group(String name, String mode, List<int> folders) async {
    final id = await db
        .into(db.groups)
        .insert(GroupsCompanion.insert(name: name, storageMode: Value(mode)));
    for (final folder in folders) {
      await db.into(db.groupCollections).insert(
          GroupCollectionsCompanion.insert(groupId: id, collectionId: folder));
    }
    return id;
  }

  /// [owner]가 null이면 이 기기에만 있는 클립.
  Future<int> clip(String title,
      {String? owner, int? inFolder, String? source, String? cached}) async {
    final id = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: title,
          filePath: owner == null ? source ?? '' : '',
          sourceFilePath: Value(source),
          thumbnailFilePath: Value(file('$title.jpg')),
          durationMs: 1000,
          collectionId: Value(inFolder),
          storageMode: Value(
              owner == null ? ClipStorageConstants.storageModeLocal : server),
          ownerScope: Value(
              owner == null ? ClipStorageConstants.ownerScopeDevice : account),
          ownerKey: Value(owner),
        ));
    await db.into(db.segments).insert(SegmentsCompanion.insert(
        clipId: id,
        startMs: 0,
        endMs: 500,
        original: title,
        pron: '',
        trans: ''));
    if (cached != null) {
      await db.into(db.clipCacheEntries).insert(
          ClipCacheEntriesCompanion.insert(
              clipId: id,
              provider: ClipStorageConstants.providerServer,
              ownerScope: account,
              ownerKey: owner!,
              filePath: cached));
    }
    return id;
  }

  Future<List<String>> titles() async =>
      [for (final c in await db.select(db.clips).get()) c.title];

  test('그 계정의 서버 클립만 자막·영상·그림까지 지운다', () async {
    await clip('mine', source: file('mine.mp4'));
    await clip('left', owner: 'mom', cached: file('left.mp4'));
    await clip('moved', owner: 'mom', source: file('moved.mp4'));
    await clip('kid', owner: 'kid', cached: file('kid.mp4'));

    await clips.migrationService.forgetAccountClips('mom');

    expect(await titles(), ['mine', 'kid']);
    expect([for (final s in await db.select(db.segments).get()) s.original],
        ['mine', 'kid']);
    expect(await db.select(db.clipCacheEntries).get(), hasLength(1));
    for (final name in ['left.mp4', 'left.jpg', 'moved.mp4', 'moved.jpg']) {
      expect(exists(name), isFalse, reason: name);
    }
    for (final name in ['mine.mp4', 'mine.jpg', 'kid.mp4', 'kid.jpg']) {
      expect(exists(name), isTrue, reason: name);
    }
  });

  test('남은 클립이 같은 영상을 쓰면 그 영상은 둔다', () async {
    final shared = file('shared.mp4');
    await clip('mine', source: shared);
    await clip('left', owner: 'mom', source: shared);

    await clips.migrationService.forgetAccountClips('mom');

    expect(await titles(), ['mine']);
    expect(exists('shared.mp4'), isTrue);
  });

  test('비게 된 서버 폴더만 없앤다', () async {
    const local = ClipStorageConstants.storageModeLocal;
    final moms = await folder('엄마 여행', server);
    final kids = await folder('아이 여행', server);
    final emptyLocal = await folder('빈 기기 폴더', local);
    await group('엄마 묶음', server, [moms]);
    await group('아이 묶음', server, [kids]);
    await group('기기 묶음', local, [emptyLocal]);
    await clip('left', owner: 'mom', inFolder: moms);
    await clip('kid', owner: 'kid', inFolder: kids);

    await clips.migrationService.forgetAccountClips('mom');

    expect([for (final c in await db.select(db.collections).get()) c.name],
        ['아이 여행', '빈 기기 폴더']);
    expect([for (final g in await db.select(db.groups).get()) g.name],
        ['아이 묶음', '기기 묶음']);
  });

  test('남을 클립과 지워질 클립을 센다', () async {
    uid = 'mom';
    final repo = clips.migrationService;
    expect(await repo.countClipsBeforeLeaving(), (device: 0, server: 0));
    await clip('a');
    await clip('b');
    await clip('c', owner: 'mom');
    await clip('d', owner: 'kid');
    expect(await repo.countClipsBeforeLeaving(), (device: 2, server: 1));
    uid = null;
    expect(await repo.countClipsBeforeLeaving(), (device: 2, server: 0));
  });
}
