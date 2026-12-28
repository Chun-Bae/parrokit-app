// 한 폰을 같이 쓰는 다른 계정의 폴더(군더더기 덜기 스물둘째 바퀴, 12-29).
//
// 클립은 계정마다 가렸는데 폴더는 저장 위치만 보고 다 보였다. 그래서 앞사람이
// 서버에 둔 폴더 이름이 뒷사람의 보관함과 폴더 고르기에 '클립 0개'로 떴고, 비어
// 보여서 지우려 하면 "폴더에 클립이 있어 지우지 않았어요"가 나왔다.
//
// 실행: flutter test test/core/state/clip_folders_of_others_test.dart
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';

const _local = ClipStorageConstants.storageModeLocal;
const _server = ClipStorageConstants.storageModeServer;
const _drive = ClipStorageConstants.storageModeGoogleDrive;

class _Drive extends GoogleDriveStorageService {
  String? account;
  var asked = 0;

  @override
  Future<String?> currentAccountKey() async {
    asked++;
    return account;
  }
}

class _Migration implements ClipMigrationRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late _Drive drive;
  late ClipProvider provider;
  String? uid;

  setUp(() {
    uid = 'me';
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    drive = _Drive();
    provider = ClipProvider(db,
        currentUid: () => uid,
        googleDriveStorageService: drive,
        clipMigrationRepository: _Migration());
  });

  tearDown(() async {
    await pumpEventQueue();
    provider.dispose();
    await db.close();
  });

  /// 폴더를 만들고 [owners]마다 클립을 하나씩 넣는다. null은 이 기기의 클립.
  Future<int> folder(String name, String mode,
      [List<String?> owners = const []]) async {
    final id = await db.into(db.collections).insert(
        CollectionsCompanion.insert(name: name, storageMode: Value(mode)));
    for (final owner in owners) {
      await db.into(db.clips).insert(ClipsCompanion.insert(
            title: '$name-$owner',
            filePath: '',
            durationMs: 1000,
            collectionId: Value(id),
            storageMode: Value(mode),
            ownerScope: Value(switch ((owner, mode)) {
              (null, _) => ClipStorageConstants.ownerScopeDevice,
              (_, _drive) => ClipStorageConstants.ownerScopeCloudAccount,
              _ => ClipStorageConstants.ownerScopeAppAccount,
            }),
            ownerKey: Value(owner),
          ));
    }
    return id;
  }

  Future<List<String>> shown(String mode) async =>
      [for (final c in await provider.fetchVisibleCollectionsFor(mode)) c.name];

  Future<List<String>> saved() async =>
      [for (final c in await db.collectionsDao.fetchAll()) c.name]..sort();

  test('다른 계정의 클립만 든 서버 폴더는 안 보인다', () async {
    await folder('내 것', _server, ['me']);
    await folder('같이 쓰는 이름', _server, ['me', 'mom']);
    await folder('엄마 여행', _server, ['mom', 'mom']);
    await folder('갓 만든 것', _server);

    expect(await shown(_server), ['갓 만든 것', '같이 쓰는 이름', '내 것']);

    // 그 계정으로 들어오면 그대로 있다.
    uid = 'mom';
    expect(await shown(_server), ['갓 만든 것', '같이 쓰는 이름', '엄마 여행']);
  });

  test('로그아웃하면 서버 폴더는 빈 것도 안 보이고, 이 기기 폴더는 보인다', () async {
    await folder('내 것', _server, ['me']);
    await folder('빈 서버 폴더', _server);
    await folder('이 기기', _local, [null]);
    await folder('빈 폴더', _local);
    uid = null;

    expect(await shown(_server), isEmpty);
    expect(await shown(_local), ['빈 폴더', '이 기기']);
    expect(await saved(), hasLength(4), reason: '가릴 뿐 지우지 않는다');
  });

  test('Drive 폴더도 연결한 계정의 것만 보이고, Drive 클립이 없으면 계정을 묻지 않는다', () async {
    await folder('서버', _server, ['me']);
    await shown(_server);
    expect(drive.asked, 0, reason: '계정 묻기는 느리다');

    await folder('내 드라이브', _drive, ['a@x']);
    await folder('남의 드라이브', _drive, ['b@x']);
    drive.account = 'a@x';
    expect(await shown(_drive), ['내 드라이브']);
  });

  test('가린 폴더와 이름이 같은 내 빈 폴더를 지울 수 있고, 가린 것은 남는다', () async {
    final mine = await folder('여행', _local);
    final theirs = await folder('여행', _server, ['mom']);
    await folder('여행/일본', _server, ['mom']);

    expect(await provider.deleteEmptyFolderPath('여행'), hasLength(1));

    final left = {
      for (final c in await db.collectionsDao.fetchAll()) c.id: c.name
    };
    expect(left, isNot(contains(mine)));
    expect(left[theirs], '여행');
    expect(left.values, contains('여행/일본'));
  });

  test('내 폴더 이름을 바꿔도 가린 폴더의 이름은 그대로다', () async {
    await folder('여행', _local, [null]);
    await folder('여행/일본', _local, [null]);
    await folder('여행', _server, ['mom']);
    await folder('여행/미국', _server, ['mom']);

    await provider.renameFolderPath('여행', '해외');

    expect(await saved(), ['여행', '여행/미국', '해외', '해외/일본']);
  });
}
