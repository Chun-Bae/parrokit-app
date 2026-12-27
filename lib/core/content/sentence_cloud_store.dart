import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import 'default_conversation_sentences.dart';
import 'sentence_import_plan.dart';
import 'package:parrokit/core/content/cloud_owner_field.dart';
import 'package:parrokit/core/content/cloud_write.dart';

/// 로그인한 사용자의 "내 문장"을 Firestore `sentences` 컬렉션에 보관한다.
///
/// 내 문장과 둘러보기에 공개된 문장은 같은 문서이고 `visibility`로만 구분한다.
/// - `ownerId`: 문서를 가진 사람. 읽기·수정·삭제 권한의 기준이다.
/// - `authorId`, `authorName`: 원작자. 내가 만든 문장이면 나, 남의 문장을 저장한 사본이면 원작자.
/// - `sourceSharedId`: 남의 공개 문장을 저장한 사본이면 원본 문서 id.
/// - `visibility`: `private`이면 나만, `public`이면 둘러보기에 보인다.
///   `public`은 `ownerId == authorId`일 때만 가능하다(보안 규칙이 강제한다).
class SentenceCloudStore {
  SentenceCloudStore({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  static const collection = 'sentences';
  static const private = 'private';
  static const public = 'public';

  /// 공개 여부 칸(정리 잡 반복 157). 값은 [private]·[public].
  ///
  /// **보안 규칙이 이 이름과 값으로** 누가 읽을지를 가른다
  /// (`resource.data.visibility == 'public'`이면 로그인한 누구나). 둘러보기
  /// 목록도 이 칸으로 걸러야 규칙이 연다. 이름이 어긋나면 공개한 문장이
  /// 둘러보기에 안 나오고(공개하기가 엉뚱한 칸만 고친다), 목록 조회는
  /// 규칙에 막힌다.
  static const visibilityField = 'visibility';

  /// 원작자 칸(정리 잡 반복 159). 남의 공개 문장을 저장한 **사본**은 원작자가
  /// 주인([ownerIdField])과 다르다.
  ///
  /// **규칙이 이 이름으로 가른다** - 공개로 바꾸려면 내가 원작자여야 하고,
  /// 원작자는 바꿀 수 없다. 앱은 이 칸으로 **차단한 사람의 문장을 빼고**, 내
  /// 문장을 내가 가져가면 세지 않는다.
  ///
  /// 글·댓글에도 같은 이름의 칸이 있지만(`authorIdField`, `post.dart`) **다른
  /// 문서**라 묶지 않는다.
  static const authorIdField = 'authorId';

  /// 언어 칸(정리 잡 반복 161). 둘러보기는 이 칸으로 언어를 거르고, 같은
  /// 문장을 두 번 넣지 않는 검사도 이 칸으로 같은 언어만 본다. 쓰는 곳은 이
  /// 파일이고 둘러보기(`shared_sentence_repository.dart`)는 다른 파일이다 -
  /// 어긋나면 둘러보기가 언어마다 텅 빈다.
  static const languageField = 'language';

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _sentences =>
      _firestore.collection(collection);

  /// 내 문장을 오래된 순으로 돌려준다.
  ///
  /// 아직 서버에 못 올라간 것은 이 기기에 적은 때로 본다(`estimate`). 안 그러면
  /// 넣은 때가 비어서, 인터넷 없이 여럿 넣으면 서로 차례가 섞였다.
  Future<List<DefaultConversationSentence>> load(String ownerId) async =>
      _sorted(await _sentences
          .where(ownerIdField, isEqualTo: ownerId)
          .get(const GetOptions(
            serverTimestampBehavior: ServerTimestampBehavior.estimate,
          )));

  /// [load]와 같은데, 비었으면 정말 없는지 서버가 답할 때까지 기다린다
  /// ([serverHasNone]). 화면에 '아직 없어요'라고 적을 곳에서 쓴다.
  Future<List<DefaultConversationSentence>> loadSure(String ownerId) async {
    final list = await load(ownerId);
    if (list.isNotEmpty) return list;
    final none = await serverHasNone(
        _sentences.where(ownerIdField, isEqualTo: ownerId),
        name: '$collection.$ownerId');
    return none ? list : load(ownerId);
  }

  /// 이 기기에 받아 둔 내 문장만 바로 돌려준다. 서버에 묻지 않는다.
  ///
  /// 인터넷이 느리면 [load]가 서버 답을 기다리느라, 앱을 켜고 12초쯤 홈
  /// 앵무새가 아무 말도 못 했다(손님 눈 목록 4 '버', 12-24 에뮬레이터 3G).
  /// 받아 둔 것이 없으면 빈 목록이다.
  Future<List<DefaultConversationSentence>> loadCached(String ownerId) async =>
      _sorted(await _sentences
          .where(ownerIdField, isEqualTo: ownerId)
          .get(const GetOptions(
            source: Source.cache,
            serverTimestampBehavior: ServerTimestampBehavior.estimate,
          )));

  /// 이 계정에 문장이 하나도 없는지 **서버에** 묻는다. 인터넷이 없으면 던진다 -
  /// 기기에 받아 둔 것만 보고 '없다'고 하면 안 되는 곳에서 쓴다.
  Future<bool> isEmptyOnServer(String ownerId) async => (await _sentences
          .where(ownerIdField, isEqualTo: ownerId)
          .limit(1)
          .get(const GetOptions(source: Source.server)))
      .docs
      .isEmpty;

  List<DefaultConversationSentence> _sorted(
          QuerySnapshot<Map<String, dynamic>> snapshot) =>
      [
        for (final doc in snapshot.docs) _fromDoc(doc.id, doc.data()),
      ]..sort((a, b) => a.addedAt!.compareTo(b.addedAt!));

  /// 그 언어에 있는 내 문장의 글. [cached]면 서버에 묻지 않고 이 기기에 받아 둔
  /// 것만 본다.
  @visibleForTesting
  Future<Set<String>> textsIn(
    String ownerId,
    String language, {
    bool cached = false,
  }) async {
    final snapshot = await _sentences
        .where(ownerIdField, isEqualTo: ownerId)
        .where(languageField, isEqualTo: language)
        .get(GetOptions(source: cached ? Source.cache : Source.serverAndCache));
    return {
      for (final doc in snapshot.docs)
        (doc.data()['text'] as String? ?? '').trim(),
    };
  }

  /// 같은 언어에 같은 문장이 이미 있으면 추가하지 않고 false를 돌려준다.
  Future<bool> add(
    String ownerId, {
    required String language,
    required String text,
    String translation = '',
    String pronunciation = '',
    String topic = '내 문장',
    String author = '',
    String authorId = '',
    String sourceSharedId = '',
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final mine = await checkCloudSoon(
      textsIn(ownerId, language),
      () => textsIn(ownerId, language, cached: true),
    );
    if (mine.contains(trimmed)) return false;
    await settleCloudWrite(_newDoc().set(_newData(
      ownerId,
      language: language,
      text: trimmed,
      translation: translation,
      pronunciation: pronunciation,
      topic: topic,
      author: author,
      authorId: authorId,
      sourceSharedId: sourceSharedId,
    )));
    return true;
  }

  /// 여러 문장을 한꺼번에 넣는다(파일·백업 불러오기). 넣은 수를 돌려준다.
  ///
  /// [add]를 문장마다 부르면 그때마다 같은 언어 문장을 서버에서 모두 다시
  /// 읽는다. 300개를 불러오면 4만 번 넘게 읽었다(손님 눈 목록 3 '더', 12-24).
  /// 여기서는 한 번만 읽고, 한 묶음으로 보낸다.
  ///
  /// 넣은 때는 서버 시각 대신 이 기기 시각에 차례를 더해 적는다. 묶음 안의
  /// 문서는 서버 시각이 모두 같아 파일에 적힌 차례가 사라지고, 하나씩 따로
  /// 보내면 안드로이드가 여러 개를 동시에 보내 차례가 섞였다.
  Future<int> addMany(
    String ownerId,
    List<DefaultConversationSentence> items,
  ) async {
    final snapshot =
        await _sentences.where(ownerIdField, isEqualTo: ownerId).get();
    String keyOf(Object? language, String text) => '$language|${text.trim()}';
    final seen = {
      for (final doc in snapshot.docs)
        keyOf(doc.data()[languageField], doc.data()['text'] as String? ?? ''),
    };
    final fresh = [
      for (final item in items)
        if (item.text.trim().isNotEmpty &&
            seen.add(keyOf(item.language, item.text)))
          item,
    ];
    await putAll(ownerId, fresh);
    return fresh.length;
  }

  /// 겹치는지 보지 않고 묶음으로 넣는다. 넣은 문장의 id를 [items]와 같은 차례로
  /// 돌려준다. 묶음마다 서버 답을 [wait]만큼만 기다린다.
  Future<List<String>> putAll(
    String ownerId,
    List<DefaultConversationSentence> items, {
    Duration wait = cloudBulkWriteWait,
  }) async {
    final base = DateTime.now().microsecondsSinceEpoch;
    final ids = <String>[];
    for (var start = 0; start < items.length; start += cloudBulkChunk) {
      final batch = _firestore.batch();
      for (var i = start; i < items.length && i < start + cloudBulkChunk; i++) {
        final item = items[i];
        final doc = _newDoc();
        ids.add(doc.id);
        batch.set(doc, {
          ..._newData(
            ownerId,
            language: item.language,
            text: item.text.trim(),
            translation: item.translation,
            pronunciation: item.pronunciation,
            topic: item.topic,
            author: item.author,
            authorId: item.authorId,
            sourceSharedId: item.sourceSharedId,
          ),
          'createdAt': Timestamp.fromMicrosecondsSinceEpoch(base + i),
        });
      }
      await settleCloudWrite(batch.commit(), wait: wait);
    }
    return ids;
  }

  /// 앱이 문장 id를 "my-"로 시작하는 것으로 내 문장임을 알아본다.
  DocumentReference<Map<String, dynamic>> _newDoc() =>
      _sentences.doc('my-${_sentences.doc().id}');

  Map<String, Object> _newData(
    String ownerId, {
    required String language,
    required String text,
    required String translation,
    required String pronunciation,
    required String topic,
    required String author,
    required String authorId,
    required String sourceSharedId,
  }) =>
      {
        ownerIdField: ownerId,
        authorIdField: authorId.isNotEmpty ? authorId : ownerId,
        'authorName': author.trim(),
        languageField: language,
        'text': text,
        'translation': translation.trim(),
        'pronunciation': pronunciation.trim(),
        'topic': topic,
        visibilityField: private,
        'likeCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        if (sourceSharedId.isNotEmpty) 'sourceSharedId': sourceSharedId,
      };

  /// 문장·발음·뜻을 고친다. null인 칸은 그대로 둔다. 공개 여부와 좋아요 수는
  /// 건드리지 않는다.
  Future<void> update(
    String id, {
    String? text,
    String? language,
    String? pronunciation,
    String? translation,
    String? topic,
  }) async {
    final changes = _changedFields(SentenceChange(
      text: text,
      language: language,
      pronunciation: pronunciation,
      translation: translation,
      topic: topic,
    ));
    if (changes.isEmpty) return;
    await settleCloudWrite(_sentences.doc(id).update(changes));
  }

  static Map<String, Object> _changedFields(SentenceChange change) => {
        if (change.text case final text?) 'text': text.trim(),
        // 언어도 고친다(6차 반복 71). 공개한 문장이면 둘러보기에서도 그
        // 언어로 옮겨 간다 - 잘못 들어간 것을 바로잡는 것이 맞다.
        if (change.language case final language?) languageField: language,
        if (change.pronunciation case final pronunciation?)
          'pronunciation': pronunciation.trim(),
        if (change.translation case final translation?)
          'translation': translation.trim(),
        if (change.topic case final topic?) 'topic': topic,
      };

  /// 지금 둘러보기에 공개 중인 내 문장 id들.
  Future<Set<String>> publishedIds(String ownerId) async {
    final query = _sentences
        .where(ownerIdField, isEqualTo: ownerId)
        .where(visibilityField, isEqualTo: public);
    final snapshot = await checkCloudSoon(
        query.get(), () => query.get(const GetOptions(source: Source.cache)));
    return {for (final doc in snapshot.docs) doc.id};
  }

  Future<void> remove(String id) =>
      settleCloudWrite(_sentences.doc(id).delete());

  /// 방금 지운 문장을 같은 id로 다시 둔다. 연습 기록과 메모가 id에 묶여 있어
  /// 새로 넣으면 이어지지 않는다. 공개하던 문장도 나만 보는 것으로 돌아온다.
  Future<void> restore(String ownerId, DefaultConversationSentence sentence) =>
      settleCloudWrite(
          _sentences.doc(sentence.id).set(_restoredData(ownerId, sentence)));

  Map<String, Object> _restoredData(
    String ownerId,
    DefaultConversationSentence sentence,
  ) =>
      {
        ..._newData(
          ownerId,
          language: sentence.language,
          text: sentence.text,
          translation: sentence.translation,
          pronunciation: sentence.pronunciation,
          topic: sentence.topic,
          author: sentence.author,
          authorId: sentence.authorId,
          sourceSharedId: sentence.sourceSharedId,
        ),
        if (sentence.addedAt != null)
          'createdAt': Timestamp.fromDate(sentence.addedAt!),
      };

  /// 여러 문장을 묶음으로 지운다. 지운 id를 돌려준다 - 묶음은 하나라도
  /// 거절되면 통째로 안 지워진다.
  Future<Set<String>> removeMany(Iterable<String> ids) => commitCloudChunks(
      ids, _firestore.batch, (batch, id) => batch.delete(_sentences.doc(id)));

  /// 여러 문장을 한꺼번에 고친다. [changes]는 문장 id와 바꿀 칸이다. 바꾼 id를
  /// 돌려준다.
  Future<Set<String>> updateMany(Map<String, SentenceChange> changes) =>
      commitCloudChunks(
          changes.keys,
          _firestore.batch,
          (batch, id) =>
              batch.update(_sentences.doc(id), _changedFields(changes[id]!)));

  /// [removeMany]로 지운 문장을 [restore]처럼 되돌린다. 하나라도 못 되돌리면
  /// 던진다.
  Future<void> restoreMany(
    String ownerId,
    List<DefaultConversationSentence> sentences,
  ) async {
    final done = await commitCloudChunks(
        sentences,
        _firestore.batch,
        (batch, sentence) => batch.set(
            _sentences.doc(sentence.id), _restoredData(ownerId, sentence)));
    if (done.length < sentences.length) throw StateError('restore rejected');
  }

  DefaultConversationSentence _fromDoc(String id, Map<String, dynamic> data) =>
      DefaultConversationSentence(
        id: id,
        language: data[languageField] as String? ?? '',
        text: data['text'] as String? ?? '',
        translation: data['translation'] as String? ?? '',
        pronunciation: data['pronunciation'] as String? ?? '',
        topic: data['topic'] as String? ?? '내 문장',
        author: data['authorName'] as String? ?? '',
        authorId: data[authorIdField] as String? ?? '',
        sourceSharedId: data['sourceSharedId'] as String? ?? '',
        // 방금 만들어 서버 시각이 아직 없으면 지금으로 본다.
        addedAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
}
