// 클립 서버 메타 문서의 '이 기기 클립 id' 칸(정리 잡 반복 160).
//
// 쓰는 쪽이 둘(클라우드 메타 저장, 서버로 옮기기)이고 읽는 쪽이 하나
// (`cleanupLegacyLibraryClipDocs`)다. 읽는 쪽은 이 칸으로 **같은 클립의 옛 메타
// 문서**를 찾아 지운다. 이름이 어긋나면 옛 문서를 못 찾아 같은 클립의 메타가
// 겹겹이 쌓인다 - 복원할 때 같은 클립이 여러 번 나온다.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/datasources/clip_firestore_metadata_datasource.dart';
import 'package:parrokit/data/local/app_database.dart';

void main() {
  String code(String path) => File(path)
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');

  test('값은 서버에 쌓인 글자 그대로다', () {
    expect(ClipStorageConstants.localIdField, 'localId');
  });

  test('같은 클립의 옛 메타만 지우고 새것과 다른 클립은 둔다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final firestore = FakeFirebaseFirestore();
    final meta = ClipFirestoreMetadataDatasource(db, firestore: firestore);
    final clips = meta.libraryClipsRef('u1');

    // 서버에 쌓여 있는 꼴 그대로(글자로) 심는다.
    await clips.doc('old').set({'localId': 7, 'title': '옛 메타'});
    await clips.doc('new').set({'localId': 7, 'title': '새 메타'});
    await clips.doc('other').set({'localId': 8, 'title': '다른 클립'});

    await meta.cleanupLegacyLibraryClipDocs(
        uid: 'u1', clipId: 7, keepDocId: 'new');

    final left = (await clips.get()).docs.map((d) => d.id).toSet();
    expect(left, {'new', 'other'});
  });

  // 기기 안 번호는 폰마다 1번부터 매긴다. 앱을 다시 깔거나 폰을 바꾸면 새 클립의
  // 번호가 옛 폰에서 올린 클립의 번호와 겹치는데, 그 문서까지 지워 다음 동기화
  // 때 모든 기기에서 그 클립이 사라졌다(안드로이드 점검 209번).
  test('번호가 같아도 영상이 붙은 문서는 지우지 않는다', () async {
    final db = AppDatabase.withExecutor(NativeDatabase.memory());
    addTearDown(db.close);
    final firestore = FakeFirebaseFirestore();
    final meta = ClipFirestoreMetadataDatasource(db, firestore: firestore);
    final clips = meta.libraryClipsRef('u1');
    await clips.doc('phone-a').set({
      'localId': 7,
      'remoteDocId': 'phone-a',
      'storagePath': 'users/u1/clips/phone-a/video.mp4',
    });
    await clips.doc('only-id').set({'localId': 7, 'remoteDocId': 'only-id'});
    await clips.doc('only-url').set({'localId': 7, 'downloadUrl': 'https://x'});

    await meta.cleanupLegacyLibraryClipDocs(
        uid: 'u1', clipId: 7, keepDocId: 'new');

    final left = (await clips.get()).docs.map((d) => d.id).toSet();
    expect(left, {'phone-a', 'only-id', 'only-url'});
  });

  test('쓰는 쪽 둘이 같은 이름으로 쓴다', () {
    for (final path in [
      'lib/core/domain/collection_clip/data/datasources/clip_cloud_metadata_datasource.dart',
      'lib/core/domain/collection_clip/data/repositories/clip_migration_repository_impl.dart',
    ]) {
      expect(code(path), contains('ClipStorageConstants.localIdField:'),
          reason: path);
    }
  });

  group('손으로 적은 이름이 없다', () {
    const declaration =
        'lib/core/domain/collection_clip/data/constants/clip_storage_constants.dart';

    test('lib 어디에도', () {
      final offenders = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) => file.path != declaration)
          .where((file) => code(file.path).contains("'localId'"))
          .map((file) => file.path)
          .toList();
      expect(offenders, isEmpty);
    });

    test('선언한 파일 안에서도 한 번만 적는다', () {
      expect("'localId'".allMatches(code(declaration)).length, 1);
    });
  });
}
