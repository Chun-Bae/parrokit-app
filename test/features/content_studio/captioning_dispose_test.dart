// 편집할 클립을 불러오는 중에 화면을 닫았을 때의 회귀 테스트.
//
// 예전엔 닫힌 뒤에도 불러오기가 이어져 해제된 입력칸에 쓰다 넘어지고, 닫은
// 화면 위로 '클립을 불러오지 못했어요'가 뜨고, 해제된 notifier를 알렸다.
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/shared/utils/keep_screen_on.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/core/state/provider/user_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/data/models/clip_item.dart';
import 'package:parrokit/data/models/clip_view.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/captioning_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../../support/delete_busy_folder.dart';

class _GatedClipProvider extends ClipProvider {
  _GatedClipProvider(super.db);

  final gate = Completer<void>();

  @override
  Future<ClipView?> fetchClipById(int clipId) async {
    final view = await super.fetchClipById(clipId);
    await gate.future;
    return view;
  }
}

/// 저장 자리마다 보이는 클립의 태그를 정해 준 보관함.
class _TaggedClipProvider extends ClipProvider {
  _TaggedClipProvider(super.db, this.tags);

  final Map<String, List<List<String>>> tags;

  @override
  Future<List<ClipItem>> fetchClipItemsByStorageMode(
          String storageMode) async =>
      [
        for (final names in tags[storageMode] ?? const <List<String>>[])
          ClipItem(
            clip: Clip(
              id: 1,
              title: 'c',
              filePath: 'c.mp4',
              ownerScope: 'device',
              storageMode: storageMode,
              storageBytes: 0,
              durationMs: 1000,
            ),
            tags: [for (final name in names) Tag(id: 1, name: name)],
            segments: const [],
          ),
      ];
}

class _User extends Fake implements UserProvider {
  @override
  AppUser? get currentUser => null;
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('captioning_dispose');
    File('${root.path}/clips/a.mp4')
      ..createSync(recursive: true)
      ..writeAsBytesSync([0, 1, 2]);
    addTearDown(() => deleteBusyFolder(root));
    PathProviderPlatform.instance = _FakePathProvider(root);
  });

  test('불러오는 중에 닫으면 입력칸에 쓰지 않고 알리지도 않는다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: '여행',
          filePath: 'clips/a.mp4',
          durationMs: 3000,
        ));

    final clips = _GatedClipProvider(db);
    final vm = CaptioningProvider(
      clipProvider: clips,
      userProvider: _User(),
      collectionsDao: db.collectionsDao,
      clipId: clipId,
    );
    var notified = 0;
    vm.addListener(() => notified++);

    vm.dispose();
    clips.gate.complete();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(notified, 0);
  });

  test('닫지 않았으면 불러온 제목을 채운다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: '여행',
          filePath: 'clips/a.mp4',
          durationMs: 3000,
        ));

    final clips = _GatedClipProvider(db);
    final vm = CaptioningProvider(
      clipProvider: clips,
      userProvider: _User(),
      collectionsDao: db.collectionsDao,
      clipId: clipId,
    );
    addTearDown(vm.dispose);
    // 영상을 여는 동안(소리 파일이면 영상으로 바꾸느라 오래 걸린다) 화면을 켜 두고
    // 다 열면 놓는다(손님 눈 목록 30 '주2').
    addTearDown(KeepScreenOn.reset);
    final held = <bool>{};
    vm.addListener(() {
      if (vm.isVideoLoading) held.add(KeepScreenOn.heldBy(vm));
    });

    clips.gate.complete();
    for (var i = 0; i < 100 && vm.isLoadingForEdit; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(vm.isLoadingForEdit, isFalse);
    expect(vm.titleCtl.text, '여행');
    expect(held, {true});
    expect(KeepScreenOn.heldBy(vm), isFalse);
  });

  // 길이를 모르는(0) 클립을 편집으로 열 때. 불러오기는 0을 '모름'(null)으로
  // 넘긴다. `durationMs != null && … > 0`을 `||`로 바꿔도 통과했다(정리 잡
  // 반복 656) - 그러면 `null!`에서 넘어져 '클립을 불러오지 못했어요'를 띄우고,
  // 그 뒤의 구간·영상 파일을 채우지 못한다.
  test('길이를 모르는 클립을 열면 길이 칸은 비우고 영상은 채운다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final clipId = await db.into(db.clips).insert(ClipsCompanion.insert(
          title: '여행',
          filePath: 'clips/a.mp4',
          durationMs: 0,
        ));

    final clips = _GatedClipProvider(db);
    final vm = CaptioningProvider(
      clipProvider: clips,
      userProvider: _User(),
      collectionsDao: db.collectionsDao,
      clipId: clipId,
    );
    addTearDown(vm.dispose);

    clips.gate.complete();
    for (var i = 0;
        i < 100 && (vm.isLoadingForEdit || vm.isVideoLoading);
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(vm.titleCtl.text, '여행');
    expect(vm.durationCtl.text, isEmpty);
    expect(vm.picked?.name, 'a.mp4');
  });

  // 태그 칸에서 눌러 붙일 것들. 보관함과 같은 길(보이는 클립)로 읽어, 이 폰을 같이
  // 쓰는 다른 계정의 태그가 안 섞인다(12-29).
  test('보관함에 보이는 클립의 태그를 많이 붙인 것부터 모은다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final vm = CaptioningProvider(
      clipProvider: _TaggedClipProvider(db, {
        'local': [
          ['드라마', '토익'],
          ['토익'],
        ],
        'server': [
          ['가족'],
        ],
      }),
      userProvider: _User(),
      collectionsDao: db.collectionsDao,
    );
    addTearDown(vm.dispose);
    for (var i = 0; i < 100 && vm.usedTagNames.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(vm.usedTagNames, ['토익', '가족', '드라마']);
  });
}
