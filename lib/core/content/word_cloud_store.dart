import 'package:cloud_firestore/cloud_firestore.dart';

import 'my_word_store.dart';
import 'package:parrokit/core/content/cloud_owner_field.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/content/sentence_topic_label.dart';

/// 로그인한 사용자의 단어를 Firestore `words`에 둔다. 본인만 읽고 쓴다
/// (firestore.rules의 match /words). 규칙이 배포되기 전에는 저장이
/// permission-denied로 실패하고, MyWordStore가 이 기기에 남긴다.
class FirestoreWordCloud
    implements
        WordCloud,
        WordCloudBulk,
        WordCloudBulkRemove,
        WordCloudCached,
        WordCloudSure,
        WordCloudRestore,
        WordCloudTopics {
  FirestoreWordCloud({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  static const collection = 'words';

  /// 언어 칸(정리 잡 반복 161). **규칙이 이 칸을 요구한다**(`validWord`:
  /// `d.language is string`) - 이름이 어긋나면 단어 저장이 규칙에 막힌다.
  /// 같은 단어를 두 번 넣지 않는 검사도 이 칸으로 같은 언어만 본다.
  static const languageField = 'language';

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _words =>
      _firestore.collection(collection);

  @override
  Future<List<MyWord>> load(String ownerId) => _load(ownerId);

  @override
  Future<List<MyWord>> loadSure(String ownerId) async {
    final list = await load(ownerId);
    if (list.isNotEmpty) return list;
    final none = await serverHasNone(
        _words.where(ownerIdField, isEqualTo: ownerId),
        name: '$collection.$ownerId');
    return none ? list : load(ownerId);
  }

  @override
  Future<List<MyWord>> loadCached(String ownerId) =>
      _load(ownerId, source: Source.cache);

  Future<List<MyWord>> _load(
    String ownerId, {
    Source source = Source.serverAndCache,
  }) async {
    final snapshot = await _words
        .where(ownerIdField, isEqualTo: ownerId)
        // 아직 서버에 못 올라간 것은 이 기기에 적은 때로 본다. 안 그러면 넣은 때가
        // 비어서, 인터넷 없이 여럿 넣으면 서로 차례가 섞였다(12-25 에뮬레이터).
        .get(GetOptions(
          source: source,
          serverTimestampBehavior: ServerTimestampBehavior.estimate,
        ));
    return [
      for (final doc in snapshot.docs)
        MyWord(
          id: doc.id,
          language: doc.data()[languageField] as String? ?? '',
          word: doc.data()['word'] as String? ?? '',
          meaning: doc.data()['meaning'] as String? ?? '',
          // 발음을 읽지 않아서, 로그인 계정에서는 적어 둔 발음이 다시 열면
          // 늘 비어 보였다(6차 반복 70). 쓰는 쪽(add)에도 빠져 있었다.
          pronunciation: doc.data()['pronunciation'] as String? ?? '',
          // 예전 문서는 예문이 하나였다(example·exampleTranslation).
          examples: parseWordExamples(
            doc.data()['examples'],
            legacyText: doc.data()['example'] as String? ?? '',
            legacyTranslation:
                doc.data()['exampleTranslation'] as String? ?? '',
            legacySentenceId: doc.data()['sourceSentenceId'] as String? ?? '',
          ),
          // 유의어는 나중에 생긴 칸이라, 예전 문서에는 없다(5차).
          synonyms: parseWordSynonyms(doc.data()['synonyms']),
          topic: doc.data()['topic'] as String? ?? myOwnWordTopic,
          addedAt: (doc.data()['createdAt'] as Timestamp?)?.toDate() ??
              DateTime.now(),
        ),
    ];
  }

  @override
  Future<bool> add(String ownerId, MyWord word,
      {bool allowDuplicate = false}) async {
    if (!allowDuplicate && await _hasSame(ownerId, word)) return false;
    await settleCloudWrite(_words.doc().set(_newData(ownerId, word)));
    return true;
  }

  /// 한 묶음으로 보낸다. 겹치는지는 보지 않는다([MyWordStore.addMany]가 한 번
  /// 읽고 가렸다). 넣은 때는 단어에 적힌 것을 그대로 쓴다 - 묶음 안의 문서는
  /// 서버 시각이 모두 같아 파일에 적힌 차례가 사라진다.
  @override
  Future<List<MyWord>> addAll(String ownerId, List<MyWord> words) async {
    final rejected = <MyWord>[];
    for (var start = 0; start < words.length; start += cloudBulkChunk) {
      final chunk = words.skip(start).take(cloudBulkChunk).toList();
      final batch = _firestore.batch();
      for (final word in chunk) {
        final addedAt = word.addedAt;
        batch.set(_words.doc(), {
          ..._newData(ownerId, word),
          if (addedAt != null) 'createdAt': Timestamp.fromDate(addedAt),
        });
      }
      try {
        await settleCloudWrite(batch.commit(), wait: cloudBulkWriteWait);
      } catch (_) {
        // 묶음은 하나라도 거절되면 통째로 안 들어간다.
        rejected.addAll(chunk);
      }
    }
    return rejected;
  }

  Map<String, Object> _newData(String ownerId, MyWord word) => {
        ownerIdField: ownerId,
        languageField: word.language,
        'word': word.word,
        'meaning': word.meaning,
        // 이 칸이 없어서 추가할 때 적은 발음이 서버에 올라가지 않았다
        // (6차 반복 70). 규칙(validWord)은 처음부터 이 칸을 받고 있었다.
        'pronunciation': word.pronunciation,
        // 첫 예문은 예전 이름으로도 쓴다(예전 앱과 서버 규칙이 이 이름을 본다).
        'example': word.example,
        'exampleTranslation': word.exampleTranslation,
        'sourceSentenceId': word.sourceSentenceId,
        'examples': [for (final e in word.examples) e.toJson()],
        'synonyms': word.synonyms,
        'topic': word.topic,
        'createdAt': FieldValue.serverTimestamp(),
      };

  Future<bool> _hasSame(String ownerId, MyWord word) async {
    final query = _words
        .where(ownerIdField, isEqualTo: ownerId)
        .where(languageField, isEqualTo: word.language);
    final same = await checkCloudSoon(
        query.get(), () => query.get(const GetOptions(source: Source.cache)));
    final normalized = word.word.trim().toLowerCase();
    return same.docs.any((d) =>
        (d.data()['word'] as String? ?? '').trim().toLowerCase() == normalized);
  }

  @override
  Future<void> setLanguage(String id, String language) =>
      settleCloudWrite(_words.doc(id).update({languageField: language}));

  @override
  Future<void> setWord(String id, String word) =>
      settleCloudWrite(_words.doc(id).update({'word': word}));

  @override
  Future<void> setMeaning(String id, String meaning) =>
      settleCloudWrite(_words.doc(id).update({'meaning': meaning}));

  @override
  Future<void> setPronunciation(String id, String pronunciation) =>
      settleCloudWrite(_words.doc(id).update({'pronunciation': pronunciation}));

  @override
  Future<void> setSynonyms(String id, List<String> synonyms) =>
      settleCloudWrite(_words.doc(id).update({'synonyms': synonyms}));

  @override
  Future<void> setTopic(String id, String topic) =>
      settleCloudWrite(_words.doc(id).update({'topic': topic}));

  @override
  Future<Set<String>> setTopics(Map<String, String> topics) =>
      commitCloudChunks(topics.keys, _firestore.batch,
          (batch, id) => batch.update(_words.doc(id), {'topic': topics[id]}));

  @override
  Future<void> setExamples(String id, List<WordExample> examples) {
    final first = examples.isEmpty ? null : examples.first;
    return settleCloudWrite(_words.doc(id).update({
      'examples': [for (final e in examples) e.toJson()],
      // 예전 이름의 칸도 함께 맞춘다(add와 같다). 남겨 두면 예문을 모두 뺐을 때
      // 이 칸을 읽는 예전 앱에서 지운 예문이 되살아난다.
      'example': first?.text ?? '',
      'exampleTranslation': first?.translation ?? '',
      'sourceSentenceId': first?.sourceSentenceId ?? '',
    }));
  }

  @override
  Future<void> remove(String id) => settleCloudWrite(_words.doc(id).delete());

  @override
  Future<void> restore(String ownerId, MyWord word) =>
      settleCloudWrite(_words.doc(word.id).set(_restoredData(ownerId, word)));

  Map<String, Object> _restoredData(String ownerId, MyWord word) => {
        ..._newData(ownerId, word),
        if (word.addedAt != null)
          'createdAt': Timestamp.fromDate(word.addedAt!),
      };

  @override
  Future<Set<String>> removeAll(Set<String> ids) => commitCloudChunks(
      ids, _firestore.batch, (batch, id) => batch.delete(_words.doc(id)));

  @override
  Future<List<MyWord>> restoreAll(String ownerId, List<MyWord> words) async {
    final done = await commitCloudChunks(
        words,
        _firestore.batch,
        (batch, word) =>
            batch.set(_words.doc(word.id), _restoredData(ownerId, word)));
    return [
      for (final word in words)
        if (!done.contains(word)) word,
    ];
  }
}
