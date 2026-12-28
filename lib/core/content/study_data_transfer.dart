// 내 문장과 내 단어를 백업 파일에 담고 다시 읽는다(5차 345, 사용자 요청).
//
// 백업은 클립과 자막(paro.db + 영상)만 담았다. 문장과 단어는 기기(또는 서버)에
// 따로 있어서 백업 파일에는 들어가지 않았고, 폰을 바꾸면 로그인하지 않은
// 사람은 잃었다.
//
// 예전 백업과 섞이지 않게 `study.json`이라는 파일 하나를 더 넣는다. 그 파일이
// 없는 예전 백업은 지금까지처럼 클립만 되돌린다.

import 'dart:convert';

import 'package:parrokit/core/content/sentence_topic_label.dart';
import 'package:parrokit/core/content/default_conversation_sentences.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/pasted_text.dart';
import 'package:parrokit/core/content/sentence_cloud_store.dart';

/// 백업 안의 공부 자료 파일 이름.
const String studyDataFileName = 'study.json';

/// 이 파일의 형식 번호. 읽을 때 모르는 번호면 읽지 않는다.
const int studyDataVersion = 1;

/// 들어온 개수.
typedef StudyRestoreCount = ({int sentences, int words});

/// 내 문장·단어를 백업에 담을 글로 만든다.
///
/// [ids]면 id도 적는다. 백업은 연습 기록을 함께 담는데 기록이 id에 묶여 있어,
/// 새로 들어온 문장·단어에 그 기록을 이어 주려면 있어야 한다([studyIdMap]).
Future<String> exportStudyData(
  String accountId, {
  bool sentences = true,
  bool words = true,
  bool ids = false,
}) async {
  final sentenceList = sentences ? await MySentenceStore.load(accountId) : [];
  final wordList = words ? await MyWordStore.load(accountId) : [];
  return const JsonEncoder.withIndent('  ').convert({
    'version': studyDataVersion,
    'savedAt': DateTime.now().toIso8601String(),
    'sentences': [
      for (final s in sentenceList)
        {
          if (ids) 'id': s.id,
          'language': s.language,
          'text': s.text,
          'translation': s.translation,
          'pronunciation': s.pronunciation,
          'topic': s.topic,
          'author': s.author,
          // 남의 공개 문장을 저장한 것이면 누구 것인지도. 안 적으면 불러온 뒤
          // 내가 만든 문장이 되어 내 이름으로 다시 공유할 수 있었다.
          if (s.authorId.isNotEmpty && s.authorId != accountId) ...{
            SentenceCloudStore.authorIdField: s.authorId,
            if (s.sourceSharedId.isNotEmpty) 'sourceSharedId': s.sourceSharedId,
          },
        },
    ],
    'words': [
      for (final w in wordList)
        {
          if (ids) 'id': w.id,
          'language': w.language,
          'word': w.word,
          'meaning': w.meaning,
          // 발음이 빠져 있었다(5차 566). 문장은 담는데 단어만 빠뜨려서,
          // 파일로 옮기거나 백업에서 되돌리면 적어 둔 발음이 사라졌다.
          // '뜻·발음 생성'으로 채운 것도 함께 사라진다.
          'pronunciation': w.pronunciation,
          'topic': w.topic,
          'synonyms': w.synonyms,
          'examples': [
            for (final e in w.examples)
              {'text': e.text, 'translation': e.translation},
          ],
        },
    ],
  });
}

/// 읽을 수 없는 파일을 골랐을 때(5차).
///
/// 전에는 못 읽어도 0을 돌려줘서, 엉뚱한 파일을 골랐을 때도 '새로 들어온
/// 문장과 단어는 없어요.'가 떴다. 사용자 눈에는 **이미 다 들어 있는 파일**을
/// 고른 것과 똑같이 보인다. 그래서 잘못 골랐다는 것을 모르고 넘어간다.
const String studyFileUnreadableMessage =
    '이 파일에서 문장과 단어를 찾지 못했어요. 내보내기로 만든 파일이 맞는지 봐 주세요.';

/// 백업에서 읽은 글을 내 문장·단어로 되돌린다. 이미 있는 것은 건너뛴다.
///
/// 모르는 형식이거나 글이 깨졌으면 [studyFileUnreadableMessage]를 담아 던진다.
/// 0을 돌려주는 것은 **제대로 읽었는데 더할 것이 없을 때**뿐이다. 둘을
/// 가르지 않으면 "못 읽었다"와 "이미 다 있다"가 같은 말로 나온다.
Future<StudyRestoreCount> importStudyData(
  String accountId,
  String source, {
  bool sentences = true,
  bool words = true,
}) async {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } catch (_) {
    throw Exception(studyFileUnreadableMessage);
  }
  if (decoded is! Map<String, dynamic>) {
    throw Exception(studyFileUnreadableMessage);
  }
  final data = decoded;

  final version = (data['version'] as num?)?.toInt() ?? 0;
  if (version <= 0 || version > studyDataVersion) {
    throw Exception(studyFileUnreadableMessage);
  }

  // 하나씩 넣지 않고 모아서 한 번에 넣는다. 하나씩 넣으면 그때마다 가진 것을
  // 서버에서 모두 다시 읽는다(손님 눈 목록 3 '더', 12-24).
  var addedSentences = 0;
  if (sentences) {
    final items = <DefaultConversationSentence>[];
    for (final item in (data['sentences'] as List? ?? const [])) {
      if (item is! Map) continue;
      final text = (item['text'] as String? ?? '').trim();
      final language = (item['language'] as String? ?? '').trim();
      if (text.isEmpty || language.isEmpty) continue;
      items.add(DefaultConversationSentence(
        id: '',
        language: language,
        text: text,
        translation: item['translation'] as String? ?? '',
        pronunciation: item['pronunciation'] as String? ?? '',
        topic: item['topic'] as String? ?? '내 문장',
        author: item['author'] as String? ?? '',
        authorId: item[SentenceCloudStore.authorIdField] as String? ?? '',
        sourceSharedId: item['sourceSharedId'] as String? ?? '',
      ));
    }
    addedSentences = await MySentenceStore.addMany(accountId, items);
  }

  var addedWords = 0;
  if (words) {
    final drafts = <MyWord>[];
    for (final item in (data['words'] as List? ?? const [])) {
      if (item is! Map) continue;
      final word = (item['word'] as String? ?? '').trim();
      final language = (item['language'] as String? ?? '').trim();
      if (word.isEmpty || language.isEmpty) continue;
      drafts.add(MyWord(
        id: '',
        language: language,
        word: word,
        meaning: item['meaning'] as String? ?? '',
        // 예전 파일에는 이 칸이 없다. 없으면 빈 값으로 둔다.
        pronunciation: item['pronunciation'] as String? ?? '',
        topic: item['topic'] as String? ?? myOwnWordTopic,
        synonyms: [
          for (final s in (item['synonyms'] as List? ?? const []))
            if (s is String) s,
        ],
        examples: [
          for (final e in (item['examples'] as List? ?? const []))
            if (e is Map)
              WordExample(
                text: e['text'] as String? ?? '',
                translation: e['translation'] as String? ?? '',
              ),
        ],
      ));
    }
    // 서버에 못 올려 이 기기에만 남은 것도 들어온 것이다(규칙 배포 전이거나
    // 오프라인). 전에는 그것을 안 세서, 단어가 멀쩡히 들어왔는데도 '새로 들어온
    // 문장과 단어는 없어요'라고 알렸다(5차).
    addedWords = await MyWordStore.addMany(accountId, drafts);
  }

  return (sentences: addedSentences, words: addedWords);
}

/// 백업에 적힌 문장·단어 id를 지금 이 계정에서 같은 문장·단어가 가진 id로
/// 잇는 표. id가 그대로면 넣지 않는다. [importStudyData] 뒤에 부른다.
///
/// 서버에 다시 넣은 문장은 id가 새로 생긴다. 그대로 두면 연습 기록은 옛 id에
/// 남고 문장은 처음 보는 것처럼 친밀도 0이었다(손님 눈 목록 29 '루2', 12-26).
Future<Map<String, String>> studyIdMap(
  String accountId,
  String source, {
  bool sentences = true,
  bool words = true,
}) async {
  try {
    final data = jsonDecode(source);
    if (data is! Map) return const {};
    String keyOf(Object? language, String text) => '$language|$text';
    String wordOf(String word) =>
        clipToLength(word.trim(), wordMaxLength).toLowerCase();

    final map = <String, String>{};
    void match(Object? list, String field, String Function(String) tidy,
        Map<String, String> now) {
      final alive = now.values.toSet();
      for (final item in (list as List? ?? const [])) {
        if (item case {'id': final String id} when !alive.contains(id)) {
          final to =
              now[keyOf(item['language'], tidy(item[field] as String? ?? ''))];
          if (to != null) map[id] = to;
        }
      }
    }

    if (sentences) {
      match(data['sentences'], 'text', tidyPastedText, {
        for (final s in await MySentenceStore.load(accountId))
          keyOf(s.language, tidyPastedText(s.text)): s.id,
      });
    }
    if (words) {
      match(data['words'], 'word', wordOf, {
        for (final w in await MyWordStore.load(accountId))
          keyOf(w.language, wordOf(w.word)): w.id,
      });
    }
    return map;
  } catch (_) {
    return const {};
  }
}

/// 백업에 든 것을 사람 말로 적는다('문장 12개 · 단어 3개').
///
/// [levelLeft]는 다른 계정의 백업이라 레벨을 두고 왔을 때다.
String studyRestoreSummary(StudyRestoreCount count, {bool levelLeft = false}) {
  final summary = _studyRestoreCounts(count);
  return levelLeft ? '$summary 레벨은 계정마다 따로예요.' : summary;
}

String _studyRestoreCounts(StudyRestoreCount count) {
  final parts = <String>[
    if (count.sentences > 0) '문장 ${count.sentences}개',
    if (count.words > 0) '단어 ${count.words}개',
  ];
  if (parts.isEmpty) return '새로 들어온 문장과 단어는 없어요.';
  // 이 안내는 백업 불러오기와 '문장·단어 파일에서 불러오기' 둘 다 쓴다.
  // 흐름 이름이 '불러오기'라 끝말도 맞춘다(5차 487).
  return '${parts.join(' · ')}를 불러왔어요.';
}

/// 백업·불러오기에서 하나도 고르지 않아 막혔을 때(5차 503).
///
/// 시트의 꺼진 단추 아래와 백업을 시작하는 쪽이 같은 말을 쓴다. 전에는
/// 시트가 '하나는 골라 주세요.', 서비스가 '백업할 것을 하나는 골라 주세요.'로
/// 갈려 있었다.
///
/// 빨강으로 적지 않는다. 아직 안 고른 것은 잘못이 아니라 할 일이다. 같은
/// 자리의 다른 화면(새 클립 '영상을 먼저 골라 주세요.', 음성 만들기 '읽을
/// 글을 적어 주세요.')도 흐린 글씨를 쓴다(5차 475의 규칙).
const String backupNoPartsMessage = '하나는 골라 주세요.';

/// 고른 것이 그 백업 파일에는 없어서 하나도 못 불러왔을 때(5차).
///
/// 전에는 이때도 '다 됐어요 / 다 불러왔어요.'가 떴다. 클립만 고르고 문장·단어만
/// 담긴 파일을 고르면 아무것도 안 들어오는데 다 들어온 것처럼 말했다.
/// 되찾는 자리에서 거짓말을 하면, 사용자는 제대로 된 백업 파일을 지운다.
const String backupNothingRestoredMessage = '고른 것이 이 백업 파일에 없어요.';

/// 고른 파일이 우리 백업이 아니거나 깨졌을 때(12-29).
const String backupFileUnreadableMessage = '백업 파일이 아니에요. 다른 파일을 골라 주세요.';

/// 백업에 담을 것들(5차 345, 사용자 요청: 문장·단어·클립을 고르게).
class BackupParts {
  const BackupParts({
    this.clips = true,
    this.sentences = true,
    this.words = true,
  });

  const BackupParts.all() : this();

  final bool clips;
  final bool sentences;
  final bool words;

  bool get isEmpty => !clips && !sentences && !words;
  bool get needsStudyFile => sentences || words;

  BackupParts copyWith({bool? clips, bool? sentences, bool? words}) =>
      BackupParts(
        clips: clips ?? this.clips,
        sentences: sentences ?? this.sentences,
        words: words ?? this.words,
      );

  List<String> get names => [
        if (clips) 'clips',
        if (sentences) 'sentences',
        if (words) 'words',
      ];

  /// manifest에 적힌 목록을 읽는다. 적혀 있지 않은 예전 백업은 클립만 담겼다.
  static BackupParts fromManifest(Object? value) {
    if (value is! List) {
      return const BackupParts(sentences: false, words: false);
    }
    final set = {
      for (final v in value)
        if (v is String) v
    };
    return BackupParts(
      clips: set.contains('clips'),
      sentences: set.contains('sentences'),
      words: set.contains('words'),
    );
  }

  /// 고른 것과 백업에 든 것 둘 다인 것만.
  BackupParts intersect(BackupParts other) => BackupParts(
        clips: clips && other.clips,
        sentences: sentences && other.sentences,
        words: words && other.words,
      );

  @override
  bool operator ==(Object other) =>
      other is BackupParts &&
      other.clips == clips &&
      other.sentences == sentences &&
      other.words == words;

  @override
  int get hashCode => Object.hash(clips, sentences, words);

  @override
  String toString() => 'BackupParts(${names.join(',')})';
}
