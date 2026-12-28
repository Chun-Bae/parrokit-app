// 보관함 화면이 그룹·콜렉션·클립을 고르고 목록 항목을 만드는 길(정리 잡 반복 224).
//
// `clip_provider.dart`는 523줄 중 43줄만 돌았다. 콜렉션을 고르는 길(`selectCollection`)이
// 목록 항목을 만들며 `FirebaseAuth.instance`를 직접 읽어 테스트에서 돌 수 없었다. 반복 224에서
// `currentUid`·`googleDriveStorageService`를 받게 했다(기본값은 그대로).
//
// 묶는 약속:
// - 저장위치 탭을 바꾸면 그 탭의 그룹만, 고른 것은 모두 비운다
// - 그룹 null = 그룹 없는 콜렉션, -1 = 그 탭 전체, id = 그 그룹 것
// - 콜렉션 null = 콜렉션 없는 클립, -1 = (그룹 루트) 그 탭 전체(만든 차례) / (그룹 안) 그 그룹 콜렉션들의 클립
// - 항목: 태그·구간(시작 순)을 붙이고, 기기 클립은 원본 경로를, 원격 클립은 **지금 계정의 캐시** 경로를 쓴다
//   **지금 동작(결함 후보, 반복 214): 드라이브 클립 캐시도 앱 계정 uid로 찾는다**
// - 만들기·이름 바꾸기·지우기(기기 탭), 이름 겹침은 같은 탭 안에서만
// - 선택·메뉴·옮기기 덮개 상태
//
// 실행: flutter test test/core/state/clip_provider_library_test.dart
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';

const _local = ClipStorageConstants.storageModeLocal;
const _server = ClipStorageConstants.storageModeServer;
const _drive = ClipStorageConstants.storageModeGoogleDrive;

class _Drive extends GoogleDriveStorageService {
  String? account;
  @override
  Future<String?> currentAccountKey() async => account;
  @override
  Future<bool> hasConnectedAccount() async => account != null;
  @override
  Future<GoogleDriveStorageQuota?> fetchStorageQuota() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _Drive drive;
  String? uid;
  late ClipProvider p;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    drive = _Drive();
    uid = null;
    p = ClipProvider(db, currentUid: () => uid, googleDriveStorageService: drive);
  });

  tearDown(() async {
    // 화면 전환 뒤 백그라운드 용량 갱신이 끝나게 둔다.
    await pumpEventQueue();
    p.dispose();
    await db.close();
  });

  Future<int> addGroup(String name, [String mode = _local]) =>
      db.groupsDao.insertGroup(name, mode);

  Future<int> addCollection(String name,
      {String mode = _local, int? inGroup}) async {
    final id = await db.into(db.collections).insert(
        CollectionsCompanion.insert(name: name, storageMode: Value(mode)));
    if (inGroup != null) {
      await db.into(db.groupCollections).insert(
          GroupCollectionsCompanion.insert(groupId: inGroup, collectionId: id));
    }
    return id;
  }

  Future<int> addClip(String title,
          {String mode = _local,
          int? inCollection,
          String ownerScope = 'device',
          String? ownerKey,
          String? source}) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
            title: title,
            filePath: '/f/$title.mp4',
            durationMs: 1000,
            storageMode: Value(mode),
            collectionId: Value(inCollection),
            ownerScope: Value(ownerScope),
            ownerKey: Value(ownerKey),
            sourceFilePath: Value(source),
          ));

  List<String> names(Iterable<dynamic> rows) =>
      [for (final r in rows) r.name as String];
  List<String> titles() => [for (final i in p.clipItems) i.clip.title];

  group('저장위치 탭과 그룹', () {
    test('탭을 바꾸면 그 탭 그룹만 이름 차례로, 고른 것은 모두 비운다', () async {
      await addGroup('나', _local);
      await addGroup('가', _local);
      await addGroup('서버', _server);
      await p.setActiveStorageMode(_local);
      expect(names(p.groups), ['가', '나']);

      final g = p.groups.first.id;
      await p.selectGroup(g);
      expect(p.selectedGroupId, g);
      await p.setActiveStorageMode(_server);
      expect(p.activeStorageMode, _server);
      expect(names(p.groups), ['서버']);
      expect(p.selectedGroupId, isNull);
      expect(p.collections, isEmpty);
    });

    test('그룹 null은 그룹 없는 콜렉션, -1은 탭 전체, id는 그 그룹 것', () async {
      final g = await addGroup('g');
      await addCollection('밖');
      await addCollection('안', inGroup: g);
      await addCollection('서버', mode: _server);
      await p.setActiveStorageMode(_local);

      await p.selectGroup(null);
      expect(names(p.collections), ['밖']);
      await p.selectGroup(-1);
      expect(names(p.collections)..sort(), ['밖', '안']);
      await p.selectGroup(g);
      expect(names(p.collections), ['안']);
    });
  });

  group('콜렉션 고르기와 목록 항목', () {
    test('null은 콜렉션 없는 클립, id는 그 콜렉션 클립', () async {
      final c = await addCollection('c');
      await addClip('떠돌이');
      await addClip('안1', inCollection: c);
      await p.setActiveStorageMode(_local);
      await p.selectCollection(null);
      expect(titles(), ['떠돌이']);
      await p.selectCollection(c);
      expect(p.selectedCollectionId, c);
      expect(titles(), ['안1']);
    });

    test('-1은 그룹 루트에서는 탭 전체(만든 차례), 그룹 안에서는 그 콜렉션들 것', () async {
      final g = await addGroup('g');
      final inG = await addCollection('안', inGroup: g);
      final outG = await addCollection('밖');
      await addClip('a', inCollection: inG);
      await addClip('b', inCollection: outG);
      await addClip('서버', mode: _server, ownerScope: 'app_account', ownerKey: 'u1');
      uid = 'u1';
      await p.setActiveStorageMode(_local);

      await p.selectGroup(-1);
      await p.selectCollection(-1);
      expect(titles(), ['a', 'b'], reason: '이 탭 것만, 만든 차례로');

      await p.selectGroup(g);
      await p.selectCollection(-1);
      expect(titles(), ['a']);

      // 그룹을 안 고른 때(null)도 탭 전체다. 그룹 루트(-1)만 보던 테스트라
      // `||`를 `&&`로 바꿔도 통과했다(정리 잡 반복 633).
      await p.selectGroup(null);
      await p.selectCollection(-1);
      expect(titles(), ['a', 'b']);
    });

    test('태그와 구간(시작 순)을 붙인다', () async {
      final id = await addClip('t');
      final tag = await db.into(db.tags).insert(TagsCompanion.insert(name: '여행'));
      await db.into(db.clipTags)
          .insert(ClipTagsCompanion.insert(clipId: id, tagId: tag));
      for (final start in [500, 100]) {
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: id,
            startMs: start,
            endMs: start + 50,
            original: 'o$start',
            pron: '',
            trans: ''));
      }
      await p.selectCollection(null);
      final item = p.clipItems.single;
      expect([for (final t in item.tags) t.name], ['여행']);
      expect([for (final s in item.segments) s.startMs], [100, 500]);
      expect(p.tagsByClip[id]?.single.name, '여행');
    });

    // 클립마다 제 구간만(정리 잡 반복 919). 위 테스트는 클립이 하나뿐이라 구간 고르기의
    // `..where(clipId)`를 빼도 통과했다 - 그러면 목록의 클립마다 모든 클립의 구간이
    // 붙는다.
    test('클립이 여럿이면 클립마다 제 구간만 붙인다', () async {
      final a = await addClip('a');
      final b = await addClip('b');
      for (final (clip, start) in [(a, 10), (b, 20), (b, 30)]) {
        await db.into(db.segments).insert(SegmentsCompanion.insert(
            clipId: clip,
            startMs: start,
            endMs: start + 5,
            original: 'o$start',
            pron: '',
            trans: ''));
      }
      await p.selectCollection(null);
      final starts = {
        for (final i in p.clipItems)
          i.clip.title: [for (final s in i.segments) s.startMs]
      };
      expect(starts, {
        'a': [10],
        'b': [20, 30],
      });
    });

    test('기기 클립은 원본 경로가 있으면 그걸 쓴다', () async {
      await addClip('a', source: '/orig/a.mp4');
      await addClip('b');
      await p.selectCollection(null);
      expect([for (final i in p.clipItems) i.clip.filePath],
          ['/orig/a.mp4', '/f/b.mp4']);
    });

    Future<void> cache(int clipId, String provider, String scope, String key,
            String path) =>
        db.into(db.clipCacheEntries).insert(ClipCacheEntriesCompanion.insert(
            clipId: clipId,
            provider: provider,
            ownerScope: scope,
            ownerKey: key,
            filePath: path));

    test('서버 클립은 남의 것이 아닌 지금 계정의 캐시 경로를 쓰고, 로그아웃이면 안 보인다', () async {
      final id = await addClip('s',
          mode: _server, ownerScope: 'app_account', ownerKey: 'u1');
      await cache(id, _server, ClipStorageConstants.ownerScopeAppAccount, 'u1',
          '/cache/u1.mp4');
      await cache(id, _server, ClipStorageConstants.ownerScopeAppAccount, 'u2',
          '/cache/u2.mp4');
      uid = 'u1';
      await p.selectCollection(null);
      expect(p.clipItems.single.clip.filePath, '/cache/u1.mp4');

      uid = null;
      await p.selectCollection(null);
      expect(p.clipItems, isEmpty, reason: '로그아웃이면 서버 클립은 안 보인다');
    });

    test('지금 동작(결함 후보): 드라이브 클립 캐시를 드라이브 계정이 아니라 앱 uid로 찾는다', () async {
      final id = await addClip('d',
          mode: _drive, ownerScope: 'cloud_account', ownerKey: 'me@x.com');
      drive.account = 'me@x.com';
      uid = 'u1';
      await cache(id, _drive, ClipStorageConstants.ownerScopeCloudAccount,
          'me@x.com', '/cache/drive.mp4');
      await p.selectCollection(null);
      expect(p.clipItems.single.clip.filePath, '/f/d.mp4',
          reason: '드라이브 계정 키로 적힌 캐시를 못 찾는다');

      await cache(id, _drive, ClipStorageConstants.ownerScopeCloudAccount, 'u1',
          '/cache/by-app-uid.mp4');
      await p.selectCollection(null);
      expect(p.clipItems.single.clip.filePath, '/cache/by-app-uid.mp4');
    });
  });

  group('만들기·이름 바꾸기·지우기(기기 탭)', () {
    setUp(() => p.setActiveStorageMode(_local));

    test('그룹을 만들고 이름을 바꾼다', () async {
      await p.createGroup('새 그룹');
      expect(names(p.groups), ['새 그룹']);
      await p.renameGroup(p.groups.single.id, '바뀐 그룹');
      expect(names(p.groups), ['바뀐 그룹']);
    });

    test('그룹 안에서 만든 콜렉션은 그 그룹에 매이고, 루트(-1)에서는 안 매인다', () async {
      final g = await addGroup('g');
      await p.selectGroup(g);
      await p.createCollection('안');
      expect(names(p.collections), ['안']);
      expect(await p.getGroupIdsForCollection(p.collections.single.id), [g]);

      await p.selectGroup(-1);
      await p.createCollection('밖');
      final out = p.collections.firstWhere((c) => c.name == '밖');
      expect(await p.getGroupIdsForCollection(out.id), isEmpty);
    });

    test('그룹을 지우면 목록에서 빠지고 덮개가 성공으로 끝난다', () async {
      final g = await addGroup('g');
      await p.loadGroups();
      await p.deleteGroupById(g);
      expect(p.groups, isEmpty);
      expect(p.storageTransferSucceeded, isTrue);
      expect(p.storageTransferError, isNull);
    });

    test('이름 겹침은 같은 탭의 그룹·콜렉션 안에서만 본다', () async {
      await addGroup('겹침');
      await addCollection('콜', mode: _server);
      expect(await p.isNameExists('겹침'), isTrue);
      expect(await p.isNameExists('겹침', storageMode: _server), isFalse);
      expect(await p.isNameExists('콜'), isFalse);
      expect(await p.isNameExists('콜', storageMode: _server), isTrue);
    });

    test('그룹·콜렉션 매핑을 통째로 바꾼다', () async {
      final g1 = await addGroup('g1');
      final g2 = await addGroup('g2');
      final c1 = await addCollection('c1', inGroup: g1);
      final c2 = await addCollection('c2');
      await p.updateGroupsForCollection(c1, [g2]);
      expect(await p.getGroupIdsForCollection(c1), [g2]);
      await p.updateCollectionsForGroup(g1, [c1, c2]);
      expect((await p.getCollectionIdsForGroup(g1))..sort(), [c1, c2]..sort());
      expect(await p.getGroupIdsForCollection(c1), unorderedEquals([g1, g2]));
    });

    // 한 콜렉션의 매핑만 바꾼다(정리 잡 반복 918). 위 테스트는 다른 콜렉션에 연결이
    // 없어서 지우기의 `..where(collectionId)`를 빼도 통과했다 - 그러면 **한 폴더의
    // 그룹을 바꿀 때 다른 모든 폴더가 그룹에서 빠진다.**
    // 그룹에서 뺀 콜렉션은 빠진다(정리 잡 반복 931). 위 테스트는 더하기만 봐서 옛 연결
    // 지우기의 `.go()`를 빼도(지우기를 안 해도) 통과했다 - 빠지면 **그룹에서 폴더를 빼도
    // 그대로 남는다.**
    test('그룹의 콜렉션을 줄이면 뺀 콜렉션은 그룹에서 빠진다', () async {
      final g = await addGroup('g');
      final c1 = await addCollection('c1', inGroup: g);
      final c2 = await addCollection('c2', inGroup: g);
      await p.updateCollectionsForGroup(g, [c2]);
      expect(await p.getCollectionIdsForGroup(g), [c2]);
      expect(await p.getGroupIdsForCollection(c1), isEmpty);
    });

    test('한 콜렉션의 그룹을 바꿔도 다른 콜렉션의 그룹은 그대로', () async {
      final g1 = await addGroup('g1');
      final g2 = await addGroup('g2');
      final c1 = await addCollection('c1', inGroup: g1);
      final c2 = await addCollection('c2', inGroup: g1);
      await p.updateGroupsForCollection(c1, [g2]);
      expect(await p.getGroupIdsForCollection(c1), [g2]);
      expect(await p.getGroupIdsForCollection(c2), [g1]);
    });
  });

  group('덮개', () {
    test('덮개: 시작·진행·끝(0.7초 뒤 닫힘)', () {
      fakeAsync((async) {
        p.startStorageTransfer(3, '옮기는 중');
        expect(p.shouldShowStorageTransferOverlay, isTrue);
        expect(p.storageTransferTitle, '클립을 옮기는 중');
        p.updateStorageTransfer(2, '2개째');
        expect(p.storageTransferProgress, 2);
        expect(p.storageTransferTotal, 3);
        p.endStorageTransfer();
        expect(p.isStorageTransferRunning, isFalse);
        expect(p.storageTransferProgress, 3);
        expect(p.shouldShowStorageTransferOverlay, isTrue);
        async.elapse(const Duration(milliseconds: 699));
        expect(p.storageTransferSucceeded, isTrue);
        async.elapse(const Duration(milliseconds: 1));
        expect(p.shouldShowStorageTransferOverlay, isFalse);
      });
    });

    test('전체를 모르면 진행 값을 전체로 삼는다', () {
      p.startStorageTransfer(0, '지우는 중');
      p.updateStorageTransfer(4, '...');
      expect(p.storageTransferTotal, 4);
    });

    test('계정 전환 초기화는 덮개·드라이브 연결 표시를 모두 끈다', () {
      p.startStorageTransfer(2, '옮기는 중');
      p.resetTransientUiState();
      expect(p.shouldShowStorageTransferOverlay, isFalse);
      expect(p.shouldShowGoogleDriveLinkBanner, isFalse);
      expect(p.storageTransferTotal, 0);
    });
  });
}
