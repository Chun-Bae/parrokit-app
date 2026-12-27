import 'package:parrokit/core/content/meaning_list.dart';
import 'package:parrokit/core/content/cloud_write.dart';
import 'package:parrokit/core/shared/utils/action_failed_text.dart';
import 'package:parrokit/data/models/user.dart';
import 'package:parrokit/core/content/json_list_prefs.dart';
import 'package:parrokit/core/content/pinyin.dart';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'learning_languages.dart';
import 'loose_match.dart';
import 'sentence_topic_label.dart';
import 'word_base_form.dart';
import 'word_game.dart'
    show blankOutWord, englishIrregularBaseOf, wordGameSpokenText;

/// 단어의 예문 하나. 같은 단어를 여러 문장에서 만나므로 여러 개를 둔다(5차).
@immutable
class WordExample {
  const WordExample({
    required this.text,
    this.translation = '',
    this.sourceSentenceId = '',
  });

  /// 예문 원문.
  final String text;

  /// 예문 뜻. 없으면 빈 값.
  final String translation;

  /// 문장에서 저장했으면 그 문장 id. 단어를 지워도 문장은 그대로다.
  final String sourceSentenceId;

  bool get isEmpty => text.trim().isEmpty;

  Map<String, Object> toJson() => {
        'text': text,
        'translation': translation,
        'sourceSentenceId': sourceSentenceId,
      };

  static WordExample? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String || text.trim().isEmpty) return null;
    String at(String key) => json[key] is String ? json[key] as String : '';
    return WordExample(
      text: text,
      translation: at('translation'),
      sourceSentenceId: at('sourceSentenceId'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WordExample &&
      other.text == text &&
      other.translation == translation &&
      other.sourceSentenceId == sourceSentenceId;

  @override
  int get hashCode => Object.hash(text, translation, sourceSentenceId);
}

/// 내 단어 하나. 문장에서 건졌으면 그 문장을 예문으로 함께 둔다.
@immutable
class MyWord {
  MyWord({
    required this.id,
    required this.language,
    required this.word,
    this.meaning = '',
    this.pronunciation = '',
    String example = '',
    String exampleTranslation = '',
    String sourceSentenceId = '',
    List<WordExample>? examples,
    List<String>? synonyms,
    this.topic = myOwnWordTopic,
    this.addedAt,
  })  : synonyms = synonyms ?? const [],
        examples = examples ??
            // 예전처럼 예문 하나만 넘기는 곳이 많아 그대로 받는다.
            (example.trim().isEmpty
                ? const []
                : [
                    WordExample(
                      text: example,
                      translation: exampleTranslation,
                      sourceSentenceId: sourceSentenceId,
                    )
                  ]);

  final String id;
  final String language;
  final String word;
  final String meaning;

  /// 한글로 적은 소리. 없을 수 있고, 예전에 저장한 단어에는 아예 없다
  /// (읽을 때 빈 값이 된다, 5차 468 사용자 요청).
  final String pronunciation;

  /// 예문 목록. 비어 있을 수 있다.
  final List<WordExample> examples;

  /// 유의어·동의어. 비어 있을 수 있다. 예전에 저장한 단어에는 없어서,
  /// 읽을 때 없으면 빈 목록이 된다(5차).
  final List<String> synonyms;

  /// 첫 예문. 예전 저장 방식과 화면을 그대로 두려고 남긴다.
  String get example => examples.isEmpty ? '' : examples.first.text;
  String get exampleTranslation =>
      examples.isEmpty ? '' : examples.first.translation;

  /// 문장에서 저장했으면 그 문장 id.
  String get sourceSentenceId =>
      examples.isEmpty ? '' : examples.first.sourceSentenceId;

  final String topic;
  final DateTime? addedAt;

  /// 한 가지만 바꾼 사본. 필드를 하나씩 다시 적다 보면 새 칸이 생길 때마다
  /// 빠뜨린 자리에서 값이 조용히 지워진다(5차 468에 발음을 더하며 겪었다).
  MyWord copyWith({
    String? language,
    String? word,
    String? meaning,
    String? pronunciation,
    List<WordExample>? examples,
    List<String>? synonyms,
    String? topic,
  }) =>
      MyWord(
        id: id,
        language: language ?? this.language,
        word: word ?? this.word,
        meaning: meaning ?? this.meaning,
        pronunciation: pronunciation ?? this.pronunciation,
        examples: examples ?? this.examples,
        synonyms: synonyms ?? this.synonyms,
        topic: topic ?? this.topic,
        addedAt: addedAt,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'language': language,
        'word': word,
        'meaning': meaning,
        'pronunciation': pronunciation,
        // 예전 형식(예문 하나)도 함께 쓴다. 예전 앱이 읽을 수 있고 서버 규칙도
        // 이 이름을 본다.
        'example': example,
        'exampleTranslation': exampleTranslation,
        'sourceSentenceId': sourceSentenceId,
        'examples': [for (final e in examples) e.toJson()],
        'synonyms': synonyms,
        'topic': topic,
        if (addedAt != null) 'addedAt': addedAt!.millisecondsSinceEpoch,
      };

  static MyWord? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], language = json['language'], word = json['word'];
    if (id is! String || language is! String || word is! String) return null;
    if (word.trim().isEmpty) return null;
    String text(String key) => json[key] is String ? json[key] as String : '';
    final added = json['addedAt'];
    return MyWord(
      id: id,
      language: language,
      word: word,
      meaning: text('meaning'),
      // 예전에 저장한 단어에는 이 칸이 없다. 없으면 빈 값이다.
      pronunciation: text('pronunciation'),
      // 예전 형식은 예문이 하나였다. examples가 없으면 그 하나를 쓴다.
      examples: parseWordExamples(
        json['examples'],
        legacyText: text('example'),
        legacyTranslation: text('exampleTranslation'),
        legacySentenceId: text('sourceSentenceId'),
      ),
      synonyms: parseWordSynonyms(json['synonyms']),
      topic: text('topic').isEmpty ? myOwnWordTopic : text('topic'),
      addedAt: added is int ? DateTime.fromMillisecondsSinceEpoch(added) : null,
    );
  }
}

/// [words]에 붙어 있는 주제. 고르는 칩의 차례대로다.
List<String> wordTopicsIn(Iterable<MyWord> words) {
  final used = {for (final word in words) word.topic};
  return pickableSentenceTopics.where(used.contains).toList();
}

/// 저장된 예문 목록을 읽는다. [raw]가 없으면 예전 형식(예문 하나)을 쓴다. 두
/// 형식이 섞여 있어도 읽을 수 있어야 해서 한곳에 모아 둔다.
///
/// 빈 목록은 '예문을 모두 뺐다'는 뜻이라 그대로 비운다. 전에는 빈 목록도 예전
/// 형식으로 돌아가, 마지막 예문을 빼고 다시 열면 되살아났다(안드로이드 점검
/// 12-23).
List<WordExample> parseWordExamples(
  Object? raw, {
  String legacyText = '',
  String legacyTranslation = '',
  String legacySentenceId = '',
}) {
  if (raw is List) {
    final parsed = [
      for (final item in raw)
        if (WordExample.fromJson(item) case final e?) e,
    ];
    if (parsed.isNotEmpty || raw.isEmpty) return parsed;
  }
  if (legacyText.trim().isEmpty) return const [];
  return [
    WordExample(
      text: legacyText,
      translation: legacyTranslation,
      sourceSentenceId: legacySentenceId,
    )
  ];
}

/// 로그인한 사용자의 단어를 서버(Firestore `words`)에 두는 쪽. 테스트에서
/// 가짜로 바꿀 수 있게 따로 뺐다.
abstract class WordCloud {
  Future<List<MyWord>> load(String ownerId);

  /// 같은 언어에 같은 단어가 이미 있으면 false.
  ///
  /// [allowDuplicate]면 겹쳐도 넣는다. 단어 추가에서 '이미 있는 단어예요'를
  /// 보고도 새로 저장하겠다고 고른 경우다(2026-12-08, 사용자 요청).
  Future<bool> add(String ownerId, MyWord word, {bool allowDuplicate = false});

  /// 낱말이 어느 언어에 있는지 고친다(6차 반복 71, 사용자 요청).
  /// 규칙(validWord)은 language의 길이(20)만 보므로 update가 된다.
  Future<void> setLanguage(String id, String language);

  /// 낱말 자체를 고친다(6차 반복 70, 사용자 요청). 오타를 지우고 다시
  /// 넣으면 복습 기록이 함께 사라지므로, 같은 문서를 고친다.
  /// 규칙(firestore.rules의 validWord)은 word의 길이만 보므로 update가 된다.
  Future<void> setWord(String id, String word);

  /// 뜻만 고친다. 규칙(firestore.rules의 words)에서 update를 허용한다.
  Future<void> setMeaning(String id, String meaning);

  /// 발음만 고친다(5차 468).
  Future<void> setPronunciation(String id, String pronunciation);

  /// 유의어만 고친다(5차).
  Future<void> setSynonyms(String id, List<String> synonyms);

  /// 예문 목록을 통째로 바꾼다(예문 더하기·지우기).
  Future<void> setExamples(String id, List<WordExample> examples);
  Future<void> remove(String id);
}

/// 여러 단어를 한꺼번에 올릴 줄 아는 서버 쪽(파일·백업 불러오기).
///
/// [WordCloud]에 넣지 않고 따로 둔 것은, 이것을 모르는 쪽(테스트의 가짜)은
/// [MyWordStore.addMany]가 하나씩 올리면 되기 때문이다.
abstract class WordCloudBulk {
  /// 겹치는지 보지 않고 차례대로 올린다. 서버가 거절한 것을 돌려준다.
  Future<List<MyWord>> addAll(String ownerId, List<MyWord> words);
}

/// 지운 단어를 같은 id로 되돌릴 줄 아는 서버 쪽. 모르는 쪽(테스트의 가짜)이면
/// [MyWordStore.restore]가 이 기기에 되돌린다.
abstract class WordCloudRestore {
  Future<void> restore(String ownerId, MyWord word);
}

/// 단어의 주제를 고칠 줄 아는 서버 쪽. 모르는 쪽(테스트의 가짜)이면 주제는
/// 그대로 남는다.
abstract class WordCloudTopics {
  Future<void> setTopic(String id, String topic);

  /// 단어 id마다 주제를 바꾼다. 바꾼 id를 돌려준다.
  Future<Set<String>> setTopics(Map<String, String> topics);
}

/// 여러 단어를 한꺼번에 지우고 되돌릴 줄 아는 서버 쪽. 모르는 쪽(테스트의
/// 가짜)은 [MyWordStore]가 하나씩 부른다.
abstract class WordCloudBulkRemove {
  /// 지운 id를 돌려준다.
  Future<Set<String>> removeAll(Set<String> ids);

  /// 되돌리지 못한 것을 돌려준다.
  Future<List<MyWord>> restoreAll(String ownerId, List<MyWord> words);
}

/// 이 기기에 받아 둔 단어만 바로 돌려줄 줄 아는 서버 쪽. 모르는 쪽(테스트의
/// 가짜)은 [MyWordStore]가 서버 답을 끝까지 기다린다.
abstract class WordCloudCached {
  Future<List<MyWord>> loadCached(String ownerId);
}

/// 비었으면 정말 없는지 서버가 답할 때까지 기다릴 줄 아는 서버 쪽.
abstract class WordCloudSure {
  Future<List<MyWord>> loadSure(String ownerId);
}

/// 고치기 저장 결과(6차 반복 70).
///
/// 낱말까지 고칠 수 있게 되면서 '이미 있는 낱말'이 결과로 생겼다. 저장
/// 실패와 달리 다시 눌러도 되지 않으므로 둘을 갈라야 한다.
enum WordEditResult {
  saved,

  /// 같은 언어에 그 낱말이 이미 있다.
  duplicate,

  /// 다른 기기에서 지워 이제 없다. 다시 눌러도 안 된다.
  gone,

  /// 저장하지 못했다(서버가 막혔거나 그 낱말을 찾지 못했다).
  failed,
}

/// 단어를 못 고쳤을 때 창에 띄우는 말. 다시 눌러도 안 되는 까닭은 따로 말한다.
String wordEditFailedText(WordEditResult result) => switch (result) {
      WordEditResult.duplicate => '이미 저장한 단어예요.',
      WordEditResult.gone => '이미 지운 단어예요.',
      _ => saveFailedMessage,
    };

enum WordAddResult {
  added,

  /// 같은 언어에 같은 단어가 이미 있다.
  duplicate,

  /// 단어 추가에서 이미 있는 단어를 불러와 그 단어를 고쳐 저장했다
  /// (2026-12-08, 사용자 요청).
  updated,

  /// 서버에 저장하지 못해 이 기기에만 저장했다(규칙 배포 전이거나 오프라인).
  savedOnDevice,
}

/// 사용자가 모은 "내 단어"를 계정별로 보관한다. 문장(MySentenceStore)과 같은 방식:
/// 로그인하면 [cloud], 게스트(`guest`)는 이 기기. 로그인했는데 서버 저장이
/// 실패하면 잃어버리지 않게 이 기기에 남기고, 읽을 때 둘을 합쳐 보여준다.
class MyWordStore {
  MyWordStore._();

  static WordCloud? cloud;

  /// 단어가 바뀌면 오른다. 목록 화면이 듣고 다시 읽는다.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static bool _useCloud(String accountId) =>
      // 판단은 user.dart 한 곳에 있다(반복 125).
      cloud != null && isCloudAccountId(accountId);

  static String _key(String accountId) => 'parrokit.my_words.v1.$accountId';

  static String _normalize(String word) => word.trim().toLowerCase();

  static String idFor(String language, String word) =>
      'word-$language-${_normalize(word).hashCode.toUnsigned(32)}';

  /// 아직 쓰지 않는 id를 고른다(6차 반복 70).
  ///
  /// id는 낱말에서 뽑는다. 낱말을 고친 뒤 **옛 낱말을 다시 넣으면** 그 id가
  /// 이미 쓰이고 있다(고친 낱말이 그 id를 그대로 들고 있다). 그대로 쓰면
  /// 한 id에 두 낱말이 되고, 복습 기록도 둘이 나눠 쓰게 된다.
  /// 서로 다른 낱말의 해시가 겹칠 때도 같은 일을 막아 준다.
  ///
  /// [taken]은 **모든 언어의 낱말**이어야 한다(6차 반복 92에서 고쳤다).
  /// 전에는 그 언어의 낱말만 넘겼는데, 반복 71이 언어를 고칠 수 있게 만든
  /// 뒤로 **id가 품은 언어와 실제 `language`가 어긋날 수 있다.** 어긋난
  /// 낱말은 그 언어 목록에 없어서 가드를 그냥 지나간다.
  static String _freeId(
    Iterable<MyWord> taken,
    String language,
    String word,
  ) {
    final base = idFor(language, word);
    if (!taken.any((w) => w.id == base)) return base;
    for (var n = 2; n < 100; n++) {
      final next = '$base-$n';
      if (!taken.any((w) => w.id == next)) return next;
    }
    return '$base-${DateTime.now().microsecondsSinceEpoch}';
  }

  static Future<List<MyWord>> _loadDevice(String accountId) =>
      // 읽는 머리는 json_list_prefs.dart 한 곳에 있다(반복 114).
      loadJsonListFromPrefs(_key(accountId), MyWord.fromJson);

  static Future<void> _saveDevice(String accountId, List<MyWord> words) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key(accountId), jsonEncode([for (final w in words) w.toJson()]));
  }

  /// 오래된 순. 로그인 계정은 서버 단어 + 이 기기에만 남은 단어.
  static Future<List<MyWord>> load(String accountId) =>
      _load(accountId, (server) => server.load(accountId));

  /// 저장하기 전에 겹치는지 볼 때나, 눌렀으니 바로 무엇이 떠야 할 때 쓴다. 서버가
  /// 1초 안에 답하지 않으면 이 기기에 받아 둔 것으로 본다([checkCloudSoon]).
  static Future<List<MyWord>> loadSoon(String accountId) =>
      _load(accountId, (server) {
        final all = server.load(accountId);
        if (server is! WordCloudCached) return all;
        final cached = server as WordCloudCached;
        return checkCloudSoon(all, () => cached.loadCached(accountId));
      });

  /// 서버를 기다리지 않고 이 기기에 있는 것만 읽는다(문장의 `loadCached`와 같다).
  static Future<List<MyWord>> loadCached(String accountId) =>
      _load(accountId, (server) async {
        if (server is! WordCloudCached) return const [];
        return (server as WordCloudCached).loadCached(accountId);
      });

  static Future<List<MyWord>> _load(
    String accountId,
    Future<List<MyWord>> Function(WordCloud server) read,
  ) async {
    final device = await _loadDevice(accountId);
    if (!_useCloud(accountId)) return device;
    List<MyWord> remote;
    try {
      remote = await read(cloud!);
    } catch (_) {
      remote = const [];
    }
    return _merge(remote, device);
  }

  /// 화면에 보일 목록. 서버 답이 늦으면 받아 둔 것을 먼저 내준다
  /// ([loadCloudInSteps]). 아직 아무것도 안 보이는 화면은 [empty]로 바로 받는다.
  static Stream<List<MyWord>> loadInSteps(
    String accountId, {
    bool empty = false,
  }) async* {
    final server = cloud;
    if (!_useCloud(accountId) || server is! WordCloudCached) {
      yield await load(accountId);
      return;
    }
    final cached = server as WordCloudCached;
    final all = server is WordCloudSure
        ? (server as WordCloudSure).loadSure(accountId)
        : server!.load(accountId);
    try {
      await for (final remote in loadCloudInSteps(
          all, () => cached.loadCached(accountId),
          wait: empty ? Duration.zero : cloudCheckWait)) {
        yield _merge(remote, await _loadDevice(accountId));
      }
    } catch (_) {
      yield await _loadDevice(accountId);
    }
  }

  static List<MyWord> _merge(List<MyWord> remote, List<MyWord> device) {
    final seen = {
      for (final w in remote) '${w.language}|${_normalize(w.word)}'
    };
    final merged = [
      ...remote,
      for (final w in device)
        if (!seen.contains('${w.language}|${_normalize(w.word)}')) w,
    ];
    merged.sort((a, b) =>
        (a.addedAt ?? DateTime(0)).compareTo(b.addedAt ?? DateTime(0)));
    return merged;
  }

  static Future<List<MyWord>> loadFor(
          String accountId, String language) async =>
      (await load(accountId))
          .where((w) => w.language == language)
          .toList(growable: false);

  /// [loadSoon]에서 그 언어만.
  static Future<List<MyWord>> loadForSoon(
          String accountId, String language) async =>
      (await loadSoon(accountId))
          .where((w) => w.language == language)
          .toList(growable: false);

  static Future<WordAddResult> add(
    String accountId, {
    required String language,
    required String word,
    String meaning = '',
    String pronunciation = '',
    String example = '',
    String exampleTranslation = '',
    String sourceSentenceId = '',
    List<WordExample>? examples,
    List<String> synonyms = const [],
    String topic = myOwnWordTopic,
    DateTime? now,

    /// 같은 단어가 있어도 하나 더 넣는다. 사용자가 '정말 새로 저장할까요?'에
    /// 새로 저장을 고른 경우에만 쓴다(2026-12-08, 사용자 요청).
    bool allowDuplicate = false,
  }) async {
    final trimmed = tidyTypedWord(word);
    if (trimmed.isEmpty) return WordAddResult.duplicate;
    // 중복은 그 언어에서만 본다. id 겹침은 **모든 언어**에서 봐야 한다
    // (반복 92): 언어를 옮긴 낱말은 옛 언어의 id를 그대로 들고 있다.
    final all = await loadSoon(accountId);
    final existing = all.where((w) => w.language == language);
    if (!allowDuplicate &&
        existing.any((w) => sameWordKey(w.word) == sameWordKey(trimmed))) {
      return WordAddResult.duplicate;
    }
    // 서버 규칙(firestore.rules의 validWord) 길이 안으로 줄인다. 문장에서
    // 저장하면 예문·번역에 긴 문장이 그대로 들어가 규칙에 걸렸고, 그 단어는
    // 서버에 못 올라가 이 기기에만 남았다(5차). 입력칸 maxLength는 미리 채운
    // 글을 줄이지 않는다.
    final given = examples ??
        [
          WordExample(
            text: example,
            translation: exampleTranslation,
            sourceSentenceId: sourceSentenceId,
          )
        ];
    final entry = MyWord(
      id: _freeId(all, language, trimmed),
      language: language,
      word: clipToLength(trimmed, wordMaxLength),
      meaning: clipToLength(meaning.trim(), meaningMaxLength),
      pronunciation: clipToLength(
          tidyPronunciation(pronunciation, language), meaningMaxLength),
      examples: clipWordExamples(given),
      synonyms: clipWordSynonyms(synonyms),
      topic: clipToLength(topic, topicMaxLength),
      addedAt: now ?? DateTime.now(),
    );
    var result = WordAddResult.added;
    if (_useCloud(accountId)) {
      try {
        final added =
            await cloud!.add(accountId, entry, allowDuplicate: allowDuplicate);
        if (!added) return WordAddResult.duplicate;
        revision.value++;
        return WordAddResult.added;
      } catch (_) {
        result = WordAddResult.savedOnDevice;
      }
    }
    final device = await _loadDevice(accountId);
    await _saveDevice(accountId, [...device, entry]);
    revision.value++;
    return result;
  }

  /// 여러 단어를 한꺼번에 넣는다(파일·백업 불러오기). 넣은 수를 돌려준다.
  ///
  /// [drafts]의 id와 넣은 때는 보지 않는다. 같은 언어에 같은 단어가 이미
  /// 있거나 파일 안에서 겹치면 건너뛴다. 서버에 못 올린 것은 [add]처럼 이
  /// 기기에 남기고, 그것도 넣은 수에 센다.
  ///
  /// [add]를 단어마다 부르면 그때마다 내 단어를 서버에서 두 번씩 모두 다시
  /// 읽는다. 500개를 불러오면 25만 번을 읽었다(손님 눈 목록 3 '더', 12-24).
  static Future<int> addMany(
    String accountId,
    List<MyWord> drafts, {
    DateTime? now,
  }) async {
    if (drafts.isEmpty) return 0;
    final all = [...await load(accountId)];
    final seen = {for (final w in all) '${w.language}|${_normalize(w.word)}'};
    final base = now ?? DateTime.now();
    final entries = <MyWord>[];
    for (final draft in drafts) {
      final trimmed = draft.word.trim();
      if (trimmed.isEmpty) continue;
      if (!seen.add('${draft.language}|${_normalize(trimmed)}')) continue;
      final entry = MyWord(
        id: _freeId(all, draft.language, trimmed),
        language: draft.language,
        word: clipToLength(trimmed, wordMaxLength),
        meaning: clipToLength(draft.meaning.trim(), meaningMaxLength),
        pronunciation: clipToLength(
            tidyPronunciation(draft.pronunciation, draft.language),
            meaningMaxLength),
        examples: clipWordExamples(draft.examples),
        synonyms: clipWordSynonyms(draft.synonyms),
        topic: clipToLength(draft.topic, topicMaxLength),
        // 넣은 차례가 남게 조금씩 뒤로 둔다.
        addedAt: base.add(Duration(microseconds: entries.length)),
      );
      all.add(entry);
      entries.add(entry);
    }
    if (entries.isEmpty) return 0;

    var onDevice = entries;
    if (_useCloud(accountId)) {
      final server = cloud!;
      if (server is WordCloudBulk) {
        try {
          onDevice = await (server as WordCloudBulk).addAll(accountId, entries);
        } catch (_) {
          // 통째로 실패하면 모두 이 기기에 남긴다.
        }
      } else {
        onDevice = [];
        for (final entry in entries) {
          try {
            await server.add(accountId, entry, allowDuplicate: true);
          } catch (_) {
            onDevice.add(entry);
          }
        }
      }
    }
    if (onDevice.isNotEmpty) {
      final device = await _loadDevice(accountId);
      await _saveDevice(accountId, [...device, ...onDevice]);
    }
    revision.value++;
    return entries.length;
  }

  /// 저장해 둔 단어의 뜻을 고친다. 고쳤으면 true.
  ///
  /// 전에는 뜻을 비워 둔 채 저장하면(문장에서 단어만 고르면 자주 그랬다)
  /// 나중에 적을 길이 없었다. 지우고 다시 넣는 수밖에 없었다(5차).
  static Future<bool> setMeaning(
    String accountId,
    String id,
    String meaning,
  ) async {
    final clipped = clipToLength(meaning.trim(), meaningMaxLength);
    return _setOne(
      accountId,
      id,
      // 뜻만 바꾼다. 나머지는 copyWith가 그대로 들고 온다(5차 468).
      onDevice: (word) => word.copyWith(meaning: clipped),
      onCloud: () => cloud!.setMeaning(id, clipped),
    );
  }

  /// 저장해 둔 뜻 뒤에 [more]를 잇는다. 이어진 뜻을 돌려주고, 저장하지 못했으면
  /// null이다. 이미 다 있는 뜻이면 그대로 둔다.
  ///
  /// 'run · 달리다'를 모은 뒤 'She runs a cafe.'를 만나면 예문만 붙고 '운영하다'는
  /// 단어 탭에서 찾아 고쳐야 넣을 수 있었다(손님 눈 목록 47 '쿠3', 12-27).
  static Future<String?> addMeaning(
    String accountId,
    String id,
    String more,
  ) async {
    final word =
        (await loadSoon(accountId)).where((w) => w.id == id).firstOrNull;
    if (word == null) return null;
    final joined = joinMeanings(word.meaning, more);
    if (joined == word.meaning) return joined;
    return await setMeaning(accountId, id, joined) ? joined : null;
  }

  /// 저장해 둔 단어의 유의어를 고친다. 고쳤으면 true.
  ///
  /// 추가할 때만 적을 수 있으면, 나중에 알게 된 유의어를 넣을 길이 없다(5차).
  static Future<bool> setSynonyms(
    String accountId,
    String id,
    List<String> synonyms,
  ) async {
    final clipped = clipWordSynonyms(synonyms);
    return _setOne(
      accountId,
      id,
      onDevice: (word) => word.copyWith(synonyms: clipped),
      onCloud: () => cloud!.setSynonyms(id, clipped),
    );
  }

  /// 발음만 고친다(5차 468, 사용자 요청).
  static Future<bool> setPronunciation(
    String accountId,
    String id,
    String pronunciation,
  ) async {
    final clipped = clipToLength(pronunciation.trim(), meaningMaxLength);
    return _setOne(
      accountId,
      id,
      onDevice: (word) => word.copyWith(pronunciation: clipped),
      onCloud: () => cloud!.setPronunciation(id, clipped),
    );
  }

  /// 이미 있는 단어에 예문 하나를 더한다(5차, 사용자 질문).
  ///
  /// 'projections'를 고를 때 단어장에 'projection'이 있으면, 새로 만들지 않고
  /// 그 단어에 이 문장을 예문으로 붙인다. 같은 문장이면 더하지 않는다.
  /// 고칠 수 있는 칸을 한 번에 저장한다(5차 469, 사용자 요청).
  ///
  /// 전에는 뜻·발음·유의어·예문을 각각 다른 창에서 고치고 저장도 따로
  /// 했다. 한 화면에서 고치게 되면서 저장도 한 번에 한다.
  /// 낱말까지 고친다(6차 반복 70, 사용자 요청).
  ///
  /// 전에는 낱말 자체를 고칠 길이 없었다. 오타를 고치려면 지우고 다시 넣어야
  /// 했고, 그러면 새 id가 생겨 **복습 기록(간격·맞힌 횟수)이 날아갔다**
  /// (WordReviewStore가 id로 묶어 둔다). 그래서 id는 그대로 두고 낱말만
  /// 바꾼다.
  ///
  /// [from]은 고치기 창을 열 때 보이던 단어다. 주면 거기서 **바뀐 칸만** 서버에
  /// 적는다. 창을 연 채로 다른 기기에서 뜻을 고치면, 여기서 예문만 고쳐도 옛
  /// 뜻으로 되돌아갔다(손님 눈 목록 40 '아3', 12-26).
  static Future<WordEditResult> saveEdits(
    String accountId,
    String id, {
    MyWord? from,
    required String word,
    required String language,
    required String meaning,
    required String pronunciation,
    required List<String> synonyms,
    required List<WordExample> examples,
    String? topic,
  }) async {
    final nextTopic =
        topic == null ? null : clipToLength(topic, topicMaxLength);
    final nextMeaning = clipToLength(meaning.trim(), meaningMaxLength);
    final nextSound = clipToLength(
        tidyPronunciation(pronunciation, language), meaningMaxLength);
    final nextSynonyms = clipWordSynonyms(synonyms);
    final nextExamples = clipWordExamples(examples);

    // 같은 낱말이 한 언어에 둘이 되면, 복습에 어느 쪽이 뜨는지 알 수 없고
    // 추가할 때 막는 규칙(add)과도 어긋난다. 고치기에서도 같이 막는다.
    final all = await loadSoon(accountId);
    MyWord? mine;
    for (final one in all) {
      if (one.id == id) {
        mine = one;
        break;
      }
    }
    // 낱말을 고쳤을 때만 딸려 온 부호를 뗀다. 예전에 'apple.'로 담은 것의 뜻만
    // 고치는데 낱말까지 바꾸면, 'apple'이 따로 있을 때 겹친다며 안 고쳐진다.
    final typedWord = word.trim();
    final nextWord = clipToLength(
        typedWord == mine?.word.trim() ? typedWord : tidyTypedWord(typedWord),
        wordMaxLength);
    // 낱말이 비면 무엇을 외우는지가 사라진다. 비울 수는 없다.
    if (nextWord.isEmpty) return WordEditResult.failed;
    // 아는 언어가 아니면 옮기지 않는다(6차 반복 71). 목록·복습·읽어 주기가
    // 모두 이 값으로 고르므로, 아무 글이나 들어가면 낱말이 어느 탭에도
    // 안 보인다.
    final nextLanguage = knownLearningLanguage(language) ? language : null;
    if (mine != null) {
      // 닫힘 안에서는 mine이 널 아님으로 좁혀지지 않는다. 한 번 받아 둔다.
      final before = mine;
      final target = nextLanguage ?? before.language;
      final moved = target != before.language;
      if (moved || _normalize(before.word) != _normalize(nextWord)) {
        final clash = all.any((w) =>
            w.id != id &&
            w.language == target &&
            sameWordKey(w.word) == sameWordKey(nextWord));
        if (clash) return WordEditResult.duplicate;
      }
    }

    final device = await _loadDevice(accountId);
    final index = device.indexWhere((w) => w.id == id);
    if (index >= 0) {
      device[index] = device[index].copyWith(
        language: nextLanguage,
        word: nextWord,
        meaning: nextMeaning,
        pronunciation: nextSound,
        synonyms: nextSynonyms,
        examples: nextExamples,
        topic: nextTopic,
      );
      await _saveDevice(accountId, device);
      revision.value++;
      return WordEditResult.saved;
    }
    if (_useCloud(accountId)) {
      try {
        // 여러 번 쓰는 동안 끊기면 일부만 바뀐다. 모두 멱등이라 같은 단추를
        // 다시 누르면 나머지가 채워진다.
        if (nextLanguage != null && nextLanguage != from?.language) {
          await cloud!.setLanguage(id, nextLanguage);
        }
        if (nextWord != from?.word) await cloud!.setWord(id, nextWord);
        if (nextMeaning != from?.meaning) {
          await cloud!.setMeaning(id, nextMeaning);
        }
        if (nextSound != from?.pronunciation) {
          await cloud!.setPronunciation(id, nextSound);
        }
        if (!listEquals(nextSynonyms, from?.synonyms)) {
          await cloud!.setSynonyms(id, nextSynonyms);
        }
        if (from == null || !_sameExamples(nextExamples, from.examples)) {
          await cloud!.setExamples(id, nextExamples);
        }
        final server = cloud!;
        if (nextTopic != null &&
            nextTopic != from?.topic &&
            server is WordCloudTopics) {
          await (server as WordCloudTopics).setTopic(id, nextTopic);
        }
        revision.value++;
        return WordEditResult.saved;
      } on FirebaseException catch (e) {
        return e.code == 'not-found'
            ? WordEditResult.gone
            : WordEditResult.failed;
      } catch (_) {
        return WordEditResult.failed;
      }
    }
    return WordEditResult.failed;
  }

  /// 여러 단어의 주제를 한꺼번에 바꾼다. [topics]는 단어 id와 붙일 주제다. 바꾼
  /// id를 돌려준다(손님 눈 목록 44 '도3', 12-27).
  static Future<Set<String>> setTopics(
    String accountId,
    Map<String, String> topics,
  ) async {
    if (topics.isEmpty) return {};
    final clipped = topics
        .map((id, topic) => MapEntry(id, clipToLength(topic, topicMaxLength)));
    final changed = <String>{};
    final device = await _loadDevice(accountId);
    for (final (index, word) in device.indexed) {
      final topic = clipped[word.id];
      if (topic == null) continue;
      device[index] = word.copyWith(topic: topic);
      changed.add(word.id);
    }
    if (changed.isNotEmpty) await _saveDevice(accountId, device);
    final rest = {
      for (final MapEntry(key: id, value: topic) in clipped.entries)
        if (!changed.contains(id)) id: topic,
    };
    final server = _useCloud(accountId) ? cloud : null;
    if (rest.isNotEmpty && server is WordCloudTopics) {
      changed.addAll(await (server as WordCloudTopics).setTopics(rest));
    }
    revision.value++;
    return changed;
  }

  static bool _sameExamples(List<WordExample> a, List<WordExample> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length)
          .every((i) => mapEquals(a[i].toJson(), b[i].toJson()));

  static Future<bool> addExample(
    String accountId,
    String id,
    WordExample example,
  ) async {
    if (example.text.trim().isEmpty) return false;
    final all = await load(accountId);
    final index = all.indexWhere((w) => w.id == id);
    if (index < 0) return false;
    final before = all[index];
    final already =
        before.examples.any((e) => e.text.trim() == example.text.trim());
    if (already) return false;
    if (before.examples.length >= examplesMaxCount) return false;
    final next = clipWordExamples([...before.examples, example]);

    return _saveExamples(accountId, id, before, next);
  }

  /// 저장해 둔 예문 하나를 뺀다(5차 328).
  ///
  /// 예문을 더할 수는 있는데 뺄 길이 없었다. '예문만 더하기'로 쌓이기 쉬워져
  /// 더 눈에 띄었다. 단어와 뜻·유의어는 그대로 둔다.
  static Future<bool> removeExample(
    String accountId,
    String id,
    int index,
  ) async {
    final all = await load(accountId);
    final found = all.indexWhere((w) => w.id == id);
    if (found < 0) return false;
    final before = all[found];
    if (index < 0 || index >= before.examples.length) return false;
    final next = [...before.examples]..removeAt(index);

    return _saveExamples(accountId, id, before, next);
  }

  /// 예문 하나를 고친다(5차 338, 사용자 요청: 이미 만든 단어도 예문을 고칠 수
  /// 있어야 한다). 글이 비면 고치지 않는다. 뺄 때는 [removeExample]을 쓴다.
  static Future<bool> updateExample(
    String accountId,
    String id,
    int index,
    WordExample example,
  ) async {
    if (example.text.trim().isEmpty) return false;
    final all = await load(accountId);
    final found = all.indexWhere((w) => w.id == id);
    if (found < 0) return false;
    final before = all[found];
    if (index < 0 || index >= before.examples.length) return false;
    final next = clipWordExamples([...before.examples]..[index] = example);

    return _saveExamples(accountId, id, before, next);
  }

  /// 단어장에서 이 낱말과 같거나 어형만 다른 단어들(5차, 사용자 요청).
  ///
  /// 같은 낱말이 먼저, 그다음이 어형만 다른 것들이다. 양쪽으로 본다:
  /// 고른 'projections'의 원형이 단어장에 있는 경우와, 단어장의
  /// 'projections'가 고른 'projection'에서 온 경우 둘 다 찾는다.
  static Future<List<MyWord>> findRelatedWords(
    String accountId, {
    required String language,
    required String word,
  }) async =>
      relatedWordsIn(await loadForSoon(accountId, language),
          language: language, word: word);

  /// [findRelatedWords]와 같되, 이미 읽어 둔 [words]에서 찾는다.
  ///
  /// 여러 낱말로 된 말은 낱말마다 견준다. 'gave up'을 고르면 'give up'을 찾는다.
  static List<MyWord> relatedWordsIn(
    List<MyWord> words, {
    required String language,
    required String word,
  }) {
    final typed = sameWordKey(word);
    if (typed.isEmpty) return const [];
    final same = <MyWord>[];
    final related = <MyWord>[];

    final typedBases = canGuessBaseForm(language)
        ? {
            ...guessBaseForms(tidyTypedWord(word)).map(_normalize),
            if (englishIrregularBaseOf(typed) case final base?) base,
          }
        : <String>{};
    final typedParts = canGuessBaseForm(language) && typed.contains(' ')
        ? [for (final part in typed.split(' ')) _englishForms(part)]
        : const <Set<String>>[];

    for (final w in words) {
      final saved = sameWordKey(w.word);
      if (saved == typed) {
        same.add(w);
        continue;
      }
      if (typedBases.contains(saved)) {
        related.add(w);
        continue;
      }
      if (canGuessBaseForm(language) &&
          (englishIrregularBaseOf(saved) == typed ||
              guessBaseForms(w.word).map(_normalize).contains(typed))) {
        related.add(w);
        continue;
      }
      if (typedParts.isEmpty || !saved.contains(' ')) continue;
      // 'look after sb'로 모았어도 looked after에서 찾는다.
      final parts = sameWordKey(wordGameSpokenText(w.word)).split(' ');
      if (parts.length == typedParts.length &&
          parts.indexed.every((part) =>
              _englishForms(part.$2).any(typedParts[part.$1].contains))) {
        related.add(w);
      }
    }
    return [...same, ...related];
  }

  /// 영어 낱말 [word](소문자)와 그 원형일 수 있는 것들.
  static Set<String> _englishForms(String word) => {
        word,
        ...guessBaseForms(word),
        if (englishIrregularBaseOf(word) case final base?) base,
      };

  /// 그 언어에 **같은 낱말**([sameWordKey])이 이미 있으면 그 단어.
  /// 어형만 다른 것은 보지 않는다. 단어 추가가 '이미 있는 단어예요'를 물을 때
  /// 쓴다 - add가 막는 기준과 같다(2026-12-08, 사용자 요청).
  static Future<MyWord?> findSame(
    String accountId, {
    required String language,
    required String word,
  }) async {
    final typed = sameWordKey(word);
    if (typed.isEmpty) return null;
    for (final w in await loadForSoon(accountId, language)) {
      if (sameWordKey(w.word) == typed) return w;
    }
    return null;
  }

  /// 같은 단어 하나만 필요할 때. 없으면 null.
  static Future<MyWord?> findSameOrBaseForm(
    String accountId, {
    required String language,
    required String word,
  }) async {
    final found =
        await findRelatedWords(accountId, language: language, word: word);
    return found.isEmpty ? null : found.first;
  }

  /// 단어만 지운다. 예문으로 붙은 원래 문장은 건드리지 않는다.
  ///
  /// 서버가 거절해 못 지웠으면 false다. 목록에는 그대로 두어 다시 지울 수 있다.
  static Future<bool> remove(String accountId, String id) async {
    final device = await _loadDevice(accountId);
    final next = device.where((w) => w.id != id).toList();
    var removed = true;
    if (next.length != device.length) await _saveDevice(accountId, next);
    if (_useCloud(accountId) && next.length == device.length) {
      try {
        await cloud!.remove(id);
      } catch (_) {
        removed = false;
      }
    }
    revision.value++;
    return removed;
  }

  /// 여러 단어를 한꺼번에 지운다. 지운 id를 돌려준다(손님 눈 목록 36 '데2',
  /// 12-26).
  static Future<Set<String>> removeMany(
    String accountId,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return {};
    final device = await _loadDevice(accountId);
    final removed = {
      for (final w in device)
        if (ids.contains(w.id)) w.id,
    };
    if (removed.isNotEmpty) {
      await _saveDevice(
          accountId, device.where((w) => !removed.contains(w.id)).toList());
    }
    final rest = ids.difference(removed);
    if (_useCloud(accountId) && rest.isNotEmpty) {
      final server = cloud!;
      if (server is WordCloudBulkRemove) {
        removed.addAll(await (server as WordCloudBulkRemove).removeAll(rest));
      } else {
        for (final id in rest) {
          try {
            await server.remove(id);
            removed.add(id);
          } catch (_) {/* 못 지운 것은 목록에 남는다 */}
        }
      }
    }
    revision.value++;
    return removed;
  }

  /// [removeMany]로 지운 단어를 [restore]처럼 되돌린다. 서버에 못 올린 것은 이
  /// 기기에 둔다.
  static Future<void> restoreMany(String accountId, List<MyWord> words) async {
    final here = {for (final w in await loadSoon(accountId)) w.id};
    final missing = words.where((w) => !here.contains(w.id)).toList();
    if (missing.isEmpty) return;
    final server = _useCloud(accountId) ? cloud : null;
    final onDevice = server is WordCloudBulkRemove
        ? await (server as WordCloudBulkRemove).restoreAll(accountId, missing)
        : missing;
    if (onDevice.isNotEmpty) {
      await _saveDevice(
          accountId, [...await _loadDevice(accountId), ...onDevice]);
    }
    revision.value++;
  }

  /// 방금 [remove]로 지운 단어를 되돌린다(12-26). 복습 기록은 id에 묶여 남아
  /// 있어, 같은 id로 돌아오면 하던 단계에서 이어진다. 서버에 못 올리면 [add]처럼
  /// 이 기기에 둔다.
  static Future<void> restore(String accountId, MyWord word) async {
    final all = await loadSoon(accountId);
    if (all.any((w) => w.id == word.id)) return;
    final server = _useCloud(accountId) ? cloud : null;
    var onServer = false;
    if (server is WordCloudRestore) {
      try {
        await (server as WordCloudRestore).restore(accountId, word);
        onServer = true;
      } catch (_) {/* 아래에서 이 기기에 둔다 */}
    }
    if (!onServer) {
      await _saveDevice(accountId, [...await _loadDevice(accountId), word]);
    }
    revision.value++;
  }

  /// 문장을 고쳤을 때 그 문장에서 담은 단어의 예문도 같이 고친다. [edits]는 문장
  /// id와 고치기 전·뒤의 글이다.
  ///
  /// 단어는 문장을 베껴 예문으로 둔다. 전에는 문장의 오타를 고쳐도 예문은 옛 글
  /// 그대로라, 복습과 빈칸 채우기에 오타가 계속 나왔다(손님 눈 목록 48 '드3',
  /// 12-27). 예문을 따로 고쳐 둔 것과, 고친 문장에 그 단어가 더는 없는 것은 그대로
  /// 둔다. 못 고쳐도 문장은 이미 고쳤으니 알리지 않는다.
  static Future<void> followSentences(
    String accountId,
    Map<String, ({WordExample before, WordExample after})> edits,
  ) async {
    if (edits.isEmpty) return;
    try {
      final changed = <String, List<WordExample>>{};
      for (final word in await loadSoon(accountId)) {
        final next = [
          for (final example in word.examples)
            _followed(word, example, edits[example.sourceSentenceId]),
        ];
        if (!listEquals(next, word.examples)) changed[word.id] = next;
      }
      if (changed.isEmpty) return;
      final device = await _loadDevice(accountId);
      var onDevice = false;
      for (final (index, word) in device.indexed) {
        final next = changed.remove(word.id);
        if (next == null) continue;
        device[index] = word.copyWith(examples: next);
        onDevice = true;
      }
      if (onDevice) await _saveDevice(accountId, device);
      if (_useCloud(accountId)) {
        await Future.wait([
          for (final MapEntry(key: id, value: next) in changed.entries)
            cloud!.setExamples(id, next),
        ]);
      }
    } catch (_) {/* 예문은 옛 글로 남는다 */}
    revision.value++;
  }

  static WordExample _followed(
    MyWord word,
    WordExample example,
    ({WordExample before, WordExample after})? edit,
  ) {
    if (edit == null) return example;
    // 긴 문장은 예문으로 둘 때 잘린다.
    final before = clipWordExamples([edit.before]).firstOrNull;
    final after = clipWordExamples([edit.after]).firstOrNull;
    if (before == null || after == null) return example;
    if (example.text.trim() != before.text.trim()) return example;
    bool has(String text) =>
        blankOutWord(text, word.word, language: word.language) != null;
    if (has(before.text) && !has(after.text)) return example;
    return WordExample(
      text: after.text,
      // 뜻만 따로 고쳐 두었을 수 있다.
      translation: example.translation.trim() == before.translation.trim()
          ? after.translation
          : example.translation,
      sourceSentenceId: example.sourceSentenceId,
    );
  }

  /// 고친 예문 목록을 적어 둔다(정리 잡 반복 118).
  ///
  /// 기기 목록에 그 낱말이 있으면 **기기에** 적고, 없고 로그인했으면
  /// **서버에** 적는다. 어느 쪽이든 적었으면 [revision]을 올려 보고 있는
  /// 화면이 다시 읽게 한다.
  ///
  /// 전에는 이 열여덟 줄이 예문 **더하기·빼기·바꾸기 셋에 글자까지 같게**
  /// 있었다. 한 곳만 `revision.value++`를 빠뜨리면 **그 동작만 화면에 바로
  /// 안 보이고**(앱을 다시 열어야 보인다), 기기 갈래를 빠뜨리면 기기에 둔
  /// 낱말의 예문이 **조용히 안 저장된다.**
  ///
  /// 서버에 적다 터지면 false. 부르는 쪽이 '못 했다'로 알린다.
  static Future<bool> _saveExamples(
    String accountId,
    String id,
    MyWord before,
    List<WordExample> next,
  ) async {
    return _setOne(
      accountId,
      id,
      // 기기 것이 아니라 받은 [before]를 바탕으로 한다(전부터 그랬다).
      onDevice: (_) => before.copyWith(examples: next),
      onCloud: () => cloud!.setExamples(id, next),
    );
  }

  /// 낱말 하나의 한 칸을 바꿔 적는다. 기기에 있으면 [onDevice]로 바꿔 기기에,
  /// 없고 서버를 쓰는 계정이면 [onCloud]로 서버에 적는다. 둘 다 아니면 false.
  /// 서버에 적다 터지면 false이고 목록 알림도 안 올린다.
  ///
  /// 뜻·비슷한 말·발음·예문 네 자리가 이 열일곱 줄을 칸 이름만 바꿔 따로
  /// 적고 있었다(정리 잡 반복 309). 한 자리만 알림(`revision`)을 빠뜨리면
  /// 그 칸을 고쳐도 목록이 앱을 다시 열 때까지 안 바뀐다.
  static Future<bool> _setOne(
    String accountId,
    String id, {
    required MyWord Function(MyWord onDevice) onDevice,
    required Future<void> Function() onCloud,
  }) async {
    final device = await _loadDevice(accountId);
    final index = device.indexWhere((w) => w.id == id);
    if (index >= 0) {
      device[index] = onDevice(device[index]);
      await _saveDevice(accountId, device);
      revision.value++;
      return true;
    }
    if (_useCloud(accountId)) {
      try {
        await onCloud();
        revision.value++;
        return true;
      } catch (_) {
        return false;
      }
    }
    return false;
  }
}

/// 단어 필드 길이 한도. firestore.rules의 validWord와 같아야 한다.
const int wordMaxLength = 80;
const int meaningMaxLength = 200;
const int exampleMaxLength = 300;
const int topicMaxLength = 40;

/// 한 단어에 둘 수 있는 예문 수. 서버에 올리는 양을 묶어 두려고 정한다.
/// 한 낱말이 들고 갈 수 있는 예문 수. 서버의 MAX_WORD_EXAMPLES와 같아야 한다.
/// 자동으로 예문을 만들 수 있게 되면서 5개로는 금방 찼다(5차 467, 사용자 요청).
const int examplesMaxCount = 10;

/// 예문 자리가 다 찼을 때 할 말.
const String examplesFullMessage = '예문은 $examplesMaxCount개까지 넣을 수 있어요.';

/// 예문 뜻만 적고 예문을 비워 둔 칸이 있을 때 막는 까닭(5차 504).
///
/// 저장은 빈 예문 칸을 버린다(칸만 열어 두고 저장해도 괜찮아야 하니까).
/// 그런데 **뜻만 적어 둔 칸도 함께 버려졌다.** 적어 둔 글이 말 한마디 없이
/// 사라져서, 저장하고 돌아오면 쓴 적 없는 것처럼 보였다.
/// 이제 그 칸이 있으면 저장을 막고 몇 번째 칸인지 짚는다.
///
/// [index]는 화면에 적힌 번호(1부터)다.
String wordExampleNeedsTextMessage(int index) =>
    '예문 $index를 적어 주세요. 뜻만 적으면 담지 못해요.';

/// 뜻만 적힌 첫 예문 칸의 번호(1부터). 없으면 null.
///
/// [texts]와 [meanings]는 길이가 같아야 한다.
int? wordExampleMissingTextAt(List<String> texts, List<String> meanings) {
  for (var i = 0; i < texts.length; i++) {
    final text = texts[i].trim();
    final meaning = i < meanings.length ? meanings[i].trim() : '';
    if (text.isEmpty && meaning.isNotEmpty) return i + 1;
  }
  return null;
}

/// 유의어 하나의 길이와 개수.
const int synonymMaxLength = 40;
const int synonymsMaxCount = 10;

/// 저장된 유의어 목록을 읽는다. 예전에 저장한 단어에는 이 칸이 없다.
List<String> parseWordSynonyms(Object? raw) {
  if (raw is! List) return const [];
  return clipWordSynonyms([
    for (final item in raw)
      if (item is String) item,
  ]);
}

/// 빈 것과 겹치는 것을 버리고, 길이와 개수를 한도 안으로 줄인다.
List<String> clipWordSynonyms(List<String> synonyms) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in synonyms) {
    final one = clipToLength(raw.trim(), synonymMaxLength);
    if (one.isEmpty || !seen.add(one)) continue;
    out.add(one);
    if (out.length >= synonymsMaxCount) break;
  }
  return out;
}

/// 사람이 적은 한 줄('big, large')을 목록으로 나눈다. 쉼표·가운뎃점으로 나눈다.
List<String> parseSynonymInput(String text) => clipWordSynonyms(
    [for (final one in text.split(RegExp(r'[,，·/]'))) tidyTypedWord(one)]);

/// 목록을 다시 한 줄로. 고치기 칸에 되돌려 넣을 때 쓴다.
String synonymInputText(List<String> synonyms) => synonyms.join(', ');

/// 빈 예문을 버리고, 길이와 개수를 한도 안으로 줄인다.
List<WordExample> clipWordExamples(List<WordExample> examples) => [
      for (final e in examples)
        if (!e.isEmpty)
          WordExample(
            text: clipToLength(e.text.trim(), exampleMaxLength),
            translation: clipToLength(e.translation.trim(), exampleMaxLength),
            sourceSentenceId: e.sourceSentenceId,
          ),
    ].take(examplesMaxCount).toList();

/// [text]를 UTF-16 길이 [max] 안으로 자른다. 이모지 같은 두 칸짜리 글자를
/// 반으로 자르지 않는다.
String clipToLength(String text, int max) {
  if (text.length <= max) return text;
  final buffer = StringBuffer();
  var length = 0;
  for (final rune in text.runes) {
    final size = rune > 0xFFFF ? 2 : 1;
    if (length + size > max) break;
    buffer.writeCharCode(rune);
    length += size;
  }
  return buffer.toString();
}
