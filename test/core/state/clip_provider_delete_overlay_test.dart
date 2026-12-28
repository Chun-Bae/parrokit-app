// 지우기 덮개: 폴더 지우기·클립 지우기가 넘어질 때(정리 잡 반복 272).
//
// `clip_provider_transfer_test`는 클립 지우기의 성공·'없는 클립'(false)만 봤다. 폴더 지우기의 덮개와
// 둘의 **넘어지는** 길은 돌지 않았다. 원격까지 지우는 일이라 넘어지면 덮개를 내리고 까닭을
// 적어야 한다 — 안 그러면 덮개가 영영 돈다.
//
// - 폴더 지우기: 안의 클립까지 지우고 '폴더를 지웠어요' / 다른 일이 도는 중이면 false / 넘어지면
//   '폴더를 지우지 못했어요…'·false·덮개 내림
// - 클립 지우기: 저장소가 넘어지면 저장소가 삼켜 false를 돌려주고, Provider는 짧은 실패 글·덮개 내림 /
//   다른 일이 도는 중이면 false. Provider의 `catch` 갈래는 지운 **뒤** 목록 다시 읽기가 넘어질 때만
//   닿는다 — 반복 447에서 클립 줄을 지운 뒤 첫 읽기만 넘어뜨리는 가로채기로 만들었다
//
// 실행: flutter test test/core/state/clip_provider_delete_overlay_test.dart
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/clip_migration_repository.dart';
import 'package:parrokit/core/infrastructure/services/cloud/google_drive_storage_service.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/core/state/provider/clip_provider.dart';
import 'package:parrokit/data/local/app_database.dart';

class _Drive extends GoogleDriveStorageService {}

/// 클립 줄을 지운 **뒤**의 첫 읽기만 넘어뜨린다(지운 뒤 목록 다시 읽기).
class _FailReadAfterClipDelete extends QueryInterceptor {
  bool _armed = false;

  @override
  Future<int> runDelete(QueryExecutor e, String statement, List<Object?> args) {
    if (statement.startsWith('DELETE FROM "clips"')) _armed = true;
    return super.runDelete(e, statement, args);
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
      QueryExecutor e, String statement, List<Object?> args) {
    if (_armed) {
      _armed = false;
      throw StateError('목록을 못 읽었다');
    }
    return super.runSelect(e, statement, args);
  }
}

class _Migration implements ClipMigrationRepository {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnsupportedError('${i.memberName}');
}

void main() {
  late AppDatabase db;
  late ClipProvider provider;
  var dbClosed = false;

  setUp(() {
    dbClosed = false;
    db = AppDatabase.withExecutor(NativeDatabase.memory());
    provider = ClipProvider(db,
        currentUid: () => null,
        googleDriveStorageService: _Drive(),
        clipMigrationRepository: _Migration());
  });

  tearDown(() async {
    await pumpEventQueue();
    provider.dispose();
    if (!dbClosed) await db.close();
  });

  Future<void> closeDb() async {
    await db.close();
    dbClosed = true;
  }

  Future<int> folder() =>
      db.into(db.collections).insert(CollectionsCompanion.insert(name: '폴더'));
  Future<int> clipIn(int? folderId) =>
      db.into(db.clips).insert(ClipsCompanion.insert(
          title: 'c',
          filePath: '/x.mp4',
          durationMs: 1,
          collectionId: Value(folderId)));

  group('폴더 지우기', () {
    test('안의 클립까지 지우고 다 됐다고', () async {
      final f = await folder();
      await clipIn(f);
      expect(await provider.deleteCollectionById(f), isTrue);
      expect(await db.select(db.clips).get(), isEmpty);
      expect(await db.select(db.collections).get(), isEmpty);
      expect(provider.storageTransferMessage, '폴더를 지웠어요');
      expect(provider.storageTransferTitle, '지우는 중');
    });

    test('다른 일이 도는 중이면 false', () async {
      final f = await folder();
      provider.startStorageTransfer(1, '다른 일');
      expect(await provider.deleteCollectionById(f), isFalse);
      expect(await db.select(db.collections).get(), hasLength(1));
    });

    test('넘어지면 까닭·false·덮개 내림', () async {
      final f = await folder();
      await closeDb();
      expect(await provider.deleteCollectionById(f), isFalse);
      expect(provider.storageTransferError, deleteFailedMessageFor('폴더'));
      expect(provider.isStorageTransferRunning, isFalse);
    });
  });

  group('클립 지우기', () {
    test('저장소가 넘어지면(삼켜서 false) 짧은 실패 글·덮개 내림', () async {
      final c = await clipIn(null);
      await closeDb();
      expect(await provider.deleteClipById(c), isFalse);
      expect(provider.storageTransferError, deleteFailedShortMessage);
      expect(provider.isStorageTransferRunning, isFalse);
    });

    test('지운 뒤 목록 다시 읽기가 넘어지면 짧은 실패 글·false·덮개 내림', () async {
      final failing = AppDatabase.withExecutor(
          NativeDatabase.memory().interceptWith(_FailReadAfterClipDelete()));
      final p = ClipProvider(failing,
          currentUid: () => null,
          googleDriveStorageService: _Drive(),
          clipMigrationRepository: _Migration());
      addTearDown(() async {
        await pumpEventQueue();
        p.dispose();
        await failing.close();
      });
      final c = await failing.into(failing.clips).insert(
          ClipsCompanion.insert(title: 'c', filePath: '/x.mp4', durationMs: 1));
      await pumpEventQueue();

      expect(await p.deleteClipById(c), isFalse);
      expect(p.storageTransferError, deleteFailedShortMessage);
      expect(p.isStorageTransferRunning, isFalse, reason: '덮개가 영영 돌면 안 된다');
      // 지우기 자체는 끝났다(넘어진 것은 그 뒤 다시 읽기다).
      expect(await failing.select(failing.clips).get(), isEmpty);
    });

    test('다른 일이 도는 중이면 false', () async {
      final c = await clipIn(null);
      provider.startStorageTransfer(1, '다른 일');
      expect(await provider.deleteClipById(c), isFalse);
      expect(await db.select(db.clips).get(), hasLength(1));
    });
  });

  // 덮개를 실패로 내리는 네 줄을 _failStorageTransfer 하나로 모았다(정리 잡
  // 반복 305). 일곱 자리가 손으로 적고 있었다.
  group('실패로 내리기(반복 305)', () {
    test('다 지웠는데 용량을 못 읽어도 다 지웠다고 한다', () async {
      final c = await clipIn(null);
      // 지운 뒤 용량을 다시 읽는데, 이 테스트의 이전 저장소는 그때 던진다.
      await provider.deleteClipsById([c]);
      expect(await db.select(db.clips).get(), isEmpty);
      expect(provider.storageTransferError, isNull);
      expect(provider.storageTransferMessage, '1개 클립을 모두 지웠어요');
      expect(provider.isStorageTransferRunning, isFalse);
    });

    test('실패로 내리기는 한 함수에서 한다', () {
      final code = File('lib/core/state/provider/clip_provider.dart')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect('_failStorageTransfer('.allMatches(code).length, 9,
          reason: '선언 하나와 여덟 자리');
      // 까닭을 적는 곳은 그 함수뿐이다. 나머지는 지우기(null)다.
      final writes = RegExp(r'_storageTransferError = (\S+);')
          .allMatches(code)
          .map((m) => m.group(1))
          .toList();
      expect(writes.where((w) => w != 'null'), ['error']);
    });
  });
}
