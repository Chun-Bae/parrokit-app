// ============================================================================
// lib/core/collection_media/data/datasources/clip_firestore_metadata_datasource.dart
// ============================================================================
//
// [역할]
// server 저장 모드 클립의 Firestore('users/{uid}/namespaces/library/...')
// 메타데이터 동기화 전담 datasource.
//
// [레이어]
// Core > Collection Media > Data > Datasources
// ============================================================================

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:parrokit/data/local/app_database.dart';
import 'package:parrokit/core/domain/collection_clip/data/constants/clip_storage_constants.dart';
import 'package:parrokit/core/domain/collection_clip/data/utils/clip_content.dart';

class ClipFirestoreMetadataDatasource {
  final AppDatabase db;

  /// 테스트에서 가짜 Firestore를 끼우려고 받는다. 안 주면 평소대로 instance.
  final FirebaseFirestore? _firestore;

  ClipFirestoreMetadataDatasource(this.db, {FirebaseFirestore? firestore})
      : _firestore = firestore;

  /// `users/{uid}/namespaces/library/{kind}` 컬렉션 레퍼런스. 클립뿐 아니라
  /// groups/collections 등 라이브러리 하위 컬렉션 전반에서 재사용합니다.
  CollectionReference<Map<String, dynamic>> libraryCollectionRef(
    String uid,
    String kind,
  ) {
    return (_firestore ?? FirebaseFirestore.instance)
        .collection('users')
        .doc(uid)
        .collection('namespaces')
        .doc('library')
        .collection(kind);
  }

  CollectionReference<Map<String, dynamic>> libraryClipsRef(String uid) {
    return libraryCollectionRef(uid, 'clips');
  }

  DocumentReference<Map<String, dynamic>> libraryClipDocRef(
    String uid,
    String docId,
  ) {
    return libraryClipsRef(uid).doc(docId);
  }

  /// 고친 칸([changes], `ClipContent.changesFrom`)만 클립 문서에 적는다.
  ///
  /// `set`이 아니라 `update`다. 다른 기기에서 지운 클립이면 실패해야 한다 -
  /// 새로 만들면 영상 없는 클립이 되살아난다.
  Future<void> updateLibraryClipDoc(
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, Object> changes,
  ) =>
      doc.update({
        ...changes,
        ClipContent.editedAtField: FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteLibraryClipDoc(String uid, String docId) async {
    if (uid.isEmpty || docId.isEmpty) return;
    await libraryClipDocRef(uid, docId).delete();
  }

  /// 영상이 붙은 진짜 서버 클립의 문서인지. 옛 메타 문서(2026-07 이전)에는 이
  /// 칸들이 없다.
  ///
  /// [ClipStorageConstants.localIdField]는 기기마다 1번부터 매기는 번호라, 앱을
  /// 다시 깔거나 폰을 바꾸면 **다른 클립과 겹친다.** 번호만 보고 지우면 옛 폰에서
  /// 올린 클립의 문서가 지워지고, 다음 동기화 때 모든 기기에서 그 클립이
  /// 사라졌다(안드로이드 점검 209번).
  static bool _isRealClipDoc(Map<String, dynamic> data) =>
      data['remoteDocId'] != null ||
      data['storagePath'] != null ||
      data['downloadUrl'] != null;

  Future<void> cleanupLegacyLibraryClipDocs({
    required String uid,
    required int clipId,
    required String keepDocId,
  }) async {
    if (uid.isEmpty) return;

    final ref = libraryClipsRef(uid);
    final docs = await ref
        .where(ClipStorageConstants.localIdField, isEqualTo: clipId)
        .get();
    for (final doc in docs.docs) {
      if (doc.id == keepDocId || _isRealClipDoc(doc.data())) continue;
      await doc.reference.delete();
    }
  }
}
