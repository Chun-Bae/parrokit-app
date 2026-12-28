// 클립을 두는 자리 셋(기기·서버·Drive)을 한 곳에서 꺼낸다(정리 잡 반복 328).
//
// 전에는 '모든 자리'를 두 곳이 저마다 손으로 늘어놓았다 - 보관함 화면이 받은
// 자리가 아는 자리인지 볼 때, 클립 만들기가 폴더 이름을 모을 때. 자리가 하나
// 늘면 한 곳만 고치기 쉽다. 보관함만 빠지면 그 자리로 가라는 주소가 조용히
// 기기 탭으로 열리고, 폴더 이름만 빠지면 그 자리의 폴더가 고르기 창에 안 떠서
// 같은 이름의 폴더를 하나 더 만들게 된다.
//
// 실행: flutter test test/core/domain/storage_modes_test.dart
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/repositories/collection_repository_impl.dart';
import 'package:parrokit/core/domain/collection_clip/domain/repositories/collection_repository.dart';
import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/features/content-studio/captioning/presentation/providers/mixins/edit_autocomplete_mixin.dart';

class _Host extends ChangeNotifier with EditAutocompleteMixin {
  _Host(this.repository);

  final CollectionRepository repository;

  @override
  Future<Iterable<String>> folderNamesIn(String storageMode) async =>
      (await repository.getAllVisibleCollections(storageMode))
          .map((c) => c.name);

  /// 알림은 provider 쪽 showToast로 낸다(반복 489). 받은 것을 적는다.
  final toasts = <String>[];
  @override
  void showToast(String msg) => toasts.add(msg);
}

/// 이름을 읽다가 터지는 저장소.
class _BrokenRepository extends CollectionRepositoryImpl {
  _BrokenRepository(super.db);

  @override
  Future<List<Collection>> getAllVisibleCollections(String storageMode) async =>
      throw StateError('DB를 못 읽었다');
}

String _code(String path) => File(path)
    .readAsLinesSync()
    .where((line) => !line.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.withExecutor(NativeDatabase.memory()));
  tearDown(() => db.close());

  // 이 글자들은 기기 DB와 서버 문서에 그대로 적힌다. 바뀌면 이미 있는 클립을
  // 못 찾는다.
  test('자리는 셋이고 값이 그대로다', () {
    expect(ClipStorageConstants.allStorageModes, ['local', 'server', 'gdrive']);
    expect(ClipStorageConstants.allStorageModes, [
      ClipStorageConstants.storageModeLocal,
      ClipStorageConstants.storageModeServer,
      ClipStorageConstants.storageModeGoogleDrive,
    ]);
  });

  group('클립 만들기의 폴더 이름 모으기', () {
    test('모든 자리의 이름을 겹치지 않게, 가나다순으로 모은다', () async {
      await db.collectionsDao.findOrCreate('여행', 'local');
      await db.collectionsDao.findOrCreate('여행', 'server');
      await db.collectionsDao.findOrCreate('공부', 'server');
      await db.collectionsDao.findOrCreate('드라이브만', 'gdrive');
      final host = _Host(CollectionRepositoryImpl(db));
      var notified = 0;
      host.addListener(() => notified++);

      await host.loadCollectionNames();

      expect(host.allCollectionNames, ['공부', '드라이브만', '여행']);
      expect(notified, 1);
    });

    // 손으로 늘어놓던 때처럼 한 자리가 빠지면 여기서 걸린다.
    for (final mode in ClipStorageConstants.allStorageModes) {
      test('$mode에만 있는 폴더도 뜬다', () async {
        await db.collectionsDao.findOrCreate('$mode 폴더', mode);
        final host = _Host(CollectionRepositoryImpl(db));

        await host.loadCollectionNames();

        expect(host.allCollectionNames, ['$mode 폴더']);
      });
    }

    // 모르는 자리의 폴더는 보관함에도 안 보인다. 고르기 창에도 안 띄운다.
    test('모르는 자리의 폴더는 모으지 않는다', () async {
      await db.collectionsDao.findOrCreate('옛 자리', 'icloud');
      final host = _Host(CollectionRepositoryImpl(db));

      await host.loadCollectionNames();

      expect(host.allCollectionNames, isEmpty);
    });

    // 폴더 목록은 고르기 창을 채울 뿐이라, 못 읽어도 새 폴더는 만들 수 있다.
    test('못 읽으면 있던 목록을 두고 조용히 돌아온다', () async {
      final host = _Host(_BrokenRepository(db))..allCollectionNames = ['있던 것'];
      var notified = 0;
      host.addListener(() => notified++);

      await expectLater(host.loadCollectionNames(), completes);

      expect(host.allCollectionNames, ['있던 것']);
      expect(notified, 0);
      expect(host.toasts, ['폴더 목록을 불러오지 못했어요. 새 폴더는 만들 수 있어요.']);
    });
  });

  group('손으로 늘어놓은 곳이 없다', () {
    const constants =
        'lib/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
    const mixin =
        'lib/features/content-studio/captioning/presentation/providers/mixins/edit_autocomplete_mixin.dart';

    // 보관함 화면(library_screen)은 예전 보관함과 함께 지웠다(2026-12-03).
    test('폴더 이름 모으기가 공용 목록을 쓴다', () {
      expect(_code(mixin),
          contains('for (final mode in ClipStorageConstants.allStorageModes)'));
    });

    // 세 자리를 잇달아 적은 파일. 아래 둘만 남는다.
    test('세 자리를 잇달아 적은 파일은 정해져 있다', () {
      final found = <String>{};
      for (final file in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) =>
              file.path.endsWith('.dart') && !file.path.endsWith('.g.dart'))) {
        final lines = file
            .readAsLinesSync()
            .where((line) => !line.trimLeft().startsWith('//'))
            .toList();
        for (var i = 0; i < lines.length; i++) {
          if (!lines[i].contains('storageModeLocal')) continue;
          final window = lines.skip(i).take(6).join('\n');
          if (window.contains('storageModeServer') &&
              window.contains('storageModeGoogleDrive')) {
            found.add(file.path);
          }
        }
      }
      expect(found, {
        // 값을 정하고 목록을 만드는 곳.
        constants,
        // 옮기는 중에 띄우는 말을 자리마다 고른다(목록이 아니라 갈래다).
        'lib/core/state/provider/clip_provider.dart',
      });
    });
  });
}
