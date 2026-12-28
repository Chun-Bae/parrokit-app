// 백업에 문장·단어를 담고 되돌린다(5차 345, 사용자 요청).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parrokit/core/content/my_sentence_store.dart';
import 'package:parrokit/core/content/my_word_store.dart';
import 'package:parrokit/core/content/study_data_transfer.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    MySentenceStore.cloud = null;
    MyWordStore.cloud = null;
  });

  // 단어 발음이 빠져 있었다(5차 566). 문장은 담는데 단어만 빠뜨려서,
  // 파일로 옮기거나 백업에서 되돌리면 적어 둔 발음이 사라졌다.
  test('단어 발음도 함께 담고 되돌린다', () async {
    await MyWordStore.add('me',
        language: '영어', word: 'huge', meaning: '거대한', pronunciation: '휴지');

    final json = await exportStudyData('me');
    expect(json, contains('휴지'));

    SharedPreferences.setMockInitialValues({});
    await importStudyData('me', json);

    final word = (await MyWordStore.loadFor('me', '영어')).single;
    expect(word.pronunciation, '휴지');
  });

  test('발음이 없는 예전 파일도 읽는다', () async {
    const old = '{"version":1,"words":[{"language":"영어","word":"huge"}]}';

    final count = await importStudyData('me', old);

    expect(count.words, 1);
    expect((await MyWordStore.loadFor('me', '영어')).single.pronunciation, '');
  });

  // 칸이 빠진 파일(정리 잡 반복 848). 다른 테스트는 `exportStudyData`가 쓴 파일이라
  // 칸이 다 차 있어서, 빈 칸의 `?? ''`을 `?? 'x'`로 바꿔도 통과했다 - 그러면 글이나
  // 언어가 없는 줄이 'x'로 들어오고, 뜻·발음·예문에 엉뚱한 글이 붙는다.
  test('칸이 빠진 파일: 글·언어 없는 줄은 건너뛰고, 나머지 빈 칸은 빈 글로 넣는다', () async {
    final file = jsonEncode({
      'version': 1,
      'sentences': [
        {'language': '영어', 'text': 'Bare one'},
        {'language': '영어'},
        {'text': 'No language'},
      ],
      'words': [
        {
          'language': '영어',
          'word': 'bare',
          'examples': [
            <String, Object>{},
            {'text': 'A bare example'},
          ],
        },
        {'language': '영어'},
        {'word': 'nolang'},
      ],
    });

    final count = await importStudyData('me', file);

    expect(count, (sentences: 1, words: 1));
    final sentence = (await MySentenceStore.load('me')).single;
    expect(sentence.language, '영어');
    expect(sentence.text, 'Bare one');
    expect(sentence.translation, '');
    expect(sentence.pronunciation, '');
    expect(sentence.author, '');
    final word = (await MyWordStore.load('me')).single;
    expect(word.language, '영어');
    expect(word.word, 'bare');
    expect(word.meaning, '');
    // 글 없는 예문은 버리고(저장소 규칙), 뜻 없는 예문은 빈 뜻으로 남는다.
    expect(word.examples.single.text, 'A bare example');
    expect(word.examples.single.translation, '');
  });

  test('담았다가 그대로 되돌린다', () async {
    await MySentenceStore.add('me',
        language: '영어', text: 'Nice to meet you.', translation: '만나서 반가워요.');
    await MyWordStore.add('me',
        language: '영어',
        word: 'huge',
        meaning: '엄청 큰',
        synonyms: ['big'],
        examples: [const WordExample(text: 'It is huge.', translation: '커요.')]);

    final json = await exportStudyData('me');

    // 다른 기기(빈 저장소)에서 되돌린다.
    SharedPreferences.setMockInitialValues({});
    final count = await importStudyData('me', json);
    expect(count.sentences, 1);
    expect(count.words, 1);

    final sentence = (await MySentenceStore.loadFor('me', '영어')).single;
    expect(sentence.text, 'Nice to meet you.');
    expect(sentence.translation, '만나서 반가워요.');
    final word = (await MyWordStore.loadFor('me', '영어')).single;
    expect(word.word, 'huge');
    expect(word.meaning, '엄청 큰');
    expect(word.synonyms, ['big']);
    expect(word.examples.single.text, 'It is huge.');
  });

  test('이미 있는 것은 건너뛴다', () async {
    await MySentenceStore.add('me', language: '영어', text: 'Hello there!');
    final json = await exportStudyData('me');
    final count = await importStudyData('me', json);
    expect(count.sentences, 0, reason: '같은 문장은 또 넣지 않는다');
    expect((await MySentenceStore.loadFor('me', '영어')).length, 1);
  });

  test('고른 것만 담고, 고른 것만 되돌린다', () async {
    await MySentenceStore.add('me', language: '영어', text: 'Hello there!');
    await MyWordStore.add('me', language: '영어', word: 'huge');

    final onlyWords = await exportStudyData('me', sentences: false);
    expect((jsonDecode(onlyWords) as Map)['sentences'], isEmpty);

    final all = await exportStudyData('me');
    SharedPreferences.setMockInitialValues({});
    final count = await importStudyData('me', all, words: false);
    expect(count.sentences, 1);
    expect(count.words, 0);
    expect(await MyWordStore.loadFor('me', '영어'), isEmpty);
  });

  test('깨진 글이나 모르는 형식은 아무것도 넣지 않고 못 읽었다고 한다', () async {
    // 전에는 0을 돌려줬다. 그러면 '이미 다 있다'와 구별되지 않아서, 엉뚱한
    // 파일을 골라도 '새로 들어온 문장과 단어는 없어요.'가 떴다(5차).
    await expectLater(
      importStudyData('me', '{'),
      throwsA(predicate(
          (e) => e.toString().contains(studyFileUnreadableMessage))),
    );
    await expectLater(
      importStudyData('me', jsonEncode({'version': 99, 'sentences': []})),
      throwsA(predicate(
          (e) => e.toString().contains(studyFileUnreadableMessage))),
    );
    // 던지더라도 쓰다 만 것이 남으면 안 된다.
    expect(await MySentenceStore.load('me'), isEmpty);
  });

  group('백업에 담은 것 목록', () {
    test('예전 백업(목록 없음)은 클립만 담긴 것으로 읽는다', () {
      final parts = BackupParts.fromManifest(null);
      expect(parts.clips, isTrue);
      expect(parts.sentences, isFalse);
      expect(parts.words, isFalse);
    });

    test('적힌 것만 담긴 것으로 읽는다', () {
      final parts = BackupParts.fromManifest(['sentences', 'words']);
      expect(parts.clips, isFalse);
      expect(parts.sentences, isTrue);
      expect(parts.names, ['sentences', 'words']);
    });

    test('고른 것과 들어 있는 것 둘 다인 것만 되돌린다', () {
      const picked = BackupParts.all();
      final inFile = BackupParts.fromManifest(['clips']);
      expect(picked.intersect(inFile),
          const BackupParts(clips: true, sentences: false, words: false));
    });
  });

  // 서버에 못 올려 이 기기에만 저장한 단어도 '들어온 것'이다(5차).
  //
  // 규칙 배포 전이거나 오프라인이면 MyWordStore.add가 savedOnDevice를
  // 돌려준다. 단어는 '내 단어'에 멀쩡히 보이는데, 전에는 added만 세서
  // 숫자가 0이었고 화면은 '새로 들어온 문장과 단어는 없어요'라고 알렸다.
  test('서버에 못 올린 단어도 들어온 것으로 센다', () async {
    MyWordStore.cloud = _FailingWordCloud();
    addTearDown(() => MyWordStore.cloud = null);

    const file = '{"version":1,"words":['
        '{"language":"영어","word":"brittle","meaning":"잘 부러지는"}]}';

    final count = await importStudyData('me', file);

    expect(count.words, 1);
    expect(studyRestoreSummary(count), '단어 1개를 불러왔어요.');
    // 실제로 기기에 들어와 있어야 센 것이 거짓말이 아니다.
    expect((await MyWordStore.loadFor('me', '영어')).single.word, 'brittle');
  });

  // 지난 파일을 넣다가 그 뒤에 고친 뜻이 옛것으로 돌아가면 안 된다. 화면의
  // '없는 것만 더해요'가 이 말이다(12-29).
  test('이미 있는 문장·단어는 파일의 뜻이 달라도 그대로 둔다', () async {
    await MySentenceStore.add('guest',
        language: '영어', text: 'Hi', translation: '지금 뜻');
    await MyWordStore.add('guest',
        language: '영어', word: 'cat', meaning: '지금 뜻');
    const file = '{"version":1,'
        '"sentences":[{"language":"영어","text":"Hi","translation":"옛 뜻"}],'
        '"words":[{"language":"영어","word":"cat","meaning":"옛 뜻"}]}';

    final count = await importStudyData('guest', file);

    expect(count, (sentences: 0, words: 0));
    expect((await MySentenceStore.load('guest')).single.translation, '지금 뜻');
    expect((await MyWordStore.load('guest')).single.meaning, '지금 뜻');
  });

  test('이미 있는 단어는 서버가 막혀도 세지 않는다', () async {
    await MyWordStore.add('me', language: '영어', word: 'brittle');
    MyWordStore.cloud = _FailingWordCloud();
    addTearDown(() => MyWordStore.cloud = null);

    const file = '{"version":1,"words":[{"language":"영어","word":"brittle"}]}';

    expect((await importStudyData('me', file)).words, 0);
    expect((await MyWordStore.loadFor('me', '영어')).length, 1);
  });

  // 많이 모은 사람의 파일(손님 눈 목록 3 '더', 12-24). 전에는 하나 넣을 때마다
  // 가진 것을 서버에서 모두 다시 읽었다 - 단어 500개면 25만 번을 읽었다.
  group('많이 든 파일', () {
    String bigFile({int sentences = 300, int words = 500}) => jsonEncode({
          'version': 1,
          'sentences': [
            for (var i = 0; i < sentences; i++)
              {'language': '영어', 'text': 'Sentence number $i', 'topic': '일상'},
          ],
          'words': [
            for (var i = 0; i < words; i++)
              {'language': '영어', 'word': 'word$i', 'meaning': '뜻 $i'},
          ],
        });

    test('문장 300개·단어 500개를 적힌 차례대로 넣고, 다시 넣으면 0개다', () async {
      final count = await importStudyData('guest', bigFile());

      expect(count, (sentences: 300, words: 500));
      final sentences = await MySentenceStore.load('guest');
      expect([for (final s in sentences) s.text],
          [for (var i = 0; i < 300; i++) 'Sentence number $i']);
      final words = await MyWordStore.load('guest');
      expect([for (final w in words) w.word],
          [for (var i = 0; i < 500; i++) 'word$i']);
      expect({for (final w in words) w.id}.length, 500, reason: 'id가 안 겹친다');

      expect(await importStudyData('guest', bigFile()),
          (sentences: 0, words: 0));
    });

    test('파일 안에서 겹치는 것은 한 번만 넣는다', () async {
      final file = jsonEncode({
        'version': 1,
        'sentences': [
          {'language': '영어', 'text': 'Same one'},
          {'language': '영어', 'text': '  Same one  '},
          {'language': '일본어', 'text': 'Same one'},
        ],
        'words': [
          {'language': '영어', 'word': 'same'},
          {'language': '영어', 'word': ' SAME '},
          {'language': '일본어', 'word': 'same'},
        ],
      });

      expect(await importStudyData('guest', file), (sentences: 2, words: 2));
    });

    test('단어를 서버에서 한 번만 읽는다', () async {
      final cloud = _CountingWordCloud();
      MyWordStore.cloud = cloud;

      final count = await importStudyData('me', bigFile(sentences: 0));

      expect(count.words, 500);
      expect(cloud.loads, 1);
      expect(cloud.saved.length, 500);
      expect([for (final w in cloud.saved.take(3)) w.word],
          ['word0', 'word1', 'word2']);
    });

    test('한꺼번에 올리는 서버에는 한 번에 넘기고, 거절된 것은 이 기기에 남긴다', () async {
      final cloud = _BulkWordCloud(reject: (w) => w.word == 'word7');
      MyWordStore.cloud = cloud;

      final count = await importStudyData('me', bigFile(sentences: 0, words: 20));

      expect(count.words, 20, reason: '이 기기에 남은 것도 들어온 것이다');
      expect(cloud.loads, 1);
      expect(cloud.bulkCalls, 1);
      expect(cloud.saved.length, 19);
      // 거절된 단어는 이 기기에 있어서 목록에 보인다.
      cloud.loadResult = cloud.saved;
      final words = await MyWordStore.loadFor('me', '영어');
      expect(words.length, 20);
      expect(words.any((w) => w.word == 'word7'), isTrue);
    });
  });

  test('되돌린 결과를 사람 말로 적는다', () {
    expect(studyRestoreSummary((sentences: 12, words: 3)),
        '문장 12개 · 단어 3개를 불러왔어요.');
    expect(
        studyRestoreSummary((sentences: 0, words: 0)), '새로 들어온 문장과 단어는 없어요.');
  });
}

/// 서버가 막힌 척한다(규칙 배포 전이거나 오프라인). 읽기는 비어 있고,
/// 저장은 터진다 - MyWordStore는 이때 이 기기에만 저장한다.
class _FailingWordCloud implements WordCloud {
  @override
  Future<List<MyWord>> load(String ownerId) async => const [];

  @override
  Future<bool> add(String ownerId, MyWord word,
          {bool allowDuplicate = false}) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setLanguage(String id, String language) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setWord(String id, String word) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setMeaning(String id, String meaning) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setPronunciation(String id, String pronunciation) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setSynonyms(String id, List<String> synonyms) async =>
      throw Exception('permission-denied');

  @override
  Future<void> setExamples(String id, List<WordExample> examples) async =>
      throw Exception('permission-denied');

  @override
  Future<void> remove(String id) async =>
      throw Exception('permission-denied');
}

/// 읽은 횟수를 세는 서버. 한꺼번에 올리기는 모른다(하나씩 받는다).
class _CountingWordCloud extends _FailingWordCloud {
  int loads = 0;
  final saved = <MyWord>[];
  List<MyWord> loadResult = const [];

  @override
  Future<List<MyWord>> load(String ownerId) async {
    loads++;
    return loadResult;
  }

  @override
  Future<bool> add(String ownerId, MyWord word,
      {bool allowDuplicate = false}) async {
    // 겹치는지 보려면 서버를 한 번 더 읽는다(진짜 서버가 그렇다).
    if (!allowDuplicate) loads++;
    saved.add(word);
    return true;
  }
}

/// 한꺼번에 올릴 줄 아는 서버.
class _BulkWordCloud extends _CountingWordCloud implements WordCloudBulk {
  _BulkWordCloud({required this.reject});

  final bool Function(MyWord word) reject;
  int bulkCalls = 0;

  @override
  Future<List<MyWord>> addAll(String ownerId, List<MyWord> words) async {
    bulkCalls++;
    saved.addAll(words.where((w) => !reject(w)));
    return words.where(reject).toList();
  }
}
