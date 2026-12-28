// 클립 옮기기의 진행 표시·드라이브 해제 진행과 실패·여러 개 옮기기의 갈래(정리 잡 반복 271).
//
// `clip_provider_transfer_test`는 진짜 저장소로 돌아서, 로그인이 없으면 옮기기가 늘 실패했다.
// 그래서 **진행 중 숫자를 덮개에 옮기는 길**, 드라이브 해제의 진행 글과 실패, 서버·드라이브로
// 여러 개 옮기기는 돌지 않았다. 반복 256에서 연 `clipMigrationRepository` 자리에 가짜를 넣는다.
//
// - 한 개 옮기기: 진행이 오면 덮개의 전체·지금 수·글을 바꾸고, 끝나면 성공 글, 보던 그룹의
//   폴더 목록을 다시 읽는다
// - 드라이브 해제: 진행 글은 '글 (지금/전체)', 전체가 0이면 글만 / 넘어지면 false·까닭·연결 중 끔
// - 여러 개 옮기기: 저장 방식마다 그 옮기기를 부르고 덮개 제목을 맞춘다
// - **지금 동작(결함 후보)**: 모르는 저장 방식이면 아무것도 안 옮기는데 '모두 옮겼어요'라고 센다
//
// 실행: flutter test test/core/state/clip_provider_move_progress_test.dart
import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/collection/shared/drive_disconnect.dart';

class _Drive extends GoogleDriveStorageService {}

class _Migration implements ClipMigrationRepository {
  final calls = <String>[];
  List<(int, int, String)> progress = const [];
  Object? failWith;
  Completer<void>? hold;

  Future<void> _move(String name, int clipId,
      ClipMigrationProgressCallback? onProgress) async {
    calls.add('$name $clipId');
    for (final (c, t, m) in progress) {
      onProgress?.call(c, t, m);
    }
    if (hold != null) await hold!.future;
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> moveClipToServer(int clipId,
          {ClipMigrationProgressCallback? onProgress}) =>
      _move('server', clipId, onProgress);
  @override
  Future<void> moveClipToGoogleDrive(int clipId,
          {ClipMigrationProgressCallback? onProgress}) =>
      _move('gdrive', clipId, onProgress);
  @override
  Future<void> moveClipToLocal(int clipId,
          {ClipMigrationProgressCallback? onProgress}) =>
      _move('local', clipId, onProgress);

  @override
  Future<void> disconnectGoogleDriveAfterLocalMove({
    void Function(int current, int total, String message)? onProgress,
  }) async {
    calls.add('disconnect');
    for (final (c, t, m) in progress) {
      onProgress?.call(c, t, m);
    }
    if (hold != null) await hold!.future;
    if (failWith != null) throw failWith!;
  }

  // 용량 다시 재기.
  @override
  Future<int> getServerStorageUsedBytes() async => 0;
  @override
  Future<int> getLocalStorageUsedBytes() async => 0;
  @override
  Future<int> getCloudStorageUsedBytes() async => 0;
  @override
  Future<int> getCachedRemoteStorageUsedBytes() async => 0;
  @override
  Future<int> getCachedRemoteClipCount() async => 0;
  @override
  Future<bool> hasGoogleDriveLinked() async => false;
  @override
  Future<GoogleDriveStorageQuota?> getGoogleDriveStorageQuota() async => null;

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late _Migration migration;
  late ClipProvider provider;

  setUp(() {
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    migration = _Migration();
    provider = ClipProvider(db,
        currentUid: () => 'u1',
        googleDriveStorageService: _Drive(),
        clipMigrationRepository: migration);
  });

  tearDown(() async {
    await pumpEventQueue();
    provider.dispose();
    await db.close();
  });

  group('한 개 옮기기', () {
    test('진행이 오면 덮개의 전체·지금 수·글을 바꾼다', () async {
      migration
        ..progress = const [(3, 10, '서버에 업로드하고 있어요')]
        ..hold = Completer<void>();
      final moving = provider.moveClipToServer(7);
      await pumpEventQueue();
      expect(provider.storageTransferTitle, '서버에 백업하는 중');
      expect(provider.storageTransferTotal, 10);
      expect(provider.storageTransferProgress, 3);
      expect(provider.storageTransferMessage, '서버에 업로드하고 있어요');
      migration.hold!.complete();
      expect(await moving, isTrue);
      expect(provider.storageTransferMessage, '서버에 백업했어요');
      expect(migration.calls, ['server 7']);
    });

    test('전체가 0인 진행은 앞서 받은 전체를 지우지 않는다', () async {
      migration
        ..progress = const [(3, 10, '올리는 중'), (0, 0, '확인 중')]
        ..hold = Completer<void>();
      final moving = provider.moveClipToGoogleDrive(1);
      await pumpEventQueue();
      expect(provider.storageTransferTotal, 10);
      expect(provider.storageTransferMessage, '확인 중');
      migration.hold!.complete();
      await moving;
      expect(migration.calls, ['gdrive 1']);
      expect(provider.storageTransferMessage, 'Google Drive 저장을 마쳤어요');
    });

    test('끝나면 보던 그룹의 폴더 목록을 다시 읽는다', () async {
      final g =
          await db.into(db.groups).insert(GroupsCompanion.insert(name: 'g'));
      provider.selectedGroupId = g;
      expect(provider.collections, isEmpty);
      final f = await db
          .into(db.collections)
          .insert(CollectionsCompanion.insert(name: '새 폴더'));
      await db.into(db.groupCollections).insert(
          GroupCollectionsCompanion.insert(groupId: g, collectionId: f));
      await provider.moveClipToLocal(1);
      expect(provider.collections.map((c) => c.name), ['새 폴더']);
    });
  });

  group('드라이브 해제', () {
    test("진행 글은 '글 (지금/전체)', 전체가 0이면 글만", () async {
      final seen = <String>[];
      provider.addListener(() => seen.add(provider.googleDriveLinkMessage));
      migration.progress = const [
        (0, 0, '옮길 파일이 없어요'),
        (1, 2, driveMovingToDeviceMessage),
      ];
      expect(await provider.disconnectGoogleDrive(), isTrue);
      expect(seen, contains('옮길 파일이 없어요'));
      expect(seen, contains('$driveMovingToDeviceMessage (1/2)'));
      expect(provider.googleDriveLinkMessage, driveDisconnectedMessage);
      expect(provider.isGoogleDriveLinking, isFalse);
    });

    test('넘어지면 false·까닭·연결 중 끔', () async {
      migration.failWith = StateError('drive down');
      expect(await provider.disconnectGoogleDrive(), isFalse);
      expect(provider.googleDriveLinkMessage, driveDisconnectFailedMessage);
      expect(provider.googleDriveLinkError, isNotNull);
      expect(provider.googleDriveLinkError, isNot(contains('drive down')));
      expect(provider.isGoogleDriveLinking, isFalse);
    });

    test('해제 중이면 다시 불러도 false', () async {
      migration.hold = Completer<void>();
      final first = provider.disconnectGoogleDrive();
      expect(await provider.disconnectGoogleDrive(), isFalse);
      migration.hold!.complete();
      expect(await first, isTrue);
      expect(migration.calls, ['disconnect']);
    });
  });

  group('여러 개 옮기기', () {
    test('저장 방식마다 그 옮기기를 부르고 제목을 맞춘다', () async {
      final titles = <String>[];
      provider.addListener(() => titles.add(provider.storageTransferTitle));
      expect(await provider.moveClipsToStorage([1, 2], 'server'), 2);
      provider.resetTransientUiState();
      expect(await provider.moveClipsToStorage([3], 'gdrive'), 1);
      provider.resetTransientUiState();
      expect(await provider.moveClipsToStorage([4], 'local'), 1);
      expect(migration.calls, ['server 1', 'server 2', 'gdrive 3', 'local 4']);
      expect(titles.toSet(),
          containsAll(['서버에 백업하는 중', 'Google Drive로 옮기는 중', '내 기기로 옮기는 중']));
    });

    // 다 옮긴 뒤 보던 폴더가 있으면 그 폴더를 다시 읽어 목록을 맞춘다
    // (`selectedCollectionId != null`). 아무도 안 봐서 `==`로 바꿔도 통과했다
    // (정리 잡 반복 692) - 그러면 보던 폴더의 목록이 옮기기 전 그대로 남는다.
    test('다 옮기면 보던 폴더를 다시 읽는다', () async {
      final folder = await db
          .into(db.collections)
          .insert(CollectionsCompanion.insert(name: '여행'));
      Future<int> clip(String title) =>
          db.into(db.clips).insert(ClipsCompanion.insert(
              title: title,
              filePath: '/$title.mp4',
              durationMs: 1,
              collectionId: Value(folder)));
      final first = await clip('하나');
      await provider.selectCollection(folder);
      expect(provider.clips.map((c) => c.title), ['하나']);

      await clip('둘'); // 그새 다른 길로 들어온 클립
      await provider.moveClipsToStorage([first], 'server');

      expect(provider.clips.map((c) => c.title), containsAll(['하나', '둘']));
    });

    test('지금 동작(결함 후보): 모르는 저장 방식이면 안 옮기고도 모두 옮겼다고 센다', () async {
      expect(await provider.moveClipsToStorage([1, 2], 'dropbox'), 2);
      expect(migration.calls, isEmpty);
      expect(provider.storageTransferTitle, '클립을 옮기는 중');
      expect(provider.storageTransferMessage, '2개 클립을 모두 옮겼어요');
    });
  });
}
