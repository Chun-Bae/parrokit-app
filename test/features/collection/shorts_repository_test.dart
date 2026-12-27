// 쇼츠 피드에 무엇이 나오나(정리 잡 반복 213, `shorts_repository` 커버리지 1 / 61줄).
//
// 반복 213에서 로그인 계정을 받게 했다(기본값은 그대로). 지금 동작을 그대로 못 박는다:
// - 기기 클립과 **지금 앱 계정의 서버 클립**만 나온다
// - **지금 동작: 드라이브 클립은 안 나온다**(라이브러리 목록에는 보인다 - 결함 후보, 사용자 몫)
// - 틀 경로: 기기는 원본, 서버는 지금 계정이 받아 둔 파일, 없으면 빈 경로
//
// 실행: flutter test test/features/collection/shorts_repository_test.dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/clip/shorts/data/shorts_repository.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _PathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  @override
  Future<String?> getApplicationDocumentsPath() async => '/docs';
}

void main() {
  late AppDatabase db;
  String? uid;
  late ShortsRepository repo;

  /// 기기에서 사라진 영상의 경로.
  var gone = <String>{};
  var online = true;

  setUp(() {
    online = true;
    PathProviderPlatform.instance = _PathProvider();
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    uid = 'u1';
    gone = {};
    repo = ShortsRepository(db,
        currentUid: () => uid,
        hasVideo: (path) async => !gone.contains(path),
        online: () async => online);
  });

  tearDown(() => db.close());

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

  Future<Map<String, String>> feed({int limit = 50}) async => {
        for (final item in await repo.getRandomClips(limit: limit))
          item.clip.title: item.clip.filePath,
      };

  test('기기 클립과 지금 앱 계정의 서버 클립만', () async {
    await clip('device');
    await clip('mine',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await clip('theirs',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u2');
    await clip('drive',
        storageMode: 'gdrive', ownerScope: 'cloud_account', ownerKey: 'me@x');
    expect((await feed()).keys.toSet(), {'device', 'mine'},
        reason: '지금 동작: 드라이브 클립은 쇼츠에 안 나온다');
  });

  test('로그아웃하면 기기 클립만', () async {
    await clip('device');
    await clip('mine',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    uid = null;
    expect((await feed()).keys, ['device']);
  });

  // 비행기에서 넘길 때마다 못 연다는 말만 뜨지 않게(손님 눈 목록 37 '베2').
  test('인터넷이 없으면 안 받은 서버 클립은 빼고, 그것뿐이면 그대로 둔다', () async {
    Future<int> server(String title) => clip(title,
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    Future<void> cache(int id, String path) =>
        db.into(db.clipCacheEntries).insert(ClipCacheEntriesCompanion.insert(
            clipId: id,
            provider: 'server',
            ownerScope: 'app_account',
            ownerKey: 'u1',
            filePath: path));
    await server('안 받음');
    online = false;
    expect((await feed()).keys, ['안 받음'], reason: '볼 것이 그것뿐이다');

    await clip('기기', filePath: 'a.mp4');
    await cache(await server('받음'), 'k.mp4');
    await cache(await server('받았다가 사라짐'), 'gone.mp4');
    gone = {'gone.mp4'};
    expect((await feed()).keys.toSet(), {'기기', '받음'});

    online = true;
    expect(await feed(), hasLength(4));
  });

  test('틀 경로: 기기는 원본, 서버는 지금 계정이 받아 둔 파일, 없으면 빈 경로', () async {
    await clip('local',
        filePath: 'media/play.mp4', sourceFilePath: 'media/src.mp4');
    final cached = await clip('cached',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await db.into(db.clipCacheEntries).insert(ClipCacheEntriesCompanion.insert(
        clipId: cached,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u1',
        filePath: 'media/cache/c.mp4'));
    final otherCache = await clip('otherCache',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    await db.into(db.clipCacheEntries).insert(ClipCacheEntriesCompanion.insert(
        clipId: otherCache,
        provider: 'server',
        ownerScope: 'app_account',
        ownerKey: 'u2',
        filePath: 'media/cache/x.mp4'));
    await clip('notCached',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');

    final paths = await feed();
    expect(paths['local'], 'media/src.mp4');
    expect(paths['cached'], 'media/cache/c.mp4');
    expect(paths['otherCache'], '', reason: '남의 캐시는 안 쓴다');
    expect(paths['notCached'], '');
  });

  test('태그·구간(시작 순)과 함께, 개수 한도', () async {
    final id = await clip('a');
    for (var i = 0; i < 5; i++) {
      await clip('extra$i');
    }
    final tag = await db.into(db.tags).insert(TagsCompanion.insert(name: '노래'));
    await db
        .into(db.clipTags)
        .insert(ClipTagsCompanion.insert(clipId: id, tagId: tag));
    for (final start in [300, 100]) {
      await db.into(db.segments).insert(SegmentsCompanion.insert(
          clipId: id,
          startMs: start,
          endMs: start + 1,
          original: 'o',
          pron: '',
          trans: ''));
    }
    expect(await repo.getRandomClips(limit: 3), hasLength(3));
    final all = await repo.getRandomClips(limit: 50);
    final item = all.firstWhere((i) => i.clip.id == id);
    expect([for (final t in item.tags) t.name], ['노래']);
    expect([for (final s in item.segments) s.startMs], [100, 300]);
    // 다른 클립에는 a의 구간이 붙지 않는다(정리 잡 반복 927). 이 줄이 없을 때는 구간
    // 고르기의 `..where(clipId)`를 빼도 통과했다 - 빠지면 쇼츠마다 모든 클립의 구간이 뜬다.
    expect(all.where((i) => i.clip.id != id).every((i) => i.segments.isEmpty),
        isTrue);
    expect(item.thumbnail, isNull, reason: '파일이 없으면 썸네일 없이');
  });

  // 새 폰에 구글 백업으로 옮기면 클립은 오고 영상은 안 온다. 넘길 때마다
  // '영상을 다시 불러오지 못했어요'만 떴다(손님 눈 목록 29 '부2', 12-26).
  test('영상 파일이 없는 기기 클립은 빼고, 있는 것으로 개수를 채운다', () async {
    for (var i = 0; i < 20; i++) {
      await clip('gone$i', filePath: 'videos/gone$i.mp4');
      gone.add('videos/gone$i.mp4');
    }
    for (var i = 0; i < 3; i++) {
      await clip('here$i', filePath: 'videos/here$i.mp4');
    }
    await clip('server',
        storageMode: 'server', ownerScope: 'app_account', ownerKey: 'u1');
    expect((await feed(limit: 10)).keys.toSet(),
        {'here0', 'here1', 'here2', 'server'},
        reason: '서버 클립은 아직 안 받았어도 받아서 튼다');
    expect(await repo.getRandomClips(limit: 2), hasLength(2));
  });

  test('클립이 없으면 빈 목록', () async {
    expect(await repo.getRandomClips(limit: 5), isEmpty);
  });
}
